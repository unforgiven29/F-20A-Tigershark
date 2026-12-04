-- ED avSimpleElectricSystem: the power source ED's own C++ devices (avSimpleRWR in Systems/rwr_src.lua) draw from.
-- Without one, avSimpleRWR:set_power(true) stays off (dcs.log "avSimpleRWR power=false") and DCS reports no emitters.
-- The F-20A's real electrical model lives in the EFM (Systems/power.lua); this device is only switched on, like the
-- A-4E-C community mod does for its single-generator aircraft.
local dev = GetSelf()
make_default_activity(1.0)
local function on()
    pcall(function() dev:AC_Generator_1_on(true) end)
    pcall(function() dev:AC_Generator_2_on(true) end)
    pcall(function() dev:DC_Battery_on(true) end)
end
function post_initialize() on() end
local n = 0
function update() n = n + 1; if n <= 5 then on() end end
need_to_be_closed = false
