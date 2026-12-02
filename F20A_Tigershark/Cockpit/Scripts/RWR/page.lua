-- AN/ALR-46 azimuth indicator: round scope, aircraft symbol at the centre, three lethality rings, threat
-- symbols at the measured bearing (radius = lethality, NOT range), priority diamond, LOCK / LAUNCH legends.
-- Driven by Systems/alr46.lua. Face -1..1 (PNT_RWR_*). Monochrome green like the DDIs.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "Systems/alr46_symbols.lua")

mfd_background("rwr_bg")
local function vis(i, lo, hi) return { "parameter_in_range", i, lo, hi } end
-- rings at the lethality radii (inner = most lethal) and the outer limit
for k, r in ipairs({ 0.30, 0.55, 0.85 }) do mfd_circle("rwr_ring" .. k, r, 48, k == 3 and "MFD_GREEN" or "MFD_DIM") end
-- 30-deg bearing ticks on the outer ring
local t = {}
for a = 0, 330, 30 do
    local s, c = math.sin(math.rad(a)), math.cos(math.rad(a))
    local l = (a % 90 == 0) and 0.10 or 0.05
    t[#t + 1] = { 0.85 * s, 0.85 * c }; t[#t + 1] = { (0.85 + l) * s, (0.85 + l) * c }
end
mfd_lines("rwr_ticks", t, "MFD_GREEN")
-- own aircraft symbol
mfd_lines("rwr_ac", { { 0, 0.07 }, { 0, -0.07 }, { -0.06, 0.0 }, { 0.06, 0.0 }, { -0.03, -0.06 }, { 0.03, -0.06 } }, "MFD_GREEN")
-- threat symbols: one text element per symbol code per slot, chosen by RWR_Snn_CODE
for i = 1, 16 do
    local k = string.format("RWR_S%02d_", i)
    mfd_group("rwr_s" .. i, nil, { k .. "X", k .. "Y", k .. "V" },
              { { "move_left_right_using_parameter", 0, 1.0 }, { "move_up_down_using_parameter", 1, 1.0 }, vis(2, 0.5, 1.5) })
    for code = 1, #ALR46_TEXT do
        mfd_group("rwr_s" .. i .. "_c" .. code, "rwr_s" .. i, { k .. "CODE" }, { vis(0, code - 0.5, code + 0.5) })
        mfd_text("rwr_s" .. i .. "_t" .. code, ALR46_TEXT[code], nil, { 0, 0 }, "CenterCenter", 0.075, "rwr_s" .. i .. "_c" .. code)
    end
    mfd_group("rwr_s" .. i .. "_pri", "rwr_s" .. i, { k .. "PRI" }, { vis(0, 0.5, 1.5) })
    mfd_lines("rwr_s" .. i .. "_dia", { { 0, 0.09 }, { 0.09, 0 }, { 0.09, 0 }, { 0, -0.09 }, { 0, -0.09 }, { -0.09, 0 }, { -0.09, 0 }, { 0, 0.09 } },
              "MFD_GREEN", "rwr_s" .. i .. "_pri")
end
mfd_group("rwr_lock_g", nil, { "RWR_LOCK" }, { vis(0, 0.5, 1.5) })
mfd_text("rwr_lock", "LOCK", nil, { -0.62, -0.90 }, "CenterCenter", 0.08, "rwr_lock_g")
mfd_group("rwr_launch_g", nil, { "RWR_LAUNCH" }, { vis(0, 0.5, 1.5) })
mfd_text("rwr_launch", "LAUNCH", nil, { 0.55, -0.90 }, "CenterCenter", 0.08, "rwr_launch_g")
-- countermeasures remaining (chaff / flare), top corners
mfd_text("rwr_chaff", "C%2.0f", "CMS_CHAFF_N", { -0.80, 0.92 }, "CenterCenter", 0.065)
mfd_text("rwr_flare", "F%2.0f", "CMS_FLARE_N", { 0.80, 0.92 }, "CenterCenter", 0.065)
