local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local ui = exports.ui

---@param victimSrc Source
RegisterNetEvent('hopouts:setPlayerSuicide', function(victimSrc)
    if not CurrentGame then
        return
    end

    local victimPlayer = CurrentGame?.players[victimSrc]
    if not victimPlayer then
        return
    end

    victimPlayer.roundState.isDead = true
    victimPlayer.roundState.deaths += 1
    victimPlayer.totalDeaths += 1

    RedrawScoreboardHud(CurrentGame)

    ui:addKillfeed({
        isHeadshot = false,
        weaponType = 'suicide',
        shouldHighlight = cache.serverId == victimSrc,
        killer = {
            id = victimPlayer.userId,
            username = victimPlayer.name,
            bannerImage = victimPlayer.callingCard,
        },
        victim = {
            id = victimPlayer.userId,
            username = victimPlayer.name,
            bannerImage = victimPlayer.callingCard,
        },
    })

    if CurrentGame.localPlayer == victimPlayer then
        TryStartSpectate(CurrentGame)
    end
end)

---@param victimSrc Source
---@param killerSrc Source
---@param weaponType string
---@param isHeadshot boolean
RegisterNetEvent('hopouts:setPlayerKilled', function(victimSrc, killerSrc, weaponType, isHeadshot)
    if not CurrentGame then
        return
    end

    local victimPlayer = CurrentGame.players[victimSrc]
    if victimPlayer then
        victimPlayer.roundState.isDead = true
        victimPlayer.roundState.deaths += 1
        victimPlayer.totalDeaths += 1
    end

    local killerPlayer = CurrentGame.players[killerSrc]
    if killerPlayer then
        killerPlayer.roundState.kills += 1
        killerPlayer.totalKills += 1
    end

    RedrawScoreboardHud(CurrentGame)

    if not victimPlayer or not killerPlayer then
        return
    end

    ui:addKillfeed({
        isHeadshot = isHeadshot,
        weaponType = weaponType,
        shouldHighlight = cache.serverId == killerSrc or cache.serverId == victimSrc,
        killer = {
            id = killerPlayer.userId,
            username = killerPlayer.name,
            bannerImage = killerPlayer.callingCard,
        },
        victim = {
            id = victimPlayer.userId,
            username = victimPlayer.name,
            bannerImage = victimPlayer.callingCard,
        },
    })

    if CurrentGame.localPlayer == victimPlayer then
        TryStartSpectate(CurrentGame)
    end
end)

---@param activeState HopOutClientStateActive
local function syncDamages(activeState)
    TriggerServerEvent('hopouts:server:syncDamages', activeState.playerDamages)
    table.wipe(activeState.playerDamages)
end

local function parseFloat(value)
    local integer = tonumber(value)
    local packedInteger = string.pack('i4', integer or 0)
    return string.unpack('f', packedInteger)
end

---@param name string
---@param data integer[]
AddEventHandler('gameEventTriggered', function(name, data)
    if name ~= 'CEventNetworkEntityDamage' then
        return
    end

    local activeState = CurrentGame?.activeState
    if not activeState then
        return
    end

    local victimId = data[1]
    local damagerId = data[2]
    local damage = parseFloat(data[3])
    local victimDestroyed = data[6] == 1
    local isHeadShot = data[11] == 1

    if
        victimId ~= cache.ped
        or damagerId == victimId
        or not IsEntityAPed(damagerId)
        or not IsPedAPlayer(damagerId)
    then
        return
    end

    local damagerPlayerIndex = NetworkGetPlayerIndexFromPed(damagerId)
    if damagerPlayerIndex == -1 then
        return
    end

    local damagerPlayerSrc = GetPlayerServerId(damagerPlayerIndex)
    local damagerPlayer = CurrentGame.players[damagerPlayerSrc]
    if not damagerPlayer then
        return
    end

    local healthTaken = damage
    if victimDestroyed and healthTaken > 100 then
        healthTaken -= 100
    end

    print(
        ('%s #%s hit you for %s damage (headshot %s, died %s).'):format(
            damagerPlayer.name,
            damagerPlayer.userId,
            healthTaken,
            isHeadShot and 'yes' or 'no',
            victimDestroyed and 'yes' or 'no'
        )
    )

    activeState.playerDamages[damagerPlayerSrc] = (activeState.playerDamages[damagerPlayerSrc] or 0)
        + healthTaken

    if victimDestroyed then
        syncDamages(activeState)
    end
end)

