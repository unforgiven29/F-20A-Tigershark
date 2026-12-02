-- Left DDI: AN/APG-67 A/A radar display, laid out from NTM 1F-20A-1 figure 1-70 (RWS), 1-71 (VS),
-- 1-72 (TWS) and 1-74 (STT). Driven by RADAR/apg67_ctl.lua. B-scope: azimuth +/-60 deg across,
-- range (VS: closing velocity) up the screen. Positions are scaled from the figures (display face -1..1).
-- Check with the offline renderer (Tools/sim) after any change: everything must stay on the face.
dofile(LockOn_Options.script_path .. "MFD/common.lua")

mfd_background("rdr_bg")

local X0, X1, Y0, Y1 = -0.70, 0.70, -0.72, 0.70       -- B-scope (fig 1-70)
local SX, SY = X1, (Y1 - Y0)
local TS = 0.052                                       -- legend text height
local function vis(i, lo, hi) return { "parameter_in_range", i or 0, lo, hi } end
local function mode_is(lo, hi) return { { "parameter_in_range", 0, lo, hi } } end
local ON = { "RDR_MODE" }

-- radar operating (RWS..ACQ) group: hidden when OFF / warming
mfd_group("rdr_on", nil, ON, mode_is(1.5, 8.5))
mfd_group("rdr_search", nil, ON, mode_is(1.5, 4.5))

