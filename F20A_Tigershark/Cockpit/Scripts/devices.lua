-- F-20A cockpit device ids
local count = 0
local function counter() count = count + 1; return count end
devices = {}
devices["INSTRUMENTS"] = counter()
devices["HUD"]         = counter()
devices["RADAR"]       = counter()   -- avSimpleRadar (detection)
devices["RADAR_CTL"]   = counter()   -- APG-67 modes, lock, displays
devices["CLICK"]       = counter()   -- clickable switches / knobs / buttons
devices["WEAPONS"]     = counter()   -- avSimpleWeaponSystem: stores, guns, missiles (Systems/weapons.lua)
devices["RWR"]         = counter()   -- AN/ALR-46 RWR (Systems/alr46.lua), fed by Scripts/F20A_RadarExport.lua
devices["RADAR_AG"]    = counter()   -- APG-67 air-to-ground modes (RADAR/apg67_ag.lua)
devices["DDI"]         = counter()   -- DDI page control: index, HSD, BIT, INS, pushbutton routing (Systems/ddi.lua)
devices["MAV"]         = counter()   -- AGM-65 seeker / DDI MAV display (Systems/maverick.lua)
devices["RWR_SRC"]     = counter()   -- DCS avSimpleRWR: default RWR intercept source (Systems/rwr_src.lua); keep LAST so
                                     -- the ids above stay fixed (Scripts/F20A_RadarExport.lua uses them)
devices["ELEC_ED"]     = counter()   -- DCS avSimpleElectricSystem: powers ED's built-in devices (avSimpleRWR) - keep LAST
