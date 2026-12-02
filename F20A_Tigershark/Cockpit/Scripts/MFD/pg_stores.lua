-- STORES display (NTM 1F-20A-1 figs 1-61, 1-62, 1-76 sheet 1, pp 1-96..1-100): weapon labels priority 1/2/3 at
-- PB-6/7/8 (boxed = selected, ready and armed; X = weapon not ready / master arm SAFE), GUN PB-10, rounds remaining
-- per gun, aircraft planform with the store label at each station, selected station box, SAFE / ARM, A/A or A/G,
-- weapons delivery program (PGM PB-11) and delivery data (WPN QTY / MD MLT / FZ INT / DR), STP PB-12, HG hot guns
-- PB-1, delivery data entry (PB-13 DATA -> PB-5 MD, PB-4 FZ, PB-3 QTY, PB-2 MLT, PB-1 INT, PB-14/15 DR +/-; the DEP
-- keyboard is not simulated), laser code (LGB), Harpoon BOL / RBL (PB-15). Driven by Systems/weapons.lua.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")
dofile(LockOn_Options.script_path .. "Systems/stores_catalog.lua")

mfd_background("ddi_bg")
mfd_page("pg_sms", DDI_PAGE.STRS)
local function vis(i, lo, hi) return { "parameter_in_range", i, lo, hi } end
local function code_text(name, param, pos, align, size, parent, prefix)
    for code = 1, N_STORE_CODES do
        local g = name .. "_c" .. code
        mfd_group(g, parent, { param }, { vis(0, code - 0.5, code + 0.5) })
        mfd_text(g .. "_t", (prefix or "") .. STORE_BY_CODE[code].label, nil, pos, align, size, g)
    end
end

-- ---- top row: priority 1/2/3 A/G weapons (PB-6/7/8), GUN (PB-10)
for k = 1, 3 do
    local n = 5 + k
    local pos, al = PB_POS(n)
    local g = "sms_pri" .. k
    mfd_group(g, nil, { "WPN_PRI" .. k }, { vis(0, 0.5, 99) })
    code_text(g, "WPN_PRI" .. k, pos, al, 0.05, g)
    -- weapon not ready (SAFE): X over the label
    mfd_group(g .. "_wnr", g, { "WPN_ARM" }, { vis(0, -0.5, 0.5) })
    mfd_lines(g .. "_x", { { pos[1] - 0.09, pos[2] - 0.035 }, { pos[1] + 0.09, pos[2] + 0.035 }, { pos[1] - 0.09, pos[2] + 0.035 }, { pos[1] + 0.09, pos[2] - 0.035 } },
              "MFD_GREEN", g .. "_wnr", nil, nil, nil, 0.008)
end
-- selection box: one per priority slot, shown when the selected code equals that slot's code (difference = 0)
for k = 1, 3 do
    local g = "sms_box" .. k
    mfd_group(g, nil, { "WPN_SELPRI", "WPN_READY" }, { vis(0, k - 0.5, k + 0.5), vis(1, 0.5, 1.5) })
    mfd_pb_box(g .. "_b", 5 + k, 4, g)
end
mfd_pb("sms_gun_lbl", 10, "GUN")
mfd_group("sms_gun_sel", nil, { "WPN_SEL" }, { vis(0, 0.5, 1.5) })
mfd_pb_box("sms_gun_box", 10, 3, "sms_gun_sel")
-- rounds remaining per gun
mfd_text("sms_gun_l", "%3.0f", "WPN_GUN_L", { -0.20, 0.70 }, "RightCenter", 0.05)
mfd_text("sms_gun_t", "GUN", nil, { 0.0, 0.70 }, "CenterCenter", 0.05)
mfd_text("sms_gun_r", "%3.0f", "WPN_GUN_R", { 0.20, 0.70 }, "LeftCenter", 0.05)
-- master mode
mfd_group("sms_aa", nil, { "WPN_MASTER" }, { vis(0, 0.5, 1.5) })
mfd_text("sms_aa_t", "A/A", nil, { -0.70, 0.70 }, "LeftCenter", 0.05, "sms_aa")
mfd_group("sms_ag", nil, { "WPN_MASTER" }, { vis(0, 1.5, 2.5) })
mfd_text("sms_ag_t", "A/G", nil, { -0.70, 0.70 }, "LeftCenter", 0.05, "sms_ag")