-- ---------------------------------------------------------------- B-scope frame and edge ticks
mfd_lines("rdr_frame", { { X0, Y0 }, { X1, Y0 }, { X1, Y0 }, { X1, Y1 }, { X1, Y1 }, { X0, Y1 }, { X0, Y1 }, { X0, Y0 } }, "MFD_GREEN", "rdr_on")
local ticks = {}
for i = 1, 3 do
    local y = Y0 + (Y1 - Y0) * i / 4
    ticks[#ticks + 1] = { X0, y }; ticks[#ticks + 1] = { X0 + 0.05, y }
    ticks[#ticks + 1] = { X1, y }; ticks[#ticks + 1] = { X1 - 0.05, y }
end
for _, a in ipairs({ -30, 0, 30 }) do
    local x = a / 60 * X1
    ticks[#ticks + 1] = { x, Y1 }; ticks[#ticks + 1] = { x, Y1 - 0.05 }
    ticks[#ticks + 1] = { x, Y0 }; ticks[#ticks + 1] = { x, Y0 + 0.05 }
end
mfd_lines("rdr_ticks", ticks, "MFD_GREEN", "rdr_on")

-- ---------------------------------------------------------------- antenna azimuth position line (sweep)
mfd_group("rdr_scan", "rdr_search", { "RDR_SCAN_X" }, { { "move_left_right_using_parameter", 0, SX } })
mfd_lines("rdr_scan_line", { { 0, Y0 }, { 0, Y1 } }, "MFD_GREEN", "rdr_scan", nil, nil, nil, 0.006)
-- scan limits (small carets on the bottom edge)
for _, s in ipairs({ { "l", "RDR_SCAN_L" }, { "r", "RDR_SCAN_R" } }) do
    mfd_group("rdr_lim_" .. s[1], "rdr_search", { s[2] }, { { "move_left_right_using_parameter", 0, SX } })
    mfd_lines("rdr_lim_" .. s[1] .. "_c", { { 0, Y0 }, { 0, Y0 + 0.035 } }, "MFD_GREEN", "rdr_lim_" .. s[1], nil, nil, nil, 0.010)
end

-- ---------------------------------------------------------------- horizon line and velocity vector (DCL removes)
mfd_group("rdr_dcl", "rdr_on", { "RDR_DCL" }, { vis(0, -0.5, 0.5) })
mfd_group("rdr_hz_roll", "rdr_dcl", { "MFD_ROLL" }, { { "rotate_using_parameter", 0, 1.0 } }, { 0, -0.01, 0 })
mfd_group("rdr_hz_pitch", "rdr_hz_roll", { "MFD_PITCH" }, { { "move_up_down_using_parameter", 0, 0.5 } })
mfd_lines("rdr_horizon", { { -0.42, 0 }, { -0.06, 0 }, { 0.06, 0 }, { 0.42, 0 }, { -0.42, 0 }, { -0.42, -0.03 }, { 0.42, 0 }, { 0.42, -0.03 } },
          "MFD_GREEN", "rdr_hz_pitch")
mfd_circle("rdr_vv", 0.03, 16, "MFD_GREEN", "rdr_dcl", nil, nil, { 0, -0.01, 0 })
mfd_lines("rdr_vv_fin", { { 0, 0.02 }, { 0, 0.07 } }, "MFD_GREEN", "rdr_dcl")

-- ---------------------------------------------------------------- antenna elevation caret (left edge, +/-60 deg)
mfd_group("rdr_el", "rdr_on", { "RDR_ELEV" }, { { "move_up_down_using_parameter", 0, (Y1 - Y0) / 2 / 60 } }, { 0, (Y0 + Y1) / 2, 0 })
mfd_lines("rdr_el_caret", { { X0 + 0.005, 0 }, { X0 - 0.045, 0.035 }, { X0 + 0.005, 0 }, { X0 - 0.045, -0.035 } }, "MFD_GREEN", "rdr_el", nil, nil, nil, 0.014)

-- ---------------------------------------------------------------- contacts: search targets, history, TWS
for i = 1, 15 do
    local k = string.format("RDR_C%02d_", i)
    local g = "rdr_c" .. i
    mfd_group(g, "rdr_search", { k .. "X", k .. "Y", k .. "V" },
              { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2, 0.5, 1.5) })
    mfd_group(g .. "_org", g, nil, nil, { 0, Y0, 0 })
    -- RWS / VS: filled square; TWS: diamond with aspect pointer (fig 1-72)
    mfd_group(g .. "_sqg", g .. "_org", { "RDR_MODE" }, mode_is(1.5, 3.5))
    mfd_fill(g .. "_sq", { { -0.022, -0.022 }, { 0.022, -0.022 }, { 0.022, 0.022 }, { -0.022, 0.022 } }, "MFD_GREEN", g .. "_sqg")
    mfd_group(g .. "_twg", g .. "_org", { "RDR_MODE" }, mode_is(3.5, 4.5))
    mfd_lines(g .. "_dia", { { 0, 0.03 }, { 0.03, 0 }, { 0.03, 0 }, { 0, -0.03 }, { 0, -0.03 }, { -0.03, 0 }, { -0.03, 0 }, { 0, 0.03 } },
              "MFD_GREEN", g .. "_twg")
    mfd_group(g .. "_trend", g .. "_twg", { k .. "TREND", k .. "TV" }, { { "rotate_using_parameter", 0, 1.0 }, vis(1, 0.5, 1.5) })
    mfd_lines(g .. "_trend_l", { { 0, 0.03 }, { 0, 0.09 } }, "MFD_GREEN", g .. "_trend")
    -- target history images (reduced intensity)
    for h = 1, 3 do
        local hk = k .. "H" .. h
        mfd_group(g .. "_h" .. h, "rdr_search", { hk .. "X", hk .. "Y", hk .. "V" },
                  { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2, 0.5, 1.5) })
        mfd_fill(g .. "_h" .. h .. "_sq", { { -0.016, -0.016 }, { 0.016, -0.016 }, { 0.016, 0.016 }, { -0.016, 0.016 } }, "MFD_DIM",
                 g .. "_h" .. h, nil, nil, { 0, Y0, 0 })
    end
end
-- TWS priority-1 target: solid diamond with bracket, Mach and altitude (fig 1-72)
mfd_group("rdr_p1", "rdr_search", { "RDR_P1_X", "RDR_P1_Y", "RDR_P1_V" },
          { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2, 0.5, 1.5) })
mfd_group("rdr_p1_org", "rdr_p1", nil, nil, { 0, Y0, 0 })
mfd_fill("rdr_p1_dia", { { 0, 0.03 }, { 0.03, 0 }, { 0, -0.03 }, { -0.03, 0 } }, "MFD_GREEN", "rdr_p1_org")
mfd_lines("rdr_p1_brk", { { -0.05, 0.05 }, { -0.05, -0.05 }, { -0.05, 0.05 }, { -0.035, 0.05 }, { -0.05, -0.05 }, { -0.035, -0.05 },
                          { 0.05, 0.05 }, { 0.05, -0.05 }, { 0.05, 0.05 }, { 0.035, 0.05 }, { 0.05, -0.05 }, { 0.035, -0.05 } },
          "MFD_GREEN", "rdr_p1_org")
mfd_text("rdr_p1_m", "M%.2f", "RDR_P1_M", { 0.07, 0.035 }, "LeftCenter", 0.042, "rdr_p1_org")
mfd_text("rdr_p1_alt", "%2.0f", "RDR_P1_ALT", { 0.07, -0.035 }, "LeftCenter", 0.042, "rdr_p1_org")

-- ---------------------------------------------------------------- single target track (fig 1-74)
mfd_group("rdr_stt", nil, { "RDR_STT_X", "RDR_STT_Y", "RDR_STT_V" },
          { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2, 0.5, 1.5) })
