local sharedConfig = require 'config.shared' ---@type HopOutSharedConfig

local devmenu = exports.devmenu

---@type string?
local newMapName = nil
---@type HopOutSharedConfigMap
local newMapConfig = nil
local selectedTeamIndex = 1
---@type integer[]
local createdEntities = {}

local pedModel = `mp_m_freemode_01`
local vehicleModel = `kuruma`

local isDebuggingSpawns = false
local isDebuggingRadius = false

local peds = {}
local vehicles = {}

local function deleteEntities()
    for _, entity in pairs(createdEntities) do
        DeleteEntity(entity)
    end
end

local function initPreviewEntity(entity)
    FreezeEntityPosition(entity, true)
    SetEntityCollision(entity, false, false)
end

local function redrawEntities()
    deleteEntities()

    lib.requestModel(pedModel)
    lib.requestModel(vehicleModel)

    for _, teamSpawn in pairs(newMapConfig.teamSpawns) do
        for _, playerCoords in pairs(teamSpawn.players) do
            local ped = CreatePed(
                0,
                pedModel,
                playerCoords.x,
                playerCoords.y,
                playerCoords.z,
                playerCoords.w,
                false,
                false
            )
            initPreviewEntity(ped)
            table.insert(createdEntities, ped)
        end

        if teamSpawn.vehicles then
            for _, vehicleCoords in pairs(teamSpawn.vehicles) do
                local vehicle = CreateVehicle(
                    vehicleModel,
                    vehicleCoords.x,
                    vehicleCoords.y,
                    vehicleCoords.z,
                    vehicleCoords.w,
                    false,
                    false
                )
                initPreviewEntity(vehicle)
                SetVehicleColours(vehicle, 1, 1)
                table.insert(createdEntities, vehicle)
            end
        end
    end

    SetModelAsNoLongerNeeded(pedModel)
    SetModelAsNoLongerNeeded(vehicleModel)
end

---@param isHopouts boolean
local function initEditorMenu(isHopouts)
    newMapName = nil
    newMapConfig = {
        isHopouts = isHopouts,
        centerPosition = vector3(0.0, 0.0, 0.0),
        initialRadius = 0.0,
        teamSpawns = {},
    }
    redrawEntities()
end

local function previewRandomZones()
    ---@type HopOutClientZoneData[][]
    local debugZones = lib.callback.await('hopouts:server:getDebugZones', nil)

    for zoneIndex, zones in pairs(debugZones) do
        for _, zoneData in pairs(zones) do
            local blip = AddBlipForRadius(
                zoneData.position.x,
                zoneData.position.y + zoneIndex * 600.0,
                zoneData.position.z,
                zoneData.radius
            )
            SetRadiusBlipEdge(blip, true)
        end
    end
end

local function createDebugSpawns()
    lib.requestModel(pedModel)
    lib.requestModel(vehicleModel)

    for _, mapData in pairs(sharedConfig.maps) do
        for _, teamData in pairs(mapData.teamSpawns) do
            for _, position in pairs(teamData.players) do
                local ped =
                    CreatePed(0, pedModel, position.x, position.y, position.z, position.w, false, false)
                FreezeEntityPosition(ped, true)
                table.insert(peds, ped)
            end

            if teamData.vehicles then
                for _, position in pairs(teamData.vehicles) do
                    local vehicle = CreateVehicle(
                        vehicleModel,
                        position.x,
                        position.y,
                        position.z,
                        position.w,
                        false,
                        false
                    )
                    FreezeEntityPosition(vehicle, true)
                    table.insert(vehicles, vehicle)
                end
            end
        end
    end

    SetModelAsNoLongerNeeded(pedModel)
    SetModelAsNoLongerNeeded(vehicleModel)
end

local function deleteDebugSpawns()
    for _, ped in pairs(peds) do
        DeleteEntity(ped)
    end

    for _, vehicle in pairs(vehicles) do
        DeleteEntity(vehicle)
    end
end

local function debugRadiusThread()
    while isDebuggingSpawns do
        for _, mapData in pairs(sharedConfig.maps) do
            local scale = mapData.initialRadius * 2.0
            DrawMarker(
                1,
                mapData.centerPosition.x,
                mapData.centerPosition.y,
                mapData.centerPosition.z - 100.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                scale,
                scale,
                500.0,
                255,
                255,
                0,
                150,
                false,
                false,
                2,
                false,
                nil,
                nil,
                false
            )
        end
        Wait(0)
    end
end

