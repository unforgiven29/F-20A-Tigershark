-- INS data display (NTM 1F-20A-1 p 1-77 / index PB-11): laser INS present position, true heading, ground track,
-- ground speed, wind direction / velocity, alignment status. Data from Systems/ddi.lua.
dofile(LockOn_Options.script_path .. "MFD/common.lua")
dofile(LockOn_Options.script_path .. "weapon_commands.lua")

mfd_background("ddi_bg")
mfd_page("pg_ins", DDI_PAGE.INS)
local Y, S = 0.62, 0.15
local rows = {
    { "POS", nil },
    { "N/S", "%3.0f*", "INS_LAT_D", "%05.2f'", "INS_LAT_M" },
    { "E/W", "%3.0f*", "INS_LON_D", "%05.2f'", "INS_LON_M" },
    { "THDG", "%03.0f", "INS_THDG" },
    { "TK", "%03.0f", "INS_TK" },
    { "GS", "%3.0f", "MFD_GS" },
    { "WIND", "%03.0f", "INS_WD", "%3.0f", "INS_WS" },
}
for i, r in ipairs(rows) do
    local y = Y - (i - 1) * S
    mfd_text("ins_l" .. i, r[1], nil, { -0.74, y }, "LeftCenter", 0.050)
    if r[2] then mfd_text("ins_v" .. i, r[2], r[3], { -0.26, y }, "LeftCenter", 0.050) end
    if r[4] then mfd_text("ins_w" .. i, r[4], r[5], { 0.18, y }, "LeftCenter", 0.050) end
end
mfd_group("ins_s", nil, { "INS_LAT_H" }, { { "parameter_in_range", 0, -1.5, -0.5 } })
mfd_text("ins_s_t", "S", nil, { -0.40, Y - S }, "LeftCenter", 0.050, "ins_s")
mfd_group("ins_n", nil, { "INS_LAT_H" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("ins_n_t", "N", nil, { -0.40, Y - S }, "LeftCenter", 0.050, "ins_n")
mfd_group("ins_w", nil, { "INS_LON_H" }, { { "parameter_in_range", 0, -1.5, -0.5 } })
mfd_text("ins_w_t", "W", nil, { -0.40, Y - 2 * S }, "LeftCenter", 0.050, "ins_w")
mfd_group("ins_e", nil, { "INS_LON_H" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
mfd_text("ins_e_t", "E", nil, { -0.40, Y - 2 * S }, "LeftCenter", 0.050, "ins_e")
mfd_text("ins_mode", "NAV", nil, { 0.0, -0.62 }, "CenterCenter", 0.060)
mfd_pb("ins_pb20", 20, "U1"); mfd_pb("ins_pb16", 16, "TCN"); mfd_pb("ins_pb17", 17, "IFF")
mfd_idx("ins_idx")
