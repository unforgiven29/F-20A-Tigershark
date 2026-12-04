-- Radar DDI page, A/G domain (NTM 1F-20A-1 figs 1-65, 1-66, 1-76, 1-79, 1-81..1-84): MAP / SEA real-beam PPI with
-- radials at 30 / 60 deg and range arcs (range of the top arc between PB-11 and PB-12), EXP / DBS expanded
-- rectangle centred on the stabilised target marker, FRZ with own-aircraft symbol, GMTI / SEA2 moving targets
-- (all the same size), MTT, AGR ranging readouts (RNG / AZ / ELV) and the A/G ranging target box, acquisition
-- cursor, TDC assignment symbol, antenna elevation caret and optimum antenna elevation symbol, receiver video
-- gain arrows, heading, KTAS / Mach, altitude. Driven by RADAR/apg67_ag.lua (video cells AGV_ii_jj = 0..3).
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_rdr_ag", DDI_PAGE.RDR, { "RDR_DOMAIN", 0.5, 1.5 })
local function vis(i, lo, hi) return { "parameter_in_range", i, lo, hi } end
local AY, R, RH = -0.70, 1.40, 0.70                  -- PPI apex / radius, EXP rectangle half size
local TS, TSS = 0.05, 0.042
local function inside(x, y) return math.abs(x) <= 0.68 and y <= 0.72 end
local function ppi(r, a) return { r * R * math.sin(a), AY + r * R * math.cos(a) } end

mfd_group("agr_on", nil, { "AGR_READY" }, { vis(0, 0.5, 1.5) })
mfd_group("agr_ppi", "agr_on", { "AGR_VIEW" }, { vis(0, -0.5, 0.5) })
mfd_group("agr_rect", "agr_on", { "AGR_VIEW" }, { vis(0, 0.5, 2.5) })

-- ---- radar video: soft dots (one per range / azimuth cell, opacity = video level), sized to overlap so the
-- picture is continuous. PPI dots (view 0) and rectangle dots (EXP / DBS). Grid: weapon_commands.lua AGV_*.
local NRC, NAC, OV = AGV_NR, AGV_NA, AGV_OVERLAP
for i = 1, NRC do
    for j = 1, NAC do
        local key = AGV_KEY(i, j)
        local rm, am = (i - 0.5) / NRC, ((j - 0.5) / NAC * 2 - 1) * math.pi / 3
        local c = ppi(rm, am)
        -- azimuth extent grows with range; near the apex only every k-th column is drawn (wider) so the dots do not pile
        -- up. Each PPI dot is turned along its radial (h = range extent, w = azimuth extent) so the overlapped dots
        -- blend into continuous video instead of leaving an upright-rectangle lattice across the fan.
        local nat = rm * R * (2 * math.pi / 3) / NAC
        local k = math.max(1, math.ceil(0.012 / nat))
        if inside(c[1], c[2]) and (j - 1) % k == 0 then
            local ac = ((j - 1 + k / 2) / NAC * 2 - 1) * math.pi / 3
            local cc = ppi(rm, ac)
            mfd_dot("agv_p" .. i .. "_" .. j, cc[1], cc[2], nat * k * OV, R / NRC * OV, key, "agr_ppi", ac)
        end
        local x = -RH + (j - 0.5) / NAC * 2 * RH
        local y = -RH + (i - 0.5) / NRC * 2 * RH
        mfd_dot("agv_r" .. i .. "_" .. j, x, y, 2 * RH / NAC * OV, 2 * RH / NRC * OV, key, "agr_rect")
    end
end

