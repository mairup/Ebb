---
title: Player and controls
updated: 2026-12-01
tags: [godot, player, input, ebb]
---

# Player and controls

The only moving thing in the scene. Implementation: `scripts/player.gd`, `scenes/player.tscn`,
instanced in `scenes/game.tscn` as `Player` in group `player`. Index: [[index]].

## Node tree

```text
Player (CharacterBody2D, collision_layer = 2, z_index = 5)
├── AnimatedSprite2D     position (0, -64), scale 0.5
├── CollisionShape2D     RectangleShape2D 52×69 at (0, -45.5)
└── Inventory            PlayerInventory (see [[items-and-inventory]])
```

`Camera2D` hangs off `Player` inside `game.tscn`, not in the player scene.

## Movement

```gdscript
const SPEED = 400.0
var direction: Vector2 = Input.get_vector("left", "right", "up", "down")
velocity = direction * SPEED
move_and_slide()
```

The four actions live in `project.godot` with arrow keys plus WASD (`A`/`D`/`W`/`S`). Add a
gamepad button by appending an event to those actions, not by adding raw-key code.

## Animation

`AnimatedSprite2D` slices `assets/player_anim_sprite_test.png` into 256×256 cells:

| Animation | Frames | Speed |
| --- | --- | --- |
| `idle` | 4 | 6 fps |
| `walk_left` | 8 | 10 fps |
| `walk_right` | 8 | 10 fps |
| `walk_up` | 8 | 12 fps |
| `walk_down` | 8 | 12 fps |

Selection is a priority chain over `direction`, horizontal first: `x > 0` → `walk_right`,
`x < 0` → `walk_left`, then `y > 0` → `walk_down`, else `walk_up`. Diagonals therefore play the
left/right animation.

## Direct key handling

`_input` reads raw keycodes instead of `InputMap` actions:

| Key | Effect |
| --- | --- |
| `1`–`5` | select hotbar slot (sets `selected_slot`, moves the highlight) |
| `G` | drop the selected item at the player |
| `Q` | throw the selected item toward the mouse |

Both item actions are guarded by `inventory.inventory_array[selected_slot] != null` — without
that guard the inventory model errors on an empty slot. The handler resolves the hotbar through
`get_tree().get_first_node_in_group("inventoryUI")` on every keypress, so the UI must exist in
that group or the lookup returns `null`.

## Wiring with the rest of the game

- **Inbound:** pickups find the player by collision (`Area2D` mask 2 ↔ player layer 2) and then
  take `get_node("Inventory")`; nothing looks the player up by group.
- **Outbound:** `inventory_screen.gd` finds the player by group `player` to reach that same
  `Inventory` node and to hand itself over as `inventory_ui`.
- **Not implemented yet:** no health, damage, hunger or eating logic exists in the scripts —
  items can be collected, dropped and thrown, and that is all. The survival loop has no code
  behind it in this checkout.
