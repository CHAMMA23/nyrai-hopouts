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

-- Revive (if needed) before teleporting: teleporting a dead ped can hang, which left
-- players killed last round lying dead with no weapons. Every round starts at full
-- health with no armour, unfrozen, with the server's loadout in hand.
---@param game HopOutClientState
local function prepareRoundPed(game)
    local spawn = game.spawnPosition
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedFatallyInjured(ped) or GetEntityHealth(ped) <= 100 then
        NetworkResurrectLocalPlayer(spawn.x, spawn.y, spawn.z, spawn.w or 0.0, 0, false)
        local deadline = GetGameTimer() + 1000
        while IsEntityDead(PlayerPedId()) and GetGameTimer() < deadline do
            Wait(0)
        end
        ped = PlayerPedId()
    end
    ClearPedTasksImmediately(ped)
    ClearPedBloodDamage(ped)
    ResetPedVisibleDamage(ped)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetPedArmour(ped, 0)
    if not game.matchFrozen then
        FreezeEntityPosition(ped, false)
        SetPlayerControl(cache.playerId, true, 0)
    end

    for name, ammo in pairs(game.roundLoadout or {}) do
        local hash = joaat(name)
        if not HasPedGotWeapon(ped, hash, false) then
            GiveWeaponToPed(ped, hash, ammo, false, false)
        elseif GetAmmoInPedWeapon(ped, hash) < ammo then
            SetPedAmmo(ped, hash, ammo)
        end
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

    prepareRoundPed(game)
    if CurrentGame ~= game or game.state ~= 'STARTING' then
        return
    end

    core:TeleportToCoords(game.spawnPosition)
    if CurrentGame ~= game or game.state ~= 'STARTING' then
        return
    end
    -- A second teleport running at the same time could leave the ped frozen
    -- (players stuck running on the spot); always release it here.
    if not game.matchFrozen then
        FreezeEntityPosition(cache.ped, false)
    end
    SetEntityHealth(cache.ped, GetEntityMaxHealth(cache.ped))
    SetPedArmour(cache.ped, 0)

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
RegisterNetEvent('hopouts:initRound', function(waitEndTime, round, teamVehicles, war, map, spawnCoords, loadout)
    if CurrentGame then
        if war then
            CurrentGame.war = war
        end
        if map then
            CurrentGame.map = map
        end
        -- The spawn must be set before the teleport below reads it; it used to arrive
        -- in a later event, so players spawned at last round's side.
        if spawnCoords then
            CurrentGame.spawnPosition = vec4(spawnCoords.x, spawnCoords.y, spawnCoords.z, spawnCoords.w or 0.0)
        end
        CurrentGame.roundLoadout = loadout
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
