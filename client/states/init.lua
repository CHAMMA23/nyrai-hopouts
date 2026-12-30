local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local ui = exports.ui
local misc = exports.misc
local playerids = exports.playerids
local perks = exports.perks
local admin = exports.admin
local shop = exports.shop

---@return HopOutClientPlayerRoundState
function InitPlayerRoundState()
    ---@type HopOutClientPlayerRoundState
    return {
        gamerTag = nil,
        pingLocation = nil,
        pingBlip = nil,
        cachedTalking = nil,
        cachedHealth = nil,
        cachedArmor = nil,
        cachedOnFoot = nil,
        isDead = false,
        kills = 0,
        deaths = 0,
    }
end

---@param initData HopOutSharedInitData
---@return table<string, HopOutClientTeamState>
---@return table<Source, HopOutClientPlayerState>
---@return HopOutClientTeamState
---@return HopOutClientPlayerState
local function formatInitData(initData)
    local teams = {}
    local players = {}

    local localTeam = nil
    local localPlayer = nil

    for _, teamName in pairs(initData.teams) do
        ---@type HopOutClientTeamState
        teams[teamName] = {
            name = teamName,
            players = {},
            roundsWon = 0,
            vehicleNetIds = {},
        }
    end

    for _, playerInitData in pairs(initData.players) do
        local teamData = teams[playerInitData.teamName]

        ---@type HopOutClientPlayerState
        local playerData = {
            source = playerInitData.source,
            userId = playerInitData.userId,
            name = playerInitData.name,
            color = sharedConfig.colors[playerInitData.colorName] or sharedConfig.colors.Green,
            colorIndex = 1,
            avatar = playerInitData.avatar,
            callingCard = playerInitData.callingCard,
            kills = 0,
            deaths = 0,
            pingTexture = nil,
            roundState = InitPlayerRoundState(),
            totalKills = 0,
            totalDeaths = 0,
            totalDamage = 0,
            disconnected = playerInitData.disconnected == true,
            rank = playerInitData.rank,
        }

        for index, name in ipairs(sharedConfig.teammateColors) do
            if name == playerInitData.colorName then
                playerData.colorIndex = index
            end
        end

        if playerInitData.source == cache.serverId then
            localTeam = teamData
            localPlayer = playerData
        end

        teamData.players[playerInitData.source] = playerData
        players[playerInitData.source] = playerData
    end

    assert(localTeam)
    assert(localPlayer)

    return teams, players, localTeam, localPlayer
end

---@param initData HopOutSharedInitData
---@param spawnPosition vector4
---@param pistolName string
---@param rifleName string
RegisterNetEvent(
    'hopouts:initGame',
    function(initData, spawnPosition, pistolName, rifleName, matchId, meleeName)
        -- Rematches bypass ranked's map-ban transition, which normally tears
        -- down the native lobby camera, clones and backdrop.
        TriggerEvent('ranked:setInBackground', true)
        ui:closeRankedMenu()
        assert(not CurrentGame, 'Attempted to start a game whilst one was already running')

        local teams, players, localTeam, localPlayer = formatInitData(initData)

        local mapData = initData.map or sharedConfig.maps[initData.mapName]

        local backgroundColourBlip = nil
        if mapData.isHopouts then
            backgroundColourBlip = AddBlipForRadius(0.0, 0.0, 0.0, 15000.0)
            SetBlipColour(backgroundColourBlip, 1)
            SetBlipAlpha(backgroundColourBlip, 120)
        end

        local boundZone = nil
        if mapData.bounds then
            boundZone = lib.zones.poly({
                thickness = 100.0,
                points = mapData.bounds,
                debug = false,
                label = 'Hopouts Bounds',
            })
        end

        ---@type table<integer, HopOutVehicleLivery>
        local vehicleLiveries = {}

        for _, spawncode in pairs(sharedConfig.vehicleModels) do
            local modelHash = joaat(spawncode)
            if not vehicleLiveries[modelHash] then
                vehicleLiveries[modelHash] = {
                    index = shop:GetSelectedLiveryIndex(spawncode) or 0,
                    spawncode = spawncode,
                }
            end
        end

        ---@type HopOutClientState
        CurrentGame = {
            state = 'INIT',
            matchId = matchId,
            meleeName = meleeName or sharedConfig.meleeName,
            war = initData.war,
            isLobby = initData.isLobby or false,
            map = mapData,
            teams = teams,
            localTeam = localTeam,
            localPlayer = localPlayer,
            players = players,
            spawnPosition = spawnPosition,
            waitEndTime = 0,
            roundEndTime = 0,
            clearTimecycleTime = nil,
            currentRound = 1,
            facechecks = initData.facechecks == true,
            backgroundColourBlip = backgroundColourBlip,
            activeState = nil,
            scoreboardCamera = 0,
            lastSentInventoryData = nil,
            scoreboardEndTime = 0,
            scoreboardDuration = 0,
            isScoreboardSlowMo = false,
            scoreboardInitData = nil,
            isScoreboardWinner = false,
            boundZone = boundZone,
            previousCountdown = 0,
            switchSideEndTime = 0,
            switchSideCenter = vector4(0.0, 0.0, 0.0, 0.0),
            switchSideCamera = 0,
            pistolName = pistolName,
            rifleName = rifleName,
            endingTime = 0,
            isEndFadingOut = false,
            vehicleLiveries = vehicleLiveries,
            switchSidePeds = {},
        }

        DisplayPlayerNameTagsOnBlips(true)
        DoScreenFadeOut(0)

        SetupDamageModifiers(false)
        if CurrentGame.map.isHopouts then
            ui:setCompassVisible(true)
            DisplayRadar(true)
        else
            DisplayRadar(false)
        end

        exports.ui:ApplyPlayerOutlineColor()

        if not CurrentGame.isLobby then
            ui:disableMenu()
        else
            ui:closeMenu()
        end

        if CurrentGame.map.isHopouts then
            misc:SetCanCrouch(true)
        end

        misc:setDamageTextVisible(true)
        ui:disablePauseMenuReturn(true)
        ui:setPauseMenuDisablePreview(true)
        ui:setPauseMenuDisableProfile(true)

        ui:setTime(12)
        ui:setWeather('CLEAR')

        admin:setNoClipDisabled(true)
        playerids:disableIds()
        playerids:disableNametags()

        LocalPlayer.state.criticalHits = false
        LocalPlayer.state.useNativeHeadDamage = true
        GlobalState.disableKillfeed = true

        perks:setHealthDisabled(true)
        perks:setArmorDisabled(true)
        perks:setReviveDisabled(true)

        InitMainGameTick()
    end
)
