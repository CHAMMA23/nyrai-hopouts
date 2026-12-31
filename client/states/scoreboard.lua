local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig
local config = require 'config.client' ---@type HopOutClientConfig

local ui = exports.ui

-- Continue the same orbit through the war scoreboard and rank progression.
function UpdateWarScoreboardCamera(game)
    if not game.war or not game.scoreboardCameraStarted then
        return
    end
    local center = game.map.centerPosition
    local radius = math.max(45.0, math.min(game.map.initialRadius or 100.0, 180.0))
    local angle = (GetGameTimer() - game.scoreboardCameraStarted) / 1000.0 * 0.035
    SetCamCoord(
        game.scoreboardCamera,
        center.x + math.cos(angle) * radius,
        center.y + math.sin(angle) * radius,
        center.z + radius * 0.9
    )
    PointCamAtCoord(game.scoreboardCamera, center.x, center.y, center.z)
end

---@param game HopOutClientState
local function resetLastActiveState(game)
    DisableActiveMadeUIs(game)
    if game.activeState then
        CleanupActiveState(game, game.activeState)
    end
end

-- A surrender enters ENDING directly; it owns the same sky camera as round results.
function EnsureMatchResultCamera(game)
    ui:setCompassVisible(false)
    TriggerScreenblurFadeIn(250)
    if game.scoreboardCamera and game.scoreboardCamera ~= 0 then
        return
    end
    local cameraCoords = game.map.centerPosition + vector3(0.0, 0.0, 50.0)
    game.scoreboardCamera = CreateCamWithParams(
        'DEFAULT_SCRIPTED_CAMERA',
        cameraCoords.x,
        cameraCoords.y,
        cameraCoords.z,
        -90.0,
        0.0,
        0.0,
        70.0,
        true,
        2
    )
    RenderScriptCams(true, false, 0, false, true)

    if game.war then
        game.scoreboardCameraStarted = GetGameTimer()
        UpdateWarScoreboardCamera(game)
    else
        local interpolateTime = math.max(
            (game.scoreboardEndTime or game.endingTime or GetNetworkTime()) - GetNetworkTime(),
            7000
        ) * 2
        InterpolateCamWithParams(
            game.scoreboardCamera,
            cameraCoords.x,
            cameraCoords.y - 100.0,
            cameraCoords.z,
            -45.0,
            0.0,
            0.0,
            70.0,
            interpolateTime,
            0,
            0,
            2,
            0
        )
    end

    SetTimecycleModifier('glasses_red')
    SetTimecycleModifierStrength(config.zoneMaxTimecycleStrength)
end

---@param game HopOutClientState
local function switchToScoreboardCamera(game)
    SetTimeScale(1.0)
    resetLastActiveState(game)
    SetCurrentPedWeapon(cache.ped, `WEAPON_UNARMED`, true)

    if not game.scoreboardInitData then
        return
    end

    ui:setRoundMvpVisible(false)
    ui:setCombatReportVisible(false)
    ui:setHopoutScoreboardVisible(true, CurrentGame.isScoreboardWinner)

    local teams = {}

    -- The server wraps the team map as initData.teams; accept both shapes.
    local teamsInitData = type(game.scoreboardInitData.teams) == 'table' and game.scoreboardInitData.teams
        or game.scoreboardInitData
    for teamName, teamInitData in pairs(teamsInitData) do
        -- Accept 'red'/'Red' style keys; the client teams are keyed 'Red'/'Blue'.
        local teamData = type(teamName) == 'string' and type(teamInitData) == 'table' and (
            CurrentGame.teams[teamName]
            or CurrentGame.teams[teamName:sub(1, 1):upper() .. teamName:sub(2):lower()]
        )
        if teamData then
            local players = {}
            for key, playerInitData in pairs(teamInitData.players or {}) do
                local playerSrc = tonumber(playerInitData.source) or tonumber(key)
                local playerData = teamData.players[playerSrc]
                if playerData then
                    table.insert(players, {
                        id = playerData.userId,
                        source = playerSrc,
                        isTalking = playerData.isTalking == true,
                        isMuted = playerData.isMuted == true,
                        disconnected = playerData.disconnected == true,
                        username = playerData.name,
                        deaths = playerInitData.deaths or playerData.totalDeaths,
                        kills = playerInitData.kills or playerData.totalKills,
                        ping = playerInitData.ping or 0,
                        avatar = playerData.avatar,
                        damage = playerInitData.damage or 0,
                        headshotPercent = playerInitData.headshotPercent or 0,
                        callingCard = playerData.callingCard,
                        rank = playerData.rank,
                    })
                end
            end

            teams[string.lower(teamData.name)] = {
                players = players,
                score = teamInitData.score,
            }
        end
    end

    ui:setHopoutScoreboardData({
        currentRound = CurrentGame.currentRound,
        teams = teams,
    })

    EnsureMatchResultCamera(game)
