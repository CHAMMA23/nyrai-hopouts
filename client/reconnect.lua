---@param game HopOutClientState
---@param oldPlayerSrc Source
---@param newPlayerSrc Source
local function updatePlayerSource(game, oldPlayerSrc, newPlayerSrc)
    local playerData = game.players[oldPlayerSrc]
    if not playerData then
        return
    end

    playerData.source = newPlayerSrc

    game.players[oldPlayerSrc] = nil
    game.players[newPlayerSrc] = playerData

    if game.activeState then
        local damage = game.activeState.playerDamages[oldPlayerSrc]
        if damage then
            game.activeState.playerDamages[oldPlayerSrc] = nil
            game.activeState.playerDamages[newPlayerSrc] = damage
        end
    end

    for _, teamData in pairs(game.teams) do
        if teamData.players[oldPlayerSrc] then
            teamData.players[oldPlayerSrc] = nil
            teamData.players[newPlayerSrc] = playerData
        end
    end
end

---@param oldPlayerSrc Source
---@param newPlayerSrc Source
RegisterNetEvent('hopouts:updatePlayerSource', function(oldPlayerSrc, newPlayerSrc)
    if CurrentGame then
        updatePlayerSource(CurrentGame, oldPlayerSrc, newPlayerSrc)
    end
end)