local function mainMenu()
    if WarMenu.MenuButton('~b~Create Hopouts Map', 'hopouts_editor') then
        initEditorMenu(true)
    end

    if WarMenu.Button('Start Test Hopouts Game') then
        TriggerServerEvent('hopouts:server:startTestGame', 'hopouts')
    end

    if WarMenu.Button('Start Test Wingman Game') then
        TriggerServerEvent('hopouts:server:startTestGame', 'wingman')
    end

    if WarMenu.MenuButton('~b~Create TDM Map', 'hopouts_editor') then
        initEditorMenu(false)
    end

    WarMenu.MenuButton('Start Test TDM Game', 'tdm_maps')

    if WarMenu.Button('~b~Preview Random Zones') then
        previewRandomZones()
    end

    if WarMenu.CheckBox('Debug Spawns', isDebuggingSpawns) then
        isDebuggingSpawns = not isDebuggingSpawns
        if isDebuggingSpawns then
            createDebugSpawns()
        else
            deleteDebugSpawns()
        end
    end

    if WarMenu.CheckBox('Debug Radius', isDebuggingRadius) then
        isDebuggingRadius = not isDebuggingRadius
        if isDebuggingRadius then
            Citizen.CreateThread(debugRadiusThread)
        end
    end

    if WarMenu.Button('Join Disconnected Game') then
        TriggerServerEvent('ranked:server:reconnectToMatch', true)
    end
end

---@param mapConfig HopOutSharedConfigMap
---@param teamSpawn HopOutSharedConfigMapSpawn
local function isTeamSpawnValid(mapConfig, teamSpawn)
    if mapConfig.isHopouts then
        return #teamSpawn.players >= 4 and #teamSpawn.vehicles >= 2
    else
        return #teamSpawn.players >= 1
    end
end

local function displayZone()
    local scale = newMapConfig.initialRadius * 2.0
    DrawMarker(
        1,
        newMapConfig.centerPosition.x,
        newMapConfig.centerPosition.y,
        newMapConfig.centerPosition.z - 100.0,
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
        255,
        100,
        false,
        false,
        2,
        false,
        nil,
        nil,
        false
    )
end

local function startSubmitMap()
    if not newMapName then
        exports.ui:notify({ text = 'You must set a map name.', type = 'error' })
        return
    end

    if #newMapConfig.centerPosition < 1 then
        exports.ui:notify({ text = 'You must set a zone center.', type = 'error' })
        return
    end

    if newMapConfig.initialRadius < 1 then
        exports.ui:notify({ text = 'You must set an initial radius.', type = 'error' })
        return
    end

    if #newMapConfig.teamSpawns < 2 then
        exports.ui:notify({ text = 'You must set up at least 2 team spawn locations.', type = 'error' })
        return
    end

    for index, teamSpawn in pairs(newMapConfig.teamSpawns) do
        if not isTeamSpawnValid(newMapConfig, teamSpawn) then
            exports.ui:notify({ text = ('Location %s team spawn is invalid.'):format(index), type = 'error' })
            return
        end
    end

    print('Client Backup:', newMapName, json.encode(newMapConfig))

    if lib.callback.await('hopouts:server:uploadMap', nil, newMapName, newMapConfig) then
        initEditorMenu(newMapConfig.isHopouts)
    else
        exports.ui:notify({ text = 'Failed to upload map. Report this to a developer.', type = 'error' })
    end
end

