-- F-20A preset loadouts. Station numbers: 1 L tip, 2 L outboard, 3 L inboard, 4 centreline,
-- 5 R inboard, 6 R outboard, 7 R tip. Sources noted per preset (see F20A.lua Pylons).
local AIM9P = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}"
local AIM9L = "{AIM-9L}"
local AIM7M = "{8D399DDA-FF81-4F14-904D-099B34FE7918}"
local MK82 = "{BCE4E030-38E9-423E-98ED-24BE3DA87C32}"
local MK84 = "{AB8B8299-F1CC-4359-89B5-2172E0CF4A5A}"
local MAV_B = "LAU_117_AGM_65B"
local MAV_D = "{444BA8AE-82A7-4345-842E-76154EFCCA46}"
local MK20 = "{ADD3FAE1-EBF6-4EF9-8EFC-B36B5DDF1E6B}"
local LAU68 = "{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}"
local TANK275 = "{0395076D-2F77-4420-9D33-087A4398130B}"
local TANK260 = "{F20A_PTB_260}"
local GBU12 = "{DB769D48-67D7-42ED-A2BE-108D566C8B1E}"
local GBU10 = "{51F9AAE5-964F-4D21-83FB-502E3BFE5F8A}"
local HPN = "{AGM_84D}"
local AIM120B = "{C8E06185-7CD6-4C90-959F-044679E90751}"
local AIM120C = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}"
local AIM9L2 = "LAU-105_2*AIM-9L"
local GBU24 = "{34759BBC-AF1E-4AEE-A581-498FF7A6EBCE}"
local M117 = "{00F5DAC4-0466-4122-998F-B1A298E34113}"
local GPU5 = "{GPU_5_POD}"
-- outboard-pylon missiles on their launchers
local AIM7M_P = "{LAU-115 - AIM-7M}"
local AIM120B_P = "{C8E06185-7CD6-4C90-959F-044679E90751}"
local AIM120C_P = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}"

local function load(name, tasks, stations)
    local pylons = {}
    for num, clsid in pairs(stations) do pylons[#pylons + 1] = { ["CLSID"] = clsid, ["num"] = num } end
    table.sort(pylons, function(a, b) return a.num < b.num end)
    return { ["name"] = name, ["pylons"] = pylons, ["tasks"] = tasks }
end

-- DCS task ids: 10 Intercept, 11 CAP, 18 Escort, 19 Fighter Sweep, 31 CAS, 32 Ground Attack, 33 Pinpoint Strike,
-- 30 Antiship Strike
local AA = { 10, 11, 18, 19 }
local AG = { 31, 32 }
local PIN = { 31, 32, 33 }
local ASH = { 30 }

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
        -- Northrop F-20 stores chart: BVR missile (AIM-7) on the OUTBOARD pylons only
        load("2x AIM-9L, 2x AIM-7M, 2x 275 gal", AA, { [1] = AIM9L, [2] = AIM7M_P, [3] = TANK275, [5] = TANK275, [6] = AIM7M_P, [7] = AIM9L }),
        load("2x AIM-9L, 2x AIM-7M, CL 275 gal", AA, { [1] = AIM9L, [2] = AIM7M_P, [4] = TANK275, [6] = AIM7M_P, [7] = AIM9L }),
        -- Stores chart "growth BVR missile" (AIM-120, option): tips and outboard
        load("4x AIM-120C, CL 275 gal", AA, { [1] = AIM120C, [2] = AIM120C_P, [4] = TANK275, [6] = AIM120C_P, [7] = AIM120C }),
        load("2x AIM-9L, 2x AIM-120B, 2x 275 gal", AA, { [1] = AIM9L, [2] = AIM120B_P, [3] = TANK275, [5] = TANK275, [6] = AIM120B_P, [7] = AIM9L }),
        load("2x AIM-120C, 4x AIM-9L (twin rails), CL 275 gal", AA, { [1] = AIM120C, [2] = AIM9L2, [4] = TANK275, [6] = AIM9L2, [7] = AIM120C }),
        -- Manual fig 1-61 (A/G stores display): 82GP outboard, tanks inboard, 84GP centreline, AIM-9 tips
        load("2x AIM-9P, 2x Mk-82, Mk-84, 2x 260 gal", AG, { [1] = AIM9P, [2] = MK82, [3] = TANK260, [4] = MK84, [5] = TANK260, [6] = MK82, [7] = AIM9P }),
        load("2x AIM-9P, 4x Mk-82, CL 275 gal", AG, { [1] = AIM9P, [2] = MK82, [3] = MK82, [4] = TANK275, [5] = MK82, [6] = MK82, [7] = AIM9P }),
        -- Secondary sources: AGM-65 on the wing pylons
        load("2x AIM-9P, 2x AGM-65B, CL 275 gal", AG, { [1] = AIM9P, [3] = MAV_B, [4] = TANK275, [5] = MAV_B, [7] = AIM9P }),
        load("2x AIM-9P, 4x AGM-65D", AG, { [1] = AIM9P, [2] = MAV_D, [3] = MAV_D, [5] = MAV_D, [6] = MAV_D, [7] = AIM9P }),
        load("2x AIM-9P, 4x Mk-20, CL 275 gal", AG, { [1] = AIM9P, [2] = MK20, [3] = MK20, [4] = TANK275, [5] = MK20, [6] = MK20, [7] = AIM9P }),
        load("2x AIM-9P, 4x LAU-68 M151, CL 275 gal", AG, { [1] = AIM9P, [2] = LAU68, [3] = LAU68, [4] = TANK275, [5] = LAU68, [6] = LAU68, [7] = AIM9P }),
        -- Laser-guided bombs (need a JTAC / buddy laser, code 1688)
        load("2x AIM-9P, 4x GBU-12, CL 275 gal", PIN, { [1] = AIM9P, [2] = GBU12, [3] = GBU12, [4] = TANK275, [5] = GBU12, [6] = GBU12, [7] = AIM9P }),
        -- stores chart: large LGBs (GBU-10 / -24) on the centreline only
        load("2x AIM-9P, CL GBU-10, 2x 275 gal", PIN, { [1] = AIM9P, [3] = TANK275, [4] = GBU10, [5] = TANK275, [7] = AIM9P }),
        load("2x AIM-9P, CL GBU-24, 2x 275 gal", PIN, { [1] = AIM9P, [3] = TANK275, [4] = GBU24, [5] = TANK275, [7] = AIM9P }),
        load("2x AIM-9P, 6x M-117", AG, { [1] = AIM9P, [2] = M117, [3] = M117, [4] = M117, [5] = M117, [6] = M117, [7] = AIM9P }),
        load("2x AIM-9P, 3x GPU-5 30 mm pod, 2x Mk-82", AG, { [1] = AIM9P, [2] = MK82, [3] = GPU5, [4] = GPU5, [5] = GPU5, [6] = MK82, [7] = AIM9P }),
        -- WHAT-IF: AGM-84D Harpoon (not an F-20 store)
        load("2x AIM-9P, 2x AGM-84D, CL 275 gal (what-if)", ASH, { [1] = AIM9P, [3] = HPN, [4] = TANK275, [5] = HPN, [7] = AIM9P }),
    },
    ["tasks"] = {},
}
return unitPayloads
