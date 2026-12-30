local config = require 'config.client' ---@type HopOutClientConfig

local ui = exports.ui

---@param zone HopOutClientZoneState
function ShowNextZoneBlips(zone)
    if zone.nextZoneVisibleAt and GetGameTimer() < zone.nextZoneVisibleAt then return end
    local zoneData = zone.zones[zone.currentIndex]

    if zone.nextRadiusBlip then
        RemoveBlip(zone.nextRadiusBlip)
    end

    zone.nextRadiusBlip =
        AddBlipForRadius(zoneData.position.x, zoneData.position.y, zoneData.position.z, zoneData.radius)
    SetRadiusBlipEdge(zone.nextRadiusBlip, true)
    SetBlipPriority(zone.nextRadiusBlip, 10)
end

---@param activeState HopOutClientStateActive
---@param zone HopOutClientZoneState
function HandleZoneDrawing(activeState, zone)
    if not zone.nextRadiusBlip then ShowNextZoneBlips(zone) end
    local zoneData = zone.zones[zone.currentIndex]

    if zoneData.fixed then
        zone.currentRadius, zone.currentPosition = zoneData.radius, zoneData.position
        if not zone.radiusBlip then
            zone.radiusBlip = AddBlipForRadius(
                zoneData.position.x,
                zoneData.position.y,
                zoneData.position.z,
                zoneData.radius
            )
            SetBlipColour(zone.radiusBlip, 2)
            SetBlipAlpha(zone.radiusBlip, 45)
            zone.radiusBlipEdge = AddBlipForRadius(
                zoneData.position.x,
                zoneData.position.y,
                zoneData.position.z,
                zoneData.radius
            )
            SetRadiusBlipEdge(zone.radiusBlipEdge, true)
        end
        DrawMarker(
            1,
            zoneData.position.x,
            zoneData.position.y,
            zoneData.position.z - 100.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            zoneData.radius * 2.0,
            zoneData.radius * 2.0,
            500.0,
            53,
            230,
            90,
            55,
            false,
            false,
            2,
            false,
            nil,
            nil,
            false
        )
        return
    end
    local networkTime = GetNetworkTime()

    -- Catch up to the current stage after a late frame or a reconnect.
    while networkTime >= zoneData.endTime and zone.currentIndex < #zone.zones do
        zone.lastZonePosition, zone.lastZoneRadius = zoneData.position, zoneData.radius
        zone.currentIndex += 1
        zoneData = zone.zones[zone.currentIndex]
        ShowNextZoneBlips(zone)
    end

    local elapsed = (zoneData.endTime - networkTime) / (zoneData.moveDuration or zoneData.duration)

    local showGasMovingIn = elapsed > 0.9 and elapsed <= 1.0
    if showGasMovingIn then
        if not activeState.showingGasMovingIn then
            ui:setGasMovingVisible(true)
            activeState.showingGasMovingIn = true
        end
    else
        if activeState.showingGasMovingIn then
            ui:setGasMovingVisible(false)
            activeState.showingGasMovingIn = false
        end
    end

    do
        elapsed = math.max(0.0, math.min(elapsed, 1.0))

        local radiusDifference = zone.lastZoneRadius - zoneData.radius
        zone.currentRadius = zoneData.radius + radiusDifference * elapsed

        -- Facechecks shrinks around a fixed center; no direction normalization is needed.
        zone.currentPosition = zoneData.position + (zone.lastZonePosition - zoneData.position) * elapsed

        -- We replace the cone marker with a cylinder, so we can still use the cylinder marker elsewhere.
        local scale = zone.currentRadius * 2.0
        DrawMarker(
            1,
            zone.currentPosition.x,
            zone.currentPosition.y,
            zone.currentPosition.z - 100.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            scale,
            scale,
            500.0,
            0,
            0,
            0,
            204,
            false,
            false,
            2,
            false,
            nil,
            nil,
            false
        )

        if zone.radiusBlip then
            RemoveBlip(zone.radiusBlip)
        end

        zone.radiusBlip = AddBlipForRadius(
            zone.currentPosition.x,
            zone.currentPosition.y,
            zone.currentPosition.z,
            zone.currentRadius
        )
        SetBlipColour(zone.radiusBlip, 22)
        SetBlipAlpha(zone.radiusBlip, 50)

        if zone.radiusBlipEdge then
            RemoveBlip(zone.radiusBlipEdge)
        end

        zone.radiusBlipEdge = AddBlipForRadius(
            zone.currentPosition.x,
            zone.currentPosition.y,
            zone.currentPosition.z,
            zone.currentRadius
        )
        SetRadiusBlipEdge(zone.radiusBlipEdge, true)
    end
end

---@param game HopOutClientState
---@param activeState HopOutClientStateActive
---@param zone HopOutClientZoneState
function HandleZoneDamage(game, activeState, zone)
    if IsEntityDead(cache.ped) then
        return
    end

    local distanceFromZone = #(GetEntityCoords(cache.ped).xy - zone.currentPosition.xy)
    if distanceFromZone > zone.currentRadius then
        local currentTime = GetGameTimer()
        if currentTime - zone.lastDamagedTime > 1000 then
            local timeLeftMsec = game.roundEndTime - GetNetworkTime()

            local damageToTake = 0
            local damageIncreases = game.facechecks and config.facechecksDamageIncreases or config.damageIncreases
            for _, damageIncrease in ipairs(damageIncreases) do
                if timeLeftMsec < damageIncrease.timeLeft then
                    damageToTake = math.max(damageToTake, damageIncrease.health)
                end
            end

            SetEntityHealth(cache.ped, GetEntityHealth(cache.ped) - damageToTake)
            zone.lastDamagedTime = currentTime
        end
    end

    local distanceOutsideRadius = (distanceFromZone - zone.currentRadius) + 2.0
    if distanceOutsideRadius > 0.0 then
        if not activeState.hasOutOfZoneTimecycle then
            SetTimecycleModifier('glasses_red')
            activeState.hasOutOfZoneTimecycle = true
        end

        local strength = math.min(distanceOutsideRadius / 3.0, config.zoneMaxTimecycleStrength)
        SetTimecycleModifierStrength(strength)
    elseif activeState.hasOutOfZoneTimecycle then
        ClearTimecycleModifier()
        activeState.hasOutOfZoneTimecycle = false
    end
end
