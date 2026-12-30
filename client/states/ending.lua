local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local ui = exports.ui

---@param data table
RegisterNetEvent('hopouts:setMatchEndedData', function(data)
    if not CurrentGame then
        return
    end

    data.war = CurrentGame.war ~= nil
    ui:setMatchEndedData(data)
    ui:setMatchEndedVisible(true)
end)

---@param endTime integer
RegisterNetEvent('hopouts:switchToEndState', function(endTime)
    if not CurrentGame then
        return
    end

    CurrentGame.endingTime = endTime
    SwitchGameToState(CurrentGame, 'ENDING')
    DisableActiveMadeUIs(CurrentGame)
    EnsureMatchResultCamera(CurrentGame)
    DoScreenFadeIn(250)
end)

---@param game HopOutClientState
function HandleClientEndingState(game)
    UpdateWarScoreboardCamera(game)
    local timeLeft = game.endingTime - GetNetworkTime()
    if timeLeft > sharedConfig.rankupFadeDurationMsec or game.isEndFadingOut then
        return
    end

    ui:setMatchEndedVisible(false)

    DoScreenFadeOut(math.max(timeLeft // 1.5, 0))
    game.isEndFadingOut = true
end

RegisterCleanupHandler('ENDING', function(game)
    if not game.keepResultCamera then
        CleanupScoreboardCameras(game)
    end

    ui:setMatchEndedVisible(false)

    DoScreenFadeIn(250)
end)
