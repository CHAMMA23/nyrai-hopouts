local config = require 'config.client' ---@type HopOutClientConfig
local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig
local smokeConfig = require '@core.data.smokes'

---@param activeState HopOutClientStateActive
function HandleGunDelayedPull(activeState)
    if activeState.lastEquippedWeapon == 0 then
        return
    end

    local currentTime = GetGameTimer()
    if currentTime - activeState.lastEquippedWeapon < config.pullOutGunTimeMsec then
        DisablePlayerFiring(cache.playerId, true)
    else
        activeState.lastEquippedWeapon = 0
    end
end

-- Track the actual owned projectile instead of searching a nearby prop by
-- model. A server-approved launch also catches throws missed by IsPedShooting.
RegisterNetEvent('hopouts:smokeLaunched', function(token)
    local active = CurrentGame and CurrentGame.activeState
    if active then
        active.smokeLaunch = token
        active.nativeSmokeSearch = active.nativeSmokeSearch or GetGameTimer()
    end
end)

function HandleSmokeGrenadesThrowing(active)
    if #active.pendingSmokes > 0 then
        return
    end
    -- Grenade throws need not report IsPedShooting. Look while this weapon is
    -- equipped and during the server-approved search after an automatic switch.
    local now = GetGameTimer()
    if GetSelectedPedWeapon(cache.ped) == joaat(sharedConfig.smokeGrenadeName) then
        active.nativeSmokeWatchUntil = now + 5000
    end
    if not active.nativeSmokeSearch and now > (active.nativeSmokeWatchUntil or 0) then
        return
    end
    local found, coords, object =
        GetProjectileNearPed(cache.ped, joaat(sharedConfig.smokeGrenadeName), 80.0, true)
    if not found then
        found, coords =
            GetProjectileNearPedCoords(cache.ped, joaat(sharedConfig.smokeGrenadeName), 80.0, true)
        object = 0
    end
    if found and coords then
        active.pendingSmokes[1] = {
            timeThrown = active.nativeSmokeSearch or GetGameTimer(),
            object = object ~= 0 and DoesEntityExist(object) and object or nil,
            coords = coords,
        }
        -- The server never sent 'hopouts:smokeLaunched', so smokes were never created.
        -- Our own projectile was found: that is the launch.
        active.smokeLaunch = active.smokeLaunch or true
        active.nativeSmokeSearch = nil
    elseif active.nativeSmokeSearch and now - active.nativeSmokeSearch > 4500 then
        if active.smokeLaunch then
            print('^3[hopouts] Smoke tracking timed out without an owned projectile position.^7')
        end
        active.nativeSmokeSearch, active.smokeLaunch = nil, nil
    end
end

function HandleSmokeGrenades(active)
    for index = #active.pendingSmokes, 1, -1 do
        local smoke = active.pendingSmokes[index]
        local exists = smoke.object and DoesEntityExist(smoke.object)
        if exists then
            smoke.coords = GetEntityCoords(smoke.object)
        else
            local found, coords =
                GetProjectileNearPedCoords(cache.ped, joaat(sharedConfig.smokeGrenadeName), 80.0, true)
            if found then
                smoke.coords = coords
            end
        end
        local elapsed = GetGameTimer() - smoke.timeThrown
        -- Keep the last valid position if the engine removes the projectile.
        -- Do not treat its first frame (before physics starts) as a landed throw.
        if
            active.smokeLaunch
            and smoke.coords
            and (
                elapsed >= 2500
                or elapsed >= 500
                    and (not exists or HasEntityCollidedWithAnything(smoke.object) or GetEntitySpeed(
                        smoke.object
                    ) < 0.2 and GetEntityHeightAboveGround(smoke.object) < 0.3)
            )
        then
            TriggerServerEvent('hopouts:server:createSmoke', smoke.coords)
            if exists then
                DeleteEntity(smoke.object)
            end
            table.remove(active.pendingSmokes, index)
            active.smokeLaunch, active.nativeSmokeSearch = nil, nil
        elseif elapsed > 6000 then
            table.remove(active.pendingSmokes, index)
            active.smokeLaunch = nil
        end
    end
end

---@param game HopOutClientState
---@param object integer
local function isSmokeStillValid(game, object)
    return game.activeState and lib.table.contains(game.activeState.createdSmokes, object)
end

---@param game HopOutClientState
---@param object integer
---@param duration integer
---@param fadeIn boolean
local function fadeObject(game, object, duration, fadeIn)
    local startTime = GetGameTimer()
    while true do
        if not isSmokeStillValid(game, object) then
            return
        end

        local elapsed = (GetGameTimer() - startTime) / duration

        local alphaElapsed = fadeIn and elapsed or 1.0 - elapsed
        local alpha = math.min(math.max(math.round(255 * alphaElapsed), 0), 255)

        SetEntityAlpha(object, alpha, false)

        if elapsed >= 1.0 then
            break
        end

        Wait(0)
    end
end

