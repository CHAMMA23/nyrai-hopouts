-- NYRA-I Hopouts server.
-- The match engine (rounds, damage, votes, reconnects) lives in the `ranked` resource so ranked
-- queues, custom lobbies and wars share one implementation. This resource keeps the match
-- lookups other resources rely on and the gang wars rooms (server/wars.lua).
Hopouts = Hopouts or {}

local function ranked()
    return GetResourceState('ranked') == 'started' and exports.ranked or nil
end

function Hopouts.GetMatch(matchId)
    local r = ranked()
    if not r then return nil end
    for _, match in ipairs(r:GetLiveMatches() or {}) do
        if match.id == matchId then return match end
    end
end

exports('GetMatch', Hopouts.GetMatch)
exports('GetAllMatches', function()
    local r = ranked()
    return r and r:GetLiveMatches() or {}
end)
exports('GetPlayerMatchChat', function(src)
    local r = ranked()
    return r and r:GetPlayerMatchChat(src) or nil
end)
