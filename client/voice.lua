local peers, muted, matchId = nil, {}, nil
RegisterNetEvent('hopouts:initGame', function(_, _, _, _, id)
    matchId = id
end)
RegisterNetEvent('hopouts:voicePeers', function(data)
    if type(data) == 'table' and type(data.all) == 'table' and type(data.peers) == 'table' then
        peers = data
    end
end)
RegisterNetEvent('hopouts:stopGame', function()
    peers, muted, matchId = nil, {}, nil
end)
AddEventHandler('hopouts:voiceMuteChanged', function(src, active)
    muted[src] = active or nil
end)
exports('GetVoicePeers', function()
    if CurrentGame and peers and peers.matchId == matchId then
        return peers, muted
    end
end)
RegisterNetEvent('hopouts:setTalking', function(src, talking)
    local player = CurrentGame and CurrentGame.players[src]
    if player then
        player.isTalking = talking == true
        exports.ui:setHopoutPlayerTalking(src, player.isTalking)
    end
end)
CreateThread(function()
    local previous
    while true do
        if CurrentGame then
            local nativeTalking = MumbleIsPlayerTalking(cache.playerId)
            local talking = nativeTalking == true or nativeTalking == 1
            if previous ~= talking then
                TriggerServerEvent('hopouts:server:setTalking', talking)
                previous = talking
            end
        else
            previous = nil
        end
        Wait(150)
    end
end)
