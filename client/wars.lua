local spectator
local stagingReturn, transferredReturn
local stageRevision = 0
local ui = exports.ui

RegisterNetEvent('wars:stage', function(coords)
    if CurrentGame or spectator then
        return
    end
    stageRevision = stageRevision + 1
    local revision = stageRevision
    stagingReturn = stagingReturn or GetEntityCoords(cache.ped)
    transferredReturn = nil
    exports.core:TeleportToCoords(coords)
    if revision ~= stageRevision then
        return
    end
    FreezeEntityPosition(cache.ped, false)
    SetEntityInvincible(cache.ped, true)
    SetPlayerControl(cache.playerId, true, 0)
end)

RegisterNetEvent('wars:leaveStaging', function(restore)
    stageRevision = stageRevision + 1
    local point = stagingReturn
    stagingReturn = nil
    if restore and point and not CurrentGame and not spectator then
        exports.core:TeleportToCoords(point)
        FreezeEntityPosition(cache.ped, false)
        SetEntityInvincible(cache.ped, false)
        SetPlayerControl(cache.playerId, true, 0)
    elseif not restore then
        transferredReturn = point
    end
end)

local function hideMatchUi()
    ui:setHopoutsGameStatsVisible(false)
    ui:setHopoutsTeammatesVisible(false, false)
    ui:setCompassVisible(false)
    ui:setHopoutsHotbarVisible(false)
    ui:setRifleFfaHotbarVisible(false)
    ui:setVitalsVisible(false)
    ui:setCombatReportVisible(false)
    ui:setRoundMvpVisible(false)
end

local function clearScene(current, preserveSky)
    CleanupMatchPresentation()
    ui:setHopoutScoreboardVisible(false, false, false, true)
    ui:setMatchEndedVisible(false)
    ui:setRequestDoubleVisible(false)
    if not preserveSky and current.game.scoreboardCamera and current.game.scoreboardCamera ~= 0 then
        CleanupScoreboardCameras(current.game)
    end
end

RegisterNetEvent('wars:spectatorState', function(data)
    local current = spectator
    if not current or type(data) ~= 'table' then
        return
    end
    current.snapshot = data
    current.deadline = GetGameTimer() + data.remaining
    local phase = data.phase .. ':' .. (data.stage or '') .. ':' .. data.round
    local cinematic = data.phase == 'scoreboard'
        or data.phase == 'war_lock'
        or data.phase == 'war_victory'
        or data.phase == 'ending'
        or data.phase == 'switching'
    local keepSky = current.cinematic and cinematic and data.stage ~= 'winner'
    current.cinematic = cinematic
    if phase ~= current.phase then
        clearScene(current, keepSky)
        current.phase = phase
        current.game.map = {
            centerPosition = vector3(
                data.map.centerPosition.x,
                data.map.centerPosition.y,
                data.map.centerPosition.z
            ),
            initialRadius = data.map.initialRadius,
        }
        hideMatchUi()
        if cinematic then
            ui:hideTextUI()
            EnsureMatchResultCamera(current.game)
            if data.phase == 'ending' and data.stage == 'elo' and data.elo then
                ui:setMatchEndedData(data.elo)
                ui:setMatchEndedVisible(true)
            elseif data.phase == 'ending' and data.presentation then
                ShowMatchEndPresentation(current.game, data.stage, data.presentation, data.remaining)
            else
                ui:setHopoutScoreboardVisible(true, false)
            end
        else
            SetCamActive(current.camera, true)
            RenderScriptCams(true, false, 0, true, true)
            TriggerScreenblurFadeOut(0)
            ui:setHopoutsGameStatsVisible(true)
            ui:setHopoutsTeammatesVisible(true, true)
            ui:setCompassVisible(true)
            ui:setTextUI({
                title = 'WAR SPECTATOR',
                subtitle = 'F: Freecam / player · ← →: Cycle · Backspace: Exit',
            })
        end
        -- End-scene cleanup restores normal player state; observers remain hidden.
        SetEntityVisible(cache.ped, false, false)
        FreezeEntityPosition(cache.ped, true)
        SetEntityInvincible(cache.ped, true)
    end
    ui:setHopoutScoreboardData({ currentRound = data.round, teams = data.teams })
    if not cinematic then
        for _, team in pairs(data.teams) do
            for _, player in ipairs(team.players) do
                local index = GetPlayerFromServerId(player.source)
                player.isTalking = index >= 0 and NetworkIsPlayerTalking(index)
                if index >= 0 then
                    player.onFoot = GetVehiclePedIsIn(GetPlayerPed(index), false) == 0
                end
            end
        end
        ui:setHopoutsTeammatesData(data.teams.red.players, data.teams.blue.players)
        ui:setHopoutsGameStatsData({
            currentRound = data.round,
            durationInSeconds = math.ceil(data.remaining / 1000),
            localTeam = 'red',
            teams = data.teams,
        })
        ui:setHopoutsGameStatsTimeFrozen(data.frozen)
    end
end)

