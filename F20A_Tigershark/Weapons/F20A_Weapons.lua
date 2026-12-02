-- F-20A Tigershark: module-declared stores.
-- NTM 1F-20A-1 fig 1-12: the two inboard wing pylons carry 260 US gal tanks (the centreline carries
-- the standard 275 gal tank). DCS has no 260 gal tank, so one is declared here with the stock
-- F-5 275 gal tank shape (same tank family) and the fuel scaled to 260 gal at the DCS density
-- used for the core 275 gal tank (805 kg / 275 gal). Empty weight as the core 275 gal tank.
local PTB275_FUEL_KG = 805.0
local PTB275_EMPTY_KG = 104.0

declare_loadout({
    category = CAT_FUEL_TANKS,
    CLSID = "{F20A_PTB_260}",
    attribute = { wsType_Air, wsType_Free_Fall, wsType_FuelTank, WSTYPE_PLACEHOLDER },
    Picture = "PTB.png",
    displayName = _("F-20 260 gal fuel tank"),
    Weight_Empty = PTB275_EMPTY_KG,
    Weight = PTB275_EMPTY_KG + PTB275_FUEL_KG * 260.0 / 275.0,
    Cx_pil = 0.001953125,
    shape_table_data = {
        {
            name = "PTB-275",
            file = "PTB-275",
            life = 1,
            fire = { 0, 1 },
            username = "PTB-275",
            index = WSTYPE_PLACEHOLDER,
        },
    },
    Elements = { { ShapeName = "PTB-275" } },
})
