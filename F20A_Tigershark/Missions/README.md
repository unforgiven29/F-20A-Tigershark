# F-20A Instant Action and test missions

The module's `QuickStart/quickstart.lua` registers three entries in DCS Instant Action. All three missions use the **Caucasus** theatre, the free map:

- **Caucasus - Free Flight** — solo air-start familiarization, with no scripted AI spawns.
- **Caucasus - Formation Flight** — one AI F-20A wingman joins after 8 seconds; the F10 dynamic spawn menu is also available.
- **Caucasus - Dynamic Spawn Range** — F10 menu for adding/removing F-20A wingmen and AI adversary groups.

A copy of the Dynamic Spawn Range mission is also stored under `Single/` for the standard Mission menu.

The player F-20A starts with 2 x AIM-9P, guns, chaff and flares. Red fighters from the F10 menu (MiG-29S / Su-27 pairs at
BVR range, or a single MiG-29S close in for BFM) carry R-73 / R-27R and are tasked to engage; "Toggle automatic red waves"
keeps two red groups in the air.

The spawn script source is `Missions/src/F20A_DynamicSpawns.lua`. It runs from a MISSION START -> DO SCRIPT trigger. After
editing it, rebuild the .miz files with `python3 Tools/build_missions.py` (run from the module root).
