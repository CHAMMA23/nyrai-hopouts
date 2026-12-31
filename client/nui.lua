local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local ui = exports.ui

---@param game HopOutClientState
---@return boolean
function UpdateLocalPlayerHud(game)
    local isTalking = NetworkIsPlayerTalking(cache.playerId)
    local health = math.max(GetEntityHealth(cache.ped) - 100, 0)
    local armor = GetPedArmour(cache.ped)

    local localPlayer = game.localPlayer
    if
        localPlayer.roundState.cachedTalking ~= isTalking
        or localPlayer.roundState.cachedHealth ~= health
        or localPlayer.roundState.cachedArmor ~= armor
    then
        localPlayer.roundState.cachedTalking = isTalking
        localPlayer.roundState.cachedHealth = health
        localPlayer.roundState.cachedArmor = armor

        return true
    end

    return false
end

---@param game HopOutClientState
---@param forceRedraw boolean
---@return boolean
function UpdateLocalTeamHud(game, forceRedraw)
    local players = {}
    local didChange = false

    for playerSrc, playerData in pairs(game.localTeam.players) do
        local health = 0
        local armor = 0
        local onFoot = true
        local talking = playerData.isTalking == true

        local playerIndex = GetPlayerFromServerId(playerSrc)
        if playerIndex >= 0 and not playerData.disconnected then
            local playerPed = GetPlayerPed(playerIndex)
            if playerPed ~= 0 then
                health = math.max(GetEntityHealth(playerPed) - 100, 0)
                armor = GetPedArmour(playerPed)
                onFoot = GetVehiclePedIsUsing(playerPed) == 0
            end
        end

        table.insert(players, {
            username = playerData.name,
            health = health,
            armor = armor,
            rank = playerData.rank,
            onFoot = onFoot,
            color = playerData.color.hex,
            source = playerSrc,
            colorIndex = playerData.colorIndex,
            isTalking = talking,
        })

        if
            playerData.roundState.cachedHealth ~= health
            or playerData.roundState.cachedArmor ~= armor
            or playerData.roundState.cachedOnFoot ~= onFoot
            or playerData.roundState.cachedTeamTalking ~= talking
        then
            playerData.roundState.cachedTeamTalking = talking
            playerData.roundState.cachedHealth = health
            playerData.roundState.cachedArmor = armor
            playerData.roundState.cachedOnFoot = onFoot
            didChange = true
        end
    end

    table.sort(players, function(a, b)
        if a.colorIndex ~= b.colorIndex then
            return a.colorIndex < b.colorIndex
        end
        return a.source < b.source
    end)

    if didChange or forceRedraw then
        ui:setHopoutsTeammatesData(players)
    end

    return didChange
end

---@param game HopOutClientState
function RedrawScoreboardHud(game)
    local teams = {}

    for teamName, teamData in pairs(game.teams) do
        local players = {}

        for _, playerData in pairs(teamData.players) do
            table.insert(players, {
                isAlive = not playerData.roundState.isDead and not playerData.disconnected,
                avatar = playerData.avatar,
            })
        end

        teams[string.lower(teamName)] = {
            score = teamData.roundsWon,
            players = players,
        }
    end

    local roundTime = 0
    if game.roundEndTime ~= 0 then
        roundTime = (game.roundEndTime - GetNetworkTime()) // 1000
    end

    ui:setHopoutsGameStatsData({
        durationInSeconds = math.max(roundTime, 0),
        currentRound = game.currentRound,
        localTeam = string.lower(game.localTeam.name),
        teams = teams,
    })
end

---@param game HopOutClientState
function HandleHudRedraws(game)
    local didLocalUpdate = UpdateLocalPlayerHud(game)
    UpdateLocalTeamHud(game, didLocalUpdate)
end

