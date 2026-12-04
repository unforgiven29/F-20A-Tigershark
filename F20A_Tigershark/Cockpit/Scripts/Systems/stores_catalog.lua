-- F-20A store catalog: stores-display label (NTM 1F-20A-1 figs 1-61/1-62 style "82GP", "F275"), store kind and
-- ballistics. Shared by Systems/weapons.lua (classification, CCIP / AUTO ballistics) and MFD/pg_stores.lua (labels).
-- kind: 1 AIM-9, 2 AIM-7, 3 GP / cluster bomb, 4 rocket launcher, 5 fuel tank, 6 other, 7 AGM-65, 8 laser-guided
--       bomb, 9 AGM-84 Harpoon
-- beta: ballistic coefficient m / (Cd A) in kg/m^2 for the CCIP / AUTO drag integration. Values are ESTIMATES from
--       public mass / diameter data with typical drag coefficients (low drag ~0.25-0.35, retarded fins open ~1.2),
--       not from the F-20 MC ballistic tables.
-- match: substrings of the DCS CLSID (first match wins, so specific entries come first).
STORES = {
    { code = 1,  label = "9L",   kind = 1, match = { "AIM-9L" } },
    { code = 2,  label = "9P",   kind = 1, match = { "9BFD8C90", "AIM-9P", "AIM-9J", "AIM-9B", "AIS_ASQ" } },
    { code = 3,  label = "7M",   kind = 2, match = { "8D399DDA", "AIM-7M" } },
    { code = 4,  label = "7F",   kind = 2, match = { "AIM-7F" } },
    -- AIM-120 (Northrop brochure "growth BVR missile", option): kind 2 = radar missile, selected with FORWARD like the
    -- AIM-7; launched on an STT track (DCS guides it from devices.RADAR, see RADAR/apg67_ctl.lua native_lock)
    { code = 23, label = "120B", kind = 2, active = true, match = { "C8E06185", "AIM-120B" } },
    { code = 24, label = "120C", kind = 2, active = true, match = { "40EF17B7", "AIM-120C" } },
    { code = 5,  label = "82GP", kind = 3, beta = 16000, match = { "BCE4E030" } },
    { code = 6,  label = "82SE", kind = 3, beta = 2200, retard = true, match = { "MK82SNAKEYE" } },
    { code = 7,  label = "81GP", kind = 3, beta = 12500, match = { "90321C8E" } },
    { code = 8,  label = "83GP", kind = 3, beta = 20000, match = { "7A44FF09" } },
    { code = 9,  label = "84GP", kind = 3, beta = 24000, match = { "AB8B8299" } },
    { code = 10, label = "M117", kind = 3, beta = 14000, match = { "00F5DAC4" } },
    { code = 11, label = "MK20", kind = 3, beta = 9500, match = { "ADD3FAE1" } },
    { code = 12, label = "CB52", kind = 3, beta = 9000, match = { "CBU-52" } },
    { code = 13, label = "BD33", kind = 3, beta = 3500, match = { "BDU-33" } },
    { code = 14, label = "GB12", kind = 8, beta = 13500, laser = true, match = { "DB769D48" } },
    { code = 15, label = "GB10", kind = 8, beta = 19000, laser = true, match = { "51F9AAE5" } },
    { code = 16, label = "GB16", kind = 8, beta = 16500, laser = true, match = { "0D33DDAE" } },
    { code = 25, label = "GB24", kind = 8, beta = 21000, laser = true, match = { "34759BBC" } },
    { code = 17, label = "MAV",  kind = 7, match = { "AGM_65A", "AGM_65B" } },
    { code = 18, label = "MAVD", kind = 7, match = { "444BA8AE", "AGM_65D" } },
    { code = 19, label = "HPN",  kind = 9, match = { "AGM_84" } },
    { code = 20, label = "RKT",  kind = 4, match = { "LAU", "3DFB7321", "FC85D2ED", "174C6E6D", "65396399", "A021F29D",
                                                    "4F977A2A", "1F7136CB", "647C5F26", "0877B74B" } },
    { code = 21, label = "F275", kind = 5, match = { "0395076D" } },
    { code = 22, label = "F260", kind = 5, match = { "F20A_PTB_260" } },
    { code = 26, label = "F150", kind = 5, match = { "PTB-150GAL" } },
    { code = 27, label = "FLR",  kind = 6, match = { "CAE48299" } },               -- SUU-25 flare dispenser
    { code = 28, label = "GPU5", kind = 10, match = { "GPU_5" } },                 -- 30 mm gun pod: fires with the guns
}
N_STORE_CODES = 28
STORE_BY_CODE = {}
for _, s in ipairs(STORES) do STORE_BY_CODE[s.code] = s end
-- weapon kind -> HUD / DDI short label
KIND_LABEL = { [3] = "GP", [4] = "RKT", [7] = "MAV", [8] = "LGB", [9] = "HPN" }

function store_of_clsid(clsid)
    local c = string.upper(clsid or "")
    if c == "" then return nil end
    for _, s in ipairs(STORES) do
        for _, m in ipairs(s.match) do
            if c:find(string.upper(m), 1, true) then return s end
        end
    end
    return nil
end
