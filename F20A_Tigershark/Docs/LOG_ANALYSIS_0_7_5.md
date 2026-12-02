# 0.7.5 — Mission Editor radio frequency units

## Root cause corrected

The 0.7.4 package incorrectly wrote `251000000` into the player aircraft group's Mission Editor `frequency` field. That field is a decimal MHz value, not a Hz integer. The correct value is `251.220` for 251.220 MHz.

This is distinct from DCS mission-scripting frequency arguments. Runtime script values used by `coalition.addGroup`, `SetFrequency`, and related scripting commands remain in Hz (for example, 251000000 Hz represents 251 MHz). The dynamic-spawn script's Hz values were therefore deliberately left unchanged.

## Files changed

- `F20A.lua`: `HumanRadio.frequency = 251.220`, `minFrequency = 225.000`, `maxFrequency = 399.999`, `modulation = 0`.
- All three `Missions/QuickStart/*.miz` player group frequency fields: `251.220` MHz decimal.
- `Missions/Single/F-20A Dynamic Spawn Test.miz` player group frequency field: `251.220` MHz decimal.

## Evidence and limits

The DCS Mission Editor forum example shows the group `frequency` and per-unit radio channel values as decimal MHz in the saved MIZ. The DCS scripting SetFrequency API uses Hz, which is a separate interface and unit convention. See the linked forum discussion and scripting reference in the accompanying release notes.

Offline MIZ/Lua/ZIP checks pass. Actual Mission Editor save acceptance, player spawn and cockpit radio operation have not been tested here.
