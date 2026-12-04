-- Radar DDI page (right DDI by default, p 1-108): AN/APG-67 A/A radar display (monochrome green), after NTM 1F-20A-1:
--   fig 1-63 radar DDI pushbuttons (PB-1..PB-20 legends and positions)
--   fig 1-68 DDI symbols, A/A mode (sheets 1 and 2)
--   fig 1-70 RWS, fig 1-71 VS, fig 1-72 TWS, fig 1-74 STT display layouts
-- Driven by RADAR/apg67_ctl.lua and Systems/weapons.lua. B-scope: azimuth +/-60 deg across, range (VS:
-- closing velocity, 2400 kt full scale) up the screen. Display face -1..1; positions scaled from the figures.
-- Check with Tools/sim/render_all.sh after any change: everything must stay on the face.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_rdr_aa", DDI_PAGE.RDR, { "RDR_DOMAIN", -0.5, 0.5 })   -- radar page, A/A domain

local X0, X1, Y0, Y1 = -0.70, 0.70, -0.72, 0.70       -- B-scope (fig 1-70)
local SX, SY = X1, (Y1 - Y0)
local YM = (Y0 + Y1) / 2
local TS = 0.050                                       -- legend text height
local TSS = 0.042                                      -- small text
local function vis(i, lo, hi) return { "parameter_in_range", i or 0, lo, hi } end
local function mode_is(lo, hi) return { { "parameter_in_range", 0, lo, hi } } end
local ON = { "RDR_MODE" }
-- RDR_MODE: 0 OFF, 1 STBY/timeout, 2 RWS, 3 VS, 4 TWS, 5 STT, 6..8 AUTO ACQ (SS, VA, BST)
mfd_group("rdr_on", nil, ON, mode_is(1.5, 8.5))
mfd_group("rdr_search", nil, ON, mode_is(1.5, 4.5))
mfd_group("rdr_rng_modes", nil, ON, { { "parameter_in_range", 0, 1.5, 8.5 } })

-- placed-in-scope group helper: moves with X/Y params (0..1 range fraction) from the scope bottom
local function scope_obj(name, parent, px, py, pv)
    mfd_group(name, parent, { px, py, pv }, { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2, 0.5, 1.5) })
    mfd_group(name .. "_o", name, nil, nil, { 0, Y0, 0 })
    return name .. "_o"
end
local function diamond(r) return { { 0, r }, { r, 0 }, { r, 0 }, { 0, -r }, { 0, -r }, { -r, 0 }, { -r, 0 }, { 0, r } } end
local function sq(r) return { { -r, -r }, { r, -r }, { r, r }, { -r, r } } end

