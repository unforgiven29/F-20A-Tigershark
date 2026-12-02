-- AN/ALR-46 threat library (LAND file default), symbol set after the Heatblur F-4E ALR-46 documentation.
-- code -> { sym = display symbol (RWR/page.lua), cat = threat | search | air | missile | unknown | ship,
--           lethal = relative lethality, erp = emitter output (dB, relative scale), eng = engagement range (m),
--           prf = representative PRF for the audio (Hz, x2 in track), launch = guidance uplink recognised
--           (MISSILE LAUNCH) else ACTIVITY, max_alt = engagement ceiling (m, LOW ALT priority logic),
--           band = 1 low / 2 mid / 3 high (0 = outside 2-18 GHz, not received) }
-- ERP, PRF, ranges and ceilings are ESTIMATES (order of magnitude from open sources), not catalogue data.
THREATS = {
    [1]  = { sym = "2",    cat = "threat",  lethal = 0.70, erp = 95, eng = 40000, prf = 1750, launch = true,  max_alt = 27000, band = 1 },  -- SA-2 Fan Song
    [2]  = { sym = "3",    cat = "threat",  lethal = 0.70, erp = 92, eng = 22000, prf = 1750, launch = true,  max_alt = 18000, band = 2 },  -- SA-3 Low Blow
    [3]  = { sym = "5",    cat = "threat",  lethal = 0.80, erp = 98, eng = 150000, prf = 900, launch = false, max_alt = 30000, band = 1 },  -- SA-5 Square Pair
    [4]  = { sym = "6",    cat = "threat",  lethal = 0.85, erp = 92, eng = 24000, prf = 2600, launch = false, max_alt = 14000, band = 3 },  -- SA-6 Straight Flush
    [5]  = { sym = "7",    cat = "threat",  lethal = 0.75, erp = 88, eng = 12000, prf = 3000, launch = false, max_alt = 6000,  band = 3 },  -- HQ-7
    [6]  = { sym = "8",    cat = "threat",  lethal = 0.80, erp = 85, eng = 10000, prf = 3200, launch = false, max_alt = 5000,  band = 3 },  -- SA-8 Land Roll
    [7]  = { sym = "10",   cat = "threat",  lethal = 0.95, erp = 98, eng = 75000, prf = 1200, launch = false, max_alt = 27000, band = 3 },  -- SA-10 Flap Lid
    [8]  = { sym = "11",   cat = "threat",  lethal = 0.90, erp = 95, eng = 35000, prf = 2200, launch = false, max_alt = 22000, band = 3 },  -- SA-11 Fire Dome
    [9]  = { sym = "15",   cat = "threat",  lethal = 0.85, erp = 88, eng = 12000, prf = 3500, launch = true,  max_alt = 6000,  band = 3 },  -- SA-15 Tor
    [10] = { sym = "19",   cat = "threat",  lethal = 0.80, erp = 85, eng = 8000,  prf = 3800, launch = false, max_alt = 3500,  band = 3 },  -- SA-19 Tunguska
    [11] = { sym = "A",    cat = "threat",  lethal = 0.60, erp = 75, eng = 2500,  prf = 4000, launch = false, max_alt = 1500,  band = 3 },  -- ZSU-23-4 Gun Dish
    [12] = { sym = "A1",   cat = "threat",  lethal = 0.45, erp = 80, eng = 5000,  prf = 1800, launch = false, max_alt = 4000,  band = 2 },  -- Fire Can SON-9
    [13] = { sym = "A3",   cat = "threat",  lethal = 0.60, erp = 78, eng = 3500,  prf = 4200, launch = false, max_alt = 2000,  band = 3 },  -- Gepard
    [14] = { sym = "H",    cat = "threat",  lethal = 0.80, erp = 92, eng = 40000, prf = 2000, launch = false, max_alt = 17000, band = 3 },  -- MIM-23 Hawk
    [15] = { sym = "P",    cat = "threat",  lethal = 0.95, erp = 98, eng = 70000, prf = 1400, launch = false, max_alt = 24000, band = 2 },  -- Patriot / SA-22
    [16] = { sym = "R",    cat = "threat",  lethal = 0.70, erp = 85, eng = 8000,  prf = 3000, launch = false, max_alt = 5500,  band = 3 },  -- Roland
    [17] = { sym = "S",    cat = "search",  lethal = 0.20, erp = 100, eng = 150000, prf = 400, launch = false, band = 2 },                -- search / acquisition
    [18] = { sym = "AWX",  cat = "air",     lethal = 0.20, erp = 100, eng = 300000, prf = 300, launch = false, band = 1 },                -- E-3 / A-50 (flat triangle)
    [19] = { sym = "AIR2", cat = "air",     lethal = 0.80, erp = 82, eng = 45000, prf = 2500, launch = false, band = 3 },                 -- modern fighter (triangle)
    [20] = { sym = "AIR1", cat = "air",     lethal = 0.60, erp = 78, eng = 25000, prf = 1800, launch = false, band = 3 },                 -- older fighter (double triangle)
    [21] = { sym = "MSL",  cat = "missile", lethal = 1.00, erp = 70, eng = 15000, prf = 4500, launch = true,  band = 3 },                 -- active radar missile seeker
    [22] = { sym = "U1",   cat = "unknown", lethal = 0.50, erp = 90, eng = 30000, prf = 800,  launch = false, band = 1 },
    [23] = { sym = "U2",   cat = "unknown", lethal = 0.50, erp = 88, eng = 30000, prf = 1500, launch = false, band = 2 },
    [24] = { sym = "U3",   cat = "unknown", lethal = 0.50, erp = 85, eng = 30000, prf = 2500, launch = false, band = 3 },
    [25] = { sym = "4",    cat = "ship",    lethal = 0.85, erp = 98, eng = 40000, prf = 2000, launch = false, band = 3 },                 -- sea file: Rezky / Kirov SAM
    [26] = { sym = "9",    cat = "ship",    lethal = 0.80, erp = 92, eng = 15000, prf = 3000, launch = false, band = 3 },                 -- sea file: Moskva / Molniya
    [27] = { sym = "C",    cat = "ship",    lethal = 0.60, erp = 98, eng = 20000, prf = 1500, launch = false, band = 2 },                 -- sea file: carriers / LHA
    [28] = { sym = "G",    cat = "ship",    lethal = 0.70, erp = 95, eng = 30000, prf = 1800, launch = false, band = 2 },                 -- sea file: O.H. Perry
    [29] = { sym = "T1",   cat = "test", lethal = 0, erp = 0, eng = 1, prf = 1000, band = 1 },
    [30] = { sym = "T2",   cat = "test", lethal = 0, erp = 0, eng = 1, prf = 1000, band = 2 },
    [31] = { sym = "T3",   cat = "test", lethal = 0, erp = 0, eng = 1, prf = 1000, band = 3 },
}
N_THREATS = 31
TEST_CODE = { 29, 30, 31 }
-- threat files: 1 LAND (default), 2 SEA, 3 TRAINING. With the wrong file loaded, emitters show as the other
-- file's symbol or as unknowns (the Heatblur notes: a Rezky tracker shows 8 on the land file, 4 on the sea file).
FILE_REMAP = {
    [1] = { [25] = 6, [26] = 23, [27] = 23, [28] = 23 },
    [2] = { [6] = 25, [9] = 26 },
    [3] = {},
}
-- display symbol for each code (text part; decorations drawn by RWR/page.lua)
ALR46_TEXT = {}
for code, t in pairs(THREATS) do
    local s = t.sym
    if s == "A1" or s == "A3" then s = "A" elseif s:sub(1, 1) == "U" then s = "U"
    elseif s:sub(1, 1) == "T" then s = s:sub(2) elseif s == "AWX" or s == "AIR1" or s == "AIR2" or s == "MSL" then s = "" end
    ALR46_TEXT[code] = s
end
