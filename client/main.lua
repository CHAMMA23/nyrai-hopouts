local ui = exports.ui
local misc = exports.misc
local playerids = exports.playerids
local perks = exports.perks
local admin = exports.admin

---@type HopOutClientState?
CurrentGame = nil

---@type table<HopOutStateType, fun(game: HopOutClientState?, nextState: HopOutStateType)>
local cleanupHandlers = {}

---@param state HopOutStateType
---@param callback fun(game: HopOutClientState?, nextState: HopOutStateType)
function RegisterCleanupHandler(state, callback)
    cleanupHandlers[state] = callback
end

---@param game HopOutClientState
---@param nextState HopOutStateType
local function cleanupCurrentState(game, nextState)
    local cleanupHandler = cleanupHandlers[game.state]
    if cleanupHandler then
        cleanupHandler(game, nextState)
    end
end

---@param game HopOutClientState
---@param state HopOutStateType
function SwitchGameToState(game, state)
    cleanupCurrentState(game, state)
    game.state = state
    -- Match rules own recoil only while this resource owns combat.
    if game.war or not game.isLobby then
        ui:setWindyRecoil(state == 'ACTIVE' and not game.war)
    end
    if state ~= 'ACTIVE' and state ~= 'SCOREBOARD' then
        ui:setCombatReportVisible(false)
    end
end

local function handleDefaults()
    SetPedConfigFlag(cache.ped, 146, true) -- DisableLadderClimbing
end

---@param game HopOutClientState
local function mainGameTick(game)
    handleDefaults()
    if game.state == 'STARTING' then
        HandleStartingState(game)
        EnsureTeamPlayerNameAndBlips(game)
    elseif game.state == 'ACTIVE' then
        if game.activeState then
            HandleActiveState(game, game.activeState)
        end
    elseif game.state == 'SCOREBOARD' then
        HandleScoreboardState(game)
    elseif game.state == 'SWITCH_SIDES' then
        HandleSwitchingSidesState(game)
    elseif game.state == 'ENDING' then
        HandleClientEndingState(game)
    end
end

function InitMainGameTick()
    while CurrentGame do
        mainGameTick(CurrentGame)
        Wait(0)
    end
end

---@param playerSrc Source
---@param playerData HopOutClientPlayerState
local function cleanupTeamPlayer(playerSrc, playerData)
    local outlined = playerData.roundState.outlinePed
    if outlined and DoesEntityExist(outlined) then
        SetEntityDrawOutline(outlined, false)
    end
    playerData.roundState.outlinePed = nil
    local playerIndex = GetPlayerFromServerId(playerSrc)
    if playerIndex >= 0 then
        local playerPed = GetPlayerPed(playerIndex)
        if playerPed ~= 0 then
            local blip = GetBlipFromEntity(playerPed)
            if blip ~= 0 then
                RemoveBlip(blip)
            end
            SetEntityDrawOutline(playerPed, false)
        end
    end

    if playerData.roundState.gamerTag then
        RemoveMpGamerTag(playerData.roundState.gamerTag)
        playerData.roundState.gamerTag = nil
    end

    if playerData.roundState.pingBlip then
        RemoveBlip(playerData.roundState.pingBlip)
        playerData.roundState.pingBlip = nil
    end
end

---@param game HopOutClientState
function DisableActiveMadeUIs(game)
    ui:setVitalsVisible(false)
    ui:setWatermarkMicVisible(false)
    ui:setHopoutsTeammatesVisible(false, false)
    ui:setHopoutsGameStatsVisible(false)
    ui:setHopoutsHotbarVisible(false)
    ui:setCompassVisible(false)
    ui:setSpectateVisible(false)
    ui:setGasMovingVisible(false)
end

---@param game HopOutClientState
local function cleanupRound(game, isStop)
    DisableActiveScoreboard()
    if isStop then
        DisableActiveMadeUIs(game)
    end

    if game.activeState and isStop then
        CleanupActiveState(game, game.activeState)
    end

    for playerSrc, playerData in pairs(game.localTeam.players) do
        cleanupTeamPlayer(playerSrc, playerData)
    end
end

---@param game HopOutClientState
local function stopGame(game, rematch)
    ui:setWindyRecoil(false)
    ui:setCombatReportVisible(false)
    TriggerEvent('killclips:client:matchEnded', game.matchId)
    if game.boundZone then
        game.boundZone:remove()
        game.boundZone = nil
    end
    cleanupCurrentState(game)
    cleanupRound(game, true)

    SetBigmapActive(false, false)
    DisplayRadar(false)
    DisplayPlayerNameTagsOnBlips(false)
    ClearTimecycleModifier()
    SetPedConfigFlag(cache.ped, 146, false)

    CancelAnyProgress()

    SetupDamageModifiers(true)

    ui:resetTime()
    ui:resetWeather()

    if not game.isLobby then
        ui:enableMenu()
    end
    misc:SetCanCrouch(false)
    misc:setDamageTextVisible(false)

    if game.backgroundColourBlip then
        RemoveBlip(game.backgroundColourBlip)
        game.backgroundColourBlip = nil
    end

    -- Players killed in the last round must not reach the lobby dead: revive in place
    -- before any teleport (teleporting a dead ped can hang), then heal.
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedFatallyInjured(ped) or GetEntityHealth(ped) <= 100 then
        local pos = GetEntityCoords(ped)
        NetworkResurrectLocalPlayer(pos.x, pos.y, pos.z, GetEntityHeading(ped), 0, false)
        ped = PlayerPedId()
    end
    ClearPedTasksImmediately(ped)
    ClearPedBloodDamage(ped)
    ResetPedVisibleDamage(ped)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetPedArmour(ped, 100)
    SetEntityVisible(ped, true, false)

    FreezeEntityPosition(ped, false)
    SetPlayerControl(cache.playerId, true, 0)
    if rematch then
        DoScreenFadeOut(0)
    else
        TriggerEvent('core:client:teleportToSpawn', true)
    end
    LocalPlayer.state.criticalHits = true
    LocalPlayer.state.useNativeHeadDamage = false
    GlobalState.disableKillfeed = false

    perks:setHealthDisabled(false)
    perks:setArmorDisabled(false)
    perks:setReviveDisabled(false)

    admin:setNoClipDisabled(false)
    playerids:enableIds()
    playerids:enableNametags()

    ui:stopAudio()
    ui:setVitalsVisible(true)
    ui:setWatermarkMicVisible(true)
    ui:disablePauseMenuReturn(false)
    ui:setPauseMenuDisablePreview(false)
    ui:setPauseMenuDisableProfile(false)
    ui:setCompassVisible(false)
end

RegisterNetEvent('hopouts:stopGame', function(rematch)
    if CurrentGame then
        stopGame(CurrentGame, rematch == true)
        CurrentGame = nil
    end
end)

RegisterNetEvent('hopouts:rematchCancelled', function()
    if not CurrentGame then
        DoScreenFadeIn(250)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then
        return
    end

    if CurrentGame then
        stopGame(CurrentGame)
        CurrentGame = nil
    end
end)

RegisterNetEvent('hopouts:cleanupRound', function()
    if CurrentGame then
        cleanupRound(CurrentGame, false)
    end
end)
