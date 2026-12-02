-- Index display (NTM 1F-20A-1 fig 1-32, p 1-56): display selection. PB-18 IDX on any other display returns here;
-- scratchpad entries are erased when IDX is selected. Implemented selections: HSI (HSD), STRS, RDR, BIT, INS.
-- HUD repeater, CNI power, IFF, COM, WPT entry, TCN and UHF-1 displays are listed but not simulated (no DEP /
-- CNI model in this module): their legends are drawn as on the real display.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_idx", DDI_PAGE.IDX)
local LBL = { [2] = "HUD", [3] = "HSI", [4] = "STRS", [5] = "RDR", [7] = "BIT", [8] = "CNI PWR", [11] = "INS",
              [12] = "IFF", [13] = "COM", [14] = "WPT", [16] = "TCN", [17] = "IFF", [20] = "U1" }
for n, t in pairs(LBL) do mfd_pb("idx_pb" .. n, n, t, nil, 0.052) end
-- scratchpad (top centre, blank) and the system time
mfd_lines("idx_sp", { { -0.30, 0.74 }, { 0.30, 0.74 } }, "MFD_DIM", nil, nil, nil, nil, 0.008)
mfd_text("idx_time_h", "%02.0f:", "PNL_CLOCK_H", { -0.125, -0.62 }, "CenterCenter", 0.055)
mfd_text("idx_time_m", "%02.0f:", "PNL_CLOCK_M", { 0.0, -0.62 }, "CenterCenter", 0.055)
mfd_text("idx_time_s", "%02.0f", "PNL_CLOCK_S", { 0.115, -0.62 }, "CenterCenter", 0.055)
-- BIT fault advisory (IDX boxed on the other displays)
mfd_group("idx_flt", nil, { "BIT_FAULT" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("idx_flt_t", "BIT", nil, { -0.62, 0.31 }, "LeftCenter", 0.052, "idx_flt")
mfd_pb_box("idx_flt_box", 7, 3, "idx_flt")
