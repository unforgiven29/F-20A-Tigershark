# F-20A Tigershark — DCS registration rebuild 0.7.3

This package is a **standalone registration/integration prototype** for DCS World 2.9. It has been rebuilt against the current Community A-4E-C plugin conventions rather than the earlier incomplete 0.6.x scaffold.

## What this package does

- Declares a separate DCS aircraft plugin and F-20A unit identifier.
- Uses the `Skins/1` folder convention for its main-menu theme artwork.
- Supplies the required plugin collection fields as tables (`binaries`, `Skins`, `Missions`, `LogBook`, `InputProfiles`, and preload resource collections). The `Options` property is omitted because this build has no special-options panel.
- Calls the aircraft database definition, UnitPayloads file, Views file, and `make_view_settings` before `plugin_done()`.
- Includes a F-20A test mission with the dynamic spawn menu.

## Required donor dependency

The installed Steam DCS F-5E FC module is required. This prototype borrows its cockpit scripts, cockpit shape/textures, and external model resources. It does not include or redistribute Eagle Dynamics aircraft assets.

## Important simulation limitations

This is not an accurate or finished F-20A module. The external model and cockpit are F-5E FC donor assets; SFM data are a donor-derived placeholder; no F-20A weapons, radar, RWR, F404 engine model, custom EDM, original cockpit, or EFM DLL is included. The aircraft is intentionally unarmed to prevent incorrect F-5 stores from appearing as F-20 stores.

## Install

1. Close DCS.
2. Remove any previous `F20A_Tigershark` folder from `%USERPROFILE%\Saved Games\DCS\Mods\aircraft\` (move it to Desktop as a backup if desired).
3. Extract `Mods/aircraft/F20A_Tigershark` from this archive into `%USERPROFILE%\Saved Games\DCS\`.
4. Launch DCS. The module should appear as a user mod theme tile and the aircraft should be listed in Mission Editor under BLUE > USA > Airplane.
5. Try the included F-20A dynamic-spawn mission.

No Module Manager enable step is part of this installation procedure.

## Validation status

This package has passed archive CRC checks, path/manifest checks, Lua syntax compilation under Lua 5.3, and a mocked DCS registration sequence that verifies the empty `Options` property is absent. Those tests do not replace a real DCS run. The package has **not** been executed inside the user's DCS installation; do not treat in-game registration or flight as verified until a fresh DCS log and Mission Editor test confirm it.
