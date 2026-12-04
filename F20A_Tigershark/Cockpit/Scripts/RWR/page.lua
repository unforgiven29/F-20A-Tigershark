-- AN/ALR-46 azimuth indicator (CRT), after the Heatblur F-4E ALR-46 documentation and photographs of the
-- indicator: fine cross through the centre, inner and middle rings (inside the middle ring = within
-- engagement range), 10-deg ticks round the edge (long every 30 deg), symbols at the measured bearing with
-- radius = threat level, priority diamond, circle = ACTIVITY / MISSILE LAUNCH, three excess-noise strobes
-- (9 / 12 / 3 o'clock = low / mid / high band). Driven by Systems/alr46.lua. Face -1..1 (PNT_RWR_*), green.
MFD_M_PER_UNIT = 0.035                 -- RWR scope half-width in metres (PNT_RWR_*), see MFD/common.lua
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "Systems/alr46_symbols.lua")

mfd_background("rwr_bg")
local function vis(i, lo, hi) return { "parameter_in_range", i, lo, hi } end
local R_IN, R_MID, R_OUT = 0.18, 0.50, 0.92
local W = 0.006                                                   -- fine graticule line

mfd_group("rwr_on", nil, { "RWR_POWER" }, { vis(0, 0.5, 1.5) })
-- graticule
mfd_circle("rwr_ring_in", R_IN, 40, "MFD_DIM", "rwr_on")
mfd_circle("rwr_ring_mid", R_MID, 64, "MFD_DIM", "rwr_on")
mfd_lines("rwr_cross", { { -R_OUT, 0 }, { -R_IN, 0 }, { R_IN, 0 }, { R_OUT, 0 }, { 0, -R_OUT }, { 0, -R_IN }, { 0, R_IN }, { 0, R_OUT } },
          "MFD_DIM", "rwr_on", nil, nil, nil, W)
