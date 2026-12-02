-- BIT display - inflight (NTM 1F-20A-1 fig 1-34, p 1-57): continuous BIT status to the right of each system label:
-- (blank) go, NO RSPNS unpowered / not responding, NO GO failed, DEGD partial failure; radar: digit 1-4 =
-- antenna / processor / computer / transmitter. Status from Systems/ddi.lua (power buses, EFM failures).
-- Initiated (maintenance) BIT is ground-only and takes up to 12 min: not simulated.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_bit", DDI_PAGE.BIT)
-- { label, param, x, y }   left and right columns as in the figure
BIT_ROWS = {
    { "CNIIU", "BIT_CNIIU", -0.64, 0.55 },
    { "ACP", "BIT_ACP", -0.64, 0.42 },
    { "CL", "BIT_CL", -0.64, 0.29 },
    { "IFF", "BIT_IFF", -0.64, 0.16 },
    { "TCN", "BIT_TCN", -0.64, 0.03 },
    { "LWT", "BIT_LWT", -0.64, -0.10 },
    { "LOB", "BIT_LOB", -0.64, -0.23 },
    { "LIB", "BIT_LIB", -0.64, -0.36 },
    { "INS", "BIT_INS", 0.02, 0.55 },
    { "RDR", "BIT_RDR", 0.02, 0.42 },
    { "MC", "BIT_MC", 0.02, 0.29 },
    { "DADU", "BIT_DADU", 0.02, 0.16 },
    { "DP", "BIT_DP", 0.02, 0.03 },
    { "RWT", "BIT_RWT", 0.02, -0.10 },
    { "ROB", "BIT_ROB", 0.02, -0.23 },
    { "RIB", "BIT_RIB", 0.02, -0.36 },
}
local ST = { { 1, "NO RSPNS" }, { 2, "NO GO" }, { 3, "DEGD" } }
for i, r in ipairs(BIT_ROWS) do
    mfd_text("bit_l" .. i, r[1], nil, { r[3], r[4] }, "LeftCenter", 0.046)
    for _, s in ipairs(ST) do
        local g = "bit_s" .. i .. "_" .. s[1]
        mfd_group(g, nil, { r[2] }, { { "parameter_in_range", 0, s[1] - 0.5, s[1] + 0.5 } })
        mfd_text(g .. "_t", s[2], nil, { r[3] + 0.26, r[4] }, "LeftCenter", 0.046, g)
    end
end
-- radar failed-unit digit
mfd_group("bit_rdr_u", nil, { "BIT_RDR_UNIT" }, { { "parameter_in_range", 0, 0.5, 4.5 } })
mfd_text("bit_rdr_u_t", "%1.0f", "BIT_RDR_UNIT", { 0.50, 0.42 }, "LeftCenter", 0.046, "bit_rdr_u")
mfd_text("bit_mux_x", "MUX X", nil, { -0.64, -0.52 }, "LeftCenter", 0.046)
mfd_text("bit_mux_y", "MUX Y", nil, { -0.64, -0.64 }, "LeftCenter", 0.046)
-- initiated BIT legends (ground only)
for n, t in pairs({ [2] = "TCN", [3] = "INS", [4] = "RDR", [5] = "CNIU", [6] = "SYS", [11] = "MC", [12] = "DP", [13] = "WPN", [14] = "MUX" }) do
    mfd_pb("bit_pb" .. n, n, t, nil, 0.044)
end
mfd_idx("bit_idx")
