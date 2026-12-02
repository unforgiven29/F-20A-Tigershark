-- MAV display (AGM-65 seeker), F/A-18A-style layout - the F-20 manual has no Maverick page (see Systems/maverick.lua):
-- seeker video (synthesised, MAVV_ii_jj), fixed crosshairs with a centre gap, track gates when tracking, seeker
-- LOS cue against the gimbal limits (lower left box), BORE / SLAVE / TRACK, FOV, WHOT / BHOT (IIR), range and
-- IN RNG, master arm, gyro timer. PB-6 FOV (IIR), PB-8 polarity (IIR), PB-10 CAGE / UNCAGE, PB-18 IDX.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_mav", DDI_PAGE.MAV)
local function vis(i, lo, hi) return { "parameter_in_range", i, lo, hi } end
local N, VH = 24, 0.72                                     -- video dots, video half size
local TS = 0.048

mfd_group("mav_vid", nil, { "MAV_READY" }, { vis(0, 0.5, 1.5) })
for i = 1, N do
    for j = 1, N do
        local x = -VH + (j - 0.5) / N * 2 * VH
        local y = VH - (i - 0.5) / N * 2 * VH
        mfd_dot(string.format("mav_px%02d_%02d", i, j), x, y, 2 * VH / N * 2.2, 2 * VH / N * 2.2, string.format("MAVV_%02d_%02d", i, j), "mav_vid")
    end
end
-- crosshairs with a centre gap (fixed), video frame
mfd_lines("mav_xh", { { -VH, 0 }, { -0.08, 0 }, { 0.08, 0 }, { VH, 0 }, { 0, -VH }, { 0, -0.08 }, { 0, 0.08 }, { 0, VH } }, "MFD_GREEN", nil, nil, nil, nil, 0.008)
mfd_lines("mav_frame", { { -VH, -VH }, { VH, -VH }, { VH, -VH }, { VH, VH }, { VH, VH }, { -VH, VH }, { -VH, VH }, { -VH, -VH } }, "MFD_GREEN", nil, nil, nil, nil, 0.008)
-- track gates (four corners round the centre) when tracking
mfd_group("mav_gate", nil, { "MAV_GATE" }, { vis(0, 0.5, 1.5) })
local g, l = 0.07, 0.03
mfd_lines("mav_gate_l", { { -g, g }, { -g + l, g }, { -g, g }, { -g, g - l }, { g, g }, { g - l, g }, { g, g }, { g, g - l },
                          { -g, -g }, { -g + l, -g }, { -g, -g }, { -g, -g + l }, { g, -g }, { g - l, -g }, { g, -g }, { g, -g + l } },
          "MFD_GREEN", "mav_gate", nil, nil, nil, 0.010)
-- seeker LOS cue in the gimbal box (lower left): x = az / 30 deg, y = el (0 at the top line)
local BX, BY, BW, BH = -0.55, -0.80, 0.09, 0.07
mfd_lines("mav_box", { { BX - BW, BY + BH * 0.15 }, { BX + BW, BY + BH * 0.15 }, { BX + BW, BY + BH * 0.15 }, { BX + BW, BY - BH },
                       { BX + BW, BY - BH }, { BX - BW, BY - BH }, { BX - BW, BY - BH }, { BX - BW, BY + BH * 0.15 }, { BX - BW, BY }, { BX + BW, BY } },
          "MFD_GREEN", nil, nil, nil, nil, 0.006)
mfd_group("mav_los", nil, { "MAV_LOS_X", "MAV_LOS_Y" }, { { "move_left_right_using_parameter", 0, BW }, { "move_up_down_using_parameter", 1, BH } }, { BX, BY, 0 })
mfd_circle("mav_los_c", 0.012, 10, "MFD_GREEN", "mav_los")
-- mode legends
for m, t in ipairs({ "BORE", "SLAVE", "TRACK" }) do
    mfd_group("mav_m" .. m, nil, { "MAV_MODE" }, { vis(0, m - 0.5, m + 0.5) })
    mfd_text("mav_mt" .. m, t, nil, { 0.0, 0.80 }, "CenterCenter", TS, "mav_m" .. m)
end
mfd_text("mav_title", "MAV", nil, { -0.62, 0.80 }, "CenterCenter", TS)
mfd_text("mav_fov", "%3.1f*", "MAV_FOV", { 0.62, 0.80 }, "CenterCenter", TS)
mfd_group("mav_rng_g", nil, { "MAV_RNG_V" }, { vis(0, 0.5, 1.5) })
mfd_text("mav_rng", "%4.1f", "MAV_RNG", { 0.62, -0.80 }, "CenterCenter", TS, "mav_rng_g")
mfd_group("mav_in", nil, { "MAV_INRNG" }, { vis(0, 0.5, 1.5) })
mfd_text("mav_in_t", "IN RNG", nil, { 0.0, -0.80 }, "CenterCenter", TS, "mav_in")
mfd_group("mav_safe", nil, { "WPN_ARM" }, { vis(0, -0.5, 0.5) })
mfd_text("mav_safe_t", "SAFE", nil, { 0.0, -0.80 }, "CenterCenter", TS, "mav_safe")
mfd_group("mav_tim", nil, { "MAV_READY" }, { vis(0, -0.5, 0.5) })
mfd_text("mav_tim_t", "TIMING", nil, { 0.0, 0.0 }, "CenterCenter", 0.06, "mav_tim")
-- pushbuttons
mfd_group("mav_iir", nil, { "MAV_IIR" }, { vis(0, 0.5, 1.5) })
mfd_group("mav_wide", "mav_iir", { "MAV_NARROW" }, { vis(0, -0.5, 0.5) })
mfd_pb("mav_pb6w", 6, "WIDE", nil, TS, "mav_wide")
mfd_group("mav_narr", "mav_iir", { "MAV_NARROW" }, { vis(0, 0.5, 1.5) })
mfd_pb("mav_pb6n", 6, "NARO", nil, TS, "mav_narr")
mfd_group("mav_wh", "mav_iir", { "MAV_BHOT" }, { vis(0, -0.5, 0.5) })
mfd_pb("mav_pb8w", 8, "WHOT", nil, TS, "mav_wh")
mfd_group("mav_bh", "mav_iir", { "MAV_BHOT" }, { vis(0, 0.5, 1.5) })
mfd_pb("mav_pb8b", 8, "BHOT", nil, TS, "mav_bh")
mfd_pb("mav_pb10", 10, "CAGE", nil, TS)
mfd_pb("mav_pb16", 16, "TCN", nil, TS); mfd_pb("mav_pb17", 17, "IFF", nil, TS); mfd_pb("mav_pb20", 20, "U1", nil, TS)
mfd_idx("mav_idx")
