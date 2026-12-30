local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local ui = exports.ui

---@param weaponName string
---@param activeState HopOutClientStateActive
---@param instant boolean
---@param allowVehicle boolean
local function tryEquipWeapon(weaponName, activeState, instant, allowVehicle)
    if cache.vehicle and not allowVehicle then
        return
    end

    local weaponHash = GetHashKey(weaponName)
    local hasWeapon, currentWeaponHash = GetCurrentPedWeapon(cache.ped)
    if hasWeapon and currentWeaponHash == weaponHash then
        SelectMatchWeapon(activeState, `WEAPON_UNARMED`)
        return
    end

    SelectMatchWeapon(activeState, weaponHash)

    if instant then
        return
    end

    lib.requestAnimDict('reaction@intimidation@1h')
    TaskPlayAnim(
        cache.ped,
        'reaction@intimidation@1h',
        'intro',
        8.0,
        8.0,
        config.pullOutGunTimeMsec // 1.2,
        48,
        0.0,
        false,
        false,
        false
    )
    RemoveAnimDict('reaction@intimidation@1h')

    activeState.lastEquippedWeapon = GetGameTimer()
end

---@param game HopOutClientState
---@param beforeRound integer
local function isGameAndRoundValid(game, beforeRound)
    if not CurrentGame or CurrentGame ~= game then
        return false
    end

    if game.state ~= 'ACTIVE' or game.currentRound ~= beforeRound then
        return false
    end

    if game.localPlayer.roundState.isDead or IsEntityDead(cache.ped) then
        return false
    end

    return true
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
local function useBlunt(game, activeState)
    local currentArmor = GetPedArmour(cache.ped)

    if
        currentArmor >= 100
        or activeState.lastUsedBlunt ~= 0
        or activeState.numJointsUsed >= config.numJoints
    then
        return
    end

    if IsPedRagdoll(cache.ped) then
        return
    end

    activeState.lastUsedBlunt = GetGameTimer()

    local beforeRound = game.currentRound

    local finished = ui:progressBar({
        duration = config.bluntTimeMsec,
        label = 'Smoking',
        useWhileDead = false,
        canCancel = true,
        disable = {
            combat = true,
        },
        anim = {
            dict = 'amb@world_human_smoking@male@male_a@enter',
            clip = 'enter',
            flag = 51,
        },
        prop = {
            model = `p_cs_joint_01`,
            bone = 47419,
            pos = vec3(0.015, -0.009, 0.003),
            rot = vec3(55.0, 0.0, 110.0),
        },
    })

    if not isGameAndRoundValid(game, beforeRound) then
        return
    end

    if not finished then
        activeState.lastUsedBlunt = 0
        return
    end

    SetPedArmour(cache.ped, GetPedArmour(cache.ped) + 25)
    activeState.lastUsedBlunt = 0
    activeState.numJointsUsed += 1
end

---@param activeState HopOutClientStateActive
local function useMedKit(activeState)
    local currentHealth = GetEntityHealth(cache.ped)
    if
        currentHealth >= 200
        or GetGameTimer() < (activeState.nextMedKitTime or 0)
        or activeState.healthToGive > 0
        or activeState.numMedKitsUsed
            >= (CurrentGame.war and CurrentGame.war.pulls or config.numMedKitItems)
    then
        return
    end

    activeState.nextMedKitTime = GetGameTimer() + config.medKitCooldownMsec
    lib.requestAnimDict('mp_suicide')
    TaskPlayAnim(cache.ped, 'mp_suicide', 'pill', 2.0, 2.0, 3200, 51, 0, false, false, false)
    RemoveAnimDict('mp_suicide')

    activeState.lastGaveHealth = 0
    activeState.healthToGive = config.healthPerMedkit
    activeState.numMedKitsUsed += 1
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
local function useArmor(game, activeState)
    local currentArmor = GetPedArmour(cache.ped)

    if
        currentArmor >= 100
        or activeState.lastUsedArmor ~= 0
        or activeState.numArmorsUsed >= config.numArmorItems
    then
        return
    end

    if IsPedRagdoll(cache.ped) then
        return
    end

    activeState.lastUsedArmor = GetGameTimer()

    local beforeRound = game.currentRound

    local finished = ui:progressBar({
        duration = config.armorTimeMsec,
        label = 'Applying Armor',
        useWhileDead = false,
        canCancel = true,
        disable = {
            combat = true,
        },
        anim = {
            dict = 'missmic4',
            clip = 'michael_tux_fidget',
            flag = 51,
        },
    })

    if not isGameAndRoundValid(game, beforeRound) then
        return
    end

    if not finished then
        activeState.lastUsedArmor = 0
        return
    end

    SetPedArmour(cache.ped, 100)
    activeState.lastUsedArmor = 0
    activeState.numArmorsUsed += 1
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
local function useRepairKit(game, activeState)
    if activeState.numRepairKitsUsed >= config.numRepairKits or activeState.repairKitVehicle ~= 0 then
        return
    end

    if IsPedRagdoll(cache.ped) then
        return
    end

    local closestVehicle = 0
    local closestVehicleDistance = config.maxRepairDistance

    local playerCoords = GetEntityCoords(cache.ped)
    for _, vehicle in pairs(GetGamePool('CVehicle')) do
        local distanceToVehicle = #(playerCoords - GetEntityCoords(vehicle))
        if distanceToVehicle < closestVehicleDistance then
            closestVehicle = vehicle
            closestVehicleDistance = distanceToVehicle
        end
    end

    if closestVehicle == 0 then
        return
    end

    activeState.repairKitVehicle = closestVehicle

    local beforeRound = game.currentRound

    local finished = ui:progressBar({
        duration = config.repairKitDurationMsec,
        label = 'Repairing Vehicle',
        useWhileDead = false,
        canCancel = true,
        disable = {
            combat = true,
            move = true,
            car = true,
        },
        anim = {
            dict = 'missexile3',
            clip = 'ex03_dingy_search_case_base_michael',
            flag = 1,
        },
    })

    if not isGameAndRoundValid(game, beforeRound) then
        return
    end

    if not finished then
        activeState.repairKitVehicle = 0
        return
    end

    if DoesEntityExist(closestVehicle) then
        local vehicleNetId = NetworkGetNetworkIdFromEntity(closestVehicle)
        if vehicleNetId >= 0 then
            TriggerServerEvent('hopouts:server:repairVehicle', vehicleNetId)
        end
    end

    activeState.repairKitVehicle = 0
    activeState.numRepairKitsUsed += 1