---@param killerPlayerSrc any
AddEventHandler('core:criticalHeadshotApplying', function(killerPlayerSrc)
    local activeState = CurrentGame?.activeState
    if not activeState or not killerPlayerSrc then
        return
    end

    local killerPlayer = CurrentGame.players[killerPlayerSrc]
    if not killerPlayer then
        return
    end

    local currentHealth = math.max(GetEntityHealth(cache.ped) - 100, 0) + GetPedArmour(cache.ped)
    if currentHealth <= 0 then
        return
    end

    print(
        ('%s #%s hit you for %s damage (headshot yes, died yes).'):format(
            killerPlayer.name,
            killerPlayer.userId,
            currentHealth
        )
    )

    activeState.playerDamages[killerPlayerSrc] = (activeState.playerDamages[killerPlayerSrc] or 0)
        + currentHealth

    syncDamages(activeState)
end)

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
function CheckDeathState(game, activeState)
    if game.boundZone and not IsEntityDead(cache.ped) and not game.boundZone.insideZone then
        SetEntityHealth(cache.ped, 0)
    end
end

---@param attackerPlayerSrcString string
---@param damage number
---@param isHeadShot boolean
RegisterNetEvent('hopouts:applyDamage', function(attackerPlayerSrcString, damage, isHeadShot)
    local attackerPlayerSrc = tonumber(attackerPlayerSrcString)
    local activeState = CurrentGame?.activeState

    if not activeState or not attackerPlayerSrc or IsEntityDead(cache.ped) then
        return
    end

    local attackerPlayerIndex = GetPlayerFromServerId(attackerPlayerSrc)
    if attackerPlayerIndex == -1 then
        return
    end

    local attackerPlayerPed = GetPlayerPed(attackerPlayerIndex)
    if attackerPlayerPed == 0 then
        return
    end

    local healthBefore = math.max(GetEntityHealth(cache.ped) - 100, 0) + GetPedArmour(cache.ped)
    ApplyDamageToPed(cache.ped, damage, true)

    local healthAfter = math.max(GetEntityHealth(cache.ped) - 100, 0) + GetPedArmour(cache.ped)
    local healthChange = math.max(healthBefore - healthAfter, 0)

    local attacker = CurrentGame.players[attackerPlayerSrc]
    if attacker and healthChange > 0 then
        print(
            ('%s #%s hit you for %s damage (headshot %s, died %s) [2].'):format(
                attacker.name,
                attacker.userId,
                math.floor(healthChange + 0.5),
                isHeadShot and 'yes' or 'no',
                healthAfter <= 0 and 'yes' or 'no'
            )
        )
    end

    activeState.playerDamages[attackerPlayerSrc] = (activeState.playerDamages[attackerPlayerSrc] or 0)
        + healthChange

    -- Plays the hitmarker sound if YOU are the victim (this is what was requested, I know)
    exports.ui:playAudio(isHeadShot and 'headshot' or 'hitmarker', isHeadShot and 0.4 or 0.5, false)

    if healthAfter <= 0 then
        syncDamages(activeState)
    end
end)

---@param isReset boolean
function SetupDamageModifiers(isReset)
    SetWeaponDamageModifier(`WEAPON_RUN_OVER_BY_CAR`, 0.00000001)

    local multiplier = isReset and 1.0 or 0.0001
    SetWeaponDamageModifier(joaat(sharedConfig.pistolName), multiplier)
    SetWeaponDamageModifier(joaat(sharedConfig.rifleName), multiplier)

    -- Use the same complete registry as the inventory and server damage handler.
    for name, weaponData in pairs(exports.core:GetWeapons()) do
        if weaponData.type == 'pistol' or weaponData.type == 'rifle' then
            SetWeaponDamageModifier(joaat(name), multiplier)
        elseif weaponData.type == 'melee' then
            SetWeaponDamageModifier(joaat(name), isReset and 1.0 or 0.6)
        end
    end
end

---@param activeState HopOutClientStateActive
function HandleDamageSyncQueue(activeState)
    if not next(activeState.playerDamages) then
        return
    end

    local currentTime = GetGameTimer()
    if currentTime - activeState.lastSentDamages < config.damageSyncFrequencyMsec then
        return
    end

    activeState.lastSentDamages = currentTime
    syncDamages(activeState)
end

---@param game HopOutClientState
function HandlePlayerDamageOverrides(game)
    for _, playerData in pairs(game.players) do
        local playerIndex = GetPlayerFromServerId(playerData.source)
        if playerIndex >= 0 then
            local playerPed = GetPlayerPed(playerIndex)
            if playerPed ~= 0 then
                SetPedResetFlag(playerPed, 187, true) -- CPED_RESET_FLAG_PreventAllMeleeTakedowns
            end
        end
    end
end

AddEventHandler('entityDamaged', function(victimEntity, culpritEntity, weaponHash)
    if weaponHash ~= `WEAPON_RUN_OVER_BY_CAR` then
        return
    end

    if victimEntity ~= cache.ped or culpritEntity == cache.ped then
        return
    end

    CurrentGame?.activeState?.lastHitByCarTime = GetGameTimer()
end)