---@param currentAmmo integer?
---@param weaponName string
---@return integer
local function getClipAmmo(currentAmmo, weaponName)
    if not currentAmmo or currentAmmo == -1 then
        return GetMaxAmmoInClip(cache.ped, weaponName, false)
    end
    return currentAmmo
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive?
function UpdateInventoryUI(game, activeState)
    if not game.map.isHopouts then
        return
    end

    local selectedWeapon = GetSelectedPedWeapon(cache.ped)

    local rifle = nil
    if HasPedGotWeapon(cache.ped, game.rifleName, false) then
        local rifleValid, rifleAmmo = GetAmmoInClip(cache.ped, game.rifleName)
        if rifleValid then
            activeState?.rifleClipAmmo = rifleAmmo
        end

        rifle = {
            selected = selectedWeapon == joaat(game.rifleName),
            currentAmmo = getClipAmmo(activeState?.rifleClipAmmo, game.rifleName),
            totalAmmo = GetAmmoInPedWeapon(cache.ped, game.rifleName),
            keybind = Keybinds.rifle.currentKey,
        }
    end

    local pistolValid, pistolAmmo = GetAmmoInClip(cache.ped, game.pistolName)
    if pistolValid then
        activeState?.pistolClipAmmo = pistolAmmo
    end

    local pistol = {
        selected = selectedWeapon == joaat(game.pistolName),
        currentAmmo = getClipAmmo(activeState?.pistolClipAmmo, game.pistolName),
        totalAmmo = GetAmmoInPedWeapon(cache.ped, game.pistolName),
        keybind = Keybinds.pistol.currentKey,
    }

    local sendData = {
        rifle = rifle,
        pistol = pistol,
        axe = {
            selected = selectedWeapon == joaat(game.meleeName),
            count = 1,
            keybind = Keybinds.axe.currentKey,
        },
        blunt = {
            count = config.numJoints - (activeState?.numJointsUsed or 0),
            keybind = Keybinds.blunt.currentKey,
        },
        medkit = {
            count = (game.war and game.war.pulls or config.numMedKitItems) - (activeState?.numMedKitsUsed or 0),
            keybind = Keybinds.medkit.currentKey,
        },
        smoke = {
            selected = selectedWeapon == joaat(sharedConfig.smokeGrenadeName),
            count = GetAmmoInPedWeapon(cache.ped, sharedConfig.smokeGrenadeName),
            keybind = Keybinds.smoke.currentKey,
        },
        vest = {
            count = config.numArmorItems - (activeState?.numArmorsUsed or 0),
            keybind = Keybinds.vest.currentKey,
        },
        repairkit = {
            count = config.numRepairKits - (activeState?.numRepairKitsUsed or 0),
            keybind = Keybinds.repairkit.currentKey,
        },
    }

    if game.war then
        sendData.blunt, sendData.repairkit, sendData.smoke = nil, nil, nil
    end

    if lib.table.matches(game.lastSentInventoryData, sendData) then
        return
    end

    ui:setHopoutsHotbarVisible(true)
    ui:setHopoutsHotbarData(sendData)
    game.lastSentInventoryData = sendData
end

---@param game HopOutClientState
local scoreboardHeld, scoreboardRequest = false, 0
local function showHopoutsScoreboard(game)
    scoreboardRequest = scoreboardRequest + 1
    local request = scoreboardRequest

    local ok, scoreboardData = pcall(lib.callback.await, 'hopouts:server:getScoreboardData', false)
    if
        not ok
        or not scoreboardHeld
        or request ~= scoreboardRequest
        or CurrentGame ~= game
        or game.state ~= 'ACTIVE'
        or type(scoreboardData) ~= 'table'
        or type(scoreboardData.players) ~= 'table'
    then
        return
    end

    local teams = {}

    for teamName, teamData in pairs(game.teams) do
        local players = {}
        for playerSrc, playerData in pairs(teamData.players) do
            local playerScoreboardData = scoreboardData.players[playerSrc]
                or scoreboardData.players[tostring(playerSrc)]
            if playerScoreboardData then
                table.insert(players, {
                    id = playerData.userId,
                    source = playerSrc,
                    isTalking = playerData.isTalking == true,
                    disconnected = playerData.disconnected == true,
                    username = playerData.name,
                    deaths = playerScoreboardData.deaths or playerData.totalDeaths,
                    kills = playerScoreboardData.kills or playerData.totalKills,
                    ping = playerScoreboardData.ping,
                    avatar = playerData.avatar,
                    damage = playerScoreboardData.damage,
                    headshotPercent = playerScoreboardData.headshotPercent,
                    rank = playerData.rank,
                    callingCard = playerData.callingCard,
                })
            end

            local serverScore = type(scoreboardData.scores) == 'table' and scoreboardData.scores[teamName]
            if serverScore then
                teamData.roundsWon = serverScore
            end
            teams[string.lower(teamName)] = {
                players = players,
                score = teamData.roundsWon or 0,
            }
        end
    end

    ui:setHopoutScoreboardData({
        currentRound = CurrentGame.currentRound,
        teams = teams,
    })
    ui:setHopoutScoreboardVisible(true, false, true)
end

function DisableActiveScoreboard(preserveBlur)
    scoreboardHeld = false
    scoreboardRequest = scoreboardRequest + 1
    ui:setHopoutScoreboardVisible(false, false, true, preserveBlur)
end

lib.addKeybind({
    name = 'hopoutscoreboard',
    description = 'Display Scoreboard',
    defaultKey = 'TAB',
    onPressed = function()
        if CurrentGame and CurrentGame.state == 'ACTIVE' and not IsNuiFocused() then
            scoreboardHeld = true
            showHopoutsScoreboard(CurrentGame)
        end
    end,
    onReleased = function()
        if CurrentGame and CurrentGame.state == 'ACTIVE' then
            DisableActiveScoreboard()
        end
    end,
})

AddEventHandler('ui:closeHeldScoreboard', function()
    if CurrentGame and CurrentGame.state == 'ACTIVE' then
        DisableActiveScoreboard()
    end
end)
