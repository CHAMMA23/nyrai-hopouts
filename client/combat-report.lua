local ui = exports.ui

RegisterNetEvent('hopouts:combatReport', function(round, report)
    local game = CurrentGame
    if not game or game.currentRound ~= round then
        return
    end
    if game.state ~= 'ACTIVE' and game.state ~= 'SCOREBOARD' then
        return
    end
    if game.scoreboardCamera and game.scoreboardCamera ~= 0 then
        return
    end
    if type(report) ~= 'table' or type(report.players) ~= 'table' then
        return
    end
    ui:setCombatReportData(report)
    ui:setCombatReportVisible(#report.players > 0)
end)

-- Dismiss without taking NUI focus away from gameplay or spectator controls.
lib.addKeybind({
    name = 'nvm_combat_report_close',
    description = 'Close combat report',
    defaultKey = 'BACK',
    onPressed = function()
        if CurrentGame then
            ui:setCombatReportVisible(false)
        end
    end,
})
