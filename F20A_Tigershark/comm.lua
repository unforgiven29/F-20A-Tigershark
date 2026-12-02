-- Default fighter radio command configuration.
local parameters = {
    fighter = true,
    radar = true,
    ECM = false,
    refueling = true,
}

return utils.verifyChunk(
    utils.loadfileIn(
        "Scripts/UI/RadioCommandDialogPanel/Config/LockOnAirplane.lua",
        getfenv()
    )
)(parameters)
