-- HSD - horizontal situation display (NTM 1F-20A-1 p 1-59, fig 1-35): compass rose turning with heading, lubber
-- line, aircraft symbol, INS waypoint bearing pointer and direct steering arrow, waypoint symbol positioned to
-- the selected range scale (centre to the inner edge of the rose), heading marker, time / range / bearing to
-- the waypoint, ground speed and TAS. Waypoints = the mission route (Systems/ddi.lua); with no route the
-- INS present-position "HOME" point (spawn) is used.
-- PB-2 HDG heading marker (to own heading here: no scratchpad/DEP), PB-11/12 range scale (ESTIMATE: the
-- manual gives no HSD range PB), PB-14 WPT step, PB-18 IDX. TACAN / ADF steering are not simulated
-- (no beacon data in the cockpit environment), their labels are shown unlit.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_hsd", DDI_PAGE.HSD)

local R = 0.66
local RI = R - 0.10                                     -- inner edge of the rose = selected range
mfd_group("hsd_card", nil, { "MFD_HDG_ROT" }, { { "rotate_using_parameter", 0, 1.0 } })
local ticks = {}
for k = 0, 71 do
    local a = math.rad(k * 5)
    local r0 = (k % 6 == 0) and R - 0.10 or (k % 2 == 0 and R - 0.06 or R - 0.04)
    ticks[#ticks + 1] = { r0 * math.sin(a), r0 * math.cos(a) }
    ticks[#ticks + 1] = { R * math.sin(a), R * math.cos(a) }
end
mfd_lines("hsd_ticks", ticks, "MFD_GREEN", "hsd_card", nil, nil, nil, 0.010)
local labels = { "N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33" }
for k, lbl in ipairs(labels) do
    local a = math.rad((k - 1) * 30)
    mfd_text("hsd_lbl_" .. k, lbl, nil, { (R - 0.17) * math.sin(a), (R - 0.17) * math.cos(a) }, "CenterCenter", 0.052, "hsd_card")
end
-- heading marker (on the rose, rotates with the card)
mfd_group("hsd_hm", "hsd_card", { "HSD_HM_ROT", "HSD_HM_V" }, { { "rotate_using_parameter", 0, -1.0 }, { "parameter_in_range", 1, 0.5, 1.5 } })
mfd_lines("hsd_hm_l", { { -0.035, R + 0.005 }, { -0.035, R + 0.05 }, { 0.035, R + 0.005 }, { 0.035, R + 0.05 }, { -0.035, R + 0.05 }, { 0.035, R + 0.05 } },
          "MFD_GREEN", "hsd_hm", nil, nil, nil, 0.010)

-- waypoint bearing pointer (tail and head) and direct steering arrow
mfd_group("hsd_brg", nil, { "HSD_WP_BRG", "HSD_WP_V" }, { { "rotate_using_parameter", 0, -1.0 }, { "parameter_in_range", 1, 0.5, 1.5 } })
mfd_lines("hsd_brg_head", { { 0, R - 0.11 }, { -0.045, R - 0.20 }, { 0, R - 0.11 }, { 0.045, R - 0.20 }, { 0, R - 0.11 }, { 0, R - 0.26 } },
          "MFD_WHITE", "hsd_brg", nil, nil, nil, 0.016)
mfd_lines("hsd_brg_tail", { { 0, -(R - 0.11) }, { 0, -(R - 0.24) } }, "MFD_WHITE", "hsd_brg", nil, nil, nil, 0.016)
mfd_lines("hsd_steer", { { 0, -0.30 }, { 0, 0.30 }, { 0, 0.30 }, { -0.05, 0.22 }, { 0, 0.30 }, { 0.05, 0.22 } }, "MFD_GREEN", "hsd_brg", nil, nil, nil, 0.010)
-- waypoint symbol at its position (range-scaled, shown inside the rose only)
mfd_group("hsd_wp", nil, { "HSD_WP_X", "HSD_WP_Y", "HSD_WP_IN" },
          { { "move_left_right_using_parameter", 0, RI }, { "move_up_down_using_parameter", 1, RI }, { "parameter_in_range", 2, 0.5, 1.5 } })
mfd_circle("hsd_wp_c", 0.028, 16, "MFD_GREEN", "hsd_wp")
mfd_text("hsd_wp_n", "%1.0f", "HSD_WP_N", { 0.045, 0.04 }, "LeftCenter", 0.042, "hsd_wp")

-- fixed lubber line and aircraft symbol
mfd_lines("hsd_lubber", { { 0, R + 0.02 }, { 0, R + 0.10 } }, "MFD_WHITE", nil, nil, nil, nil, 0.022)
mfd_lines("hsd_ac", { { 0, 0.10 }, { 0, -0.12 }, { -0.10, 0.02 }, { 0.10, 0.02 }, { -0.045, -0.10 }, { 0.045, -0.10 } }, "MFD_WHITE", nil, nil, nil, nil, 0.018)

-- data blocks: heading top centre; waypoint number / bearing / range / time to go upper left
mfd_fill("hsd_hdg_bg", { { -0.13, 0.86 }, { 0.13, 0.86 }, { 0.13, 0.76 }, { -0.13, 0.76 } }, "MFD_BG")
mfd_lines("hsd_hdg_box", { { -0.13, 0.86 }, { 0.13, 0.86 }, { 0.13, 0.86 }, { 0.13, 0.76 }, { 0.13, 0.76 }, { -0.13, 0.76 }, { -0.13, 0.76 }, { -0.13, 0.86 } },
          "MFD_GREEN", nil, nil, nil, nil, 0.008)
mfd_text("hsd_hdg", "%03.0f", "HUD_HDG", { 0, 0.81 }, "CenterCenter", 0.058)
mfd_group("hsd_wpd", nil, { "HSD_WP_V" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("hsd_wp_lbl", "WYPT %1.0f", "HSD_WP_N", { -0.88, 0.86 }, "LeftCenter", 0.042, "hsd_wpd")
mfd_text("hsd_wp_brg", "%03.0f", "HSD_WP_MAGB", { -0.88, 0.79 }, "LeftCenter", 0.042, "hsd_wpd")
mfd_text("hsd_wp_dist", "%5.1f", "MFD_HOME_DIST", { -0.62, 0.79 }, "RightCenter", 0.042, "hsd_wpd")
mfd_text("hsd_wp_ttg_m", "%2.0f:", "HSD_WP_TTG_M", { -0.80, 0.72 }, "RightCenter", 0.042, "hsd_wpd")
mfd_text("hsd_wp_ttg_s", "%02.0f", "HSD_WP_TTG_S", { -0.80, 0.72 }, "LeftCenter", 0.042, "hsd_wpd")
mfd_group("hsd_home_g", nil, { "HSD_HOME" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("hsd_home", "HOME", nil, { -0.88, 0.86 }, "LeftCenter", 0.042, "hsd_home_g")
-- range scale (lower right of the rose), ground speed / TAS bottom
mfd_text("hsd_rng", "%3.0f", "HSD_RNG", { 0.62, -0.62 }, "CenterCenter", 0.046)
mfd_text("hsd_tas", "TAS %3.0f", "MFD_TAS", { -0.86, -0.78 }, "LeftCenter", 0.046)
mfd_text("hsd_gs", "GS %3.0f", "MFD_GS", { 0.86, -0.78 }, "RightCenter", 0.046)

-- pushbutton legends
mfd_pb("hsd_pb2", 2, "HDG")
mfd_pb("hsd_pb4", 4, "ADF")
mfd_pb("hsd_pb5", 5, "TCN")
mfd_pb("hsd_pb11", 11, "^")
mfd_pb("hsd_pb12", 12, "v")
mfd_pb("hsd_pb14", 14, "WPT")
mfd_pb("hsd_pb16", 16, "TCN")
mfd_pb("hsd_pb17", 17, "IFF")
mfd_idx("hsd_idx")
mfd_pb("hsd_pb20", 20, "U1")
