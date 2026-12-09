# Game context
Ebb · Backcountry is a top-down survival expedition built in Godot 4.7 with GL Compatibility. Mara stabilizes the player after the loss of an arm. The player searches a procedural landscape for the kiln holding the missing arm. Exploration and clues can resolve this goal without combat. Blood pays for attacks and dodges as well as survival.

The normal entry point is `scenes/game.tscn` and `scripts/expedition.gd`. Surface guard rosters stream through `scripts/survey_groups.gd`. Underground guards live in `scripts/survey_delve.gd`. Both use `ExpeditionCombat.spawn_enemy()`. The controller forwards each committed wind-up to `scripts/trail_audio.gd`, which also handles regional ambience and footsteps.

On seed 2026, Reed Burrows hosts the Fen Matriarch and Reed Heron. Fault Hollow hosts the Fault Bellkeeper and Shale Moth. Deep galleries have a boss at the specimen case every third floor. The field compass shows a needle when a marked destination gives it a bearing. The arm-search objective follows the evidence from the relay and refuge.

In the field, blood appears as a brushstroke on the dressing. Breath appears as a row of stitches. The journal holds the exact values and training marks. The game bundles Radley for titles and italic notes and Spectral for reading text. The map, inventory, encounter labels and training cards use the same lettering.

Surface materials mix the existing painted swatches at two scales. Dirt trails expose finer gravel. The stones in shallow water stay fixed under moving ripples. The corner mask follows the same terrain cells that determine crossings. The paired seed-2026 [terrain comparison](Playtest/Ground-comparison.png) shows the result at gameplay scale.

Consult the repository README and FIELD-GUIDE for controls, progression and playtest commands. Use AGENTS.md for engine conventions and verification requirements. The Windows export preset targets ../Playtest/Backcountry/Ebb-Backcountry.exe.
