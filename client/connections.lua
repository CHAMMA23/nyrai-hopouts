RegisterNetEvent('hopouts:connectionState', function(src, connected)
    local game = CurrentGame
    local player = game and game.players[src]
    if not player then
        return
    end
    player.disconnected = connected ~= true
    if player.disconnected then
        player.isTalking, player.roundState.isDead = false, true
    end
    RedrawScoreboardHud(game)
    UpdateLocalTeamHud(game, true)
    exports.ui:setHopoutPlayerConnection(src, connected)
end)

RegisterNetEvent('hopouts:updatePlayerSource', function(old, current)
    exports.ui:replaceHopoutPlayerSource(old, current)
end)
