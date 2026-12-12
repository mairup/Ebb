# Session log

## 2026-12-09 · Studio setup
Branch observed: playable-expedition. Existing baseline reported by integration review: d834237. The project already has a Windows playtest and a Godot export preset.

The first review traced surface and underground encounter entry points. Implementation was paused to establish this vault. No new gameplay or Windows export has been verified in this session.

Next action: check agent handoffs and Git status, establish the baseline playtest, then agree on encounter triggers and disjoint file ownership before integrating changes.
Source review found that an unset compass pin can appear to point north and that opening instructions omit the M then C sequence for choosing a district. Verify both in play. The HUD owner requested an edit to scripts/field_readout.gd before the pause. Inspect its diff before resuming.
Encounter behavior and telegraphs belong in scripts/combat/expedition_enemy.gd and enemy_art.gd. Terrain and river presentation belong in assets/terrain_ink.gdshader and flowing_water.gdshader.

## 2026-12-09 · Premium expedition pass · Producer handoff

Branch playable-expedition, HEAD d834237. Producer checks covered the vault, Git status and diff, audio assets, cue definitions and controller call sites. The working tree includes AGENTS.md, Studio/ and a HUD diff that enlarges blood digits and mission text and changes the fallback prompt to “M  Open map”. These are source observations. No new player-visible or audible outcome, test pass or Windows export was verified.

**Assignments for integration**
- Audio owner owns scripts/trail_audio.gd and assets/audio/. Five regional beds and five footstep samples exist. Keep follow, set_exploring and cue compatible. Make a hostile wind-up distinguishable from damage and footsteps during movement. The challenge cue already exists. Supply the cue ID, intended trigger, sample provenance for any new recordings, and a repeatable listening location.
- Encounter owner owns expedition_enemy.gd and enemy_art.gd. Supply the boss and mob roster, surface/delve trigger, visible wind-up and cancel/reset behavior. Emit a single warning per committed wind-up. Keep the clue-only kiln route playable. Agree on the trigger with audio before wiring it.
- Presentation owner owns the terrain and flowing-water shaders. Supply same-seed before/after views showing river edges, hazard silhouettes and enemy animation against the revised lighting.
- UI owner owns field_readout.gd. Verify the unset pin, map-to-atlas M then C instructions and blood/mission readability through the opening journey. Design and UX reviewers independently return the player problem, relevant reference observation and evidence from that journey.
- Senior integration engineer owns shared expedition.gd wiring and the Windows build. Collect each owner's changed paths, revision, reproduction steps and observed result here. Acknowledge receipt before merging shared wiring. Confirm the warning agrees with the visual wind-up, survives a second encounter and stays silent during dialogue. Listen across a biome border and on journal open/close in the Windows build.

**Next action and release checks.** Integration establishes the seed-2026 baseline using the README campaign playtest, then repeats the route after integration, including a delve and a combat-free kiln resolution. Run the AGENTS.md headless import/startup checks and inspect logs for SCRIPT ERROR. Launch the Windows export and record build revision, route, listening result and outstanding defects. Godot was not found on the producer shell PATH. Runtime verification and owner acknowledgements are pending. Open decision for encounter and audio owners: which attack marks the first warning trigger?

## 2026-12-09 · Backcountry Windows playtest

The Windows x86-64 build uses Godot 4.7.stable.official.5b4e0cb0f and game revision `0b06b7a` on `playable-expedition`. The exe SHA-256 is `3f2d11a8ef7126278ded9ab4eb9bd91b07565769af5715ac9a3118d1fed3ec24`. The full local Windows ZIP includes the matching source, field guide and screenshots. The smaller ZIP lives in `playtest/`.

