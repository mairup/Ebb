# Fieldwork playtest

[[Game context]] · [[Session log]]

The question for this build is how soon a player can choose something interesting to do, and whether following that lead helps them reach a larger goal.

## A first walk

From Mara’s camp, follow the trail south until you meet Sol. Press **E** to hear about his sister. **M** previews the way to the freight table. At Whitepine Hold you can slip through, read the ledger and leave with a fare. Try approaching without the map first. Look for the pennant, the table and the patrol.

The named route uses seed 2026. Run `Ebb-Fieldwork.exe -- --ephemeral --seed=2026` to try it without touching an existing save. The normal executable uses the Backcountry slot.

### Camp before and after

Both captures are from the same spawn at 1280 × 720. The new view leaves room to see travelers at the edges of the screen.

![[Playtest/Fieldwork-before.png]]
![[Playtest/Fieldwork-camp.png]]

### Two different map decisions

The local survey estimates how far a report is by trail, what it might offer and where the risk lies. Mark a detour while following a country bearing and the crossing resumes on arrival. In a mine the route should follow excavated cells as passages open.

![[Playtest/Fieldwork-map.png]]
![[Playtest/Fieldwork-gallery.png]]

### Why these changes

- Starting routes felt empty. The designers of [Factorio](https://factorio.com/blog/post/fff-258) describe making starting resources more predictable and keeping them out of water. Ebb reserves the approaches to camp for travelers first. A separate seed stream fills dry ground farther out, preserving the earlier atlas.
- Following a lead needed to pay off. In [A Short Hike](https://blog.playstation.com/2021/11/13/the-award-winning-a-short-hike-hits-ps4-november-16/), discoveries give the player more ways to finish the journey. Ebb lets travelers, cave specimens and amber fund a ride once the player has worked out the destination. The entire route remains walkable.

## Human playtest

1. Start a fresh temporary expedition. Count seconds until the first voluntary detour and record what caught the player's eye.
2. Ask the player to find a den, get a specimen and return to the rope. Note whether they understand the route, camera, pocket space and the trade at the engraving.
3. Watch whether they find a relay and a refuge, discover the timetable without help, and understand what one fare buys.
4. After the first hour, ask which requests felt different and which they skipped. The frontier reuses eight trades. Check that the player still wants to investigate a new district.

The simulation covers movement, saves and encounter limits. Use real players for difficulty, discovery, visual readability and whether longer sessions stay interesting.
