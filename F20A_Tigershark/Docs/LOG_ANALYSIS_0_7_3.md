# DCS startup log analysis — F-20A 0.7.2 to 0.7.3

## Observed failure
The supplied DCS 2.9.32.30490 log reaches the Game GUI transition and then reports:

`Error starting Game GUI: [string "./MissionEditor/modules/Options\PluginsInfo.lua"]:17: attempt to index local 'pluginOptions' (a nil value)`

This places the failure in DCS's plugin special-options enumeration, not in DirectX initialization or aircraft spawning.

## Package finding
The 0.7.2 `entry.lua` declared `Options = {}` even though the module has no configurable special-options panel. This is an empty array with no option-entry record. The public DCS plugin examples model `Options` as an array of records containing fields such as `name`, `nameId`, `dir`, and `CLSID`; other flyable-plugin examples omit `Options` when they have no special options.

## 0.7.3 change
The empty `Options = {}` property has been removed entirely. The module does not advertise a special-options panel until it has real option definitions and a matching options UI/database implementation.

## What this establishes
The log specifically identifies the Options plugin path as the GUI startup failure. The 0.7.2 empty Options array is a direct, concrete package defect matching that failure path. Removing it is the targeted correction.

## What remains to be tested
This environment cannot launch DCS. Therefore 0.7.3 has not been verified in the user's DCS process. It still needs a real startup check. If DCS proceeds past the Game GUI after this correction, the next test is the Mission Editor aircraft list and then a player spawn.
