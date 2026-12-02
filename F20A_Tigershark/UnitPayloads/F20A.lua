-- F-20A preset loadouts. Station numbers: 1 L tip, 2 L outboard, 3 L inboard, 4 centreline,
-- 5 R inboard, 6 R outboard, 7 R tip. Sources noted per preset (see F20A.lua Pylons).
local AIM9P = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}"
local AIM9L = "{AIM-9L}"
local AIM7M = "{8D399DDA-FF81-4F14-904D-099B34FE7918}"
local MK82 = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}"
local MK84 = "{AB8B8299-F1CC-4359-89B5-2172E0CF4A5A}"
local TANK275 = "{0395076D-2F77-4420-9D33-087A4398130B}"
local TANK260 = "{F20A_PTB_260}"

local function load(name, tasks, stations)
    local pylons = {}
    for num, clsid in pairs(stations) do pylons[#pylons + 1] = { ["CLSID"] = clsid, ["num"] = num } end
    table.sort(pylons, function(a, b) return a.num < b.num end)
    return { ["name"] = name, ["pylons"] = pylons, ["tasks"] = tasks }
end

-- DCS task ids: 10 Intercept, 11 CAP, 18 Escort, 19 Fighter Sweep, 31 CAS, 32 Ground Attack
local AA = { 10, 11, 18, 19 }
local AG = { 31, 32 }

local unitPayloads = {
    ["name"] = "F20A",
    ["unitType"] = "F20A",
    ["payloads"] = {
        -- Combat configuration of the Northrop performance figures (16,015 lb: 50 % fuel, 2 x AIM-9)
        load("2x AIM-9P", AA, { [1] = AIM9P, [7] = AIM9P }),
        -- Manual fig 1-61 (A/A stores display): AIM-9 tips, 275 gal tanks
        load("2x AIM-9P, CL 275 gal", AA, { [1] = AIM9P, [4] = TANK275, [7] = AIM9P }),
        -- Manual fig 1-12 maximum fuel: centreline 275 gal + 2 inboard 260 gal
        load("2x AIM-9P, 3 tanks (max fuel)", AA, { [1] = AIM9P, [3] = TANK260, [4] = TANK275, [5] = TANK260, [7] = AIM9P }),
        -- Secondary sources: AIM-7 on underwing pylons
        load("2x AIM-9L, 4x AIM-7M", AA, { [1] = AIM9L, [2] = AIM7M, [3] = AIM7M, [5] = AIM7M, [6] = AIM7M, [7] = AIM9L }),
        load("2x AIM-9L, 2x AIM-7M, CL 275 gal", AA, { [1] = AIM9L, [3] = AIM7M, [4] = TANK275, [5] = AIM7M, [7] = AIM9L }),
        -- Manual fig 1-61 (A/G stores display): 82GP outboard, tanks inboard, 84GP centreline, AIM-9 tips
        load("2x AIM-9P, 2x Mk-82, Mk-84, 2x 260 gal", AG, { [1] = AIM9P, [2] = MK82, [3] = TANK260, [4] = MK84, [5] = TANK260, [6] = MK82, [7] = AIM9P }),
        load("2x AIM-9P, 4x Mk-82, CL 275 gal", AG, { [1] = AIM9P, [2] = MK82, [3] = MK82, [4] = TANK275, [5] = MK82, [6] = MK82, [7] = AIM9P }),
    },
    ["tasks"] = {},
}
return unitPayloads
