-- Release old round markers before roundState is replaced, including restart
-- and stop paths. Keep DUI textures within a match, then destroy each browser.
local gameWithPings
local referencePings = HandleLocationPings
function HandleLocationPings(game)
    gameWithPings = game
    referencePings(game)
end
local function clearPings(destroy)
    local game = gameWithPings or CurrentGame
    if not game then
        return
    end
    for _, player in pairs(game.players) do
        local round = player.roundState
        if round then
            if round.pingBlip then
                RemoveBlip(round.pingBlip)
            end
            round.pingBlip, round.pingLocation, round.pingVehicle = nil, nil, nil
        end
        if destroy and player.pingTexture then
            DestroyDui(player.pingTexture.duiObject)
            player.pingTexture = nil
        end
    end
    if destroy then
        gameWithPings = nil
    end
end
RegisterNetEvent('hopouts:pingLocation', function()
    gameWithPings = CurrentGame
end)
RegisterNetEvent('hopouts:cleanupRound', function()
    clearPings(false)
end)
RegisterNetEvent('hopouts:initRound', function()
    clearPings(false)
end)
RegisterNetEvent('hopouts:stopGame', function()
    clearPings(true)
end)
AddEventHandler('onResourceStop', function(resource)
    if resource == cache.resource then
        clearPings(true)
    end
end)
