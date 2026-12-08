# Ebb · Field Survey

You wake up at Mara’s lamp with an empty sleeve. Somewhere beyond camp, a broken winch is holding what the animal took. You can spend blood to fight, spend time to learn where to look, or take an uncertain route while you still have strength to run.

## A first expedition

Open **Ebb-Field-Survey.exe** and press **Enter**. In the source project, open `project.godot` with Godot 4.7 and press **F5**. To share the same landscape on Windows, run `Ebb-Field-Survey.exe -- --seed=2026`.

1. Press **M** at camp. Four reports point in different directions. Select a mark and pin it if you want a compass bearing. Rumours mark a possible destination. A visit fills in its terrain and reveals neighbouring leads. **Z** changes the map scale. The simulation pauses while you read.
2. Decide what would make the trip worthwhile. A staffed station offers information and provisions. A village has tools and finite patrols. A creature den has a cave you can enter. Paths connect neighbouring districts, so you can change plans without walking back through camp.
3. For the arm, look for a kiln. A radio bearing rules out two of the four ruins. A medic’s independent account can distinguish the remaining two. You can also investigate a ruin on sight. At the correct winch, look for strips of pale cloth on the cable and the bandaged cuff. Watch the falling-rock shadow, reach the sleeve and press **E**.
4. After the recovery, take a new commission to keep your pack, training and catalogue. You can also start a fresh character. The next commissions send you after missing medicine, two silent relays, and a lost surveyor. Either refuge can take a delivery, and the relays work in either order. Later commissions draw from the same three jobs on new survey sheets.

## Reasons to take a detour

- **Field catalogue.** Inspect the cave mouth, freight table and old winch in each of Swamp, Ice, Rocky and Lava. The journal tracks all twelve entries across commissions. At three, Mara stocks Vampire Teeth. At six, she stocks Sickle Cell. At twelve, each new commission restores full health. Earlier departures restore up to 35 HP.
- **Underground.** Look for the rope at the west side of any den. A green ration tin offers a safer resupply. A guarded specimen case gives gear and research XP. A separate gallery leads down another seeded floor. The rope on each floor takes you straight back to the surface. Cleared guards, searched cases and supplies you leave behind persist for that sheet.
- **Settlements.** Villages and dens each start with two or three residents. Villages can contain a freight thief and a masked pikeman. A thief can steal a carried item and keeps it when you leave. Recover it by returning and defeating that thief. Wildlife varies by biome. Six is the surface-wide limit for active guards. New posts become stronger as you gain levels and take later commissions. A previously visited post keeps its own strength and surviving residents.
- **Terrain.** Pale, stony water is shallow enough to wade. The current can move you off your approach. Dark water and molten ground block travel. Marked routes have usable crossings. Fog, snow and rockfall change the value of the supplies in your pack.

## One blood reserve

Start with 100 HP. Bleeding consumes 0.27 HP per second of active play. A blood shot costs 1 HP and a dodge costs 3. Sprinting draws on stamina, whose ceiling is **25 + 0.75 × current HP**. At 40 HP you can hold only 55 stamina. Healing buys both time and a longer escape. At a staffed sample bench you can also spend 8 HP for 12 research XP once per station per sheet.

Discover sites, file evidence, recover specimens or defeat enemies to earn XP. Every level offers the same four repeatable choices. **Max HP** adds 5 capacity and leaves current health where it is. **Shot damage** and **fire rate** each add 5% of their base value. **Movement** adds 3% of base speed. Falling returns you to camp with 70% health and a ration. Your dropped kit stays where you fell, and you keep discoveries and training.

The stitched dressing at the upper left shows blood, stamina and training progress. The compass sewn into the right strap turns toward your pin. The selected pocket lifts on the supply roll. Choosing training stamps the ledger with the new rank.

## Five slots, twenty supplies

At a locker, **E** packs what fits. To take one particular item, press **R** to browse the shelf, then **E** to pack the displayed item. Everything else stays there. Carried tools and legendaries take a slot for as long as you want their benefit.

| Supply | What it does |
|---|---|
| Fresh Meat | Recover 25 HP immediately. |
| Salted Jerky | Pause natural bleeding for 12 seconds. |
| Honeycomb | Recover 40 HP over 6 seconds at 10% movement speed. |
| Wild Berries | Equal chance to gain 50 HP or lose 10 HP. |
| Carrot | Clear swamp fog for 12 seconds. |
| Frozen Berry | Restore normal dodge speed on snow for 12 seconds. |
| Dragon Fruit | Block the next falling rock. Leaving Lava ends the ward. |
| Soda Can | Fire for 6 seconds without paying HP for a shot. |
| Vampire Teeth | For 6 seconds, the first enemy hit by a shot returns 2 HP. |
| Garlic | For 4 seconds, repel enemies that touch the ring. Projectiles pass through. |
| Ice Cube | For 12 seconds, three hits on the same enemy freeze it for 2 seconds. |
| Cracked Mirror | For 8 seconds, a shot can ricochet once off a solid boundary. |
| Red Button | Instantly clear nearby hostile projectiles. |
| Fridge Magnet | Double the range at which you collect dropped food while carrying it. |
| Chalk | Place or move your ground mark. The surface mark also appears on the map. |
| Spare Battery | Extend the most recently activated, still-running combat effect by 3 seconds. Keep the battery if none is running. |
| Gold Star | Earn 20% more enemy XP while carried. |
| Blood Ring | Two consecutive hits charge a triple-damage third shot. A miss breaks the streak and costs 5 extra HP. |
| Hemophilia | Leave a three-second trail while moving. Enemies on it take 2 damage per second. |
| Sickle Cell | Each shot can hit two enemies. Carrying it adds 20% of normal bleeding even while jerky is active. |

## Controls

| Input | Action |
|---|---|
| WASD or arrows | Move |
| Shift while moving | Sprint on dry ground |
| Left mouse | Aim and fire while standing still. Hold for repeat fire. |
| Space | Dodge |
| E | Talk, investigate, search a locker, use a rope or take a specimen |
| 1–5, then F | Select a slot, then use its contents |
| G / Q | Drop / throw the selected item |
| R at a locker | Browse individual supplies |
| M | Open or close the field map. Use the mouse or Tab and Enter to pin a lead. |
| J or Esc | Open or close the journal |
| U | Spend a banked training point |

## For the team playtest

Try the same seed independently. Compare the first place each person chose, the clue that changed their route, and what they left in a full pack. After recovering the arm, see whether a new commission, an unfinished field record or a deeper cave gives you a specific reason to head out again. The build supports continued expeditions. How long those decisions stay interesting needs human playtesting.

Two design references informed the prototype. Minecraft’s trial spawners give a place a finite encounter budget. Ebb ties each guard and its possessions to a home. Outer Wilds lets a discovery create a reason to investigate somewhere else. Ebb uses independent radio and witness reports that revise the player’s map. [Minecraft trial spawners](https://www.minecraft.net/en-us/article/trial-spawner) · [Outer Wilds](https://www.mobiusdigitalgames.com/outer-wilds.html)