local function createAnimatedSmoke(game, coords, item)
    local activeState = game.activeState
    local baseModel = lib.requestModel(joaat(item.model))
    local layerModel = lib.requestModel(joaat(item.animation.model))
    if CurrentGame ~= game or game.activeState ~= activeState then
        SetModelAsNoLongerNeeded(baseModel)
        SetModelAsNoLongerNeeded(layerModel)
        return
    end
    local objects = {}
    for _, model in ipairs({ baseModel, layerModel }) do
        local object = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, false, false, false)
        SetModelAsNoLongerNeeded(model)
        FreezeEntityPosition(object, true)
        SetEntityCollision(object, false, false)
        SetEntityAlpha(object, 0, false)
        objects[#objects + 1] = object
        activeState.createdSmokes[#activeState.createdSmokes + 1] = object
    end
    local startTime, lastBase, lastLayer = GetGameTimer(), -1, -1
    while
        CurrentGame == game
        and game.activeState == activeState
        and isSmokeStillValid(game, objects[1])
        and isSmokeStillValid(game, objects[2])
    do
        local elapsed = GetGameTimer() - startTime
        if elapsed >= 17000 then
            break
        end
        local envelope = math.min(1, elapsed / 200, (17000 - elapsed) / 1000)
        -- Keep the original opaque cloud throughout the hold. Only the color layer moves.
        -- Entity opacity uses 51-point steps; don't send redundant alpha changes.
        local baseAlpha = math.floor(envelope * 5 + 0.5) * 51
        local pulse = (1 + math.sin(elapsed / item.animation.period * math.pi * 2)) / 2
        local layerAlpha = math.floor(envelope * (1 + pulse * 2) + 0.5) * 51
        if baseAlpha ~= lastBase then
            SetEntityAlpha(objects[1], baseAlpha, false)
            lastBase = baseAlpha
        end
        if layerAlpha ~= lastLayer then
            SetEntityAlpha(objects[2], layerAlpha, false)
            lastLayer = layerAlpha
        end
        SetEntityHeading(objects[2], (elapsed * item.animation.turnsPerSecond * 0.36) % 360)
        Wait(50)
    end
    -- Round cleanup owns removed handles; only release objects still in this round's list.
    for _, object in ipairs(objects) do
        for index, smoke in ipairs(activeState.createdSmokes) do
            if smoke == object then
                table.remove(activeState.createdSmokes, index)
                DeleteEntity(object)
                break
            end
        end
    end
end

---@param game HopOutClientState
---@param coords vector3
local function createSmoke(game, coords, smokeId)
    local activeState = game.activeState
    local item = smokeConfig.items[smokeId]
    if item and item.animation then
        return createAnimatedSmoke(game, coords, item)
    end
    local modelHash = lib.requestModel(joaat(item and item.model or smokeConfig.defaultModel))
    if CurrentGame ~= game or game.activeState ~= activeState then
        SetModelAsNoLongerNeeded(modelHash)
        return
    end

    local object = CreateObjectNoOffset(modelHash, coords.x, coords.y, coords.z, false, false, false)
    SetModelAsNoLongerNeeded(modelHash)

    FreezeEntityPosition(object, true)
    SetEntityCollision(object, false, false)
    SetEntityAlpha(object, 0, false)

    table.insert(game.activeState.createdSmokes, object)

    fadeObject(game, object, 200, true)
    Wait(15000)
    fadeObject(game, object, 1000, false)
    if game.activeState == activeState and isSmokeStillValid(game, object) then
        for index, smoke in ipairs(activeState.createdSmokes) do
            if smoke == object then
                table.remove(activeState.createdSmokes, index)
                break
            end
        end
        DeleteEntity(object)
    end
end

---@param coords vector3
RegisterNetEvent('hopouts:createSmoke', function(coords, smokeId)
    if CurrentGame and CurrentGame.activeState then
        createSmoke(CurrentGame, coords, smokeId)
    end
end)

---@param activeState HopOutClientStateActive
function HandleMeleeSprint(activeState)
    local selectedWeapon = GetSelectedPedWeapon(cache.ped)
    -- Adapt the readable fist lock-on delay to our existing active-state loop.
    if selectedWeapon ~= activeState.lastLockonWeapon then
        activeState.lastLockonWeapon = selectedWeapon
        activeState.fistLockonUntil = selectedWeapon == `WEAPON_UNARMED`
            and GetGameTimer() + config.noFistLockOnTimeMsec or 0
    end
    local blockLockon = GetGameTimer() < (activeState.fistLockonUntil or 0)
    if blockLockon or activeState.fistLockonBlocked then
        SetPlayerLockon(cache.playerId, not blockLockon)
        activeState.fistLockonBlocked = blockLockon
    end
    local shouldRunFaster = selectedWeapon == joaat(CurrentGame.meleeName)

    if shouldRunFaster then
        if not activeState.hasSprintModifier then
            SetRunSprintMultiplierForPlayer(cache.playerId, 1.2)
            activeState.hasSprintModifier = true
        end
    else
        if activeState.hasSprintModifier then
            SetRunSprintMultiplierForPlayer(cache.playerId, 1.0)
            activeState.hasSprintModifier = false
        end
    end
end

-- Keep hotbar bindings aligned with server-authorized replacements and restores.
local gangWeapons = require '@core.data.gang-weapons'
RegisterNetEvent('core:client:activityWeapons', function(weapons)
    local game = CurrentGame
    if not game then return end
    for _, slot in ipairs({ 'rifle', 'pistol' }) do
        local field = slot .. 'Name'
        local current = game[field]
        local definition = gangWeapons[current]
        local replacement
        if definition and not weapons[current] and weapons[definition.base] then
            replacement = definition.base
        elseif not weapons[current] then
            for name, item in pairs(gangWeapons) do
                if item.type == slot and item.base == current and weapons[name] then
                    replacement = name
                    break
                end
            end
        end
        if replacement then
            game[field] = replacement
            if game.activeState then game.activeState[slot .. 'ClipAmmo'] = nil end
            game.lastSentInventoryData = nil
        end
    end
end)
