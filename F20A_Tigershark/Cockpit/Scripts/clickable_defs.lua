-- Clickable element constructors (same table layout ED's own modules use). Self-contained so the mod does not
-- depend on any other module's Cockpit/Scripts folder. class_type is provided by the engine.
cursor_mode = { CUMODE_CLICKABLE = 0, CUMODE_CLICKABLE_AND_CAMERA = 1, CUMODE_CAMERA = 2 }
anim_speed_default = 16

-- push button: arg goes to arg_val while pressed, back to 0 on release
function default_button(hint_, device_, command_, arg_, arg_val_, arg_lim_, sound_)
    local arg_val = arg_val_ or 1
    local arg_lim = arg_lim_ or { 0, 1 }
    return {
        class = { class_type.BTN },
        hint = hint_,
        device = device_,
        action = { command_ },
        stop_action = { command_ },
        arg = { arg_ },
        arg_value = { arg_val },
        arg_lim = { arg_lim },
        use_release_message = { true },
        sound = sound_ and { { sound_ }, { sound_ } } or nil
    }
end

function default_2_position_tumb(hint_, device_, command_, arg_, sound_, animation_speed_)
    local speed = animation_speed_ or anim_speed_default
    return {
        class = { class_type.TUMB, class_type.TUMB },
        hint = hint_,
        device = device_,
        action = { command_, command_ },
        arg = { arg_, arg_ },
        arg_value = { 1, -1 },
        arg_lim = { { 0, 1 }, { 0, 1 } },
        updatable = true,
        use_OBB = true,
        animated = { true, true },
        animation_speed = { speed, speed },
        sound = sound_ and { { sound_, sound_ } } or nil
    }
end

function default_3_position_tumb(hint_, device_, command_, arg_, cycled_, inversed_, sound_, animation_speed_)
    local speed = animation_speed_ or anim_speed_default
    local val = inversed_ and -1 or 1
    return {
        class = { class_type.TUMB, class_type.TUMB },
        hint = hint_,
        device = device_,
        action = { command_, command_ },
        arg = { arg_, arg_ },
        arg_value = { val, -val },
        arg_lim = { { -1, 1 }, { -1, 1 } },
        updatable = true,
        use_OBB = true,
        cycle = cycled_ or false,
        animated = { true, true },
        animation_speed = { speed, speed },
        sound = sound_ and { { sound_, sound_ } } or nil
    }
end

-- rotary axis with no end stops
function default_axis(hint_, device_, command_, arg_, default_, gain_, updatable_, relative_)
    return {
        class = { class_type.LEV },
        hint = hint_,
        device = device_,
        action = { command_ },
        arg = { arg_ },
        arg_value = { default_ or 1 },
        arg_lim = { { 0, 1 } },
        updatable = updatable_ or false,
        use_OBB = true,
        gain = { gain_ or 0.1 },
        relative = { relative_ or false }
    }
end

-- axis with end stops (knobs)
function default_axis_limited(hint_, device_, command_, arg_, default_, gain_, updatable_, relative_, arg_lim_)
    return {
        class = { class_type.LEV },
        hint = hint_,
        device = device_,
        action = { command_ },
        arg = { arg_ },
        arg_value = { default_ or 0 },
        arg_lim = { arg_lim_ or { 0, 1 } },
        updatable = updatable_ or false,
        use_OBB = false,
        gain = { gain_ or 0.1 },
        relative = { relative_ or false },
        cycle = false
    }
end
