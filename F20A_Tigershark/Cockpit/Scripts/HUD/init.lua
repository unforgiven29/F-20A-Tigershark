dofile(LockOn_Options.common_script_path .. "devices_defs.lua")
indicator_type = indicator_types.COLLIMATOR
purposes = { render_purpose.GENERAL, render_purpose.HUD_ONLY_VIEW }
init_pageID = 1
BASE = 1
page_subsets = { [BASE] = LockOn_Options.script_path .. "HUD/page.lua" }
pages = { { BASE } }
collimator_default_distance_factor = { 0.15, 0, 0 }
