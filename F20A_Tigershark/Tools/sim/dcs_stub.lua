-- Minimal offline stand-in for the DCS cockpit Lua environment, used by Tools/sim tests.
-- Implements just what the F-20A cockpit devices call; it is NOT DCS.
STUB = { params = {}, actions = {}, listened = {}, launched = {}, selected = {}, jettisoned = false, t = 0 }
local Param = {}
Param.__index = Param
function Param:get() return self.v end
function Param:set(v) self.v = v end
function get_param_handle(name)
    local h = STUB.params[name]
    if not h then h = setmetatable({ v = 0, name = name }, Param); STUB.params[name] = h end
    return h
end
function dispatch_action(_, cmd, value) STUB.actions[#STUB.actions + 1] = cmd end
function make_default_activity(dt) STUB.dt = dt end
function print_message_to_user(m) print("MSG: " .. tostring(m)) end
LockOn_Options = { script_path = (STUB_SCRIPT_PATH or "./"), common_script_path = "" }
STUB.stations = {}   -- [0-based] = { count, CLSID, weapon = {level2, level3} }
local Dev = {}
Dev.__index = Dev
function Dev:listen_command(c) STUB.listened[c] = true end
function Dev:get_station_info(i)
    local s = STUB.stations[i]
    if not s then return { count = 0, CLSID = "", weapon = { level1 = 0, level2 = 0, level3 = 0, level4 = 0 } } end
    return s
end
function Dev:select_station(i) STUB.selected[#STUB.selected + 1] = i end
function Dev:launch_station(i)
    local s = STUB.stations[i]
    if s and s.count > 0 then s.count = s.count - 1; STUB.launched[#STUB.launched + 1] = i end
end
function Dev:emergency_jettison() STUB.jettisoned = true end
STUB.chaff, STUB.flare, STUB.drops = 30, 15, {}
function Dev:drop_chaff(n, d) STUB.chaff = math.max(0, STUB.chaff - n); STUB.drops[#STUB.drops + 1] = { "C", d, STUB.t } end
function Dev:drop_flare(n, d) STUB.flare = math.max(0, STUB.flare - n); STUB.drops[#STUB.drops + 1] = { "F", d, STUB.t } end
function Dev:get_chaff_count() return STUB.chaff end
function Dev:get_flare_count() return STUB.flare end
function Dev:set_power(v) STUB.radar_power = v end
function Dev:get_power() return STUB.radar_power end
function GetSelf() return setmetatable({}, Dev) end
STUB.base = nil
function get_base_data()
    if STUB.sensor then return STUB.sensor end
    if STUB.base then return STUB.base end
    STUB.base = {
        getPitch = function() return 0 end, getRoll = function() return 0 end, getHeading = function() return 0 end,
        getBarometricAltitude = function() return 3000 end, getTrueAirSpeed = function() return 200 end,
        getIndicatedAirSpeed = function() return 180 end, getMachNumber = function() return 0.6 end,
        getWOW_LeftMainLandingGear = function() return 0 end,
    }
    return STUB.base
end

-- multi-device tests: load a device script in its own environment (its SetCommand / update / globals stay
-- separate) and make it reachable through GetDevice(id). Shared: parameters, helper globals from dofile'd files.
STUB.devices = {}
function STUB_LOAD_DEVICE(id, path)
    local env = setmetatable({}, { __index = _G })
    local chunk = assert(loadfile(path))
    setfenv(chunk, env)
    chunk()
    STUB.devices[id] = env
    return env
end
function GetDevice(id)
    local env = STUB.devices[id]
    if not env then return nil end
    return { SetCommand = function(_, c, v) if env.SetCommand then env.SetCommand(c, v) end end }
end