-- ---- PPI grid: radials at 0 / 30 / 60 deg, range arcs at quarter scale (declutter removes the arcs)
local grid = {}
for _, d in ipairs({ -60, -30, 0, 30, 60 }) do
    local a = math.rad(d)
    local last = { 0, AY }
    for k = 1, 40 do
        local p = ppi(k / 40, a)
        if not inside(p[1], p[2]) then break end
        grid[#grid + 1] = last; grid[#grid + 1] = p; last = p
    end
end
mfd_lines("agr_radials", grid, "MFD_DIM", "agr_ppi", nil, nil, nil, 0.007)
mfd_group("agr_arcs_g", "agr_ppi", { "AGR_DCL" }, { vis(0, -0.5, 0.5) })
local arcs = {}
for _, f in ipairs({ 0.25, 0.5, 0.75, 1.0 }) do
    for k = -30, 29 do
        local pa, pb = ppi(f, k / 30 * math.pi / 3), ppi(f, (k + 1) / 30 * math.pi / 3)
        if inside(pa[1], pa[2]) and inside(pb[1], pb[2]) then arcs[#arcs + 1] = pa; arcs[#arcs + 1] = pb end
    end
end
mfd_lines("agr_arcs", arcs, "MFD_DIM", "agr_arcs_g", nil, nil, nil, 0.007)
-- antenna sweep line and scan limits (rotate about the apex)
mfd_group("agr_apex", "agr_ppi", nil, nil, { 0, AY, 0 })
mfd_group("agr_sweep", "agr_apex", { "AGR_SWEEP" }, { { "rotate_using_parameter", 0, -1.0 } })
mfd_lines("agr_sweep_l", { { 0, 0.02 }, { 0, 0.30 } }, "MFD_GREEN", "agr_sweep", nil, nil, nil, 0.008)
for _, s in ipairs({ "L", "R" }) do
    mfd_group("agr_lim" .. s, "agr_apex", { "AGR_SCAN_" .. s }, { { "rotate_using_parameter", 0, -1.0 } })
    mfd_lines("agr_lim" .. s .. "_l", { { 0, 0.0 }, { 0, 0.12 } }, "MFD_GREEN", "agr_lim" .. s, nil, nil, nil, 0.008)
end
-- expanded-display frame (EXP / DBS)
mfd_lines("agr_rect_frame", { { -RH, -RH }, { RH, -RH }, { RH, -RH }, { RH, RH }, { RH, RH }, { -RH, RH }, { -RH, RH }, { -RH, -RH } },
          "MFD_GREEN", "agr_rect", nil, nil, nil, 0.008)
mfd_group("agr_exp_pend", "agr_on", { "AGR_EXP_PEND", "AGR_MK_V" }, { vis(0, 0.5, 1.5), vis(1, 0.5, 1.5) })

-- ---- symbols
local function at(name, parent, px, py, pv)
    mfd_group(name, parent, { px, py, pv }, { { "move_left_right_using_parameter", 0, 1.0 }, { "move_up_down_using_parameter", 1, 1.0 }, vis(2, 0.5, 1.5) })
    return name
end
-- acquisition cursor (two vertical bars)
local cur = at("agr_cur", "agr_on", "AGR_CUR_DX", "AGR_CUR_DY", "AGR_CUR_V")
mfd_lines("agr_cur_l", { { -0.03, -0.04 }, { -0.03, 0.04 }, { 0.03, -0.04 }, { 0.03, 0.04 } }, "MFD_WHITE", cur, nil, nil, nil, 0.010)
-- stabilised target marker (diamond with centre dot, fig 1-76)
local mk = at("agr_mk", "agr_on", "AGR_MK_X", "AGR_MK_Y", "AGR_MK_V")
mfd_lines("agr_mk_d", { { 0, 0.04 }, { 0.04, 0 }, { 0.04, 0 }, { 0, -0.04 }, { 0, -0.04 }, { -0.04, 0 }, { -0.04, 0 }, { 0, 0.04 } }, "MFD_WHITE", mk, nil, nil, nil, 0.009)
mfd_circle("agr_mk_c", 0.006, 8, "MFD_WHITE", mk)
-- moving targets (GMTI / SEA2): all the same size (p 1-130)
for k = 1, 16 do
    local m = at(string.format("agr_mv%02d", k), "agr_on", string.format("AGM%02d_X", k), string.format("AGM%02d_Y", k), string.format("AGM%02d_V", k))
    mfd_fill(m .. "_s", { { -0.018, -0.018 }, { 0.018, -0.018 }, { 0.018, 0.018 }, { -0.018, 0.018 } }, "MFD_GREEN", m)
end
-- MTT: target marked with a box, "MTT"; memory = box only
local mt = at("agr_mtt", "agr_on", "AGR_MTT_X", "AGR_MTT_Y", "AGR_MTT")
mfd_lines("agr_mtt_b", { { -0.04, -0.04 }, { 0.04, -0.04 }, { 0.04, -0.04 }, { 0.04, 0.04 }, { 0.04, 0.04 }, { -0.04, 0.04 }, { -0.04, 0.04 }, { -0.04, -0.04 } }, "MFD_WHITE", mt, nil, nil, nil, 0.009)
mfd_group("agr_mtt_lbl", "agr_on", { "AGR_MTT" }, { vis(0, 0.5, 1.5) })
mfd_text("agr_mtt_t", "MTT", nil, { 0.0, 0.62 }, "CenterCenter", TS, "agr_mtt_lbl")
-- freeze: own aircraft symbol
local ac = at("agr_ac", "agr_on", "AGR_AC_X", "AGR_AC_Y", "AGR_AC_V")
mfd_lines("agr_ac_s", { { 0, 0.035 }, { 0, -0.035 }, { -0.035, 0.008 }, { 0.035, 0.008 }, { -0.014, -0.03 }, { 0.014, -0.03 } }, "MFD_GREEN", ac, nil, nil, nil, 0.008)
-- AGR (TD on the HUD): A/G ranging target box and readouts (fig 1-76 sheet 2, fig 1-79)
mfd_group("agr_agr", "agr_on", { "AGR_AGR" }, { vis(0, 0.5, 1.5) })
mfd_text("agr_agr_t", "AGR", nil, { 0.0, 0.62 }, "CenterCenter", TS, "agr_agr")
mfd_text("agr_rng", "RNG %5.0f", "AGR_RNG_FT", { -0.62, -0.50 }, "LeftCenter", TSS, "agr_agr")
mfd_text("agr_az", "AZ %3.0f", "AGR_AZ", { -0.62, -0.58 }, "LeftCenter", TSS, "agr_agr")
mfd_text("agr_elv", "ELV %3.0f", "AGR_ELV", { -0.62, -0.66 }, "LeftCenter", TSS, "agr_agr")

-- ---- antenna elevation scale / caret and optimum antenna elevation symbol (left edge, +/-60 deg)
local EX, EY0, EY1 = -0.75, -0.62, 0.62
local el = {}
for k = -4, 4 do
    local y = k / 4 * EY1
    el[#el + 1] = { EX, y }; el[#el + 1] = { EX + ((k == 0) and 0.05 or 0.03), y }
end
mfd_lines("agr_el_scale", el, "MFD_GREEN", "agr_on", nil, nil, nil, 0.008)
mfd_group("agr_el", "agr_on", { "RDR_ELEV" }, { { "move_up_down_using_parameter", 0, EY1 / 60 } })
mfd_lines("agr_el_caret", { { EX + 0.06, 0 }, { EX + 0.10, 0.025 }, { EX + 0.06, 0 }, { EX + 0.10, -0.025 } }, "MFD_GREEN", "agr_el", nil, nil, nil, 0.010)
mfd_group("agr_opt", "agr_on", { "AGR_OPT_EL" }, { { "move_up_down_using_parameter", 0, EY1 / 60 } })
mfd_lines("agr_opt_l", { { EX - 0.05, 0 }, { EX, 0 }, { EX - 0.05, 0.02 }, { EX - 0.05, -0.02 } }, "MFD_WHITE", "agr_opt", nil, nil, nil, 0.009)

-- ---- pushbutton legends (fig 1-65 / 1-66)
local function arrow(name, x, y, up, parent)
    local s = up and 1 or -1
    mfd_lines(name, { { x - 0.03, y - s * 0.02 }, { x, y + s * 0.025 }, { x, y + s * 0.025 }, { x + 0.03, y - s * 0.02 }, { x + 0.03, y - s * 0.02 }, { x - 0.03, y - s * 0.02 } },
              "MFD_GREEN", parent, nil, nil, nil, 0.008)
end
mfd_group("agr_mapsea", nil, { "AGR_MODE" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_group("agr_sea", nil, { "AGR_MODE" }, { { "parameter_in_range", 0, 2.5, 3.5 } })
arrow("agr_pb1", -0.90, PB_POS(1)[2], false, "agr_mapsea"); arrow("agr_pb2", -0.90, PB_POS(2)[2], true, "agr_mapsea")
arrow("agr_pb1s", -0.90, PB_POS(1)[2], false, "agr_sea"); arrow("agr_pb2s", -0.90, PB_POS(2)[2], true, "agr_sea")
mfd_text("agr_gain_v", "%1.0f", "AGR_GAIN", { -0.84, PB_POS(1)[2] + 0.155 }, "CenterCenter", TSS, "agr_mapsea")
mfd_text("agr_gain_vs", "%1.0f", "AGR_GAIN", { -0.84, PB_POS(1)[2] + 0.155 }, "CenterCenter", TSS, "agr_sea")
for m, t in ipairs({ "MAP", "GMTI", "SEA", "SEA2" }) do
    local g = "agr_m" .. m
    mfd_group(g, nil, { "AGR_MODE" }, { vis(0, m - 0.5, m + 0.5) })
    mfd_pb(g .. "_t", 3, t, nil, TS, g)
    mfd_pb_box(g .. "_b", 3, #t, g)
end
mfd_group("agr_nav", nil, { "WPN_MASTER" }, { vis(0, -0.5, 0.5) })
mfd_pb("agr_pb4", 4, "A/A", nil, TS, "agr_nav")
mfd_group("agr_mti", nil, { "AGR_MODE" }, { { "parameter_in_range", 0, 1.5, 2.5 } })
mfd_group("agr_mti2", nil, { "AGR_MODE" }, { { "parameter_in_range", 0, 3.5, 4.5 } })
for _, g in ipairs({ "agr_mti", "agr_mti2" }) do
    mfd_text(g .. "_ch", "%1.0f", "AGR_CHAN", PB_POS(5), "LeftCenter", TS, g)
    mfd_pb(g .. "_trk", 10, "TRK", nil, TS, g)
    mfd_group(g .. "_trkb", g, { "AGR_TRK" }, { vis(0, 0.5, 1.5) })
    mfd_pb_box(g .. "_trkbx", 10, 3, g .. "_trkb")
end
mfd_pb("agr_intl", 16, "INTL", nil, TS, "agr_mti")
mfd_group("agr_intlb", "agr_mti", { "AGR_INTL" }, { vis(0, 0.5, 1.5) })
mfd_pb_box("agr_intlbx", 16, 4, "agr_intlb")
for _, g in ipairs({ "agr_mapsea", "agr_sea" }) do
    mfd_pb(g .. "_exp", 6, "EXP", nil, TS, g)
    mfd_pb(g .. "_dbs", 7, "DBS", nil, TS, g)
    mfd_group(g .. "_expb", g, { "AGR_EXP" }, { vis(0, 0.5, 1.5) }); mfd_pb_box(g .. "_expbx", 6, 3, g .. "_expb")
    mfd_group(g .. "_dbsb", g, { "AGR_DBS" }, { vis(0, 0.5, 1.5) }); mfd_pb_box(g .. "_dbsbx", 7, 3, g .. "_dbsb")
end
mfd_pb("agr_frz", 9, "FRZ", nil, TS)
mfd_group("agr_frzb", nil, { "AGR_FRZ" }, { vis(0, 0.5, 1.5) })
mfd_pb_box("agr_frzbx", 9, 3, "agr_frzb")
mfd_pb("agr_ers", 8, "ERS", nil, TS, "agr_frzb")
-- bearing to the designated target under FRZ (EXP / DBS): L / R degrees from the track
mfd_group("agr_brg", "agr_rect", { "AGR_TGT_BRG_V" }, { vis(0, -1.5, -0.5) })
mfd_text("agr_brg_l", "L%2.0f", "AGR_TGT_BRG", { PB_POS(9)[1], 0.84 }, "CenterCenter", TSS, "agr_brg")
mfd_group("agr_brgr", "agr_rect", { "AGR_TGT_BRG_V" }, { vis(0, 0.5, 1.5) })
mfd_text("agr_brg_r", "R%2.0f", "AGR_TGT_BRG", { PB_POS(9)[1], 0.84 }, "CenterCenter", TSS, "agr_brgr")
-- range increase / decrease with the range between them
arrow("agr_pb11", 0.90, PB_POS(11)[2], true); arrow("agr_pb12", 0.90, PB_POS(12)[2], false)
mfd_text("agr_rng_v", "%2.0f", "AGR_RANGE", { 0.92, (PB_POS(11)[2] + PB_POS(12)[2]) / 2 }, "RightCenter", TS)
-- marker intensity
arrow("agr_pb14", 0.90, PB_POS(14)[2], true); arrow("agr_pb15", 0.90, PB_POS(15)[2], false)
mfd_text("agr_mk_lbl", "M", nil, { 0.84, (PB_POS(14)[2] + PB_POS(15)[2]) / 2 }, "CenterCenter", TSS)
-- bottom row: PB-19 azimuth scan, PB-18 IDX, PB-17 DCL
mfd_text("agr_azw", "%3.0f", "AGR_AZW", PB_POS(19), "CenterCenter", TS)
mfd_idx("agr_idx")
mfd_pb("agr_dcl", 17, "DCL", nil, TS)
mfd_group("agr_dclb", nil, { "AGR_DCL" }, { vis(0, 0.5, 1.5) })
mfd_pb_box("agr_dclbx", 17, 3, "agr_dclb")
-- heading, KTAS / Mach, altitude, TDC assignment symbol (upper right when the cursor is assigned here)
mfd_text("agr_hdg", "%03.0f", "RDR_OWN_HDG", { 0.0, 0.80 }, "CenterCenter", TS)
mfd_text("agr_tas", "T%3.0f", "RDR_OWN_TAS", { -0.69, -0.80 }, "LeftCenter", TSS)
mfd_text("agr_mach", "M%.2f", "RDR_OWN_M", { -0.69, -0.86 }, "LeftCenter", TSS)
mfd_text("agr_alt", "%5.0f", "RDR_OWN_ALT", { 0.69, -0.80 }, "RightCenter", TSS)
mfd_group("agr_tdc", nil, { "AGR_TDC_HERE" }, { vis(0, 0.5, 1.5) })
mfd_circle("agr_tdc_c", 0.025, 16, "MFD_GREEN", "agr_tdc", nil, nil, { 0.80, 0.80, 0 })
-- radar not ready
mfd_group("agr_off", nil, { "AGR_READY" }, { vis(0, -0.5, 0.5) })
mfd_text("agr_off_t", "RDR STBY", nil, { 0.0, 0.10 }, "CenterCenter", 0.065, "agr_off")
