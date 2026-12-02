-- Panel digital readouts (F-20A flight manual Fig. 1-3), drawn over the black windows of
-- Cockpit_F20A.edm. Plane: PNT_PNL_* connectors, FOV units = 0.40 m, centred on figure
-- pixel (607, 470); window positions below are the figure pixel positions.
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local S, CX, CY, H = 0.00088, 607, 470, 0.40
local function uv(fx, fy) return { (fx - CX) * S / H, (CY - fy) * S / H } end

local FONT = MakeFont and MakeFont({ used_DXUnicodeFontData = "font_cockpit_usa" }, { 255, 170, 40, 255 }, 50, "f20_panel_font")
local SIZE = 0.022     -- character height in FOV units (~9 mm)

local function readout(name, fx, fy, fmt, param, size)
    if not FONT then return end
    local t = CreateElement "ceStringPoly"
    t.name = name
    t.material = FONT
    t.alignment = "CenterCenter"
    local s = size or SIZE
    t.stringdefs = { s * 0.2, s * 0.15, 0, 0 }      -- x 0.2: DCS text size calibration (see MFD/common.lua)
    t.init_pos = uv(fx, fy)
    t.collimated = false
    t.use_mipfilter = true
    if param then
        t.formats = { fmt }
        t.element_params = { param }
        t.controllers = { { "text_using_parameter", 0, 0 } }
    else
        t.value = fmt
    end
    Add(t)
end

-- (11) tachometer, (12) EGT, (13) nozzle position, (16) fuel flow, (17) oil pressure
readout("pnl_rpm", 975, 412, "%3.0f", "PNL_RPM")
readout("pnl_egt", 975, 447, "%3.0f", "PNL_EGT")
readout("pnl_noz", 975, 487, "%3.0f", "PNL_NOZ")
readout("pnl_ff", 975, 512, "%5.0f", "PNL_FF")
readout("pnl_oil", 975, 549, "%3.0f", "PNL_OIL")
-- (15) fuel quantity totalizer
readout("pnl_fuel", 1010, 628, "%5.0f", "PNL_FUEL", 0.016)
-- (25) altimeter digital counter
readout("pnl_alt", 432, 560, "%05.0f", "PNL_ALT", 0.018)
-- (19) clock
readout("pnl_clk_h", 836, 548, "%02.0f:", "PNL_CLK_H", 0.016)
readout("pnl_clk_m", 855, 548, "%02.0f:", "PNL_CLK_M", 0.016)
readout("pnl_clk_s", 873, 548, "%02.0f", "PNL_CLK_S", 0.016)
-- (20) data control / alphanumeric display: mode "A", raw number "02"
readout("pnl_dcp_mode", 728, 548, "A", nil, 0.016)
readout("pnl_dcp_raw", 765, 548, "02", nil, 0.016)
