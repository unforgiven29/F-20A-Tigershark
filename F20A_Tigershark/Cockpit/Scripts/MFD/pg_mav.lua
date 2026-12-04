-- MAV display (AGM-65 seeker), F/A-18A-style layout - the F-20 manual has no Maverick page (see Systems/maverick.lua):
-- seeker video (synthesised, MAVV_ii_jj), fixed crosshairs with a centre gap, track gates when tracking, seeker
-- LOS cue against the gimbal limits (lower left box), BORE / SLAVE / TRACK, FOV, WHOT / BHOT (IIR), range and
-- IN RNG, master arm, gyro timer. PB-6 FOV (IIR), PB-8 polarity (IIR), PB-10 CAGE / UNCAGE, PB-18 IDX.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_mav", DDI_PAGE.MAV)
local function vis(i, lo, hi) return { "parameter_in_range", i, lo, hi } end
local N, VH = MAV_VIDEO_N, 0.72                                     -- video dots, video half size
local TS = 0.048

if MAV_USE_CAMERA then
    -- REAL DCS CAMERA PICTURE (MAVCAM/init.lua -> render_target_1). The camera is fixed to the airframe (MAV_CAM); the
    -- picture is shifted by the seeker az / el (params MAV_CAM_X / MAV_CAM_Y, display units, set by Systems/maverick.lua)
    -- and enlarged by camera fov / seeker fov (one quad per seeker FOV: 2.5, 5 and 6 deg), clipped to the video frame.
    mfd_group("mav_vid", nil, { "MAV_READY" }, { vis(0, 0.5, 1.5) })
    local box = { { -VH, VH }, { VH, VH }, { VH, -VH }, { -VH, -VH } }
    local function clip(name, rel, lvl)
        local m = CreateElement "ceMeshPoly"
        m.name = name
        m.primitivetype = "triangles"
        m.vertices = box
        m.indices = { 0, 1, 2, 0, 2, 3 }
        m.material = "HUD_CLEAR"
        m.init_pos = { 0, 0, 0 }
        m.h_clip_relation = rel
        m.level = lvl
        m.collimated = false
        m.isvisible = true
        m.parent_element = "mav_vid"
        Add(m)
    end
    clip("mav_clip_in", h_clip_relations.INCREASE_IF_LEVEL, MFD_LEVEL)
    local cam_fov = math.deg(MAV_CAM.fov)
    for k, v in ipairs({ { 2.5, 2.0, 3.0 }, { 5.0, 4.5, 5.5 }, { 6.0, 5.5, 6.5 } }) do
        local s = cam_fov / v[1]
        mfd_group("mav_cam_g" .. k, "mav_vid", { "MAV_FOV", "MAV_CAM_X", "MAV_CAM_Y" },
                  { vis(0, v[2], v[3]), { "move_left_right_using_parameter", 1, 1.0 }, { "move_up_down_using_parameter", 2, 1.0 } })
        local e = CreateElement "ceTexPoly"
        e.name = "mav_cam_img" .. k
        local h = VH * s
        e.vertices = { { -h, h }, { h, h }, { h, -h }, { -h, -h } }
        e.indices = { 0, 1, 2, 0, 2, 3 }
        e.tex_coords = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } }
        e.material = "render_target_1"
        e.additive_alpha = true
        e.init_pos = { 0, 0, 0 }
        e.h_clip_relation = h_clip_relations.COMPARE
        e.level = MFD_LEVEL + 1
        e.collimated = false
        e.isvisible = true
        e.parent_element = "mav_cam_g" .. k
        Add(e)
    end
    clip("mav_clip_out", h_clip_relations.DECREASE_IF_LEVEL, MFD_LEVEL + 1)
end
-- synthesised video (always drawn for now: it shows if the camera texture stays empty)
do
mfd_group("mav_vid", nil, { "MAV_READY" }, { vis(0, 0.5, 1.5) })
for i = 1, N do
    for j = 1, N do
        local x = -VH + (j - 0.5) / N * 2 * VH
        local y = VH - (i - 0.5) / N * 2 * VH
        mfd_dot(string.format("mav_px%02d_%02d", i, j), x, y, 2 * VH / N * 2.0, 2 * VH / N * 2.0, string.format("MAVV_%02d_%02d", i, j), "mav_vid")
    end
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