local t = {}
for a = 0, 350, 10 do
    local s, c = math.sin(math.rad(a)), math.cos(math.rad(a))
    local l = (a % 30 == 0) and 0.10 or 0.05
    t[#t + 1] = { R_OUT * s, R_OUT * c }; t[#t + 1] = { (R_OUT - l) * s, (R_OUT - l) * c }
end
mfd_lines("rwr_ticks", t, "MFD_DIM", "rwr_on", nil, nil, nil, W)
mfd_circle("rwr_centre_dot", 0.008, 8, "MFD_GREEN", "rwr_on")
-- excess-noise strobes: "T" shapes at 9 (low), 12 (mid) and 3 (high band) o'clock near the centre
local strobes = { { "RWR_STROBE_LO", -1, 0 }, { "RWR_STROBE_MID", 0, 1 }, { "RWR_STROBE_HI", 1, 0 } }
for i, sb in ipairs(strobes) do
    mfd_group("rwr_strobe" .. i, "rwr_on", { sb[1] }, { vis(0, 0.5, 1.5) })
    local cx, cy, dx, dy = sb[2] * 0.11, sb[3] * 0.11, sb[2], sb[3]
    -- stem points outward, bar across at the outer end
    local ox, oy = cx + dx * 0.05, cy + dy * 0.05
    mfd_lines("rwr_strobe" .. i .. "_t", { { cx, cy }, { ox, oy }, { ox - dy * 0.025, oy - dx * 0.025 }, { ox + dy * 0.025, oy + dx * 0.025 } },
              "MFD_GREEN", "rwr_strobe" .. i, nil, nil, nil, 0.008)
end

-- symbol decorations
local function tri(cx, cy, w, h) return { { cx - w, cy - h }, { cx + w, cy - h }, { cx + w, cy - h }, { cx, cy + h }, { cx, cy + h }, { cx - w, cy - h } } end
local function dots(n, y)
    local segs = {}
    for k = 1, n do
        local x = (k - (n + 1) / 2) * 0.03
        segs[#segs + 1] = { x - 0.006, y }; segs[#segs + 1] = { x + 0.006, y }
    end
    return segs
end
local DECOR = {
    A1 = dots(1, -0.06), A3 = dots(3, -0.06), U1 = dots(1, -0.06), U2 = dots(2, -0.06), U3 = dots(3, -0.06),
    P = { { -0.035, -0.045 }, { 0.035, 0.045 } },                        -- slashed P
    AWX = { { -0.05, -0.012 }, { 0.05, -0.012 }, { 0.05, -0.012 }, { 0, 0.018 }, { 0, 0.018 }, { -0.05, -0.012 } },   -- flat triangle
    AIR2 = tri(0, 0, 0.032, 0.03),                                       -- triangle (modern fighter)
    AIR1 = (function() local a = tri(0, 0.016, 0.026, 0.02); for _, v in ipairs(tri(0, -0.03, 0.026, 0.02)) do a[#a + 1] = v end; return a end)(),
    MSL = { { 0, 0.045 }, { 0, -0.03 }, { -0.02, -0.045 }, { 0, -0.03 }, { 0.02, -0.045 }, { 0, -0.03 },
            { -0.015, 0.02 }, { 0.015, 0.02 } },                            -- missile body with fins
}

for i = 1, 16 do
    local k = string.format("RWR_S%02d_", i)
    local g = "rwr_s" .. i
    mfd_group(g, "rwr_on", { k .. "X", k .. "Y", k .. "V" },
              { { "move_left_right_using_parameter", 0, 1.0 }, { "move_up_down_using_parameter", 1, 1.0 }, vis(2, 0.5, 1.5) })
    for code = 1, N_THREATS do
        local th = THREATS[code]
        local cg = g .. "_c" .. code
        mfd_group(cg, g, { k .. "CODE" }, { vis(0, code - 0.5, code + 0.5) })
        local txt = ALR46_TEXT[code]
        if txt and txt ~= "" then mfd_text(cg .. "_t", txt, nil, { 0, 0 }, "CenterCenter", 0.075, cg) end
        if DECOR[th.sym] then mfd_lines(cg .. "_d", DECOR[th.sym], "MFD_GREEN", cg, nil, nil, nil, 0.010) end
    end
    mfd_group(g .. "_pri", g, { k .. "PRI" }, { vis(0, 0.5, 1.5) })
    mfd_lines(g .. "_dia", { { 0, 0.10 }, { 0.10, 0 }, { 0.10, 0 }, { 0, -0.10 }, { 0, -0.10 }, { -0.10, 0 }, { -0.10, 0 }, { 0, 0.10 } },
              "MFD_GREEN", g .. "_pri", nil, nil, nil, 0.010)
    mfd_group(g .. "_circ", g, { k .. "CIRC" }, { vis(0, 0.5, 1.5) })
    mfd_circle(g .. "_circle", 0.085, 24, "MFD_GREEN", g .. "_circ")
end

-- file indication in the lower half (T = training, ship = sea), self-test flashing
mfd_group("rwr_file_t", "rwr_on", { "RWR_FILE" }, { vis(0, 2.5, 3.5) })
mfd_text("rwr_file_t_txt", "T", nil, { 0, -0.70 }, "CenterCenter", 0.07, "rwr_file_t")
mfd_group("rwr_file_s", "rwr_on", { "RWR_FILE" }, { vis(0, 1.5, 2.5) })
mfd_lines("rwr_file_ship", { { -0.06, -0.68 }, { 0.06, -0.68 }, { 0.06, -0.68 }, { 0.04, -0.72 }, { 0.04, -0.72 }, { -0.04, -0.72 },
                             { -0.04, -0.72 }, { -0.06, -0.68 }, { 0, -0.68 }, { 0, -0.64 } }, "MFD_GREEN", "rwr_file_s", nil, nil, nil, 0.009)
mfd_group("rwr_test", nil, { "RWR_TEST" }, { vis(0, 0.5, 1.5) })
for _, a in ipairs({ 45, 135, 225, 315 }) do
    mfd_text("rwr_test_" .. a, "8", nil, { 0.55 * math.sin(math.rad(a)), 0.55 * math.cos(math.rad(a)) }, "CenterCenter", 0.075, "rwr_test")
end
