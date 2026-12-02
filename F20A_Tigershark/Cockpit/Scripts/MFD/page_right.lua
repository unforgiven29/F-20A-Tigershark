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

-- ================================================================ STORES display (NTM 1F-20A-1 fig 1-61)
-- Replaces the HSI whenever an A/A or A/G master mode is selected (WPN_MASTER > 0).
-- Planform with the seven stations, gun rounds remaining, master arm state, selected station boxed.
mfd_group("sms", nil, { "WPN_MASTER" }, { { "parameter_in_range", 0, 0.5, 2.5 } })
mfd_fill("sms_bg", { { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }, "MFD_BG", "sms")
-- aircraft planform outline (fuselage centre section + wings), as drawn in fig 1-61
mfd_lines("sms_planform", { { -0.12, 0.30 }, { 0.12, 0.30 }, { -0.12, 0.30 }, { -0.12, 0.22 }, { 0.12, 0.30 }, { 0.12, 0.22 },
                            { -0.12, 0.22 }, { -0.62, -0.13 }, { 0.12, 0.22 }, { 0.62, -0.13 } }, "MFD_GREEN", "sms")
mfd_text("sms_gun", "GUN", nil, { 0, 0.45 }, "CenterCenter", 0.055, "sms")
mfd_text("sms_gun_l", "%3.0f", "WPN_GUN_L", { -0.22, 0.45 }, "CenterCenter", 0.055, "sms")
mfd_text("sms_gun_r", "%3.0f", "WPN_GUN_R", { 0.22, 0.45 }, "CenterCenter", 0.055, "sms")
mfd_group("sms_arm_g", "sms", { "WPN_ARM" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("sms_arm", "ARM", nil, { 0, -0.12 }, "CenterCenter", 0.075, "sms_arm_g")
mfd_group("sms_safe_g", "sms", { "WPN_ARM" }, { { "parameter_in_range", 0, -0.5, 0.5 } })
mfd_text("sms_safe", "SAFE", nil, { 0, -0.12 }, "CenterCenter", 0.075, "sms_safe_g")
-- station label positions (1 L tip ... 7 R tip)
local ST = { { -0.68, -0.26 }, { -0.47, -0.10 }, { -0.29, 0.02 }, { 0.0, 0.13 }, { 0.29, 0.02 }, { 0.47, -0.10 }, { 0.68, -0.26 } }
-- store types (Systems/weapons.lua): 1 AIM-9, 2 AIM-7, 3 bomb, 4 rocket, 5 tank, 6 other, 7 AGM-65
local LBL = { [1] = "9", [2] = "7", [3] = "GP", [4] = "RKT", [5] = "F", [6] = "*", [7] = "MAV" }
for i, pos in ipairs(ST) do
    for t, lbl in pairs(LBL) do
        local g = string.format("sms_st%d_t%d", i, t)
        mfd_group(g, "sms", { string.format("WPN_ST%d_TYPE", i) }, { { "parameter_in_range", 0, t - 0.5, t + 0.5 } })
        if t == 1 or t == 2 then
            -- missile symbol: body with fins, AIM-7 longer
            local L = t == 1 and 0.10 or 0.13
            mfd_lines(g .. "_sym", { { pos[1], pos[2] - L }, { pos[1], pos[2] + L },
                                     { pos[1] - 0.025, pos[2] - L }, { pos[1] + 0.025, pos[2] - L },
                                     { pos[1] - 0.02, pos[2] + L - 0.04 }, { pos[1] + 0.02, pos[2] + L - 0.04 } }, "MFD_GREEN", g)
            mfd_text(g .. "_n", lbl, nil, { pos[1], pos[2] - L - 0.06 }, "CenterCenter", 0.045, g)
        else
            mfd_text(g .. "_n", lbl, nil, { pos[1], pos[2] }, "CenterCenter", 0.05, g)
        end
    end
    -- selected-station box
    local sg = string.format("sms_sel%d", i)
    mfd_group(sg, "sms", { "WPN_STATION" }, { { "parameter_in_range", 0, i - 0.5, i + 0.5 } })
    local b = 0.075
    mfd_lines(sg .. "_box", { { pos[1] - b, pos[2] - b * 1.6 }, { pos[1] + b, pos[2] - b * 1.6 }, { pos[1] + b, pos[2] - b * 1.6 }, { pos[1] + b, pos[2] + b * 1.6 },
                              { pos[1] + b, pos[2] + b * 1.6 }, { pos[1] - b, pos[2] + b * 1.6 }, { pos[1] - b, pos[2] + b * 1.6 }, { pos[1] - b, pos[2] - b * 1.6 } },
              "MFD_WHITE", sg, nil, nil, nil, 0.010)
end
-- selected weapon legend and quantities (lower area)
mfd_group("sms_aa", "sms", { "WPN_MASTER" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("sms_aa_t", "A/A", nil, { -0.70, 0.80 }, "CenterCenter", 0.055, "sms_aa")
mfd_group("sms_ag", "sms", { "WPN_MASTER" }, { { "parameter_in_range", 0, 1.5, 2.5 } })
mfd_text("sms_ag_t", "A/G", nil, { -0.70, 0.80 }, "CenterCenter", 0.055, "sms_ag")
mfd_text("sms_n9", "AIM-9 %1.0f", "WPN_N_AIM9", { -0.45, -0.55 }, "CenterCenter", 0.05, "sms")
mfd_text("sms_n7", "AIM-7 %1.0f", "WPN_N_AIM7", { 0.0, -0.55 }, "CenterCenter", 0.05, "sms")
mfd_text("sms_nag", "A/G %2.0f", "WPN_N_AG", { 0.45, -0.55 }, "CenterCenter", 0.05, "sms")
mfd_text("sms_stp", "S\nT\nP", nil, { 0.92, 0.30 }, "CenterCenter", 0.05, "sms")
mfd_text("sms_idx", "IDX", nil, { 0.0, -0.93 }, "CenterCenter", 0.052, "sms")
