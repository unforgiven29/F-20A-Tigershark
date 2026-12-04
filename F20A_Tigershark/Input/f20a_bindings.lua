-- Shared F-20A HOTAS / weapons / radar bindings for the keyboard and joystick profiles.
-- Usage (from Input/<device>/default.lua):
--     local F20A_BIND = dofile(folder .. "../f20a_bindings.lua")
--     F20A_BIND(res, with_keys, folder, _)
-- DCS gives `folder` and the translation function `_` only to the profile file itself, not to files it
-- dofile()s, so both are passed in.

-- base-profile commands that would bypass the F-20A weapons system (native gun fire / pickle)
local NATIVE_FIRE = { [84] = true, [85] = true, [350] = true, [351] = true }

local function k(key, mods) return { { key = key, reformers = mods } } end

local function F20A_BIND(res, keys, folder, tr)
    local _ = tr or function(x) return x end
    local cockpit = folder .. "../../Cockpit/Scripts/"
    dofile(cockpit .. "devices.lua")
    dofile(cockpit .. "weapon_commands.lua")
    local kept = {}
    for _k, c in ipairs(res.keyCommands) do
        if not (NATIVE_FIRE[c.down] or NATIVE_FIRE[c.up] or NATIVE_FIRE[c.pressed]) then kept[#kept + 1] = c end
    end
    res.keyCommands = kept
    local W, R = devices.WEAPONS, devices.RADAR_CTL
    local cat_w, cat_h, cat_r = _('Weapons (F-20A)'), _('HOTAS (F-20A)'), _('Radar (APG-67)')
    local list = {
        { k('Space'), down = WPN_CMD.TRIGGER_ON, up = WPN_CMD.TRIGGER_OFF, dev = W, name = _('Trigger (guns / missile launch)'), cat = cat_h },
        { k('Space', { 'RAlt' }), down = WPN_CMD.RELEASE_ON, up = WPN_CMD.RELEASE_OFF, dev = W, name = _('Weapon Release Button (A/G)'), cat = cat_h },
        -- stick A/A weapon select switch (NTM p 1-93: three-position momentary, F/A-18-type hat): bind to a hat
        { k('1', { 'LShift' }), down = WPN_CMD.AA_GUN, dev = W, name = _('Weapon Select Hat AFT - Guns'), cat = cat_h },
        { k('2', { 'LShift' }), down = WPN_CMD.AA_SRM, dev = W, name = _('Weapon Select Hat DOWN (press) - AIM-9'), cat = cat_h },
        { k('3', { 'LShift' }), down = WPN_CMD.AA_MRM, dev = W, name = _('Weapon Select Hat FORWARD - Missile (AIM-7 / AIM-9)'), cat = cat_h },
        { nil, down = WPN_CMD.AA_SRM_LEFT, dev = W, name = _('Weapon Select Hat LEFT - AIM-9 (F/A-18 position, same as DOWN)'), cat = cat_h },
        -- stick pitch / aileron trim button (4-way hat) and YAW TRIM knob: flight-model commands, rate while held
        -- stick trim hat / YAW TRIM knob: use DCS's own "Trim: ..." bindings (iCommandPlaneTrim*, already in the base
        -- profile; adding them again would duplicate those commands and DCS rejects the whole profile)
        { k('4', { 'LShift' }), down = WPN_CMD.AG_MODE, dev = W, name = _('A/G Mode Select (step station)'), cat = cat_h },
        { k('5', { 'LShift' }), down = WPN_CMD.NAV_MODE, dev = W, name = _('NAV Master Mode'), cat = cat_h },
        { k('C', { 'LShift' }), down = WPN_CMD.CAGE_TOGGLE, dev = W, name = _('Missile Cage / Uncage (AIM-9)'), cat = cat_h },
        { k('S', { 'LShift' }), down = WPN_CMD.WPN_STEP, dev = W, name = _('Weapons Step (STP)'), cat = cat_w },
        { k('A', { 'LAlt' }), down = WPN_CMD.MASTER_ARM_TOGGLE, dev = W, name = _('Master Arm SAFE / ARM'), cat = cat_w },
        -- for a 2-position throttle / panel switch: switch ON = ARM, switch OFF = SAFE (the toggle above gets out of step
        -- with a maintained switch, because flipping it OFF sends nothing)
        { nil, down = WPN_CMD.MASTER_ARM_SET, up = WPN_CMD.MASTER_ARM_SET, dev = W, name = _('Master Arm switch (ON = ARM, OFF = SAFE)'), cat = cat_w },
        { nil, down = WPN_CMD.MASTER_ARM_SET, dev = W, name = _('Master Arm ARM'), cat = cat_w },
        { nil, down = WPN_CMD.MASTER_ARM_SET, vd = 0, dev = W, name = _('Master Arm SAFE'), cat = cat_w },
        { k('J', { 'LShift' }), down = WPN_CMD.EMER_JETTISON, dev = W, name = _('Emergency Jettison'), cat = cat_w },
        { k('Up', { 'RCtrl' }), down = WPN_CMD.SCS_FWD, dev = W, name = _('Sensor Control Switch FWD (A/A BST / A/G HUD)'), cat = cat_h },
        { k('Down', { 'RCtrl' }), down = WPN_CMD.SCS_AFT, dev = W, name = _('Sensor Control Switch AFT (A/A VACQ)'), cat = cat_h },
        { k('Left', { 'RCtrl' }), down = WPN_CMD.SCS_LEFT, dev = W, name = _('Sensor Control Switch LEFT (A/A SS / A/G left DDI)'), cat = cat_h },
        { k('Right', { 'RCtrl' }), down = WPN_CMD.SCS_RIGHT, dev = W, name = _('Sensor Control Switch RIGHT (A/A SS / A/G right DDI)'), cat = cat_h },
        { k('Enter', { 'RShift' }), down = WPN_CMD.TDC_DEPRESS, dev = W, name = _('TDC Depress (A/G designate)'), cat = cat_h },
        { k(',', { 'RShift' }), pressed = WPN_CMD.TDC_LEFT, up = WPN_CMD.TDC_STOP, dev = W, name = _('TDC Left (HUD designator)'), cat = cat_h },
        { k('/', { 'RShift' }), pressed = WPN_CMD.TDC_RIGHT, up = WPN_CMD.TDC_STOP, dev = W, name = _('TDC Right (HUD designator)'), cat = cat_h },
        { k(';', { 'RShift' }), pressed = WPN_CMD.TDC_UP, up = WPN_CMD.TDC_STOP, dev = W, name = _('TDC Up (HUD designator)'), cat = cat_h },
        { k('.', { 'RShift' }), pressed = WPN_CMD.TDC_DOWN, up = WPN_CMD.TDC_STOP, dev = W, name = _('TDC Down (HUD designator)'), cat = cat_h },
        { k('R', { 'RCtrl' }), down = WPN_CMD.CAS_RESET, dev = W, name = _('CAS Reset Paddle'), cat = cat_h },
        { k('Back', { 'LShift' }), down = RDR_CMD.UNDESIGNATE, dev = R, name = _('Undesignate (break lock / reject AUTO ACQ)'), cat = cat_h },
        { k('6', { 'LShift' }), down = RDR_CMD.AUTO_ACQ, dev = R, name = _('Sensor Control - AUTO ACQ submode'), cat = cat_h },
        { k('I', { 'LShift' }), down = RDR_CMD.POWER_CYCLE, dev = R, name = _('RDR Power OFF / STBY / OPR'), cat = cat_r },
        { k('B', { 'LShift' }), down = RDR_CMD.BARS, dev = R, name = _('Radar Bars 1 / 2 / 4 (PB-6)'), cat = cat_r },
        { k('Z', { 'LShift' }), down = RDR_CMD.AZ_SCAN, dev = R, name = _('Radar Azimuth Scan Width (PB-19)'), cat = cat_r },
        { k('P', { 'LShift' }), down = RDR_CMD.PRF, dev = R, name = _('Radar PRF LO / MED / AUTO (PB-1)'), cat = cat_r },
        { k('H', { 'LShift' }), down = RDR_CMD.HISTORY, dev = R, name = _('Radar Target History 1-4 (PB-10)'), cat = cat_r },
        { k('V', { 'LShift' }), down = RDR_CMD.VEL_REJECT, dev = R, name = _('Radar Velocity Reject 25/55/80 (PB-2)'), cat = cat_r },
        { k('N', { 'LShift' }), down = RDR_CMD.CHANNEL, dev = R, name = _('Radar Channel 1-4 (PB-5)'), cat = cat_r },
        { k('D', { 'LShift' }), down = RDR_CMD.DECLUTTER, dev = R, name = _('Radar Declutter DCL (PB-17)'), cat = cat_r },
        { k('T', { 'LShift' }), down = RDR_CMD.MODE_TWS, dev = R, name = _('Radar TWS'), cat = cat_r },
        { k('Y', { 'LShift' }), down = RDR_CMD.MODE_VS, dev = R, name = _('Radar VS'), cat = cat_r },
        { k('R', { 'LShift' }), down = RDR_CMD.MODE_RWS, dev = R, name = _('Radar RWS'), cat = cat_r },
        { k('H', { 'LCtrl', 'LShift' }), down = HUD_CMD.DCL, dev = devices.INSTRUMENTS, name = _('HUD Declutter (DEP DCL)'), cat = cat_h },
        { k('Delete'), down = CMS_CMD.CHAFF, dev = W, name = _('FLARE/CHAFF switch - Chaff program'), cat = cat_h },
        { k('Insert'), down = CMS_CMD.FLARE, dev = W, name = _('FLARE/CHAFF switch - Flare program'), cat = cat_h },
        { k('End'), down = CMS_CMD.BOTH, dev = W, name = _('FLARE/CHAFF - Chaff + flare programs'), cat = cat_h },
        { k('Home'), down = CMS_CMD.STOP, dev = W, name = _('Countermeasures - Stop program'), cat = cat_h },
        { k('Delete', { 'RCtrl' }), down = CMS_CMD.SINGLE_CHAFF, dev = W, name = _('Countermeasures - Single chaff'), cat = cat_w },
        { k('Insert', { 'RCtrl' }), down = CMS_CMD.SINGLE_FLARE, dev = W, name = _('Countermeasures - Single flare'), cat = cat_w },
        { k('Home', { 'RCtrl' }), down = CMS_CMD.PROG, dev = W, name = _('Countermeasures - Program select 1-4'), cat = cat_w },
        { k('PageUp', { 'LShift' }), pressed = RDR_CMD.ELEV_UP, up = RDR_CMD.ELEV_STOP, dev = R, name = _('Antenna Elevation Up'), cat = cat_h },
        { k('PageDown', { 'LShift' }), pressed = RDR_CMD.ELEV_DOWN, up = RDR_CMD.ELEV_STOP, dev = R, name = _('Antenna Elevation Down'), cat = cat_h },
    }
    -- TDC slew as analog axes (throttle-mounted thumb controller): HUD designator, A/A radar cursor or DDI designator
    if not keys and res.axisCommands then
        res.axisCommands[#res.axisCommands + 1] = { action = WPN_CMD.TDC_AXIS_X, cockpit_device_id = W, name = _('TDC Slew Horizontal (axis)'), category = cat_h }
        res.axisCommands[#res.axisCommands + 1] = { action = WPN_CMD.TDC_AXIS_Y, cockpit_device_id = W, name = _('TDC Slew Vertical (axis)'), category = cat_h }
    end
    -- AN/ALR-46 control panel (Heatblur F-4E ALR-46 documentation)
    local RW, cat_rwr = devices.RWR, _('RWR (ALR-46)')
    for _i, r in ipairs({ { 4760, 'POWER' }, { 4761, 'MODE OPEN / PRIORITY' }, { 4762, 'SEARCH' }, { 4765, 'LAUNCH (audio test)' },
                         { 4766, 'LOW ALT' }, { 4767, 'TGT SEP' }, { 4768, 'SYS TEST' }, { 4769, 'UNKNOWN' },
                         { 4770, 'AUDIO volume up' }, { 4771, 'AUDIO volume down' } }) do
        list[#list + 1] = { nil, down = r[1], dev = RW, name = _('RWR ') .. r[2], cat = cat_rwr }
    end
    list[#list + 1] = { nil, down = 4763, up = 4764, dev = RW, name = _('RWR HANDOFF (hold to cycle diamond)'), cat = cat_rwr }
    list[#list + 1] = { nil, down = 4820, name = _('Main generator switch MAIN / OFF / RESET'), cat = _('Electrical') }
    list[#list + 1] = { nil, down = 4821, name = _('Backup generator switch BACKUP / OFF'), cat = _('Electrical') }
    list[#list + 1] = { nil, down = 4822, name = _('Main battery switch OFF / ON / ORIDE'), cat = _('Electrical') }
    list[#list + 1] = { nil, down = 4823, name = _('Emergency hydraulic battery switch OFF / ON / ORIDE'), cat = _('Electrical') }
    list[#list + 1] = { k('F', { 'RCtrl', 'RShift' }), down = 4801, name = _('Fuel feed MANUAL - aft tank (toggle)'), cat = _('Systems') }
    for n = 1, 20 do
        list[#list + 1] = { nil, down = DDI_L_PB0 + n, dev = devices.DDI, name = _('Left DDI PB-') .. n, cat = _('DDI (F-20A)') }
        list[#list + 1] = { nil, down = DDI_R_PB0 + n, dev = devices.DDI, name = _('Right DDI PB-') .. n, cat = _('DDI (F-20A)') }
    end
    for _k, b in ipairs(list) do
        local e = { down = b.down, up = b.up, pressed = b.pressed, cockpit_device_id = b.dev,   -- nil dev = flight model command
                    value_down = b.vd or 1, value_up = 0, value_pressed = 1, name = b.name, category = b.cat }
        if keys then e.combos = b[1] end
        res.keyCommands[#res.keyCommands + 1] = e
    end
    -- DCS refuses an input profile in which two key commands are the same command: keep the first of each
    local seen, kept2 = {}, {}
    for _k, c in ipairs(res.keyCommands) do
        local h = table.concat({ tostring(c.down), tostring(c.up), tostring(c.pressed), tostring(c.cockpit_device_id),
                                 tostring(c.value_down), tostring(c.value_up), tostring(c.value_pressed) }, "|")
        if not seen[h] then seen[h] = true; kept2[#kept2 + 1] = c end
    end
    res.keyCommands = kept2
    return res
end
return F20A_BIND
