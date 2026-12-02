-- Left digital display indicator (Fig. 1-3 item 4): AN/APG-67 radar, B-scope format.
-- Driven by RADAR/apg67_ctl.lua. Azimuth +/-60 deg across, range 0..scale up the screen.
dofile(LockOn_Options.script_path .. "MFD/common.lua")

mfd_background("rdr_bg")

local X0, X1, Y0, Y1 = -0.78, 0.78, -0.70, 0.74
local SX, SY = X1, (Y1 - Y0)                          -- param -> screen scale
local function vis(param) return { "parameter_in_range", param, 0.5, 1.5 } end

-- ---------------------------------------------------------------- static frame
mfd_lines("rdr_frame", { { X0, Y0 }, { X1, Y0 }, { X1, Y0 }, { X1, Y1 }, { X1, Y1 }, { X0, Y1 }, { X0, Y1 }, { X0, Y0 } }, "MFD_GREEN")
local grid = {}
for i = 1, 3 do
    local y = Y0 + (Y1 - Y0) * i / 4
    for xx = X0, X1 - 0.05, 0.10 do grid[#grid + 1] = { xx, y }; grid[#grid + 1] = { xx + 0.04, y } end
end
for _, a in ipairs({ -30, 0, 30 }) do
    local x = a / 60 * X1
    for yy = Y0, Y1 - 0.05, 0.10 do grid[#grid + 1] = { x, yy }; grid[#grid + 1] = { x, yy + 0.04 } end
end
mfd_lines("rdr_grid", grid, "MFD_GREEN", nil, nil, nil, nil, 0.006)
local az = {}
for a = -60, 60, 10 do
    local x = a / 60 * X1
    az[#az + 1] = { x, Y0 - 0.02 }; az[#az + 1] = { x, Y0 - ((a % 30 == 0) and 0.07 or 0.045) }
end
mfd_lines("rdr_az_ticks", az, "MFD_GREEN")

-- ---------------------------------------------------------------- radar artificial horizon
mfd_group("rdr_hz_roll", nil, { "MFD_ROLL" }, { { "rotate_using_parameter", 0, 1.0 } })
mfd_group("rdr_hz_pitch", "rdr_hz_roll", { "MFD_PITCH" }, { { "move_up_down_using_parameter", 0, 1.0 } })
mfd_lines("rdr_horizon", { { -0.62, 0 }, { -0.18, 0 }, { 0.18, 0 }, { 0.62, 0 }, { -0.62, 0 }, { -0.62, -0.05 }, { 0.62, 0 }, { 0.62, -0.05 } },
          "MFD_GREEN", "rdr_hz_pitch")

-- ---------------------------------------------------------------- antenna azimuth caret (bottom)
mfd_group("rdr_scan", nil, { "RDR_SCAN_X", "RDR_MODE" },
          { { "move_left_right_using_parameter", 0, SX }, { "parameter_in_range", 1, 1.5, 9 } })
mfd_lines("rdr_scan_caret", { { 0, Y0 - 0.09 }, { -0.03, Y0 - 0.14 }, { 0, Y0 - 0.09 }, { 0.03, Y0 - 0.14 } }, "MFD_GREEN", "rdr_scan")

-- ---------------------------------------------------------------- contacts (up to 15; TWS trend lines)
for i = 1, 15 do
    local k = string.format("RDR_C%02d_", i)
    local g = "rdr_c" .. i
    mfd_group(g, nil, { k .. "X", k .. "Y", k .. "V" },
              { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2) })
    mfd_group(g .. "_org", g, nil, nil, { 0, Y0, 0 })
    mfd_fill(g .. "_sq", { { -0.025, -0.025 }, { 0.025, -0.025 }, { 0.025, 0.025 }, { -0.025, 0.025 } }, "MFD_GREEN", g .. "_org")
    mfd_group(g .. "_trend", g .. "_org", { k .. "TREND", k .. "TV" }, { { "rotate_using_parameter", 0, 1.0 }, vis(1) })
    mfd_lines(g .. "_trend_l", { { 0, 0.025 }, { 0, 0.11 } }, "MFD_GREEN", g .. "_trend")
end

-- ---------------------------------------------------------------- locked target (STT): box around the contact
mfd_group("rdr_stt", nil, { "RDR_STT_X", "RDR_STT_Y", "RDR_STT_V" },
          { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, vis(2) })
mfd_group("rdr_stt_org", "rdr_stt", nil, nil, { 0, Y0, 0 })
mfd_lines("rdr_stt_box", { { -0.05, -0.05 }, { 0.05, -0.05 }, { 0.05, -0.05 }, { 0.05, 0.05 }, { 0.05, 0.05 }, { -0.05, 0.05 },
                           { -0.05, 0.05 }, { -0.05, -0.05 } }, "MFD_YELLOW", "rdr_stt_org", nil, nil, nil, 0.012)

-- ---------------------------------------------------------------- acquisition cursor (two bars), hidden in STT/ACM
mfd_group("rdr_tdc", nil, { "RDR_TDC_X", "RDR_TDC_Y", "RDR_MODE" },
          { { "move_left_right_using_parameter", 0, SX }, { "move_up_down_using_parameter", 1, SY }, { "parameter_in_range", 2, 1.5, 4.5 } })
mfd_group("rdr_tdc_org", "rdr_tdc", nil, nil, { 0, Y0, 0 })
mfd_lines("rdr_tdc_bars", { { -0.04, -0.05 }, { -0.04, 0.05 }, { 0.04, -0.05 }, { 0.04, 0.05 } }, "MFD_WHITE", "rdr_tdc_org", nil, nil, nil, 0.014)

-- ---------------------------------------------------------------- legends
mfd_text("rdr_range", "%2.0f", "RDR_RANGE", { 0.90, 0.25 }, "CenterCenter", 0.06)
mfd_text("rdr_range_up", "^", nil, { 0.90, 0.40 }, "CenterCenter", 0.06)
mfd_text("rdr_range_dn", "v", nil, { 0.90, 0.10 }, "CenterCenter", 0.06)
mfd_text("rdr_bars", "4B", nil, { -0.90, 0.40 }, "CenterCenter", 0.05)
mfd_text("rdr_azlim", "A6", nil, { -0.90, 0.20 }, "CenterCenter", 0.05)
-- mode legend: one text per mode, shown by RDR_MODE value
local MODES = { { 0, "OFF" }, { 1, "WARM" }, { 2, "RWS" }, { 3, "VS" }, { 4, "TWS" }, { 5, "STT" }, { 6, "ACM HUD" }, { 7, "ACM VA" }, { 8, "ACM BST" } }
for _, m in ipairs(MODES) do
    if FONT_OK ~= false then
        mfd_group("rdr_mode_g" .. m[1], nil, { "RDR_MODE" }, { { "parameter_in_range", 0, m[1] - 0.5, m[1] + 0.5 } })
        mfd_text("rdr_mode_" .. m[1], m[2], nil, { -0.55, 0.86 }, "CenterCenter", 0.06, "rdr_mode_g" .. m[1])
    end
end
mfd_group("rdr_warm_g", nil, { "RDR_MODE" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("rdr_warm", "WARM %2.0f S", "RDR_WARM", { 0.0, 0.15 }, "CenterCenter", 0.07, "rdr_warm_g")
mfd_group("rdr_off_g", nil, { "RDR_MODE" }, { { "parameter_in_range", 0, -0.5, 0.5 } })
mfd_text("rdr_off", "RDR OFF", nil, { 0.0, 0.15 }, "CenterCenter", 0.08, "rdr_off_g")

-- locked-target data block (top right): range, closure, aspect, altitude, heading
mfd_group("rdr_stt_data", nil, { "RDR_STT_V" }, { vis(0) })
mfd_text("rdr_stt_rng", "R %4.1f", "RDR_STT_RNG", { 0.45, 0.86 }, "CenterCenter", 0.05, "rdr_stt_data")
mfd_text("rdr_stt_vc", "VC %4.0f", "RDR_STT_VC", { 0.45, 0.78 }, "CenterCenter", 0.05, "rdr_stt_data")
mfd_text("rdr_stt_asp", "A %3.0f", "RDR_STT_ASP", { -0.10, -0.88 }, "CenterCenter", 0.05, "rdr_stt_data")
mfd_text("rdr_stt_alt", "ALT %4.1f", "RDR_STT_ALT", { 0.45, -0.88 }, "CenterCenter", 0.05, "rdr_stt_data")
mfd_text("rdr_stt_hdg", "H %03.0f", "RDR_STT_HDG", { -0.62, -0.88 }, "CenterCenter", 0.05, "rdr_stt_data")
