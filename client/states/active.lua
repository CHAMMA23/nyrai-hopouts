local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local ui = exports.ui

---@param game HopOutClientState
local function handleTimecycleExit(game)
    local timeElapsed = GetGameTimer() - game.clearTimecycleTime
    local ratio = timeElapsed / config.timecycleEndDurationMsec
    if ratio > 1.0 then
        ClearTimecycleModifier()
        game.clearTimecycleTime = nil
    else
        SetTimecycleModifierStrength(math.min(1.0 - ratio, config.zoneMaxTimecycleStrength))
    end
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
function HandleActiveState(game, activeState)
    MaintainMatchAmmo(activeState)
    if game.clearTimecycleTime then
        handleTimecycleExit(game)
    end

    HandleBigMapSwitching(activeState)
    HandleLocationPings(game)
    HandleHudRedraws(game)

    if game.map.isHopouts then
        HandleSmokeGrenades(activeState)
        HandleMeleeSprint(activeState)
    end

    if activeState.zone then
        HandleZoneDrawing(activeState, activeState.zone)
    end

    if game.localPlayer.roundState.isDead then
        HandleSpectating(game, activeState)
    else
        HandleLocationPingsCreation(game)

        if game.map.isHopouts then
            HandleItemDurationEffects(activeState)
            HandleSmokeGrenadesThrowing(activeState)
            HandleGunDelayedPull(activeState)
            HandleFirstPersonShooting(activeState)
            HandleAntiVDM(activeState)
        end

        HandleItemKeyBinds(game, activeState, game.map.isHopouts)

        if activeState.zone then
            HandleZoneDamage(game, activeState, activeState.zone)
        end

        CheckDeathState(game, activeState)
        HandleDamageSyncQueue(activeState)
    end

    EnsureTeamPlayerNameAndBlips(game)
    EnsureVehicleStates(game)
    HandlePlayerDamageOverrides(game)

    HandleLocalVehicleLivery(game)
end

---@param game HopOutClientState
local function switchToActiveState(game)
    SwitchGameToState(game, 'ACTIVE')
    if not game.matchFrozen then
        FreezeEntityPosition(cache.ped, false)
        SetPlayerControl(cache.playerId, true, 0)
    end
    for name, ammo in pairs(game.roundLoadout or {}) do
        if not HasPedGotWeapon(cache.ped, joaat(name), false) then
            GiveWeaponToPed(cache.ped, joaat(name), ammo, false, false)
        end
    end
    ui:setCombatReportVisible(false)
    exports.gamechat:setChatInputDisabled(false)
    exports.gamechat:restoreChatState()

    if game.map.isHopouts then
        game.clearTimecycleTime = GetGameTimer()
    end

    RedrawScoreboardHud(game)

    if game.map.isHopouts then
        UpdateInventoryUI(game, game.activeState)
        UseItem('pistol', game, game.activeState, true)
    else
        SetCurrentPedWeapon(cache.ped, GetHashKey(sharedConfig.weaponName), true)
    end
end

---@param zone HopOutClientZoneState?
---@return HopOutClientStateActive
local function initActiveState(zone)
    ---@type HopOutClientStateActive
    return {
        previousVehicleViewMode = nil,
        bigMapOpened = false,
        zone = zone,
        lastGaveHealth = 0,
        healthToGive = 0,
        lastUsedBlunt = 0,
        lastUsedArmor = 0,
        pendingSmokes = {},
        createdSmokes = {},
        numArmorsUsed = 0,
        numMedKitsUsed = 0,
        numJointsUsed = 0,
        numRepairKitsUsed = 0,
        hasOutOfZoneTimecycle = false,
        lastEquippedWeapon = 0,
        showingGasMovingIn = false,
        specatingPlayerSrc = nil,
        cachedSpectatePlayerData = nil,
        hasSpectateUI = false,
        playerDamages = {},
        lastSentDamages = 0,
        pistolClipAmmo = -1,
        rifleClipAmmo = -1,
        endRepairKitTime = 0,
        repairKitVehicle = 0,
        hasSprintModifier = false,
        previousViewMode = nil,
        ragdollStartTime = 0,
        lastEnterVehicleTime = 0,
        lastHitByCarTime = 0,
    }
end

---@param roundEndTime integer
---@param zones HopOutClientZoneData[]?
RegisterNetEvent('hopouts:startRound', function(roundEndTime, zones)
    if CurrentGame then
        CurrentGame.roundEndTime = roundEndTime

        CurrentGame.activeState = initActiveState(zones and {
            currentIndex = 1,
            -- Reveal the next circle after the readable mode-specific delay.
            -- Keep the current boundary visible and damage active throughout.
            nextZoneVisibleAt = GetGameTimer() + (CurrentGame.war and 0
                or (CurrentGame.facechecks and config.facechecksZoneFirstShownDelayMsec
                    or config.zoneFirstShownDelayMsec)),
            lastZonePosition = CurrentGame.map.centerPosition,
            lastZoneRadius = CurrentGame.map.initialRadius,
            zones = zones,
            radiusBlip = nil,
            radiusBlipEdge = nil,
            nextRadiusBlip = nil,
            lastDamagedTime = 0,
            currentPosition = CurrentGame.map.centerPosition,
            currentRadius = CurrentGame.map.initialRadius,
        } or nil)

        if CurrentGame.activeState.zone then
            ShowNextZoneBlips(CurrentGame.activeState.zone)
        end

        switchToActiveState(CurrentGame)
    end
end)

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
function CleanupActiveState(game, activeState)
    if activeState.fistLockonBlocked then SetPlayerLockon(cache.playerId, true) end
    if activeState.zone then
        RemoveBlip(activeState.zone.radiusBlip)
        RemoveBlip(activeState.zone.radiusBlipEdge)
        RemoveBlip(activeState.zone.nextRadiusBlip)
    end

    if activeState.hasSprintModifier then
        SetRunSprintMultiplierForPlayer(cache.playerId, 1.0)
        activeState.hasSprintModifier = false
    end

    for _, smokeData in pairs(activeState.pendingSmokes) do
        DeleteEntity(smokeData.object)
    end
    table.wipe(activeState.pendingSmokes)

    for _, object in pairs(activeState.createdSmokes) do
        DeleteEntity(object)
    end
    table.wipe(activeState.createdSmokes)

    if activeState.showingGasMovingIn then
        ui:setGasMovingVisible(false)
        activeState.showingGasMovingIn = false
    end

    TryStopSpectate(game, activeState)

    if activeState.previousViewMode then
        SetFollowPedCamViewMode(activeState.previousViewMode)
        activeState.previousViewMode = nil
    end

    game.activeState = nil
end

---@param winningTeamName string
RegisterNetEvent('hopouts:increaseRoundsWon', function(winningTeamName)
    if CurrentGame then
        CurrentGame.teams[winningTeamName]?.roundsWon += 1
    end
end)

RegisterCleanupHandler('ACTIVE', function()
    CancelAnyProgress()
end)
