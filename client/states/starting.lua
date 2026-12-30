local config = require 'config.client' ---@type HopOutClientConfig

local core = exports.core
local ui = exports.ui

---@param game HopOutClientState
function HandleStartingState(game)
    DisableAllControlActions(0)
    EnableControlAction(0, 0, true) -- INPUT_NEXT_CAMERA
    EnableControlAction(0, 1, true) -- INPUT_LOOK_LR
    EnableControlAction(0, 2, true) -- INPUT_LOOK_UD

    DisableOnFootFirstPersonViewThisUpdate()

    EnsureVehicleStates(game)

    if not game.spawnReady or game.waitEndTime == 0 then
        return
    end
    local countdownTime = math.max(0, math.ceil((game.waitEndTime - GetNetworkTime()) / 1000))
    if game.previousCountdown ~= countdownTime then
        ui:setCountdownValue(countdownTime)
        game.previousCountdown = countdownTime
    end
end

---@param game HopOutClientState
local function switchToStartingState(game)
    game.spawnReady = false
    SwitchGameToState(game, 'STARTING')

    if game.isLobby then
        ui:closeMenu()
    end

    for _, playerData in pairs(game.players) do
        playerData.roundState = InitPlayerRoundState()
    end

    if game.map.isHopouts then
        SetTimecycleModifier('glasses_red')
        SetTimecycleModifierStrength(config.zoneMaxTimecycleStrength)
    end

    SetPedArmour(cache.ped, 100)

    core:TeleportToCoords(game.spawnPosition)
    if CurrentGame ~= game or game.state ~= 'STARTING' then
        return
    end

    SetGameplayCamRelativePitch(0.0, 1.0)
    SetGameplayCamRelativeHeading(0.0)

    if game.currentRound == 1 then
        -- This is a hack that R* themselves do in their scripts
        SetFollowPedCamViewMode(4)
        SetFollowPedCamViewMode(0)
    end

    ui:setCompassVisible(game.map.isHopouts == true)
    ui:setVitalsVisible(true)
    ui:setWatermarkMicVisible(true)
    ui:setHopoutsTeammatesVisible(true)
    ui:setHopoutsGameStatsVisible(true)
    if game.map.isHopouts then
        ui:setHopoutsHotbarVisible(true)
    end

    UpdateLocalPlayerHud(game)
    UpdateLocalTeamHud(game, true)

    RedrawScoreboardHud(game)
    UpdateInventoryUI(game, nil)

    ClearArea(0.0, 0.0, 0.0, 10000.0, true, false, false, false)

    if game.map.isHopouts and game.currentRound == 1 then
        ui:playAudio('hopouts-intro', 0.1, false)
    end
    if CurrentGame ~= game or game.state ~= 'STARTING' then
        return
    end
    DoScreenFadeIn(500)
    while CurrentGame == game and game.state == 'STARTING' and not IsScreenFadedIn() do
        Wait(0)
    end
    if CurrentGame ~= game or game.state ~= 'STARTING' then
        return
    end
    game.spawnReady = true
    TriggerServerEvent('hopouts:server:roundReady', game.matchId, game.currentRound)
end

RegisterCleanupHandler('STARTING', function(game)
    if game.previousCountdown ~= 0 then
        ui:setCountdownValue(0)
        game.previousCountdown = 0
    end
end)

---@param waitEndTime integer
---@param round integer
---@param teamVehicles table<string, integer[]>
RegisterNetEvent('hopouts:initRound', function(waitEndTime, round, teamVehicles, war, map)
    if CurrentGame then
        if war then
            CurrentGame.war = war
        end
        if map then
            CurrentGame.map = map
        end
        CurrentGame.waitEndTime = waitEndTime
        CurrentGame.currentRound = round

        for teamName, vehicleNetIds in pairs(teamVehicles) do
            CurrentGame.teams[teamName]?.vehicleNetIds = vehicleNetIds
        end

        switchToStartingState(CurrentGame)
    end
end)

RegisterNetEvent('hopouts:countdown', function(matchId, round, deadline)
    local game = CurrentGame
    if game and game.matchId == matchId and game.currentRound == round and game.state == 'STARTING' then
        game.waitEndTime = deadline
    end
end)