mfd_group("rdr_stt_org", "rdr_stt", nil, nil, { 0, Y0, 0 })
mfd_fill("rdr_stt_tgt", { { -0.025, -0.025 }, { 0.025, -0.025 }, { 0.025, 0.025 }, { -0.025, 0.025 } }, "MFD_GREEN", "rdr_stt_org")
mfd_lines("rdr_stt_box", { { -0.05, -0.05 }, { 0.05, -0.05 }, { 0.05, -0.05 }, { 0.05, 0.05 }, { 0.05, 0.05 }, { -0.05, 0.05 },
                           { -0.05, 0.05 }, { -0.05, -0.05 } }, "MFD_YELLOW", "rdr_stt_org", nil, nil, nil, 0.010)
mfd_group("rdr_stt_data", nil, { "RDR_STT_V" }, { vis(0, 0.5, 1.5) })
mfd_text("rdr_stt_rng", "R %4.1f", "RDR_STT_RNG", { -0.66, 0.64 }, "LeftCenter", 0.045, "rdr_stt_data")
mfd_text("rdr_stt_vc", "VC %4.0f", "RDR_STT_VC", { -0.66, 0.57 }, "LeftCenter", 0.045, "rdr_stt_data")
mfd_text("rdr_stt_asp", "ASP %3.0f", "RDR_STT_ASP", { 0.66, 0.64 }, "RightCenter", 0.045, "rdr_stt_data")
mfd_text("rdr_stt_alt", "ALT %4.1f", "RDR_STT_ALT", { 0.66, 0.57 }, "RightCenter", 0.045, "rdr_stt_data")
mfd_text("rdr_stt_hdg", "TH %03.0f", "RDR_STT_HDG", { 0.66, 0.50 }, "RightCenter", 0.045, "rdr_stt_data")
mfd_group("rdr_mem", nil, { "RDR_STT_MEM" }, { vis(0, 0.5, 1.5) })
mfd_text("rdr_mem_txt", "MEM", nil, { 0.0, 0.50 }, "CenterCenter", 0.05, "rdr_mem")

-- ---------------------------------------------------------------- acquisition cursor with beam coverage altitudes
mfd_group("rdr_tdc", nil, { "RDR_TDC_X", "RDR_TDC_Y", "RDR_MODE" },
          { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2, 1.5, 4.5) })
mfd_group("rdr_tdc_org", "rdr_tdc", nil, nil, { 0, Y0, 0 })
mfd_lines("rdr_tdc_bars", { { -0.025, -0.045 }, { -0.025, 0.045 }, { 0.025, -0.045 }, { 0.025, 0.045 } }, "MFD_WHITE", "rdr_tdc_org", nil, nil, nil, 0.014)
mfd_text("rdr_tdc_top", "%2.0f", "RDR_CUR_TOP", { 0, 0.085 }, "CenterCenter", 0.042, "rdr_tdc_org")
mfd_text("rdr_tdc_bot", "%2.0f", "RDR_CUR_BOT", { 0, -0.085 }, "CenterCenter", 0.042, "rdr_tdc_org")

-- ---------------------------------------------------------------- right side: range scale (range modes) / velocity scale (VS)
mfd_group("rdr_rng_lbls", "rdr_on", ON, mode_is(1.5, 2.5))
mfd_group("rdr_rng_lbls2", "rdr_on", ON, mode_is(3.5, 8.5))
for _, g in ipairs({ "rdr_rng_lbls", "rdr_rng_lbls2" }) do
    mfd_text(g .. "_top", "%2.0f", "RDR_RANGE", { X1 + 0.03, Y1 - 0.02 }, "LeftCenter", 0.045, g)
    mfd_text(g .. "_mid", "%2.0f", "RDR_RANGE_HALF", { X1 + 0.03, (Y0 + Y1) / 2 }, "LeftCenter", 0.045, g)
    mfd_text(g .. "_bot", "0", nil, { X1 + 0.03, Y0 + 0.02 }, "LeftCenter", 0.045, g)
