local utils = require '@core.modules.utils'

local ui = exports.ui

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
---@param up boolean
---@return HopOutClientPlayerState
local function switchToNextSpectatePlayer(game, activeState, up)
    local playerSrcs = {}

    for playerSrc, playerData in pairs(game.localTeam.players) do
        if not playerData.roundState.isDead then
            table.insert(playerSrcs, playerSrc)
        end
    end

    table.sort(playerSrcs)

    local didAssign = false
    if activeState.specatingPlayerSrc then
        if up then
            for _, playerSrc in pairs(playerSrcs) do
                if playerSrc > activeState.specatingPlayerSrc then
                    activeState.specatingPlayerSrc = playerSrc
                    didAssign = true
                    break
                end
            end
        else
            for index = #playerSrcs, 1, -1 do
                local playerSrc = playerSrcs[index]
                if playerSrc < activeState.specatingPlayerSrc then
                    activeState.specatingPlayerSrc = playerSrc
                    didAssign = true
                    break
                end
            end
        end
    end

    if not didAssign then
        activeState.specatingPlayerSrc = up and playerSrcs[1] or playerSrcs[#playerSrcs]
    end

    return game.localTeam.players[activeState.specatingPlayerSrc]
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
local function ensureSpectatingPed(game, activeState)
    local playerData = game.localTeam.players[activeState.specatingPlayerSrc]
        or switchToNextSpectatePlayer(game, activeState, true)
    if not playerData then
        return
    end

    local targetPlayerIndex = GetPlayerFromServerId(playerData.source)
    if targetPlayerIndex == -1 then
        return
    end

    local targetPlayerPed = GetPlayerPed(targetPlayerIndex)
    if targetPlayerPed == 0 then
        return
    end

    NetworkSetInSpectatorMode(true, targetPlayerPed)
    SetMinimapInSpectatorMode(true, targetPlayerPed)

    SetGameplayCamRelativePitch(0.0, 1.0)
    SetGameplayCamRelativeHeading(0.0)

    ---@type HopOutSpectatePlayerData
    local spectatePlayerData = {
        health = math.max(GetEntityHealth(targetPlayerPed) - 100, 0),
        armor = GetPedArmour(targetPlayerPed),
        ammo = GetAmmoInPedWeapon(targetPlayerPed, GetSelectedPedWeapon(targetPlayerPed)),
        username = playerData.name,
        id = playerData.userId,
        previousKeybind = 'DOWN ARROW',
        nextKeybind = 'UP ARROW',
    }

    if not lib.table.matches(spectatePlayerData, activeState.cachedSpectatePlayerData) then
        ui:setSpectateData(spectatePlayerData)
        activeState.cachedSpectatePlayerData = spectatePlayerData
    end
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
function HandleSpectating(game, activeState)
    DisableControlAction(0, 0, true)

    if not activeState.previousViewMode then
        activeState.previousViewMode = GetFollowPedCamViewMode()
    end

    SetFollowPedCamViewMode(2)

    DisableControlAction(0, 188, true)
    if IsDisabledControlJustPressed(0, 188) then
        switchToNextSpectatePlayer(game, activeState, true)
    end

    DisableControlAction(0, 187, true)
    if IsDisabledControlJustPressed(0, 187) then
        switchToNextSpectatePlayer(game, activeState, false)
    end

    ensureSpectatingPed(game, activeState)
end

exports('spectatePrevious', function()
    if CurrentGame and CurrentGame.activeState and CurrentGame.activeState.hasSpectateUI then
        switchToNextSpectatePlayer(CurrentGame, CurrentGame.activeState, false)
    end
end)

exports('spectateNext', function()
    if CurrentGame and CurrentGame.activeState and CurrentGame.activeState.hasSpectateUI then
        switchToNextSpectatePlayer(CurrentGame, CurrentGame.activeState, true)
    end
end)

---@param game HopOutClientState
function TryStartSpectate(game)
    if not game.activeState or utils.getTableSize(game.localTeam.players) <= 1 then
        return
    end

    ui:setVitalsVisible(false)
    ui:setWatermarkMicVisible(false)

    if game.map.isHopouts then
        ui:setHopoutsHotbarVisible(false)
    end

    ui:setSpectateVisible(true)
    game.activeState.hasSpectateUI = true
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
function TryStopSpectate(game, activeState)
    if not activeState.hasSpectateUI then
        return
    end

    NetworkSetInSpectatorMode(false, 0)
    SetMinimapInSpectatorMode(false, 0)

    ui:setSpectateVisible(false)
    ui:setVitalsVisible(true)
    ui:setWatermarkMicVisible(true)

    if game.map.isHopouts then
        ui:setHopoutsHotbarVisible(true)
    end
end