-- ---- planform and stations
mfd_lines("sms_planform", { { -0.10, 0.52 }, { 0.10, 0.52 }, { -0.10, 0.52 }, { -0.10, -0.10 }, { 0.10, 0.52 }, { 0.10, -0.10 },
                            { -0.10, 0.30 }, { -0.66, 0.02 }, { 0.10, 0.30 }, { 0.66, 0.02 }, { -0.66, 0.02 }, { -0.66, -0.04 },
                            { 0.66, 0.02 }, { 0.66, -0.04 }, { -0.66, -0.04 }, { -0.10, 0.10 }, { 0.66, -0.04 }, { 0.10, 0.10 } },
          "MFD_DIM", nil, nil, nil, nil, 0.008)
local ST = { { -0.72, -0.14 }, { -0.50, -0.06 }, { -0.28, 0.04 }, { 0.0, -0.20 }, { 0.28, 0.04 }, { 0.50, -0.06 }, { 0.72, -0.14 } }
for i, pos in ipairs(ST) do
    local g = "sms_st" .. i
    code_text(g, string.format("WPN_ST%d_CODE", i), pos, "CenterCenter", 0.045)
    -- quantity on multi-store racks / launchers
    mfd_group(g .. "_q", nil, { string.format("WPN_ST%d_N", i) }, { vis(0, 1.5, 99) })
    mfd_text(g .. "_qt", "%1.0f", string.format("WPN_ST%d_N", i), { pos[1], pos[2] - 0.075 }, "CenterCenter", 0.04, g .. "_q")
    local sg = "sms_sel" .. i
    mfd_group(sg, nil, { "WPN_STATION" }, { vis(0, i - 0.5, i + 0.5) })
    local bw, bh = 0.105, 0.05
    mfd_lines(sg .. "_box", { { pos[1] - bw, pos[2] - bh }, { pos[1] + bw, pos[2] - bh }, { pos[1] + bw, pos[2] - bh }, { pos[1] + bw, pos[2] + bh },
                              { pos[1] + bw, pos[2] + bh }, { pos[1] - bw, pos[2] + bh }, { pos[1] - bw, pos[2] + bh }, { pos[1] - bw, pos[2] - bh } },
              "MFD_WHITE", sg, nil, nil, nil, 0.008)
end
mfd_group("sms_arm_g", nil, { "WPN_ARM" }, { vis(0, 0.5, 1.5) })
mfd_text("sms_arm", "ARM", nil, { 0, 0.20 }, "CenterCenter", 0.06, "sms_arm_g")
mfd_group("sms_safe_g", nil, { "WPN_ARM" }, { vis(0, -0.5, 0.5) })
mfd_text("sms_safe", "SAFE", nil, { 0, 0.20 }, "CenterCenter", 0.06, "sms_safe_g")

-- ---- delivery data (A/G, selected weapon) - fig 1-62 layout
mfd_group("sms_dd", nil, { "WPN_MASTER", "WPN_CODE" }, { vis(0, 1.5, 2.5), vis(1, 0.5, 99) })
local DX, DY, DS = -0.62, -0.40, 0.085
mfd_text("sms_dd_wpn", "WPN", nil, { DX, DY }, "LeftCenter", 0.046, "sms_dd")
code_text("sms_dd_w", "WPN_CODE", { DX + 0.19, DY }, "LeftCenter", 0.046, "sms_dd")
mfd_text("sms_dd_qty", "QTY %1.0f", "WPN_P_QTY", { DX + 0.62, DY }, "LeftCenter", 0.046, "sms_dd")
mfd_text("sms_dd_md", "MD", nil, { DX, DY - DS }, "LeftCenter", 0.046, "sms_dd")
for _, m in ipairs({ { 1, "CCIP" }, { 2, "MAN" } }) do
    mfd_group("sms_dd_md" .. m[1], "sms_dd", { "WPN_P_MD" }, { vis(0, m[1] - 0.5, m[1] + 0.5) })
    mfd_text("sms_dd_md" .. m[1] .. "_t", m[2], nil, { DX + 0.19, DY - DS }, "LeftCenter", 0.046, "sms_dd_md" .. m[1])