end
mfd_group("rdr_vs_lbls", "rdr_on", ON, mode_is(2.5, 3.5))
mfd_text("rdr_vs_top", "1200", nil, { X1 + 0.03, Y1 - 0.02 }, "LeftCenter", 0.040, "rdr_vs_lbls")
mfd_text("rdr_vs_mid", "600", nil, { X1 + 0.03, (Y0 + Y1) / 2 }, "LeftCenter", 0.040, "rdr_vs_lbls")
mfd_text("rdr_vs_bot", "0", nil, { X1 + 0.03, Y0 + 0.02 }, "LeftCenter", 0.040, "rdr_vs_lbls")
-- PB-11 / PB-12 range increase / decrease with the selected range between them
mfd_lines("rdr_rng_arrows", { { 0.925, 0.53 }, { 0.925, 0.68 }, { 0.925, 0.68 }, { 0.905, 0.64 }, { 0.925, 0.68 }, { 0.945, 0.64 },
                              { 0.925, 0.37 }, { 0.925, 0.22 }, { 0.925, 0.22 }, { 0.905, 0.26 }, { 0.925, 0.22 }, { 0.945, 0.26 } },
          "MFD_GREEN", "rdr_on", nil, nil, nil, 0.008)
mfd_text("rdr_range_v", "%2.0f", "RDR_RANGE", { 0.925, 0.45 }, "CenterCenter", TS, "rdr_on")

-- ---------------------------------------------------------------- left side legends (PB-1..PB-5 area)
mfd_text("rdr_chan", "%1.0f", "RDR_CHAN", { -0.915, 0.60 }, "CenterCenter", TS, "rdr_on")
local MODE_LBL = { { 2, "R\nW\nS" }, { 3, "V\nS" }, { 4, "T\nW\nS" }, { 5, "S\nT\nT" }, { 6, "A\nC\nQ" }, { 7, "A\nC\nQ" }, { 8, "A\nC\nQ" } }
for _, m in ipairs(MODE_LBL) do
    mfd_group("rdr_ml_" .. m[1], nil, ON, mode_is(m[1] - 0.5, m[1] + 0.5))
    mfd_text("rdr_ml_t" .. m[1], m[2], nil, { -0.915, 0.30 }, "CenterCenter", TS, "rdr_ml_" .. m[1])
end
mfd_lines("rdr_ml_box", { { -0.95, 0.20 }, { -0.88, 0.20 }, { -0.88, 0.20 }, { -0.88, 0.40 }, { -0.88, 0.40 }, { -0.95, 0.40 }, { -0.95, 0.40 }, { -0.95, 0.20 } },
          "MFD_GREEN", "rdr_on", nil, nil, nil, 0.008)
-- velocity reject (RWS / ACQ) as vertical digits; PRF legend
mfd_group("rdr_vr_g", "rdr_on", ON, mode_is(1.5, 2.5))
for _, v in ipairs({ { 25, "2\n5" }, { 55, "5\n5" }, { 80, "8\n0" } }) do
    mfd_group("rdr_vr_" .. v[1], "rdr_vr_g", { "RDR_VR" }, { vis(0, v[1] - 1, v[1] + 1) })
    mfd_text("rdr_vr_t" .. v[1], v[2], nil, { -0.915, -0.33 }, "CenterCenter", TS, "rdr_vr_" .. v[1])
end
for _, v in ipairs({ { 0, "L\nO" }, { 1, "M\nE\nD" }, { 2, "A\nU\nT\nO" }, { 3, "H\nI" } }) do
    mfd_group("rdr_prf_" .. v[1], "rdr_on", { "RDR_PRF" }, { vis(0, v[1] - 0.5, v[1] + 0.5) })
    mfd_text("rdr_prf_t" .. v[1], v[2], nil, { -0.915, -0.64 }, "CenterCenter", 0.046, "rdr_prf_" .. v[1])