| Owner | Player problem and change | Verification |
| --- | --- | --- |
| Encounter | Dens needed distinct threats with room to react. Reed Burrows introduces the Fen Matriarch’s split volley and long thrust. Fault Hollow introduces the Bellkeeper’s ring with a safe center. Their escorts join from closer range. | On seed 2026 both bosses streamed into their surface posts. Entering the ropes led to a Reed Heron and Shale Moth on the first floors. Tests checked sidesteps, ring damage, canceled wind-ups and saved guards. [Encounter captures](Playtest/Seed-2026-encounters.png) |
| Audio | A two-note warning now starts when a hostile locks its attack. The notes are synthesized in `trail_audio.gd`. Opening the journal or talking stops the warning and footsteps. | The cave exchange test observed warning playback start with a surface wind-up, stop during Mara’s dialogue and start again in the cave. The Windows capture below records the actual mix. |
| Presentation and UX | The pale pike line disappeared over snow and the unpinned compass pointed north at camp. Dark-backed lines reveal the thrust, directional ground texture and ford glints distinguish the crossings, and lifting a pin clears its needle. | Compared the same seed at camp, the east ford, molten ground and Whitepine Hold at 1280 × 720 on an RTX 3070. A sweep of 1,025 journal fold positions went from 21 invalid polygons to zero. [Before and after](Playtest/Seed-2026-comparison.png) |
| Integration | The cover identifies the clue sources and the M then C controls. The objective now follows corroborated reports through arrival at the destination. Both spawn paths share the warning signal. | M, C, Right and Enter set the east crossing. The displayed distance fell from 94 paces at camp to three near the ford. Unpinning cleared the needle. The upgraded blood counter also fit 1000 / 1000. |

