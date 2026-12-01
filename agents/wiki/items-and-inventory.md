---
title: Items and inventory
updated: 2026-12-01
tags: [godot, inventory, items, ebb]
---

# Items and inventory

How a world object becomes an inventory slot and back again. Implementation:
`scripts/item_data.gd` (`Item`), `scripts/item_pickup.gd`, `scripts/player_inventory.gd`,
`scripts/inventory_screen.gd`, `scripts/item_icons.gd` (autoload `ItemIcons`); scenes:
`scenes/{Apple,bannana,bottle,can}.tscn`, `scenes/inventory_screen.tscn`. Index: [[index]].

## Data model

`Item` is a `Resource` with four fields: `item_ID: int`, `item_name: String`,
`path_to_scene: String`, `throwable: bool`. There are no standalone `.tres` files — each item
type owns one instance stored as an embedded sub-resource inside the item's own scene:

```ini
[sub_resource type="Resource" id="Resource_h8w7v"]
script = ExtResource("2_qoyyq")
item_ID = 2
item_name = "Apple"
path_to_scene = "res://scenes/Apple.tscn"
throwable = true
```

`path_to_scene` is the only link back to the world object, which is why drop and throw can
respawn an item without a second lookup table.

| `item_ID` | `item_name` | Scene | Throwable |
| --- | --- | --- | --- |
| 0 | Bananna | `scenes/bannana.tscn` | yes |
| 2 | Apple | `scenes/Apple.tscn` | yes |
| 3 | Bottle | `scenes/bottle.tscn` | yes |
| 4 | can | `scenes/can.tscn` | yes |

`item_ID` 1 is unused. Banana's ID is 0 because its scene never writes the field — see
[Sharp edges](#sharp-edges).

## Icon registry (`ItemIcons` autoload)

The hotbar never loads a texture per item; it asks the registry for a region of one shared
sheet (`assets/items_sprite.png`).

- `register(item_ID, texture, region)` stores `{spriteTexture, region}` in a dictionary.
- `register_from_sprite(item_ID, sprite)` reads `sprite.texture` and `sprite.region_rect`, so the
  world pickup sprite and the hotbar icon are the same pixels by construction.
- `get_icon(item_ID)` builds an `AtlasTexture` (with `filter_clip = true`) over the sheet for
  that region and returns it.

Registration happens in the item scene's `_ready` (`item_pickup.gd`), so an item's icon only
exists after that item type has spawned at least once.

## Pickup

Each item scene is an `Area2D` with `collision_mask = 2` (the player is `collision_layer = 2`),
a `SpriteIcon` (`region_enabled = true`), a `CircleShape2D` and a `body_entered` connection. The
pickup circle is per-item and not standardised — 16 px on Apple, ~12 on banana and bottle, 11 on
can — so a large item needs its own radius.

```text
body_entered
  → body is CharacterBody2D ?  (no: ignore)
  → body.get_node("Inventory").add_item(item)   → bool
  → accepted ? queue_free() : leave it in the world
```

A full inventory therefore refuses the item rather than destroying it.

## Inventory model (`PlayerInventory`)

- A plain `Node` named `Inventory` under the player, `class_name PlayerInventory`.
- `MAX_SLOTS = 5` and `inventory_array: Array[Item]` initialised to five `null`s.
- `add_item(item) -> bool`: writes the first `null` slot, tells the UI, returns `true`;
  prints `inventory is full` and returns `false` otherwise.
- `drop_item(index, player_position)`: clears the slot and its icon, instantiates
  `path_to_scene` at `player_position + Vector2(0, -150)` — the offset keeps the player from
  instantly re-collecting it.
- `throw_item(index, player_position, mouse_position)`: clears the slot and icon, spawns the
  scene at the player, then calls `throw(mouse_position - spawn_position)` on it.

No stacking, no counts, no reordering: one slot holds one item, permanently.

## Throw and despawn (`item_pickup.gd`)

`throw()` normalises the direction, sets `is_thrown`, disables `monitoring` for 0.3 s so the
item cannot be caught mid-flight, then re-enables it. `_physics_process` moves the item at
`throw_speed = 600` px/s and `queue_free()`s it after `MAX_THROW_TIME = 5.0` s. There is no
gravity or world collision — thrown items travel in a straight line and then vanish.

## Hotbar UI (`InventoryScreen`)

- `inventory_screen.tscn` is instanced under the `CanvasLayer` named `User interface` in
  `game.tscn`, in group `inventoryUI`.
- `GridContainer` `InventorySlots` (5 columns) holds five `Panel` slots, each with a
  `TextureRect` (icon) and a `Highlight` (`inventory_slot_selected.png`).
- `update_inventory(index, item_ID)` pulls the icon from `ItemIcons` and assigns it;
  `remove_texture(index)` clears it; `select_item(index)` shows the highlight on one slot.
- Wiring runs downward from the screen: `_ready` sets `inventory.inventory_ui = self`. The
  inventory model never looks up the scene tree.

Key handling for slots, drop and throw lives in `player.gd` — see [[player-and-controls]].

## Adding an item

1. Duplicate `scenes/Apple.tscn` (cleanest existing item).
2. Fill in the `Item` sub-resource: a unique `item_ID`, `item_name`, `path_to_scene` pointing at
   the new scene, `throwable`.
3. Set `SpriteIcon.region_rect` to the icon's rectangle inside `assets/items_sprite.png`; the
   hotbar shows exactly that rectangle.
4. Keep `collision_mask = 2`, the `CollisionShape2D`, and the `body_entered` connection to
   `_on_body_entered`.
5. Instance the scene in `scenes/game.tscn`, or spawn it from code.

No registry edit is needed: the icon registers itself on first spawn and `path_to_scene` makes
drop and throw work.

## Sharp edges

- **Banana has no explicit ID.** `bannana.tscn` never writes `item_ID`, so it is 0 while the
  others are 2/3/4. Only one item occupies 0 today, but the next scene left at the default would
  silently share banana's icon. Write the field.
- **Slot count has two sources of truth.** `MAX_SLOTS = 5` is declared next to a literal
  five-element array; the array is what sizes the inventory and `MAX_SLOTS` is never read.
- **Empty slots are assumed impossible in the model.** `drop_item` / `throw_item` clear the slot
  and then use `item.path_to_scene` regardless; `player.gd` guards both calls, so only a direct
  call with an empty slot breaks.
- **`body.get_node("Inventory")` is a hard-coded child name.** Any `CharacterBody2D` reaching a
  pickup without an `Inventory` child errors out.
- **`get_icon` allocates per call.** Fine for five slots, wrong for per-frame redraws.
- **`inventory_ui` is set late.** `add_item` calls `inventory_ui.update_inventory` immediately, so
  an inventory used before the hotbar's `_ready` (a headless test, a new scene) hits a null.