end

---@param itemName string
---@param game HopOutClientState
---@param activeState HopOutClientStateActive
---@param instant boolean
function UseItem(itemName, game, activeState, instant)
    if game.war and (itemName == 'blunt' or itemName == 'repairkit' or itemName == 'smokes') then
        return
    end
    if itemName == 'rifle' then
        tryEquipWeapon(game.rifleName, activeState, instant, false)
    elseif itemName == 'pistol' then
        tryEquipWeapon(game.pistolName, activeState, instant, true)
    elseif itemName == 'smokes' then
        tryEquipWeapon(sharedConfig.smokeGrenadeName, activeState, instant, false)
    elseif itemName == 'melee' then
        tryEquipWeapon(game.meleeName, activeState, instant, false)
    elseif itemName == 'blunt' then
        useBlunt(game, activeState)
    elseif itemName == 'armor' then
        useArmor(game, activeState)
    elseif itemName == 'medkit' then
        useMedKit(activeState)
    elseif itemName == 'repairkit' then
        useRepairKit(game, activeState)
    end
    UpdateInventoryUI(game, activeState)
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
---@param checkUI boolean
function HandleItemKeyBinds(game, activeState, checkUI)
    for controlId = 157, 168 do -- Disables INPUT_SELECT_WEAPON_UNARMED -> INPUT_SELECT_WEAPON_SPECIAL
        DisableControlAction(0, controlId, true)
    end

    if checkUI and (IsPedShooting(cache.ped) or IsPedReloading(cache.ped)) then
        UpdateInventoryUI(game, activeState)
    end
end

local healthPerTime = 4
local healthDelayInterval = config.medKitTimeMsec * healthPerTime / config.healthPerMedkit

---@param activeState HopOutClientStateActive
local function handleMedKit(activeState)
    local currentTime = GetGameTimer()
    if currentTime - activeState.lastGaveHealth < healthDelayInterval then
        return
    end

    local healthToGive = math.min(activeState.healthToGive, healthPerTime)
    local currentHealth = GetEntityHealth(cache.ped)
    if currentHealth < 200 then
        SetEntityHealth(cache.ped, currentHealth + healthToGive)
    end

    activeState.healthToGive -= healthToGive
    activeState.lastGaveHealth = currentTime
end

---@param activeState HopOutClientStateActive
function HandleItemDurationEffects(activeState)
    if activeState.healthToGive ~= 0 then
        handleMedKit(activeState)
    end
end

RegisterNetEvent('hopouts:repairVehicle', function(vehicleNetId)
    if
        not NetworkDoesNetworkIdExist(vehicleNetId) or not NetworkDoesEntityExistWithNetworkId(vehicleNetId)
    then
        return
    end

    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    if vehicle == 0 then
        return
    end

    SetVehicleEngineHealth(vehicle, 9999)
    SetVehiclePetrolTankHealth(vehicle, 9999)
    SetVehicleFixed(vehicle)
end)

---@param name string
---@param description string
---@param defaultKey string
---@param itemName string
---@param ignoredRounds integer[]?
local function registerHopoutBind(name, description, defaultKey, itemName, ignoredRounds)
    return lib.addKeybind({
        name = name,
        description = description,
        defaultKey = defaultKey,
        onPressed = function()
            if not CurrentGame then
                TriggerEvent('hopouts:itemBindPressed', itemName)
                return
            end
            if not CurrentGame.activeState or CurrentGame.state ~= 'ACTIVE' then
                return
            end

            if CurrentGame.localPlayer.roundState.isDead then
                return
            end

            if
                ignoredRounds
                and not CurrentGame.facechecks
                and (
                    (CurrentGame.war and CurrentGame.war.round == 1)
                    or (not CurrentGame.war and lib.table.contains(ignoredRounds, CurrentGame.currentRound))
                )
            then
                return
            end

            if CurrentGame.map.isHopouts then
                UseItem(itemName, CurrentGame, CurrentGame.activeState, true)
            end
        end,
    })
end

Keybinds = {
    rifle = registerHopoutBind('equiprifle', 'Equip Rifle', '1', 'rifle', sharedConfig.pistolOnlyRounds),
    pistol = registerHopoutBind('equippistol', 'Equip Pistol', '2', 'pistol', nil),
    axe = registerHopoutBind('useaxe', 'Use Axe', '3', 'melee', nil),
    vest = registerHopoutBind('usevest', 'Use Vest', '4', 'armor', nil),
    medkit = registerHopoutBind('usemedkit', 'Use Med Kit', '5', 'medkit', nil),
    blunt = registerHopoutBind('useblunt', 'Use Blunt', '6', 'blunt', nil),
    repairkit = registerHopoutBind('userepairkit', 'Use Repair Kit', '7', 'repairkit', nil),
    smoke = registerHopoutBind('usesmoke', 'Use Smoke', '8', 'smokes', nil),
}
