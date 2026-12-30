local vote
function SubmitSurrenderVote(value)
    if not vote then
        return false
    end
    return lib.callback.await('hopouts:server:castSurrender', false, value)
end
function IsSurrenderVoteActive()
    return vote ~= nil
end

local yes = lib.addKeybind({
    name = 'surrenderyes',
    description = 'Vote yes to surrender',
    defaultKey = 'F1',
    onPressed = function()
        SubmitSurrenderVote(true)
    end,
})
local no = lib.addKeybind({
    name = 'surrenderno',
    description = 'Vote no to surrender',
    defaultKey = 'F2',
    onPressed = function()
        SubmitSurrenderVote(false)
    end,
})
RegisterNetEvent('hopouts:surrenderVote', function(data)
    vote = data
    exports.ui:setVotesVisible(data ~= nil)
    if not data then
        return
    end
    exports.ui:setVotesData({
        title = 'Vote To Surrender',
        description = ('%d yes votes required from your team'):format(data.required),
        yesKeybind = yes.currentKey,
        noKeybind = no.currentKey,
        numYesVotes = data.numYesVotes,
        numNoVotes = data.numNoVotes,
        votedYes = data.votedYes,
        votedNo = data.votedNo,
    })
end)
CreateThread(function()
    while true do
        if vote then
            exports.ui:setVotesCountdown(math.max(0, math.ceil((vote.deadline - GetNetworkTime()) / 1000)))
        end
        Wait(250)
    end
end)
AddEventHandler('hopouts:stopGame', function()
    vote = nil
    exports.ui:setVotesVisible(false)
end)
AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        exports.ui:setVotesVisible(false)
    end
end)
