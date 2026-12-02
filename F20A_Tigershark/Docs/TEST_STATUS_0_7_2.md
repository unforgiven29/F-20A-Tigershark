# F-20A 0.7.3 validation status

## Static checks performed
- All Lua files are syntax-checked with Lua 5.3.
- `entry.lua` plugin metadata, resource mounts and registration sequence are checked with a mocked DCS API.
- Aircraft database fields checked: `Tasks`, `DefaultTask`, `SFM_Data`, `Damage`, `DamageParts`, `Pylons`, `Guns`, `shape_table_data`.
- Donor damage cell names and damage fragment names are copied from the public DCS F-5E-3_FC database.
- Mission ZIPs and package ZIP CRCs are checked.

## Not verified in this environment
This environment cannot launch DCS World. Therefore it cannot prove main-menu display, Mission Editor availability, 3D model resolution, cockpit entry, or player spawn. Do not treat static validation as an in-game pass.

## Scope
This remains an F-5E FC donor integration: F-5E external model, cockpit scripts/model/textures and F-5E-derived SFM. It is not an authentic F-20A model or simulation. Sound mounting is omitted until actual sound assets are supplied.
