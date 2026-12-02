-- Right digital display indicator (Fig. 1-3 item 9): horizontal situation (HSI) format.
-- Compass rose turning with heading, lubber line, aircraft symbol, bearing pointer to the
-- INS "HOME" point (the spawn position), heading, distance, TAS and ground speed.
-- Engine data lives in the dedicated digital windows (Fig. 1-3 items 11-17), not here.
dofile(LockOn_Options.script_path .. "MFD/common.lua")

mfd_background("hsi_bg")

local CY = 0.0
local R = 0.66
mfd_group("hsi_center", nil, nil, nil, { 0, CY, 0 })
mfd_group("hsi_card", "hsi_center", { "MFD_HDG_ROT" }, { { "rotate_using_parameter", 0, 1.0 } })
local ticks = {}
for k = 0, 71 do
    local a = math.rad(k * 5)
    local r0 = (k % 6 == 0) and R - 0.10 or R - 0.05
    ticks[#ticks + 1] = { r0 * math.sin(a), r0 * math.cos(a) }
    ticks[#ticks + 1] = { R * math.sin(a), R * math.cos(a) }
end
mfd_lines("hsi_ticks", ticks, "MFD_WHITE", "hsi_card")
local labels = { "N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33" }
for k, lbl in ipairs(labels) do
    local a = math.rad((k - 1) * 30)
    mfd_text("hsi_lbl_" .. k, lbl, nil, { (R - 0.20) * math.sin(a), (R - 0.20) * math.cos(a) }, "CenterCenter", 0.055, "hsi_card")
end

-- bearing pointer to HOME (relative bearing in radians)
mfd_group("hsi_brg", "hsi_center", { "MFD_HOME_BRG" }, { { "rotate_using_parameter", 0, -1.0 } })
mfd_lines("hsi_brg_ptr", { { 0, R - 0.12 }, { 0, -(R - 0.12) }, { 0, R - 0.12 }, { -0.06, R - 0.22 }, { 0, R - 0.12 }, { 0.06, R - 0.22 } },
          "MFD_YELLOW", "hsi_brg", nil, nil, nil, 0.018)

-- fixed lubber line and aircraft symbol
mfd_lines("hsi_lubber", { { 0, CY + R + 0.02 }, { 0, CY + R + 0.12 } }, "MFD_WHITE", nil, nil, nil, nil, 0.025)
mfd_lines("hsi_ac", { { 0, CY + 0.12 }, { 0, CY - 0.14 }, { -0.12, CY + 0.02 }, { 0.12, CY + 0.02 },
                      { -0.05, CY - 0.12 }, { 0.05, CY - 0.12 } }, "MFD_WHITE", nil, nil, nil, nil, 0.02)

-- data blocks
mfd_fill("hsi_hdg_bg", { { -0.17, 0.99 }, { 0.17, 0.99 }, { 0.17, 0.86 }, { -0.17, 0.86 } }, "MFD_BG")
mfd_text("hsi_hdg", "%03.0f", "HUD_HDG", { 0, 0.925 }, "CenterCenter", 0.065)
mfd_text("hsi_wp", "HOME", nil, { -0.78, 0.90 }, "CenterCenter", 0.05)
mfd_text("hsi_dist", "%5.1f NM", "MFD_HOME_DIST", { -0.72, 0.80 }, "CenterCenter", 0.05)
mfd_text("hsi_tas", "TAS %3.0f", "MFD_TAS", { -0.72, -0.88 }, "CenterCenter", 0.05)
mfd_text("hsi_gs", "GS %3.0f", "MFD_GS", { 0.72, -0.88 }, "CenterCenter", 0.05)
mfd_text("hsi_mode", "INS", nil, { 0.80, 0.90 }, "CenterCenter", 0.05)
