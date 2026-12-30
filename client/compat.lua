local shared = require 'config.shared'
local core = exports.core

RegisterNetEvent('hopouts:confirmHit', function(target, damage, headshot)
    if not CurrentGame or CurrentGame.state ~= 'ACTIVE' then
        return
    end
    exports.misc:setDamageTextVisible(true)
    TriggerEvent('bloodfx:showDamage', target, damage, headshot)
end)

-- Preserve the readable ending state while matching the latest config names.
shared.rankupFadeDurationMsec = shared.eloProgressionFadeDurationMsec
shared.rankupDurationMsec = shared.eloProgressionDurationMsec
shared.weaponName = 'WEAPON_NVMAPPISTOL'

exports('SetupDamageModifiers', SetupDamageModifiers)
exports('GetItemKeybindKey', function(key)
    local bind = Keybinds[key]
    return bind and bind.currentKey
end)

local muted = {}
exports('togglePlayerMute', function(userId)
    if not CurrentGame then
        return false
    end
    for src, player in pairs(CurrentGame.players) do
        if player.userId == userId then
            exports['pma-voice']:toggleMutePlayer(src)
            local active = exports['pma-voice']:getMutedPlayers()[src] == true
            muted[userId] = active and src or nil
            player.isMuted = active
            MumbleSetVolumeOverrideByServerId(src, active and 0.0 or -1.0)
            TriggerEvent('hopouts:voiceMuteChanged', src, active)
            return muted[userId] ~= nil
        end
    end
    return false
end)

RegisterNetEvent('hopouts:initGame', function(_, _, _, _, matchId)
    CreateThread(function()
        local deadline = GetGameTimer() + 10000
        while not CurrentGame and GetGameTimer() < deadline do
            Wait(0)
        end
        local game = CurrentGame
        while game and CurrentGame == game and game.state == 'INIT' and GetGameTimer() < deadline do
            TriggerServerEvent('hopouts:server:ready', matchId)
            Wait(600)
        end
    end)
end)

RegisterNetEvent('hopouts:restoreRoundState', function(data)
    if not CurrentGame then
        return
    end
    CurrentGame.currentRound = data.round
    for team, score in pairs(data.scores) do
        if CurrentGame.teams[team] then
            CurrentGame.teams[team].roundsWon = score
        end
    end
    for src, stats in pairs(data.players) do
        local player = CurrentGame.players[tonumber(src)]
        if player then
            player.totalKills, player.totalDeaths, player.totalDamage =
                stats.kills, stats.deaths, stats.damage
            player.roundState.isDead = not stats.alive
        end
    end
end)

exports('submitRequestDoubleVote', function(vote)
    return lib.callback.await('hopouts:server:requestDouble', false, vote)
end)
exports('handleVotePressed', function(vote)
    if IsSurrenderVoteActive and IsSurrenderVoteActive() then
        return SubmitSurrenderVote(vote == true or vote == 'yes')
    end
    return lib.callback.await('hopouts:server:requestDouble', false, vote == true or vote == 'yes')
end)

AddEventHandler('hopouts:stopGame', function()
    for _, src in pairs(muted) do
        MumbleSetVolumeOverrideByServerId(src, -1.0)
    end
    muted = {}
end)

RegisterNetEvent('hopouts:setMatchFrozen', function(frozen, delay)
    if not CurrentGame then
        return
    end
    CurrentGame.matchFrozen = frozen == true
    FreezeEntityPosition(cache.ped, frozen)
    SetPlayerControl(cache.playerId, not frozen, 0)
    if delay then
        for _, key in ipairs({ 'waitEndTime', 'roundEndTime', 'scoreboardEndTime', 'switchSideEndTime' }) do
            if CurrentGame[key] and CurrentGame[key] > 0 then
                CurrentGame[key] = CurrentGame[key] + delay
            end
        end
        local zone = CurrentGame.activeState and CurrentGame.activeState.zone
        if zone then
            for _, data in ipairs(zone.zones) do
                data.endTime = data.endTime + delay
            end
        end
    end
end)
