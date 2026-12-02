# 0.7.4 corrections — Instant Action, radio and aircraft image

## Instant Action list

The 0.7.3 package contained a `.miz` under `Missions/QuickStart` but no `quickstart.lua`. DCS uses this Lua index to populate the aircraft's Instant Action list. Version 0.7.4 adds the list and three matching Caucasus `.miz` files.

## Invalid player-flight frequency

The player group in the mission uses 251000000 in its saved mission table. DCS stores this mission/group frequency in Hz (251 MHz). The aircraft database did not define `HumanRadio`, which provides DCS with the aircraft's primary radio frequency and allowed range in MHz. The 0.7.4 aircraft definition now declares a donor-compatible UHF range of 225.000–399.975 MHz, a 251.000 MHz default and AM modulation, matching the F-5E FC donor's AN/ARC-164 UHF radio. The mission's saved 251000000 value remains unchanged.

## Square image

`F20A.png` is now 512x512. The existing graphic was preserved without non-uniform scaling or cropping; the canvas was extended vertically and reframed as a square.

## What remains unverified

This environment cannot launch DCS. The new QuickStart index, mission archives, radio definition and image dimensions are statically checked, but the Instant Action menu, Mission Editor acceptance, and in-game mission startup must still be confirmed in the user's DCS installation.
