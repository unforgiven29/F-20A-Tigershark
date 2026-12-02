-- Left DDI: every display page; each page shows only while DDI_L_PAGE selects it (Systems/ddi.lua).
DDI_SIDE = "L"
for _, pg in ipairs({ "pg_radar_aa", "pg_radar_ag", "pg_hsd", "pg_stores", "pg_index", "pg_bit", "pg_ins", "pg_mav" }) do
    dofile(LockOn_Options.script_path .. "MFD/" .. pg .. ".lua")
end
