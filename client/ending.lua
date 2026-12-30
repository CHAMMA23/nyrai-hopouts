-- The latest end scenes are protected. This adapter uses their readable UI
-- contracts, appearance service and winner camera configuration.
local ui = exports.ui
local config = require 'config.client'
local scene

local function cleanup()
    local old = scene
    scene = nil
    if old then
        ui:closeWheel()
    end
    ui:setMatchWinnerVisible(false)
    ui:setRequestDoubleVisible(false)
    if not old then
        return
    end
    for _, ped in ipairs(old.peds) do
        if DoesEntityExist(ped) then
            DeleteEntity(ped)
        end
    end
    if old.camera and DoesCamExist(old.camera) then
        RenderScriptCams(false, false, 0, true, false)
        DestroyCam(old.camera, false)
    end
    ClearFocus()
    FreezeEntityPosition(cache.ped, false)
    SetEntityVisible(cache.ped, true, false)
    SetPlayerControl(cache.playerId, true, 0)
end

function ShowMatchEndPresentation(game, stage, data, remaining)
    if not game or type(data) ~= 'table' then
        return
    end
    cleanup()
    game.keepResultCamera = stage == 'double'
    if game == CurrentGame then
        SwitchGameToState(game, 'WINNER_PREVIEW')
    end
    game.keepResultCamera = nil
    DisableActiveScoreboard(stage == 'double')
    DisableActiveMadeUIs(game)
    ui:setRoundMvpVisible(false)
    ui:setSwitchSizesVisible(false)
    ui:setChatInputVisible(false)
    if stage ~= 'double' then
        TriggerScreenblurFadeOut(0)
        ClearTimecycleModifier()
    end
    ui:setMatchEndedVisible(false)
    local active = { peds = {}, bySource = {}, deadline = GetGameTimer() + remaining }
    scene = active
    FreezeEntityPosition(cache.ped, true)
    SetEntityVisible(cache.ped, false, false)
    SetPlayerControl(cache.playerId, false, 0)
    DoScreenFadeIn(250)
    if stage == 'double' then
        EnsureMatchResultCamera(game)
        ui:setRequestDoubleTeams(data.teams)
        ui:setRequestDoubleVisible(true, true)
        CreateThread(function()
            while scene == active do
                UpdateWarScoreboardCamera(game)
                ui:setRequestDoubleCountdown(
                    math.max(0, math.ceil((active.deadline - GetGameTimer()) / 1000))
                )
                Wait(200)
            end
        end)
        return
    end

    local base = data.coords
    local angle = math.rad(base.w or 0)
    local forward, right =
        vec3(-math.sin(angle), math.cos(angle), 0), vec3(math.cos(angle), math.sin(angle), 0)
    local origin = vec3(base.x, base.y, base.z)
    for index, player in ipairs(data.players) do
        if scene ~= active then
            return
        end
        local model = joaat(player.appearance and player.appearance.model or 'mp_m_freemode_01')
        local loaded = pcall(lib.requestModel, model, 4000)
        if scene ~= active then
            SetModelAsNoLongerNeeded(model)
            return
        end
        if loaded then
            local offset = config.winnerPreviewOffsets[index].pedOffset
            local coords = origin + right * offset.x + forward * offset.y + vec3(0, 0, offset.z)
            local ped = CreatePed(4, model, coords.x, coords.y, coords.z, base.w or 0, false, false)
            SetModelAsNoLongerNeeded(model)
            if ped ~= 0 then
                active.peds[#active.peds + 1] = ped
                if player.source then
                    active.bySource[player.source] = ped
                end
                SetEntityInvincible(ped, true)
                FreezeEntityPosition(ped, true)
                SetBlockingOfNonTemporaryEvents(ped, true)
                if player.appearance then
                    exports.appearance:setPedAppearance(ped, player.appearance)
                end
                TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CHEERING', 0, true)
            end
        end
    end
    if scene ~= active then
        return
    end
    local camera = config.winnerPreviewCamera
    local position = origin + forward * camera.distance + vec3(0, 0, camera.height)
    active.camera = CreateCamWithParams(
        'DEFAULT_SCRIPTED_CAMERA',
        position.x,
        position.y,
        position.z,
        0,
        0,
        0,
        camera.fov,
        true,
        0
    )
    PointCamAtCoord(active.camera, base.x, base.y, base.z + camera.pointHeight)
    RenderScriptCams(true, false, 0, true, false)
    ui:setMatchWinnerData(data)
    ui:setMatchWinnerVisible(true)
    CreateThread(function()
        local nextUi = 0
        while scene == active do
            HideHudAndRadarThisFrame()
            DisableAllControlActions(0)
            EnableControlAction(0, 29, true) -- Emote wheel during the victory scene.
            if GetGameTimer() >= nextUi then
                local width, height = GetActiveScreenResolution()
                local positions = {}
                for index, ped in ipairs(active.peds) do
                    local coords = GetEntityCoords(ped)
                    local shown, x, y = GetScreenCoordFromWorldCoord(
                        coords.x,
                        coords.y,
                        coords.z + config.winnerPreviewOffsets[index].cardHeight
                    )
                    positions[index] =
                        { x = shown and x * width or -1000, y = y * height, scale = height / 1080 }
                end
                ui:setMatchWinnerPositions(positions)
                nextUi = GetGameTimer() + 50
            end
            Wait(0)
        end
    end)
end

function CleanupMatchPresentation()
    cleanup()
end

exports('getVictoryPed', function()
    return scene and scene.bySource and scene.bySource[cache.serverId]
end)

RegisterNetEvent('hopouts:victoryEmote', function(source, emote)
    local active = scene
    local ped = active and active.bySource and active.bySource[source]
    if ped then
        exports.shop:playSceneEmote(ped, emote, function()
            return scene == active
        end)
    end
end)

RegisterNetEvent('hopouts:endPresentation', function(stage, data, remaining)
    ShowMatchEndPresentation(CurrentGame, stage, data, remaining)
end)

RegisterNetEvent('hopouts:doubleCount', function(team, count)
    ui:setRequestDoubleTeamCount(team, count)
end)
AddEventHandler('hopouts:stopGame', cleanup)
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        cleanup()
    end
end)

RegisterCleanupHandler('WINNER_PREVIEW', function(game)
    cleanup()
    if not game.keepResultCamera then
        CleanupScoreboardCameras(game)
    end
end)