RegisterNetEvent('wars:notice', function(message)
    ui:notify({ text = message, type = 'inform', duration = 5000 })
end)

local function stop()
    if not spectator then
        return
    end
    local old = spectator
    spectator = nil
    clearScene(old)
    hideMatchUi()
    ui:setWarSpectatorVisible(false)
    SetPlayerControl(cache.playerId, true, 0)
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(old.camera, false)
    ClearFocus()
    SetEntityVisible(cache.ped, true, false)
    SetEntityCollision(cache.ped, true, true)
    FreezeEntityPosition(cache.ped, false)
    SetEntityInvincible(cache.ped, false)
    exports.core:TeleportToCoords(old.returnCoords)
    ui:enableMenu()
    ui:hideTextUI()
    ui:setVitalsVisible(true)
    ui:setWatermarkMicVisible(true)
end
RegisterNetEvent('wars:stopSpectating', stop)

RegisterNetEvent('wars:spectate', function(data)
    if spectator or CurrentGame then
        return
    end
    ui:closeMenu()
    local center = vector3(data.center.x, data.center.y, data.center.z)
    local point = center + vector3(0, 0, 55)
    local camera = CreateCamWithParams(
        'DEFAULT_SCRIPTED_CAMERA',
        point.x,
        point.y,
        point.z,
        -35.0,
        0.0,
        0.0,
        65.0,
        true,
        2
    )
    spectator = {
        camera = camera,
        returnCoords = transferredReturn or GetEntityCoords(cache.ped),
        game = { war = {}, scoreboardCamera = 0 },
        data = data,
        position = point,
        rotation = vector3(-35, 0, 0),
        target = 0,
    }
    local current = spectator
    transferredReturn = nil
    ui:setWarSpectatorVisible(true)
    hideMatchUi()
    SetEntityVisible(cache.ped, false, false)
    FreezeEntityPosition(cache.ped, true)
    SetEntityInvincible(cache.ped, true)
    if not exports.core:TeleportToCoords(point, false, { cameraOnly = true }) then
        stop()
        return
    end
    if spectator ~= current then
        return
    end
    SetEntityCollision(cache.ped, false, false)
    RenderScriptCams(true, false, 0, true, true)
    ui:setVitalsVisible(false)
    ui:setTextUI({
        title = 'WAR SPECTATOR',
        subtitle = 'F: Freecam / player · ← →: Cycle · WASD: Move · Q/E: Height · Shift: Faster · Backspace: Exit',
    })
    CreateThread(function()
        while spectator == current do
            Wait(0)
            HideHudAndRadarThisFrame()
            if current.cinematic then
                UpdateWarScoreboardCamera(current.game)
                if IsDisabledControlJustPressed(0, 177) then
                    lib.callback.await('wars:server:action', false, 'stopSpectating', {})
                    break
                end
                goto continue
            end
            if IsNuiFocused() then
                goto continue
            end
            DisableAllControlActions(0)
            if IsDisabledControlJustPressed(0, 177) then
                lib.callback.await('wars:server:action', false, 'stopSpectating', {})
                break
            end
            local direction = IsDisabledControlJustPressed(0, 175) and 1
                or IsDisabledControlJustPressed(0, 174) and -1
                or 0
            if IsDisabledControlJustPressed(0, 23) then
                current.target = current.target == 0 and 1 or 0
                direction = current.target > 0 and 1 or 0
                current.target = current.target > 0 and 0 or current.target
            end
            if direction ~= 0 and #data.players > 0 then
                current.target = ((current.target + direction - 1) % #data.players) + 1
                local target = data.players[current.target]
                local coords = lib.callback.await('wars:server:target', false, target.source)
                if spectator ~= current then
                    break
                end
                if coords then
                    current.position = vector3(coords.x, coords.y, coords.z + 3)
                    SetFocusPosAndVel(coords.x, coords.y, coords.z, 0.0, 0.0, 0.0)
                end
            end
            local target = data.players[current.target]
            local index = target and GetPlayerFromServerId(target.source) or -1
            if index >= 0 then
                local ped = GetPlayerPed(index)
                local coords = GetEntityCoords(ped)
                current.position = GetOffsetFromEntityInWorldCoords(ped, 0.0, -4.0, 2.0)
                SetCamCoord(camera, current.position.x, current.position.y, current.position.z)
                PointCamAtEntity(camera, ped, 0.0, 0.0, 0.5, true)
                SetFocusPosAndVel(coords.x, coords.y, coords.z, 0.0, 0.0, 0.0)
            else
                StopCamPointing(camera)
                local rotation = current.rotation
                rotation = vector3(
                    math.max(-85, math.min(85, rotation.x - GetDisabledControlNormal(0, 2) * 5)),
                    0,
                    rotation.z - GetDisabledControlNormal(0, 1) * 5
                )
                local yaw, pitch = math.rad(rotation.z), math.rad(rotation.x)
                local forward = vector3(
                    -math.sin(yaw) * math.cos(pitch),
                    math.cos(yaw) * math.cos(pitch),
                    math.sin(pitch)
                )
                local right = vector3(math.cos(yaw), math.sin(yaw), 0)
                local delta = forward * -GetDisabledControlNormal(0, 31)
                    + right * GetDisabledControlNormal(0, 30)
                if IsDisabledControlPressed(0, 44) then
                    delta = delta + vector3(0, 0, -1)
                end
                if IsDisabledControlPressed(0, 38) then
                    delta = delta + vector3(0, 0, 1)
                end
                local position = current.position
                    + delta * GetFrameTime() * (IsDisabledControlPressed(0, 21) and 70 or 20)
                local offset = position - center
                if #offset > data.radius + 100 then
                    position = center + offset / #offset * (data.radius + 100)
                end
                current.position, current.rotation = position, rotation
                SetCamCoord(camera, position.x, position.y, position.z)
                SetCamRot(camera, rotation.x, rotation.y, rotation.z, 2)
                SetFocusPosAndVel(position.x, position.y, position.z, 0.0, 0.0, 0.0)
            end
            local teams = current.snapshot and current.snapshot.teams or {}
            for teamName, team in pairs(teams) do
                for _, player in ipairs(team.players or {}) do
                    if player.isAlive and not player.disconnected then
                        local playerIndex = GetPlayerFromServerId(player.source)
                        if playerIndex >= 0 then
                            local ped = GetPlayerPed(playerIndex)
                            if ped ~= 0 then
                                local color = current.target == 0
                                        and (teamName == 'blue' and '#4A90E2' or '#2cb2c7')
                                    or nil
                                DrawMatchPlayerName(ped, player, color)
                            end
                        end
                    end
                end
            end
            ::continue::
        end
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then
        stop()
        if stagingReturn then
            exports.core:TeleportToCoords(stagingReturn)
            FreezeEntityPosition(cache.ped, false)
            SetEntityInvincible(cache.ped, false)
        end
    end
end)
