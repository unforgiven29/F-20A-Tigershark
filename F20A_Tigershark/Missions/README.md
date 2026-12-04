# F-20A Instant Action and test missions

The module's `QuickStart/quickstart.lua` registers these entries in DCS Instant Action. All use the **Caucasus** theatre, the free map:

- **Caucasus - BVR AIM-120** — BVR intercept with 2 x AIM-120C on the outboard pylons and 2 x AIM-9L on the tips; red Su-27 pairs attack 10 s after start.
- **Caucasus - BVR AIM-7** — the same intercept with 2 x AIM-7M on the outboard pylons and 2 x AIM-9L on the tips.
- **Caucasus - Formation Flight** — one AI F-20A wingman joins after 8 seconds; the F10 dynamic spawn menu is also available.
- **Caucasus - Dynamic Spawn Range** — F10 menu for adding/removing F-20A wingmen and AI adversary groups.
- **Caucasus - Maverick Strike** — A/G range (AGM-65D).

Free Flight (`F-20A - Caucasus - Free Flight.miz`) is no longer listed in Instant Action, but its file stays in the folder because the Maverick Strike mission is built from it.

A copy of the Dynamic Spawn Range mission is also stored under `Single/` for the standard Mission menu.

The player F-20A starts with 2 x AIM-9P, guns, chaff and flares. Red fighters from the F10 menu (MiG-29S / Su-27 pairs at
BVR range, or a single MiG-29S close in for BFM) carry R-73 / R-27R and are tasked to engage; "Toggle automatic red waves"
keeps two red groups in the air.

The spawn script source is `Missions/src/F20A_DynamicSpawns.lua`. It runs from a MISSION START -> DO SCRIPT trigger. After
editing it, rebuild the .miz files with `python3 Tools/build_missions.py` (run from the module root).
