local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local ui = exports.ui
local appearance = exports.appearance

---@param game HopOutClientState
---@param teamSpawn HopOutSharedConfigMapSpawn
---@param switchSideData HopOutSwitchTeamUserData[]
local function createPreviewPeds(game, teamSpawn, switchSideData)
    game.switchSideCenter = teamSpawn.players[1]

    local right =
        vector3(math.cos(math.rad(game.switchSideCenter.w)), math.sin(math.rad(game.switchSideCenter.w)), 0.0)

    for _, userData in pairs(switchSideData) do
        if userData.appearance then
            local playerSpawn = game.switchSideCenter.xyz
                + right * sharedConfig.switchSideOffsets[userData.index]

            local model = lib.requestModel(userData.appearance.model)
            if game.state ~= 'SWITCH_SIDES' then
                return
            end

            local ped = CreatePed(
                0,
                model,
                playerSpawn.x,
                playerSpawn.y,
                playerSpawn.z,
                game.switchSideCenter.w,
                false,
                false
            )
            appearance:setPedAppearance(ped, userData.appearance)

            FreezeEntityPosition(ped, true)
            SetBlockingOfNonTemporaryEvents(ped, true)

            GiveWeaponToPed(ped, `WEAPON_PISTOL`, 0, true, true)
            ForcePedMotionState(ped, `MOTIONSTATE_STEALTH_IDLE`, true, 1, true)

            SetModelAsNoLongerNeeded(model)
            table.insert(game.switchSidePeds, ped)
        end
    end
end

---@param game HopOutClientState
local function createPanningCamera(game)
    SetEntityVisible(cache.ped, false, false)

    game.switchSideCamera = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    PointCamAtCoord(
        game.switchSideCamera,
        game.switchSideCenter.x,
        game.switchSideCenter.y,
        game.switchSideCenter.z + 1.3
    )

    SetCamFov(game.switchSideCamera, 18.0)
    SetCamUseShallowDofMode(game.switchSideCamera, true)
    SetCamNearDof(game.switchSideCamera, 5.0)
    SetCamFarDof(game.switchSideCamera, 15.0)
    SetCamDofStrength(game.switchSideCamera, 1.0)

    SetFocusPosAndVel(
        game.switchSideCenter.x,
        game.switchSideCenter.y,
        game.switchSideCenter.z,
        0.0,
        0.0,
        0.0
    )
    RenderScriptCams(true, false, 0, false, false)
end

---@param game HopOutClientState#
---@param teamMapIndex integer
---@param switchSideData HopOutSwitchTeamUserData[]
local function setupSwitchSides(game, teamMapIndex, switchSideData)
    TriggerEvent('core:client:revive')

    DoScreenFadeOut(1)
    SetPlayerControl(cache.playerId, false, 0)

    local teamSpawn = game.map.teamSpawns[teamMapIndex]
    if teamSpawn then
        createPreviewPeds(game, teamSpawn, switchSideData)
    end

    createPanningCamera(game)

    -- Optimisation to remove now un-needed apperarance data before sending to NUI
    for _, userData in pairs(switchSideData) do
        userData.appearance = nil
    end

    ui:setSwitchSizesVisible(true)
    ui:setSwitchSidesData(switchSideData)
end

---@param switchSidesEndTime integer
---@param teamMapIndex integer
---@param switchSideData HopOutSwitchTeamUserData[]
RegisterNetEvent('hopouts:switchSides', function(switchSidesEndTime, teamMapIndex, switchSideData)
    if CurrentGame then
        CurrentGame.switchSideEndTime = switchSidesEndTime
        SwitchGameToState(CurrentGame, 'SWITCH_SIDES')
        setupSwitchSides(CurrentGame, teamMapIndex, switchSideData)
    end
end)

---@param game HopOutClientState
function HandleSwitchingSidesState(game)
    if IsScreenFadedOut() or IsScreenFadingOut() then
        DoScreenFadeIn(0)
    end

    local timeRemainingMsec = game.switchSideEndTime - GetNetworkTime()
    local elapsed = 1.0 - (timeRemainingMsec / sharedConfig.switchSidesDurationMsec)
    if elapsed > 1.0 then
        return
    end

    local addAngle = config.switchSideTotalAngle * elapsed
    local finalAngle = game.switchSideCenter.w + config.switchSideStartAngle + addAngle

    local direction = vector3(math.cos(math.rad(finalAngle)), math.sin(math.rad(finalAngle)), 0.0)
    local targetPos = game.switchSideCenter.xyz + direction * 8.0 + vector3(0.0, 0.0, 1.5)
    SetCamCoord(game.switchSideCamera, targetPos.x, targetPos.y, targetPos.z)

    SetUseHiDof()
    HideHudAndRadarThisFrame()
end

RegisterCleanupHandler('SWITCH_SIDES', function(game)
    for _, ped in pairs(game.switchSidePeds) do
        DeleteEntity(ped)
    end

    table.wipe(game.switchSidePeds)

    if game.switchSideCamera ~= 0 then
        ClearFocus()
        SetEntityVisible(cache.ped, true, true)

        RenderScriptCams(false, false, 0, false, false)
        SetCamActive(game.switchSideCamera, false)
        DestroyCam(game.switchSideCamera, true)

        game.switchSideCamera = 0
    end

    DoScreenFadeIn(0)
    SetPlayerControl(cache.playerId, true, 0)
    FreezeEntityPosition(cache.ped, false)

    RemoveWeaponFromPed(cache.ped, `WEAPON_PISTOL`)
    ui:setSwitchSizesVisible(false)

    SetPedStealthMovement(cache.ped, false, 'DEFAULT_ACTION')
    ClearPedTasksImmediately(cache.ped)
end)
