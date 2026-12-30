local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local shop = exports.shop

---@param vehicle integer
---@param teamName string
local function initHopoutVehicle(vehicle, teamName)
    SetVehicleModKit(vehicle, 0)
    SetVehicleMod(vehicle, 11, 2, false)
    SetVehicleMod(vehicle, 13, 2, false)
    SetVehicleMod(vehicle, 12, 2, false)
    SetVehicleMod(vehicle, 15, 3, false)
    ToggleVehicleMod(vehicle, 18, true)

    SetVehicleRadioEnabled(vehicle, false)
    SetVehRadioStation(vehicle, 'OFF')

    local vehicleColor = sharedConfig.colors[teamName]?.vehicle
    if vehicleColor then
        SetVehicleColours(vehicle, vehicleColor, vehicleColor)
    end
    if teamName == 'Red' or teamName == 'Green' then
        SetVehicleCustomPrimaryColour(vehicle, 49, 199, 44)
        SetVehicleCustomSecondaryColour(vehicle, 49, 199, 44)
    end

    for extraId = 1, 13 do
        if DoesExtraExist(vehicle, extraId) and IsVehicleExtraTurnedOn(vehicle, extraId) then
            SetVehicleExtra(vehicle, extraId, true)
        end
    end

    SetVehicleLivery(vehicle, 0)

    ---@type HopOutClientConfigVehicleMod?
    local vehicleMods = config.vehicleMods[GetEntityModel(vehicle)]
    if not vehicleMods then
        return
    end

    if vehicleMods.spoiler then
        SetVehicleMod(vehicle, 0, vehicleMods.spoiler, false)
    end

    if vehicleMods.enabledExtras then
        for _, extraId in pairs(vehicleMods.enabledExtras) do
            SetVehicleExtra(vehicle, extraId, false)
        end
    end
end

---@param game HopOutClientState
function EnsureVehicleStates(game)
    -- TODO: This ideally would be done with state bags, however trying to match the behaviour of R* scripts.
    -- To see if this alliviates the reliability concerns of server side spawning. If rubbish we'll switch back.
    -- This is based off a limited investigation into sync nodes and how update intervals may lead to race conditions?
    -- Use of decors is intentional as their update interval is on par with the slowest nodes.
    for teamName, teamData in pairs(game.teams) do
        for _, vehicleNetId in pairs(teamData.vehicleNetIds) do
            if
                NetworkDoesNetworkIdExist(vehicleNetId) and NetworkDoesEntityExistWithNetworkId(vehicleNetId)
            then
                local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
                if vehicle ~= 0 and NetworkHasControlOfEntity(vehicle) then
                    if not DecorGetBool(vehicle, 'hopoutInit') then
                        initHopoutVehicle(vehicle, teamName)
                        DecorSetBool(vehicle, 'hopoutInit', true)
                    end
                end
            end
        end
    end
end

DecorRegister('hopoutInit', 2)

---@param game HopOutClientState
function HandleLocalVehicleLivery(game)
    if cache.vehicle == 0 then
        return
    end

    if GetPedInVehicleSeat(cache.vehicle, -1) ~= cache.ped then
        return
    end

    local modelHash = GetEntityModel(cache.vehicle)
    local liveryData = game.vehicleLiveries[modelHash]
    if not liveryData then
        return
    end

    if game.lastSkinnedVehicle ~= cache.vehicle or GetVehicleLivery(cache.vehicle) ~= liveryData.index then
        shop:ApplySelectedVehicleSkin(cache.vehicle, liveryData.spawncode)
        game.lastSkinnedVehicle = cache.vehicle
    end
end

---@param activeState HopOutClientStateActive
function HandleAntiVDM(activeState)
    if activeState.ragdollStartTime == 0 then
        if IsPedRagdoll(cache.ped) then
            activeState.ragdollStartTime = GetGameTimer()
        end
        return
    end

    if not IsPedRagdoll(cache.ped) then
        activeState.ragdollStartTime = 0
        return
    end

    local currentTime = GetGameTimer()

    local durationRagdoll = currentTime - activeState.ragdollStartTime
    local lastByCarTime = currentTime - activeState.lastHitByCarTime

    if durationRagdoll < config.maxRagdollTimeMsec or lastByCarTime > 2500 then
        return
    end

    ClearPedTasksImmediately(cache.ped)
    activeState.ragdollStartTime = 0
end