end

---@param game HopOutClientState
local function checkLateJoinSwitch(game)
    local timeLeft = game.scoreboardEndTime - GetNetworkTime()
    local elapsedSinceStart = game.scoreboardDuration - timeLeft
    if elapsedSinceStart > sharedConfig.scoreboardSlowMoIntroMsec then
        switchToScoreboardCamera(game)
    end
end

---@param scoreboardEndTime integer
---@param sendData HopOutScoreboardInitData
RegisterNetEvent('hopouts:setScoreboardState', function(scoreboardEndTime, sendData)
    if not CurrentGame then
        return
    end

    DoScreenFadeIn(0)

    -- Clean the previous state before storing this scoreboard's payload.
    SwitchGameToState(CurrentGame, 'SCOREBOARD')

    CurrentGame.scoreboardEndTime = scoreboardEndTime
    CurrentGame.scoreboardDuration = sendData.duration
    CurrentGame.scoreboardInitData = sendData.initData
    CurrentGame.isScoreboardWinner = CurrentGame.localTeam.name == sendData.winnerTeamName

    exports['pma-voice']:overrideProximityRange(10000.0)

    if sendData.mvpPlayer then
        ui:setRoundMvpData({
            won = CurrentGame.localTeam.name == sendData.winnerTeamName,
            name = sendData.mvpPlayer.name,
            kills = sendData.mvpPlayer.kills,
            damage = sendData.mvpPlayer.damage,
            profileImage = sendData.mvpPlayer.avatar,
            bannerImage = sendData.mvpPlayer.banner,
        })
        ui:setRoundMvpVisible(true)

        if sendData.mvpPlayer.audio then
            ui:playAudio(sendData.mvpPlayer.audio, 0.1, false)
        end
    end

    CurrentGame.warFinalScoreboard = sendData.warFinal == true
    if CurrentGame.warFinalScoreboard then
        switchToScoreboardCamera(CurrentGame)
    else
        checkLateJoinSwitch(CurrentGame)
    end
end)

---@param game HopOutClientState
function CleanupScoreboardCameras(game)
    game.scoreboardCameraStarted = nil
    ClearTimecycleModifier()
    TriggerScreenblurFadeOut(250)
    RenderScriptCams(false, false, 0, false, false)
    SetCamActive(game.scoreboardCamera, false)
    DestroyCam(game.scoreboardCamera, false)
    game.scoreboardCamera = 0

    exports['pma-voice']:clearProximityOverride()
end

RegisterCleanupHandler('SCOREBOARD', function(game, nextState)
    resetLastActiveState(game)

    if game.isScoreboardSlowMo then
        SetTimeScale(1.0)
        game.isScoreboardSlowMo = false
    end

    game.scoreboardEndTime = 0
    game.scoreboardDuration = 0
    game.scoreboardInitData = nil
    game.isScoreboardWinner = false
    game.warFinalScoreboard = false

    local keepScene = nextState == 'ENDING' or nextState == 'SCOREBOARD'
    if not keepScene then
        CleanupScoreboardCameras(game)
        game.scoreboardCamera = 0
    end
    ui:setHopoutScoreboardVisible(false, false, false, keepScene)
    ui:setRoundMvpVisible(false)
end)

---@param game HopOutClientState
function HandleScoreboardState(game)
    HideHudAndRadarThisFrame()
    UpdateWarScoreboardCamera(game)
    if game.warFinalScoreboard then
        return
    end

    local timeLeft = game.scoreboardEndTime - GetNetworkTime()
    if timeLeft <= 0 then
        return
    end

    if game.activeState and game.activeState.zone then
        HandleZoneDrawing(game.activeState, game.activeState.zone)
    end

    local elapsedSinceStart = game.scoreboardDuration - timeLeft
    local slowMoRatio = elapsedSinceStart / sharedConfig.scoreboardSlowMoIntroMsec
    if slowMoRatio <= 1.0 then
        SetTimeScale(1.0 - slowMoRatio)
        game.isScoreboardSlowMo = true
    elseif game.isScoreboardSlowMo then
        switchToScoreboardCamera(game)
        game.isScoreboardSlowMo = false
    end
end

---@param spawnCoords vector4
RegisterNetEvent('hopouts:updatePlayerSpawnLocation', function(spawnCoords)
    if CurrentGame then
        CurrentGame.spawnPosition = spawnCoords
    end
end)