Two reference observations informed the review. Nintendo’s map guide teaches the two actions for placing a pin and shows where it will appear. Ebb now gives the opening sequence on the cover and shows the bearing on returning to the field. Supergiant increased the time before and after Thanatos’s area attack. Ebb’s ring gives the player time to move inside or outside before release. [Nintendo map guide](https://www.nintendo.com/my/news/article/4lw0KPoChaf42SJdzRNc76) · [Supergiant patch notes](https://www.supergiantgames.com/blog/hades-big-bad-update-patch-notes/)

The pre-integration seed-2026 campaign on `d834237` with the pending HUD and shader edits recovered the arm in 4,796 active seconds. The integrated campaign recovered it at Ochre Spillway in 4,776 active seconds. Both walks completed all four commissions with zero kills and a peak of five active surface guards. For the visual comparisons the reviewer repositioned the character between sites. The campaign test walked the routes and entered the delve through its rope.

The final Windows executable ran on an RTX 3070 with OpenGL and WASAPI. From Mara’s Camp, the audio reviewer opened and closed the journal, spoke to Mara and walked across the grass-to-ice border to Whitepine Hold twice. A test observer in an isolated copy recorded the 48 kHz stereo master. At 15.62 and 35.60 seconds the warning sounded with the pikeman’s visible wind-up. The first thrust hit, and the player retreated. The mix included 41 footfalls, three biome transitions, silence in the journal and returning ambience on close. The final replay had no journal triangulation errors. The 5.5-second clip preserves the original gain, with the warning at 1.5 seconds. [Hear the approach, thrust and retreat](Playtest/Whitepine-Hold-warning.wav)

The release check used headless import and startup, the seed-2026 campaign in the README and all 16 scripts in `tests/`. We also launched the standalone executable and a copy extracted from the full ZIP. Both ZIPs passed integrity checks and contained the same executable hash. The baseline and final Godot logs both reported a Windows root certificate store diagnostic. The playtest ran offline.

The remaining playtest question is whether a first-time player can recognize the Bellkeeper’s safe center and react to the warning during overlapping footsteps. On seed 2026, try Fault Hollow after Reed Burrows and record the first attempted dodge.

## 2026-12-09 · Field dressing, lettering and ground materials

On branch `playable-expedition`, the Windows game was exported from revision `c4a8393` with Godot 4.7. Its executable SHA-256 is `b5d16f338dc7361eeffd39284bd68a654e0cc64612e87d33426bd232efab7cc6`.

| Owner | Change and observed result |
| --- | --- |
| Field HUD | A brushstroke on the linen dressing follows blood. Ten stitches show available breath and open into needle holes as the player sprints. All twenty pocket descriptions fit within two lines with the bundled type. [Field view](Playtest/Dressing-and-ground.png) |
| Integration | Radley titles and italic notes sit alongside Spectral reading text across the game. Exact reserves and research marks moved into the journal. Training cards give the benefit in plain language and retain the numerical gain. [Field journal](Playtest/Field-journal.png) |
| Terrain | Two material swatches combine in each outdoor surface. Meadow grass breaks through fallen leaves, snow covers fractured ice, and rocks and gravel sit beneath the current. The terrain owner compared seven locations at the same camera positions. At 1280 × 720 on an RTX 3070, the 95th-percentile frame times over 180 uncapped frames were 5.01 ms at camp and 5.00 ms at the ford. [Grassland, ford and ice at native scale](Playtest/Ground-comparison.png) |
| Playtest | The reviewer found a cover paragraph overlapping its action ribbon. After repositioning the text, all four cover states cleared the button. A 17-screen route through the Windows executable covered dialogue, both maps, training, a full and an empty pocket, low blood, sprinting, and five terrain regions. The journal showed 30 of 100 blood and 28 of 47 breath after the sprint. Locations were set directly for matched terrain shots. |
| Code review | An independent review caught two incorrect item and interaction descriptions. The battery note now specifies combat effects, and the sample bench confirms collection. The reviewer also checked the new terrain mask against every valid neighbouring tile pair. |

Headless import and startup succeeded. All 16 test scripts passed, including the seed-2026 campaign in the README. It reached the arm at Ochre Spillway in 4,776 active seconds and completed all four commissions with zero kills. The offline source and Windows runs logged the same root certificate store diagnostic as the previous build. The release ran with OpenGL on an RTX 3070.

For the next human playtest, sprint from Mara’s Camp and use the dressing to judge when to slow down. Open the journal to compare that estimate with the remaining breath.

## 2026-12-10 · Water, banks and crossings

The previous build made the east ford look like a brown track cut through a squared-off river. On the seed-2026 screenshot, the median ford color was RGB (75, 69, 54) and the dry bank was (89, 76, 64). The gravel offered little visual evidence that the player was standing in water.

Three observations guided the changes.

- Wube treats surface reflections, transparency and foam as distinct signals. In Ebb, moving light now spans a crossing while the submerged stones stay in place. The deep channel hides its bed. [Factorio’s animated water](https://www.factorio.com/blog/post/fff-323)
- Adam Robinson-Yu describes the water in *A Short Hike* turning foamy where it meets the shore. Ebb uses a broken pale strand and a darker wet lip along that contact, so the bank is legible even in a still image. [Developer’s illustrated breakdown](https://threadreaderapp.com/thread/1113100182655262721.html)
- Wube found that softening a shoreline could make a gap look passable while collision still stopped the player. Ebb’s movement sampler now follows the rendered contour. [Factorio’s tile-transition collision study](https://www.factorio.com/blog/post/fff-344)

The Shoreline agent replaced separate wet tiles with one river surface. The Water agent set the depth colors, underwater visibility and ripples. Integration staggered and rotated the painted ground patches, reduced contrast on worn paths, and reshaped the gravel bar around each established district crossing. The Playtest agent compared the earlier Windows build against the revised one at matched camera positions. An independent code review found a seam where three materials met at the bank. The revised ground blending uses only the available dry area at that edge.

The final Windows executable came from revision `12828f2` on `playable-expedition`. Its SHA-256 is `1fc207af87c0547165dc99ac0351b5e70fb0bad34ba853499e5cd68581876726`. The reviewer found a second edge case where a distant rock corner showed through a grass-to-gravel transition. The final blend passed all 11,664 shared-edge comparisons. In 14 frames from the executable, the playtest reviewer compared visible water and depth against the game's movement samples at four-pixel intervals. All differences fell in the sampling interval at the corresponding boundary. On seeds 2026 and 2307, walking across the gravel reached the other bank and walking into the dark channel stopped at deep water. [Matched river and volcanic terrain views](Playtest/River-crossings.png) · [River in motion](Playtest/River-in-motion.gif) · [Full gameplay view](Playtest/East-ford.png)

The seed-2026 validation used Godot 4.7 with OpenGL on an RTX 3070 at 1280 × 720. Over 180 uncapped frames at each location, the 95th-percentile frame times were 4.91 ms at camp and 5.22 ms at the east ford. The geography test checked 192 crossings from both adjoining districts and sampled 8,118 blocked transects. It also checked that the gravel bends across the east ford and the old shelf stays wadeable. The offline source and native runs reported the same Windows certificate-store diagnostic as the previous build.

Headless import and startup succeeded. All 17 gameplay test scripts passed on the shipping revision. The room-geography process exited before reporting a result during the parallel run. Its isolated rerun checked 200 seeds and 2,597 sites with zero failures. The full campaign recovered the arm at Ochre Spillway in 4,761 active seconds and completed all four commissions with zero kills.

The remaining human playtest is to approach a new river without opening the atlas and point out a complete wading route before stepping into the water.


## 2026-12-12 · Fieldwork · playable-expedition

Local working tree based on `643c660`. [[Fieldwork playtest]] covers the first route, matched views, references and human playtest plan. The updated game is in `../Playtest/Fieldwork/Ebb-Fieldwork.exe`. The previous Windows build and the Backcountry archive remain available. The Fieldwork package is tracked separately in `playtest/Ebb-Fieldwork-Windows.zip`. The release target is `mairup/Ebb` on `playable-expedition`. The new build shares Backcountry's autosave. For an isolated tour, use `Ebb-Fieldwork.exe -- --ephemeral --seed=2026`.

Harvey reduced the HUD and made the journal, training and belt clickable. Nash added trail previews, reward and risk labels, nearby choices and crossing guidance. Galileo painted new foliage and trail detail, wind, light and shadows. Leibniz reviewed the exploration loop and animated regional posts. Huygens built persistent patrols and shy foragers. Ramanujan added four cave layouts, hidden trades, winches, atmosphere and compatibility for older floors. Bacon reviewed the integrated build. Integration added travelers and jobs, roadside finds, mail fares and bells, the underground map, Glasswing and Cinder Stag, artwork, tests and packaging.

Release review found that a spent tent lost cover, a depleted locker hid a request, the two map pins competed, the train and dialogue shared a click, older caves lacked a working winch and fares accumulated after arm recovery. All six were fixed. A later commission can use one ticket to return to a visited district selected in the atlas.

Godot 4.7 import and startup passed. All 22 headless test scripts passed with isolated user data. The campaign walked to the arm at 4,771 active seconds, completed four commissions in 4,901 seconds and recorded zero kills. Controls and save checks included a real disk restart for caves and district persistence, five mail legs and a homecoming in the scene test, and the clickable train control on the RTX 3070. The mail test repositions the player between interactions. Staged third- and sixth-floor captures checked the new bosses. Their projectile directions matched the warnings and wounds survived a snapshot.

The layout sweep covered 400 districts with eight travelers and 163–213 total stops each. The farthest nearest traveler at a home camp was 793.23 px. Wildlife generation placed 10,374 clearings across 200 seeds with 11 species. The cave sweep produced 1,000 distinct layouts. An additional three-hour surface simulation first stopped after 174 crossings at a curved bank in district (94, -80). The test walker now checks actual footing before rejoining the tile network. The rerun crossed that bank on a 12-tile detour, visited 200 districts, surveyed 961 sites and inspected 50 landmarks. It finished with 88.6 blood, zero kills and a peak of six active enemies.

The release executable started on Windows for 180 frames with OpenGL and exited cleanly. Its SHA-256 is `0933c8c29f7a74d8dd4fee28df7245d18aa7654abbdcfd49bca6338e0654aedb`. The local `../Playtest/Ebb-Fieldwork-Windows.zip` contains that same binary, notices, the field guide and the matching 306-file source archive. A fresh extraction imported and passed the full mail route. Local logs and captures live in `../Playtest/Fieldwork-QA`.

Next action is a blind first session. Watch whether players can find a destination without instruction, read cave routes and enjoy the returning trades after several districts. Measure the first decision and repeated tasks before tuning density or fares.
