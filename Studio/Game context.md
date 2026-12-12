# Game context
Ebb · Backcountry is a top-down survival expedition built in Godot 4.7 with GL Compatibility. Mara stabilizes the player after the loss of an arm. The player searches a procedural landscape for the kiln holding the missing arm. Exploration and clues can resolve this goal without combat. Blood pays for attacks and dodges as well as survival.

The normal entry point is `scenes/game.tscn` and `scripts/expedition.gd`. Surface guard rosters stream through `scripts/survey_groups.gd`. Underground guards live in `scripts/survey_delve.gd`. Both use `ExpeditionCombat.spawn_enemy()`. The controller forwards each committed wind-up to `scripts/trail_audio.gd`, which also handles regional ambience and footsteps.

On seed 2026, Reed Burrows hosts the Fen Matriarch and Reed Heron. Fault Hollow hosts the Fault Bellkeeper and Shale Moth. Deep galleries have a boss at the specimen case every third floor. The field compass shows a needle when a marked destination gives it a bearing. The arm-search objective follows the evidence from the relay and refuge.

In the field, blood appears as a brushstroke on the dressing. Breath appears as a row of stitches. The journal holds the exact values and training marks. The game bundles Radley for titles and italic notes and Spectral for reading text. The map, inventory, encounter labels and training cards use the same lettering.

Surface materials mix rotated, overlapping patches of the existing paintings. Worn paths expose quieter stretches of compacted ground. The river surface spans banks, shoals and channels. Dark blue hides the bed in deep water. Pale stones under blue-green water trace a wadeable shelf, and the light at the bank follows the shoreline. The movement sampler uses the same four terrain samples and curve as the renderer. The two sides of each district crossing share a gravel bar. [Matched river views](Playtest/River-crossings.png)

The local Fieldwork build adds eight travelers per district and seeded finds along trails and across dry ground. The active requests and fares are in J. M opens a trail survey on the surface and an excavated route map in a mine. C opens the country atlas from the surface survey. A local pin takes priority over a country bearing until arrival. U spends training points when the player chooses.

A favor, specimen or three pieces of amber earns a mail fare. After confirming the goal district, press R at a camp or relay to preview a leg and Enter to board. Subsequent commissions unlock direct return travel to a visited district pinned in the atlas. Ice galleries have Glasswing and volcanic galleries have Cinder Stag at the specimen case every third floor. Existing saves preserve their rosters and floor plans. See [[Fieldwork playtest]] for reference views and remaining questions.

Consult the repository README and FIELD-GUIDE for controls, progression and playtest commands. Use AGENTS.md for engine conventions and verification requirements. The preset still defaults to ../Playtest/Backcountry/Ebb-Backcountry.exe. Fieldwork was exported separately to ../Playtest/Fieldwork/Ebb-Fieldwork.exe. Both builds share the same autosave.
