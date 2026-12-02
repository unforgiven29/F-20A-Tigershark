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