end

-- ---------------------------------------------------------------- top row: bars, heading, weapon, history, TDC symbol
mfd_text("rdr_bars", "%1.0fB", "RDR_BARS", { -0.60, 0.95 }, "CenterCenter", TS, "rdr_search")
mfd_group("rdr_hist_g", "rdr_on", ON, mode_is(1.5, 2.5))
mfd_text("rdr_hist", "%1.0f", "RDR_HIST", { 0.61, 0.95 }, "CenterCenter", TS, "rdr_hist_g")
mfd_text("rdr_hdg", "%03.0f", "RDR_OWN_HDG", { 0.0, 0.76 }, "CenterCenter", TS, "rdr_on")
mfd_group("rdr_sw", "rdr_on", { "WPN_SEL" }, { vis(0, 1.5, 2.5) })
mfd_text("rdr_sw_t", "SW%1.0f", "WPN_N_AIM9", { 0.41, 0.76 }, "CenterCenter", TS, "rdr_sw")
mfd_group("rdr_sp", "rdr_on", { "WPN_SEL" }, { vis(0, 2.5, 3.5) })
mfd_text("rdr_sp_t", "SP%1.0f", "WPN_N_AIM7", { 0.41, 0.76 }, "CenterCenter", TS, "rdr_sp")
mfd_group("rdr_gun", "rdr_on", { "WPN_SEL" }, { vis(0, 0.5, 1.5) })
mfd_text("rdr_gun_t", "GUN", nil, { 0.41, 0.76 }, "CenterCenter", TS, "rdr_gun")
mfd_lines("rdr_tdc_sym", { { 0.85, 0.89 }, { 0.89, 0.85 }, { 0.89, 0.85 }, { 0.85, 0.81 }, { 0.85, 0.81 }, { 0.81, 0.85 }, { 0.81, 0.85 }, { 0.85, 0.89 } },
          "MFD_GREEN", "rdr_on", nil, nil, nil, 0.008)

-- ---------------------------------------------------------------- bottom: own speed / Mach / altitude, PB-19 / IDX / DCL
mfd_text("rdr_tas", "T%3.0f", "RDR_OWN_TAS", { -0.69, -0.775 }, "LeftCenter", 0.046, "rdr_on")
mfd_text("rdr_mach", "M%.2f", "RDR_OWN_M", { -0.69, -0.845 }, "LeftCenter", 0.046, "rdr_on")
mfd_text("rdr_alt", "%5.0f", "RDR_OWN_ALT", { 0.44, -0.775 }, "CenterCenter", 0.046, "rdr_on")
mfd_text("rdr_azw", "%3.0f", "RDR_AZW", { -0.31, -0.93 }, "CenterCenter", TS, "rdr_search")
mfd_text("rdr_idx", "IDX", nil, { 0.0, -0.93 }, "CenterCenter", TS)
mfd_text("rdr_dcl_t", "DCL", nil, { 0.30, -0.93 }, "CenterCenter", TS, "rdr_on")
mfd_group("rdr_dcl_box_g", "rdr_on", { "RDR_DCL" }, { vis(0, 0.5, 1.5) })
mfd_lines("rdr_dcl_box", { { 0.23, -0.965 }, { 0.37, -0.965 }, { 0.37, -0.965 }, { 0.37, -0.895 }, { 0.37, -0.895 }, { 0.23, -0.895 },
                           { 0.23, -0.895 }, { 0.23, -0.965 } }, "MFD_GREEN", "rdr_dcl_box_g", nil, nil, nil, 0.008)

-- ---------------------------------------------------------------- power states
mfd_group("rdr_warm_g", nil, ON, mode_is(0.5, 1.5))
mfd_text("rdr_warm", "RDR STBY %3.0f", "RDR_WARM", { 0.0, 0.10 }, "CenterCenter", 0.065, "rdr_warm_g")
mfd_text("rdr_warm2", "TIMEOUT / BIT", nil, { 0.0, -0.02 }, "CenterCenter", 0.05, "rdr_warm_g")
mfd_group("rdr_off_g", nil, ON, mode_is(-0.5, 0.5))
mfd_text("rdr_off", "RDR OFF", nil, { 0.0, 0.10 }, "CenterCenter", 0.07, "rdr_off_g")