local function editorMenu()
    displayZone()

    local namePressed, nameInput = WarMenu.InputButton(
        'Map Name',
        nil,
        newMapName,
        nil,
        newMapName and ('~g~%s'):format(newMapName) or '~r~N/A'
    )
    if namePressed and nameInput then
        newMapName = nameInput
    end

    if
        WarMenu.Button('Set Zone Center', #newMapConfig.centerPosition < 1.0 and '~r~N/A' or '~g~Configured')
    then
        newMapConfig.centerPosition = GetEntityCoords(cache.ped)
    end

    local radiusPressed, radiusInput = WarMenu.InputButton(
        'Set Zone Radius',
        nil,
        newMapConfig.initialRadius,
        nil,
        newMapConfig.initialRadius < 1.0 and '~r~N/A' or ('~g~%s'):format(newMapConfig.initialRadius)
    )
    if radiusPressed and radiusInput then
        newMapConfig.initialRadius = tonumber(radiusInput) or 0.0
    end

    local isSpawnpointsInvalid = #newMapConfig.teamSpawns < 2
    for _, teamSpawn in pairs(newMapConfig.teamSpawns) do
        isSpawnpointsInvalid = isSpawnpointsInvalid or not isTeamSpawnValid(newMapConfig, teamSpawn)
    end

    WarMenu.MenuButton(
        'Edit Team Spawns',
        'hopouts_spawns',
        isSpawnpointsInvalid and '~r~Invalid' or '~g~Valid'
    )

    if WarMenu.Button('~b~Submit Map', 'Uploads the map.') then
        startSubmitMap()
    end

    if WarMenu.Button('~r~Reset Map', 'Deletes the map.') then
        initEditorMenu(newMapConfig.isHopouts)
    end
end

local function spawnsMenu()
    displayZone()

    if WarMenu.Button('~b~Add Team Spawn') then
        table.insert(newMapConfig.teamSpawns, {
            players = {},
            vehicles = newMapConfig.isHopouts and {} or nil,
        })
    end

    for index, teamSpawn in pairs(newMapConfig.teamSpawns) do
        if
            WarMenu.MenuButton(
                ('Location %s'):format(index),
                'hopouts_team',
                isTeamSpawnValid(newMapConfig, teamSpawn) and '~g~Valid' or '~r~Invalid'
            )
        then
            selectedTeamIndex = index
        end

        if WarMenu.IsItemHovered() and IsControlJustPressed(0, 214) then
            table.remove(newMapConfig.teamSpawns, index)
            break
        end
    end
end

local function teamMenu()
    displayZone()

    local teamSpawn = newMapConfig.teamSpawns[selectedTeamIndex]
    if not teamSpawn then
        return
    end

    if WarMenu.Button('~b~Add Player Spawn') then
        local playerCoords = GetEntityCoords(cache.ped) + vector3(0.0, 0.0, -1.0)
        table.insert(
            teamSpawn.players,
            vector4(playerCoords.x, playerCoords.y, playerCoords.z, GetEntityHeading(cache.ped))
        )
        redrawEntities()
    end

    for index, playerCoords in pairs(teamSpawn.players) do
        WarMenu.Button(('Player %s'):format(index))
        if WarMenu.IsItemHovered() then
            DrawMarker(
                28,
                playerCoords.x,
                playerCoords.y,
                playerCoords.z + 1.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.7,
                0.7,
                0.7,
                255,
                0,
                0,
                200,
                false,
                false,
                2,
                false,
                nil,
                nil,
                false
            )
            if IsControlJustPressed(0, 214) then
                table.remove(teamSpawn.players, index)
                redrawEntities()
                break
            end
        end
    end

    if teamSpawn.vehicles then
        if WarMenu.Button('~b~Add Vehicle Spawn') then
            local vehicleCoords = GetEntityCoords(cache.ped)
            table.insert(
                teamSpawn.vehicles,
                vector4(vehicleCoords.x, vehicleCoords.y, vehicleCoords.z, GetEntityHeading(cache.ped))
            )
            redrawEntities()
        end

        for index, playerCoords in pairs(teamSpawn.vehicles) do
            WarMenu.Button(('Vehicle %s'):format(index))
            if WarMenu.IsItemHovered() then
                DrawMarker(
                    28,
                    playerCoords.x,
                    playerCoords.y,
                    playerCoords.z,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    0.7,
                    0.7,
                    0.7,
                    255,
                    0,
                    0,
                    200,
                    false,
                    false,
                    2,
                    false,
                    nil,
                    nil,
                    false
                )
                if IsControlJustPressed(0, 214) then
                    table.remove(teamSpawn.vehicles, index)
                    redrawEntities()
                    break
                end
            end
        end
    end
end

local function tdmMapsMenu()
    for mapName, mapData in pairs(sharedConfig.maps) do
        if not mapData.isHopouts then
            if WarMenu.Button(mapName) then
                TriggerServerEvent('hopouts:server:startTestGame', 'tdm', mapName)
                break
            end
        end
    end
end

local function menuDispatch()
    if WarMenu.Begin('hopouts') then
        mainMenu()
        WarMenu.End()
    elseif WarMenu.Begin('hopouts_editor') then
        editorMenu()
        WarMenu.End()
    elseif WarMenu.Begin('hopouts_spawns') then
        spawnsMenu()
        WarMenu.End()
    elseif WarMenu.Begin('hopouts_team') then
        teamMenu()
        WarMenu.End()
    elseif WarMenu.Begin('tdm_maps') then
        tdmMapsMenu()
        WarMenu.End()
    end
    return WarMenu.IsAnyMenuOpened()
end

local function registerMenu()
    devmenu:RegisterSubMenu('Ranked Editor', menuDispatch, function()
        initEditorMenu(true)
        WarMenu.OpenMenu('hopouts')
    end)

    WarMenu.CreateMenu('hopouts', 'Ranked Editor', 'Main Menu')
    WarMenu.CreateSubMenu('hopouts_editor', 'hopouts', 'Map Editor')
    WarMenu.CreateSubMenu('hopouts_spawns', 'hopouts_editor', 'Spawn Editor')
    WarMenu.CreateSubMenu('hopouts_team', 'hopouts_spawns', 'Spawn Editor')
    WarMenu.CreateSubMenu('tdm_maps', 'hopouts', 'TDM Maps')
end

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == 'devmenu' then
        registerMenu()
    end
end)

Citizen.CreateThread(function()
    if GetResourceState('devmenu') == 'started' then
        registerMenu()
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() == resourceName then
        deleteEntities()
        deleteDebugSpawns()
    end
end)