end
mfd_text("sms_dd_mlt", "MLT %1.0f", "WPN_P_MLT", { DX + 0.62, DY - DS }, "LeftCenter", 0.046, "sms_dd")
mfd_text("sms_dd_fz", "FZ", nil, { DX, DY - 2 * DS }, "LeftCenter", 0.046, "sms_dd")
for _, f in ipairs({ { 1, "N" }, { 2, "T" }, { 3, "N/T" } }) do
    mfd_group("sms_dd_fz" .. f[1], "sms_dd", { "WPN_P_FZ" }, { vis(0, f[1] - 0.5, f[1] + 0.5) })
    mfd_text("sms_dd_fz" .. f[1] .. "_t", f[2], nil, { DX + 0.19, DY - 2 * DS }, "LeftCenter", 0.046, "sms_dd_fz" .. f[1])
end
mfd_text("sms_dd_int", "INT %3.0f", "WPN_P_INT", { DX + 0.62, DY - 2 * DS }, "LeftCenter", 0.046, "sms_dd")
mfd_group("sms_dd_dr", "sms_dd", { "WPN_P_MD" }, { vis(0, 1.5, 2.5) })
mfd_text("sms_dd_dr_t", "DR %3.0f", "WPN_P_DR", { DX, DY - 3 * DS }, "LeftCenter", 0.046, "sms_dd_dr")
-- laser code (LGB) / Harpoon launch mode
mfd_group("sms_lsr", "sms_dd", { "WPN_LGB" }, { vis(0, 0.5, 1.5) })
mfd_text("sms_lsr_t", "CODE %4.0f", "WPN_LASER_CODE", { DX + 0.62, DY - 3 * DS }, "LeftCenter", 0.046, "sms_lsr")
mfd_group("sms_hpn", nil, { "WPN_SEL" }, { vis(0, 7.5, 8.5) })
for _, m in ipairs({ { 1, "BOL" }, { 2, "RBL" } }) do
    mfd_group("sms_hpn" .. m[1], "sms_hpn", { "WPN_HPN_MODE" }, { vis(0, m[1] - 0.5, m[1] + 0.5) })
    mfd_pb("sms_hpn" .. m[1] .. "_t", 15, m[2], nil, 0.046, "sms_hpn" .. m[1])
end
-- A/A missile quantities
mfd_group("sms_aaq", nil, { "WPN_MASTER" }, { vis(0, -0.5, 1.5) })
mfd_text("sms_n9", "AIM-9 %1.0f", "WPN_N_AIM9", { -0.62, -0.42 }, "LeftCenter", 0.046, "sms_aaq")
mfd_text("sms_n7", "AIM-7 %1.0f", "WPN_N_AIM7", { -0.62, -0.51 }, "LeftCenter", 0.046, "sms_aaq")

-- ---- side pushbuttons
mfd_group("sms_norm", nil, { "WPN_ENTRY" }, { vis(0, -0.5, 0.5) })
mfd_pb("sms_pb1", 1, "HG", nil, 0.046, "sms_norm")
mfd_group("sms_hg", "sms_norm", { "WPN_HG" }, { vis(0, 0.5, 1.5) })
mfd_pb_box("sms_hg_box", 1, 2, "sms_hg")
mfd_group("sms_entry", nil, { "WPN_ENTRY" }, { vis(0, 0.5, 1.5) })
for n, t in pairs({ [1] = "INT", [2] = "MLT", [3] = "QTY", [4] = "FZ", [5] = "MD", [14] = "DR+" }) do
    mfd_pb("sms_e" .. n, n, t, nil, 0.046, "sms_entry")
end
mfd_group("sms_e15g", "sms_entry", { "WPN_SEL" }, { { "parameter_in_range", 0, -0.5, 7.5 } })
mfd_pb("sms_e15", 15, "DR-", nil, 0.046, "sms_e15g")
mfd_text("sms_pgm", "PGM %1.0f", "WPN_PGM", { 0.92, PB_POS(11)[2] }, "RightCenter", 0.046)
mfd_pb("sms_stp", 12, "STP", nil, 0.046)
mfd_group("sms_mavpb", "sms_norm", { "WPN_SEL" }, { vis(0, 5.5, 6.5) })
mfd_pb("sms_mavpb_t", 14, "MAV", nil, 0.046, "sms_mavpb")
mfd_pb("sms_data", 13, "DATA", nil, 0.046)
mfd_group("sms_data_b", nil, { "WPN_ENTRY" }, { vis(0, 0.5, 1.5) })
mfd_pb_box("sms_data_box", 13, 4, "sms_data_b")
mfd_pb("sms_pb16", 16, "TCN", nil, 0.046); mfd_pb("sms_pb17", 17, "IFF", nil, 0.046); mfd_pb("sms_pb20", 20, "U1", nil, 0.046)
mfd_idx("sms_idx")
