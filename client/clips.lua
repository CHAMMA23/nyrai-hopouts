-- The recording resource owns GPU/encoder work; this adapter only sends state changes.
local generation = 0

local function publish(game, state)
    local ending = state == 'ENDING' and 'ELO_PROGRESSION' or state
    local endsAt = ({
        STARTING = game.waitEndTime,
        ACTIVE = game.roundEndTime,
        SCOREBOARD = game.scoreboardEndTime,
        SWITCH_SIDES = game.switchSideEndTime,
    })[state] or 0
    TriggerEvent('killclips:client:phase', game.matchId, ending, endsAt, {
        participant = true,
        isCustom = false,
        modeType = game.war and 'wars' or game.facechecks and 'facechecks' or 'hopouts',
        alive = not game.localPlayer.roundState.isDead,
        frozen = game.matchFrozen == true,
        round = game.currentRound,
        isFinal = game.warFinalScoreboard == true,
        timeout = false,
    })
end

AddEventHandler('hopouts:initGame', function()
    generation = generation + 1
    local current = generation
    CreateThread(function()
        Wait(0)
        if current ~= generation then
            return
        end
        local game = CurrentGame
        if game and GetResourceState('killclips') == 'started' then
            publish(game, 'INIT')
            local previous
            local nextHudAt = 0
            while CurrentGame == game and current == generation do
                local state = game.state == 'STARTING' and not game.spawnReady and 'SPAWNING' or game.state
                local key = table.concat({
                    state,
                    tostring(game.localPlayer.roundState.isDead),
                    tostring(game.matchFrozen),
                    game.currentRound,
                    game.waitEndTime or 0,
                    game.roundEndTime or 0,
                    game.scoreboardEndTime or 0,
                }, ':')
                if key ~= previous then
                    publish(game, state)
                    previous = key
                end
                if GetGameTimer() >= nextHudAt and (state == 'ACTIVE' or state == 'SCOREBOARD') then
                    nextHudAt = GetGameTimer() + 200
                    local weapon = GetSelectedPedWeapon(cache.ped)
                    local _, ammo = GetAmmoInClip(cache.ped, weapon)
                    local opponent = game.localTeam.name == 'Red' and game.teams.Blue or game.teams.Red
                    TriggerEvent('killclips:client:hudSnapshot', {
                        matchId = game.matchId,
                        round = game.currentRound,
                        ownScore = game.localTeam.roundsWon,
                        enemyScore = opponent.roundsWon,
                        seconds = math.max(
                            0,
                            math.ceil(((game.roundEndTime or 0) - GetNetworkTime()) / 1000)
                        ),
                        health = math.max(0, GetEntityHealth(cache.ped) - 100),
                        armour = GetPedArmour(cache.ped),
                        ammo = ammo or 0,
                        reserve = math.max(0, GetAmmoInPedWeapon(cache.ped, weapon) - (ammo or 0)),
                    })
                end
                Wait(100)
            end
        end
    end)
end)