-- ================================================================ B-scope frame, edge ticks
mfd_lines("rdr_frame", { { X0, Y0 }, { X1, Y0 }, { X1, Y0 }, { X1, Y1 }, { X1, Y1 }, { X0, Y1 }, { X0, Y1 }, { X0, Y0 } }, "MFD_GREEN", "rdr_on")
local ticks = {}
for _, a in ipairs({ -30, 0, 30 }) do                    -- azimuth ticks at +/-30 deg and 0, top and bottom
    local x = a / 60 * X1
    ticks[#ticks + 1] = { x, Y1 }; ticks[#ticks + 1] = { x, Y1 - 0.045 }
    ticks[#ticks + 1] = { x, Y0 }; ticks[#ticks + 1] = { x, Y0 + 0.045 }
end
mfd_lines("rdr_az_ticks", ticks, "MFD_GREEN", "rdr_on")

-- ================================================================ antenna elevation scale + caret (left edge, fig 1-68)
-- scale spans the scope height: +60 deg top, 0 (aircraft horizon, centre tick) middle, -60 deg bottom
local el = {}
for k = -4, 4 do
    local y = YM + k / 4 * (Y1 - Y0) / 2
    local l = (k == 0) and 0.06 or ((k % 2 == 0) and 0.045 or 0.03)
    el[#el + 1] = { X0, y }; el[#el + 1] = { X0 + l, y }
end
mfd_lines("rdr_el_scale", el, "MFD_GREEN", "rdr_on")
mfd_group("rdr_el", "rdr_on", { "RDR_ELEV" }, { { "move_up_down_using_parameter", 0, (Y1 - Y0) / 2 / 60 } }, { 0, YM, 0 })
mfd_lines("rdr_el_caret", { { X0 + 0.075, 0 }, { X0 + 0.115, 0.03 }, { X0 + 0.075, 0 }, { X0 + 0.115, -0.03 } }, "MFD_GREEN", "rdr_el", nil, nil, nil, 0.012)
-- target differential altitude next to the caret (TWS P1 / STT), negative = target below
mfd_group("rdr_dalt_g", "rdr_el", { "RDR_DALT_V" }, { vis(0, 0.5, 1.5) })
mfd_text("rdr_dalt", "%5.0f", "RDR_DALT", { X0 + 0.125, 0 }, "LeftCenter", TSS, "rdr_dalt_g")

-- ================================================================ range scale (right edge) / closure scale (VS)
local rt = {}
for k = 1, 7 do
    local y = Y0 + (Y1 - Y0) * k / 8
    local l = (k % 2 == 0) and 0.045 or 0.025
    rt[#rt + 1] = { X1, y }; rt[#rt + 1] = { X1 - l, y }
end
mfd_lines("rdr_rng_scale", rt, "MFD_GREEN", "rdr_on")
mfd_group("rdr_rng_lbls", "rdr_on", ON, { { "parameter_in_range", 0, 1.5, 2.5 } })
mfd_group("rdr_rng_lbls2", "rdr_on", ON, mode_is(3.5, 8.5))
for _, g in ipairs({ "rdr_rng_lbls", "rdr_rng_lbls2" }) do
    mfd_text(g .. "_top", "%2.0f", "RDR_RANGE", { X1 + 0.025, Y1 - 0.01 }, "LeftCenter", TSS, g)
    mfd_text(g .. "_mid", "%2.0f", "RDR_RANGE_HALF", { X1 + 0.025, YM }, "LeftCenter", TSS, g)
    mfd_text(g .. "_bot", "0", nil, { X1 + 0.025, Y0 + 0.01 }, "LeftCenter", TSS, g)
end
mfd_group("rdr_vs_lbls", "rdr_on", ON, mode_is(2.5, 3.5))              -- VS: target closure scale 0..2400 kt
mfd_text("rdr_vs_top", "24", nil, { X1 + 0.025, Y1 - 0.01 }, "LeftCenter", TSS, "rdr_vs_lbls")
mfd_text("rdr_vs_mid", "12", nil, { X1 + 0.025, YM }, "LeftCenter", TSS, "rdr_vs_lbls")
mfd_text("rdr_vs_bot", "0", nil, { X1 + 0.025, Y0 + 0.01 }, "LeftCenter", TSS, "rdr_vs_lbls")
-- target range caret '>' left of the range scale with closing velocity left of it (TWS P1 / STT)
mfd_group("rdr_rc", "rdr_on", { "RDR_RC_Y", "RDR_RC_V" }, { { "move_up_down_using_parameter", 0, SY }, vis(1, 0.5, 1.5) }, { 0, Y0, 0 })
mfd_lines("rdr_rc_caret", { { X1 - 0.075, 0.03 }, { X1 - 0.035, 0 }, { X1 - 0.075, -0.03 }, { X1 - 0.035, 0 } }, "MFD_GREEN", "rdr_rc", nil, nil, nil, 0.012)
mfd_text("rdr_rc_vc", "%4.0f", "RDR_RC_VC", { X1 - 0.085, 0 }, "RightCenter", TSS, "rdr_rc")

-- ================================================================ antenna azimuth (sweep) line
-- One fixed line per degree of azimuth, shown only while RDR_SCAN_X selects it. A moving line (move_left_right gain)
-- left the scope box on the FOV-scaled DDI; fixed vertices use the same coordinates as the frame, so the bar can never
-- leave the box (X0..X1, Y0..Y1).
for a = -60, 60 do
    local x = a / 60 * X1
    mfd_lines("rdr_scan_" .. (a + 60), { { x, Y0 }, { x, Y1 } }, "MFD_GREEN", "rdr_search", { "RDR_SCAN_X" },
              { { "parameter_in_range", 0, (a - 0.5) / 60, (a + 0.5) / 60 } }, nil, 0.006)
end

-- ================================================================ horizon line symbol + velocity vector (fixed), DCL removes
mfd_group("rdr_dcl", "rdr_on", { "RDR_DCL" }, { vis(0, -0.5, 0.5) })
mfd_group("rdr_hz_roll", "rdr_dcl", { "MFD_ROLL" }, { { "rotate_using_parameter", 0, 1.0 } }, { 0, YM, 0 })
mfd_group("rdr_hz_pitch", "rdr_hz_roll", { "MFD_PITCH" }, { { "move_up_down_using_parameter", 0, 0.5 } })
mfd_lines("rdr_horizon", { { -0.40, 0 }, { -0.12, 0 }, { 0.12, 0 }, { 0.40, 0 }, { -0.40, 0 }, { -0.40, -0.03 }, { 0.40, 0 }, { 0.40, -0.03 } },
          "MFD_GREEN", "rdr_hz_pitch")
mfd_circle("rdr_vv", 0.028, 16, "MFD_GREEN", "rdr_dcl", nil, nil, { 0, YM, 0 })
mfd_lines("rdr_vv_wings", { { -0.075, YM }, { -0.028, YM }, { 0.028, YM }, { 0.075, YM }, { 0, YM + 0.028 }, { 0, YM + 0.065 } }, "MFD_GREEN", "rdr_dcl")

-- ================================================================ targets
for i = 1, 15 do
    local k = string.format("RDR_C%02d_", i)
    local o = scope_obj("rdr_c" .. i, "rdr_search", k .. "X", k .. "Y", k .. "V")
    -- radar-detected target: filled square (RWS, VS); filed target (TWS): filled square with aspect pointer
    mfd_fill("rdr_c" .. i .. "_sq", sq(0.02), "MFD_GREEN", o)
    mfd_group("rdr_c" .. i .. "_tr", o, { k .. "TREND", k .. "TV" }, { { "rotate_using_parameter", 0, 1.0 }, vis(1, 0.5, 1.5) })
    mfd_lines("rdr_c" .. i .. "_tr_l", { { 0, 0.02 }, { 0, 0.075 } }, "MFD_GREEN", "rdr_c" .. i .. "_tr", nil, nil, nil, 0.010)
    for h = 1, 3 do                                   -- target history (reduced intensity)
        local hk = k .. "H" .. h
        local ho = scope_obj("rdr_c" .. i .. "_h" .. h, "rdr_search", hk .. "X", hk .. "Y", hk .. "V")
        mfd_fill("rdr_c" .. i .. "_h" .. h .. "_sq", sq(0.015), "MFD_DIM", ho)
    end
end
-- No. 1 priority target (TWS): solid diamond under a bracket, target Mach left, altitude (kft) right
local p1 = scope_obj("rdr_p1", "rdr_search", "RDR_P1_X", "RDR_P1_Y", "RDR_P1_V")
mfd_fill("rdr_p1_dia", { { 0, 0.03 }, { 0.03, 0 }, { 0, -0.03 }, { -0.03, 0 } }, "MFD_GREEN", p1)
mfd_lines("rdr_p1_brk", { { -0.04, 0.035 }, { -0.04, 0.05 }, { -0.04, 0.05 }, { 0.04, 0.05 }, { 0.04, 0.05 }, { 0.04, 0.035 } }, "MFD_GREEN", p1, nil, nil, nil, 0.010)
mfd_group("rdr_p1_tr", p1, { "RDR_P1_TREND" }, { { "rotate_using_parameter", 0, 1.0 } })
mfd_lines("rdr_p1_tr_l", { { 0, 0.03 }, { 0, 0.085 } }, "MFD_GREEN", "rdr_p1_tr", nil, nil, nil, 0.010)
mfd_text("rdr_p1_m", "%.1f", "RDR_P1_M", { -0.05, 0 }, "RightCenter", TSS, p1)
mfd_text("rdr_p1_alt", "%2.0f", "RDR_P1_ALT", { 0.05, 0 }, "LeftCenter", TSS, p1)
-- No. 2 priority target (TWS): hollow diamond with aspect pointer
local p2 = scope_obj("rdr_p2", "rdr_search", "RDR_P2_X", "RDR_P2_Y", "RDR_P2_V")
mfd_lines("rdr_p2_dia", diamond(0.025), "MFD_GREEN", p2, nil, nil, nil, 0.010)
mfd_group("rdr_p2_tr", p2, { "RDR_P2_TREND" }, { { "rotate_using_parameter", 0, 1.0 } })
mfd_lines("rdr_p2_tr_l", { { 0, 0.025 }, { 0, 0.075 } }, "MFD_GREEN", "rdr_p2_tr", nil, nil, nil, 0.010)

-- ================================================================ single target track (fig 1-74)
-- antenna line through the target azimuth with missile min/max range ticks
mfd_group("rdr_stt_line", nil, { "RDR_STT_X", "RDR_STT_V" }, { { "move_left_right_using_parameter", 0, SX }, vis(1, 0.5, 1.5) })
mfd_lines("rdr_stt_line_l", { { 0, Y0 }, { 0, Y1 } }, "MFD_GREEN", "rdr_stt_line", nil, nil, nil, 0.006)
for _, t in ipairs({ { "rmin", "RDR_RMIN_Y" }, { "rmax", "RDR_RMAX_Y" } }) do
    mfd_group("rdr_" .. t[1], "rdr_stt_line", { t[2], "WPN_ASE" }, { { "move_up_down_using_parameter", 0, SY }, vis(1, 0.5, 1.5) }, { 0, Y0, 0 })
    mfd_lines("rdr_" .. t[1] .. "_t", { { -0.03, 0 }, { 0.03, 0 } }, "MFD_GREEN", "rdr_" .. t[1], nil, nil, nil, 0.012)
end
local stt = scope_obj("rdr_stt", nil, "RDR_STT_X", "RDR_STT_Y", "RDR_STT_V")
mfd_fill("rdr_stt_tgt", sq(0.022), "MFD_GREEN", stt)
mfd_group("rdr_stt_tr", stt, { "RDR_STT_TREND" }, { { "rotate_using_parameter", 0, 1.0 } })
mfd_lines("rdr_stt_tr_l", { { 0, 0.022 }, { 0, 0.08 } }, "MFD_GREEN", "rdr_stt_tr", nil, nil, nil, 0.010)
mfd_text("rdr_stt_m", "%.1f", "RDR_STT_M", { -0.045, 0 }, "RightCenter", TSS, stt)
mfd_text("rdr_stt_talt", "%2.0f", "RDR_STT_TALT", { 0.045, 0 }, "LeftCenter", TSS, stt)
mfd_text("rdr_stt_kcas", "C%3.0f", "RDR_STT_KCAS", { 0, -0.075 }, "CenterCenter", TSS, stt)
mfd_group("rdr_mem", nil, { "RDR_STT_MEM" }, { vis(0, 0.5, 1.5) })
mfd_text("rdr_mem_txt", "MEM", nil, { 0.0, Y1 - 0.06 }, "CenterCenter", TS, "rdr_mem")
-- ASE circle with steering dot and SHOOT cue in the scope (missile STT)
mfd_group("rdr_ase", nil, { "WPN_ASE" }, { vis(0, 0.5, 1.5) }, { 0, YM - 0.10, 0 })
mfd_circle("rdr_ase_c", 0.15, 32, "MFD_GREEN", "rdr_ase")
mfd_group("rdr_steer", "rdr_ase", { "HUD_STEER_X", "HUD_STEER_Y" },
          { { "move_left_right_using_parameter", 0, 0.15 / 49 }, { "move_up_down_using_parameter", 1, 0.15 / 49 } })
mfd_circle("rdr_steer_dot", 0.012, 10, "MFD_GREEN", "rdr_steer")
mfd_group("rdr_shoot", nil, { "WPN_SHOOT", "RDR_STT_V" }, { vis(0, 0.5, 1.5), vis(1, 0.5, 1.5) })
mfd_text("rdr_shoot_t", "SHOOT", nil, { 0, YM - 0.32 }, "CenterCenter", TS, "rdr_shoot")
mfd_group("rdr_gun_g", nil, { "WPN_SEL", "RDR_STT_V" }, { vis(0, 0.5, 1.5), vis(1, 0.5, 1.5) })
mfd_text("rdr_gun_stt", "GUN", nil, { 0, YM - 0.20 }, "CenterCenter", TS, "rdr_gun_g")

-- ================================================================ acquisition cursor
-- One element moved continuously by RDR_TDC_X (-1..1 = +/-60 deg) and RDR_TDC_Y (0..1 = range scale), exactly like the
-- target squares (scope_obj). On this FOV-scaled DDI move_* gains are in display units (checked against the Su-30
-- community MFD: +/-0.4 wide horizon line moved with gain -0.53), so SX / SY put it on the scope. It replaces a grid of
-- fixed copies that made the cursor jump from cell to cell.
-- Shape: two short parallel vertical bars (acquisition cursor, fig 1-68), 0.048 apart and 0.07 tall.
mfd_group("rdr_tdc", nil, { "RDR_MODE" }, { vis(0, 1.5, 4.5) })
mfd_group("rdr_tdc_mv", "rdr_tdc", { "RDR_TDC_X", "RDR_TDC_Y" },
          { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY } })
mfd_group("rdr_tdc_o", "rdr_tdc_mv", nil, nil, { 0, Y0, 0 })
local CW, CH = 0.024, 0.035
mfd_lines("rdr_tdc_b", { { -CW, -CH }, { -CW, CH }, { CW, -CH }, { CW, CH } }, "MFD_WHITE", "rdr_tdc_o", nil, nil, nil, 0.012)
-- cursor beam coverage altitudes (kft, top / bottom) at a fixed place on the right of the scope
mfd_group("rdr_tdc_alt", "rdr_tdc", nil, nil)
mfd_text("rdr_tdc_top", "%2.0f", "RDR_CUR_TOP", { X1 - 0.12, Y1 - 0.06 }, "CenterCenter", TSS, "rdr_tdc_alt")
mfd_text("rdr_tdc_bot", "%02.0f", "RDR_CUR_BOT", { X1 - 0.12, Y0 + 0.06 }, "CenterCenter", TSS, "rdr_tdc_alt")

-- ================================================================ pushbutton legends (fig 1-63)
-- left column, PB-5 (top) .. PB-1 (bottom): channel, mode (boxed), MAP (NAV only), velocity reject, PRF
mfd_text("rdr_pb5", "%1.0f", "RDR_CHAN", { -0.915, 0.60 }, "CenterCenter", TS, "rdr_on")
local MODE_LBL = { { 2, "R\nW\nS" }, { 3, "V\nS" }, { 4, "T\nW\nS" }, { 5, "S\nT\nT" }, { 6, "A\nC\nQ" }, { 7, "A\nC\nQ" }, { 8, "A\nC\nQ" } }
for _, m in ipairs(MODE_LBL) do
    mfd_group("rdr_ml_" .. m[1], nil, ON, mode_is(m[1] - 0.5, m[1] + 0.5))
    mfd_text("rdr_ml_t" .. m[1], m[2], nil, { -0.915, 0.31 }, "CenterCenter", TS, "rdr_ml_" .. m[1])
end
mfd_lines("rdr_ml_box", { { -0.95, 0.21 }, { -0.88, 0.21 }, { -0.88, 0.21 }, { -0.88, 0.41 }, { -0.88, 0.41 }, { -0.95, 0.41 }, { -0.95, 0.41 }, { -0.95, 0.21 } },
          "MFD_GREEN", "rdr_on", nil, nil, nil, 0.008)
mfd_group("rdr_vr_g", "rdr_on", ON, { { "parameter_in_range", 0, 1.5, 2.5 } })   -- RWS (and AUTO ACQ, below)
mfd_group("rdr_vr_g2", "rdr_on", ON, mode_is(5.5, 8.5))
for _, g in ipairs({ "rdr_vr_g", "rdr_vr_g2" }) do
    for _, v in ipairs({ { 25, "2\n5" }, { 55, "5\n5" }, { 80, "8\n0" } }) do
        mfd_group(g .. "_" .. v[1], g, { "RDR_VR" }, { vis(0, v[1] - 1, v[1] + 1) })
        mfd_text(g .. "_t" .. v[1], v[2], nil, { -0.915, -0.30 }, "CenterCenter", TS, g .. "_" .. v[1])
    end
end
mfd_group("rdr_prf_g", "rdr_on", ON, { { "parameter_in_range", 0, 1.5, 2.5 } })   -- PRF legend in RWS
for _, v in ipairs({ { 0, "L\nO" }, { 1, "M\nE\nD" }, { 2, "A\nU\nT\nO" } }) do
    mfd_group("rdr_prf_" .. v[1], "rdr_prf_g", { "RDR_PRF" }, { vis(0, v[1] - 0.5, v[1] + 0.5) })
    mfd_text("rdr_prf_t" .. v[1], v[2], nil, { -0.915, -0.63 }, "CenterCenter", 0.046, "rdr_prf_" .. v[1])
end
-- right column, PB-11..PB-15: range increase/decrease with range between (not VS), RSET (TWS), marker M
mfd_group("rdr_rng_pb", "rdr_on", ON, { { "parameter_in_range", 0, 1.5, 2.5 } })
mfd_group("rdr_rng_pb2", "rdr_on", ON, mode_is(3.5, 8.5))
for _, g in ipairs({ "rdr_rng_pb", "rdr_rng_pb2" }) do
    mfd_lines(g .. "_arr", { { 0.925, 0.52 }, { 0.925, 0.67 }, { 0.925, 0.67 }, { 0.908, 0.635 }, { 0.925, 0.67 }, { 0.942, 0.635 },
                             { 0.925, 0.38 }, { 0.925, 0.23 }, { 0.925, 0.23 }, { 0.908, 0.265 }, { 0.925, 0.23 }, { 0.942, 0.265 } },
              "MFD_GREEN", g, nil, nil, nil, 0.008)
    mfd_text(g .. "_v", "%2.0f", "RDR_RANGE", { 0.925, 0.45 }, "CenterCenter", TS, g)
end
mfd_group("rdr_rset", "rdr_on", ON, mode_is(3.5, 4.5))
mfd_text("rdr_rset_t", "R\nS\nE\nT", nil, { 0.925, 0.02 }, "CenterCenter", 0.044, "rdr_rset")
mfd_lines("rdr_mk_arr", { { 0.925, -0.25 }, { 0.925, -0.38 }, { 0.925, -0.25 }, { 0.908, -0.285 }, { 0.925, -0.25 }, { 0.942, -0.285 },
                          { 0.925, -0.52 }, { 0.925, -0.68 }, { 0.925, -0.68 }, { 0.908, -0.645 }, { 0.925, -0.68 }, { 0.942, -0.645 } },
          "MFD_GREEN", "rdr_on", nil, nil, nil, 0.008)
mfd_text("rdr_mk_m", "M", nil, { 0.925, -0.45 }, "CenterCenter", 0.044, "rdr_on")
-- top row: PB-6 bars, heading / selected weapon (above the scope), PB-10 target history, TDC assignment symbol
mfd_text("rdr_bars", "%1.0fB", "RDR_BARS", { -0.60, 0.95 }, "CenterCenter", TS, "rdr_search")
mfd_group("rdr_hist_g", "rdr_on", ON, { { "parameter_in_range", 0, 1.5, 2.5 } })
mfd_text("rdr_hist", "%1.0f", "RDR_HIST", { 0.61, 0.95 }, "CenterCenter", TS, "rdr_hist_g")
mfd_text("rdr_hdg", "%03.0f", "RDR_OWN_HDG", { 0.0, 0.755 }, "CenterCenter", TS, "rdr_on")
mfd_group("rdr_sw", "rdr_on", { "WPN_SEL" }, { vis(0, 1.5, 2.5) })
mfd_text("rdr_sw_t", "SW%1.0f", "WPN_N_AIM9", { 0.42, 0.755 }, "CenterCenter", TS, "rdr_sw")
mfd_group("rdr_sp", "rdr_on", { "WPN_SEL" }, { vis(0, 2.5, 3.5) })
mfd_text("rdr_sp_t", "SP%1.0f", "WPN_N_AIM7", { 0.42, 0.755 }, "CenterCenter", TS, "rdr_sp")
mfd_group("rdr_gun", "rdr_on", { "WPN_SEL", "WPN_MASTER" }, { vis(0, 0.5, 1.5), vis(1, 0.5, 1.5) })
mfd_text("rdr_gun_t", "GUN", nil, { 0.42, 0.755 }, "CenterCenter", TS, "rdr_gun")
mfd_lines("rdr_tdc_sym", { { 0.85, 0.89 }, { 0.89, 0.85 }, { 0.89, 0.85 }, { 0.85, 0.81 }, { 0.85, 0.81 }, { 0.81, 0.85 }, { 0.81, 0.85 }, { 0.85, 0.89 } },
          "MFD_GREEN", "rdr_on", nil, nil, nil, 0.008)
mfd_circle("rdr_tdc_sym_dot", 0.008, 8, "MFD_GREEN", "rdr_on", nil, nil, { 0.85, 0.85, 0 })
-- bottom: KTAS / Mach, own altitude (thousands large, hundreds small), PB-19 azimuth, PB-18 IDX, PB-17 DCL
mfd_text("rdr_tas", "T%3.0f", "RDR_OWN_TAS", { -0.69, -0.775 }, "LeftCenter", 0.046, "rdr_on")
mfd_text("rdr_mach", "M%.2f", "RDR_OWN_M", { -0.69, -0.845 }, "LeftCenter", 0.046, "rdr_on")
mfd_text("rdr_alt_k", "%2.0f", "RDR_OWN_ALT_K", { 0.44, -0.775 }, "RightCenter", 0.050, "rdr_on")
mfd_text("rdr_alt_h", "%03.0f", "RDR_OWN_ALT_H", { 0.445, -0.78 }, "LeftCenter", 0.036, "rdr_on")
mfd_text("rdr_azw", "%2.0f", "RDR_AZW", { -0.31, -0.93 }, "CenterCenter", TS, "rdr_search")
mfd_idx("rdr_idx")
mfd_text("rdr_dcl_t", "DCL", nil, { 0.30, -0.93 }, "CenterCenter", TS, "rdr_on")
mfd_group("rdr_dcl_box_g", "rdr_on", { "RDR_DCL" }, { vis(0, 0.5, 1.5) })
mfd_lines("rdr_dcl_box", { { 0.23, -0.965 }, { 0.37, -0.965 }, { 0.37, -0.965 }, { 0.37, -0.895 }, { 0.37, -0.895 }, { 0.23, -0.895 },
                           { 0.23, -0.895 }, { 0.23, -0.965 } }, "MFD_GREEN", "rdr_dcl_box_g", nil, nil, nil, 0.008)

-- ================================================================ power states (p 1-101)
mfd_group("rdr_warm_g", nil, ON, mode_is(0.5, 1.5))
mfd_text("rdr_warm", "RDR STBY", nil, { 0.0, 0.12 }, "CenterCenter", 0.065, "rdr_warm_g")
mfd_text("rdr_warm2", "TIMEOUT %3.0f", "RDR_WARM", { 0.0, 0.0 }, "CenterCenter", 0.05, "rdr_warm_g")
mfd_group("rdr_off_g", nil, ON, mode_is(-0.5, 0.5))
mfd_text("rdr_off", "RDR OFF", nil, { 0.0, 0.10 }, "CenterCenter", 0.07, "rdr_off_g")
