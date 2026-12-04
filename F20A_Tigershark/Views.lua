-- F-20A integration prototype view configuration.
-- CockpitLocalPoint is the pilot eye point = origin of Cockpit_F20A.edm.
ViewSettings = {
    Cockpit = {
        [1] = {
            CameraViewAngleLimits = {20.0, 140.0},
            -- pilot eye in the native model (seat S-III headrest at x 2.3, HUD at x 3.3). Y was 0.86 before the cockpit was
            -- raised 0.0643 m inside Cockpit_F20A.edm (Shapes/source/fix_hud_eye.py: HUD glass centre on the line of sight),
            -- so the cockpit itself stays where it was relative to the airframe and only the eye is 0.0643 m lower.
            CockpitLocalPoint = {2.62, 0.7957, 0.0},
            CameraAngleRestriction = {false, 90.0, 0.4},
            CameraAngleLimits = {200.0, -90.0, 90.0},
            EyePoint = {0.0, 0.0, 0.0},
            ShoulderSize = 0.25,
            Allow360rotation = false,
            limits_6DOF = {
                x = {-0.05, 0.30},
                y = {-0.30, 0.10},
                z = {-0.17, 0.17},
                roll = 90.0,
            },
        },
    },
    Chase = {
        LocalPoint = {-8.0, 3.0, -4.0},
        AnglesDefault = {-60.0, -30.0},
    },
    Arcade = {
        LocalPoint = {-20.0, 5.0, 0.0},
        AnglesDefault = {0.0, -8.0},
    },
}

SnapViews = {
    [1] = {
        [13] = {
            viewAngle = 75.0,
            hAngle = 0.0,
            vAngle = -13.0,
            x_trans = 0.0,
            y_trans = -0.01,
            z_trans = 0.0,
            rollAngle = 0.0,
        },
    },
}
