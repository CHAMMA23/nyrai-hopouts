local ui = exports.ui

---@param activeState HopOutClientStateActive
function HandleBigMapSwitching(activeState)
    if IsControlJustPressed(0, 48) then
        activeState.bigMapOpened = not activeState.bigMapOpened
        SetBigmapActive(activeState.bigMapOpened, false)
    end
end

---@param activeState HopOutClientStateActive
function HandleFirstPersonShooting(activeState)
    local currentTime = GetGameTimer()

    local isEnteringVehicle = GetIsTaskActive(cache.ped, 160) or GetIsTaskActive(cache.ped, 163)
    if isEnteringVehicle then
        activeState.lastEnterVehicleTime = currentTime
    end

    -- HACK: If recently entering a vehicle, prevent aiming straight away.
    -- If the player is aiming entering a vehicle, SetFollowVehicleCamViewMode seems to do nothing.
    if currentTime - activeState.lastEnterVehicleTime < 500 then
        DisableControlAction(0, 25, true)
        DisableControlAction(0, 50, true)
        DisableControlAction(0, 68, true)
        DisableControlAction(0, 70, true)
    end

    if cache.vehicle and (IsControlPressed(0, 24) or IsControlPressed(0, 25)) then
        if not activeState.previousVehicleViewMode then
            activeState.previousVehicleViewMode = GetFollowVehicleCamViewMode()
        end
        SetFollowVehicleCamViewMode(4)
    elseif activeState.previousVehicleViewMode then
        SetFollowVehicleCamViewMode(activeState.previousVehicleViewMode)
        activeState.previousVehicleViewMode = nil
    end
end

---@param playerPed integer
---@param playerData table
---@param colorOverride string?
function DrawMatchPlayerName(playerPed, playerData, colorOverride)
    -- Anchor above the head, independent of health bars or the bottom HUD.
    local head = GetPedBoneCoords(playerPed, 31086, 0.0, 0.0, 0.48)
    local shown, x, y = GetScreenCoordFromWorldCoord(head.x, head.y, head.z)
    if shown then
        local color = playerData.color
        local hex = colorOverride or (type(color) == 'table' and color.hex or color)
        if type(hex) ~= 'string' or not hex:match('^#%x%x%x%x%x%x$') then
            hex = '#2cb2c7'
        end
        SetTextFont(4)
        SetTextScale(0.0, 0.30)
        SetTextCentre(true)
        SetTextColour(
            tonumber(hex:sub(2, 3), 16),
            tonumber(hex:sub(4, 5), 16),
            tonumber(hex:sub(6, 7), 16),
            255
        )
        SetTextOutline()
        BeginTextCommandDisplayText('STRING')
        local name = tostring(playerData.name or playerData.username or 'Player'):gsub('~', '')
        local playerIndex = NetworkGetPlayerIndexFromPed(playerPed)
        local id = playerIndex >= 0 and GetPlayerServerId(playerIndex) or nil
        AddTextComponentSubstringPlayerName(id and ('%s #%s'):format(name, id) or name)
        EndTextCommandDisplayText(x, y)
    end
end

---@param playerPed integer
---@param playerData HopOutClientPlayerState
local function checkPlayerNameAndBlip(playerPed, playerData)
    local blip = GetBlipFromEntity(playerPed)
    if blip == 0 then
        blip = AddBlipForEntity(playerPed)
        SetBlipCategory(blip, 7)
        SetBlipSprite(blip, 1)
        SetBlipColour(blip, playerData.color.blip)
        ShowHeadingIndicatorOnBlip(blip, true)

        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(playerData.name)
        EndTextCommandSetBlipName(blip)
    end

    SetBlipRotation(blip, GetEntityHeading(playerPed))

    local state = playerData.roundState
    if state.gamerTag and (state.gamerTagPed ~= playerPed or not IsMpGamerTagActive(state.gamerTag)) then
        RemoveMpGamerTag(state.gamerTag)
        state.gamerTag = nil
    end
    if not state.gamerTag then
        state.gamerTag = CreateFakeMpGamerTag(playerPed, tostring(playerData.name or 'Player'):gsub('~', ''), false, false, '', 0)
        state.gamerTagPed = playerPed
        SetMpGamerTagColour(state.gamerTag, 0, playerData.color.hud)
    end
    SetMpGamerTagVisibility(state.gamerTag, 0, true)
end

---@param game HopOutClientState
-- Automatic for every participant: Hopouts, Facechecks and Wars share this path.
-- Only the server-provided local team is rendered; no staff permission or command.
function EnsureTeamPlayerNameAndBlips(game)
    for playerSrc, playerData in pairs(game.localTeam.players) do
        local playerIndex = GetPlayerFromServerId(playerSrc)
        if playerIndex >= 0 and playerIndex ~= cache.playerId and not playerData.disconnected then
            local playerPed = GetPlayerPed(playerIndex)
            if playerPed ~= 0 then
                local previous = playerData.roundState.outlinePed
                if previous and previous ~= playerPed and DoesEntityExist(previous) then
                    SetEntityDrawOutline(previous, false)
                end
                playerData.roundState.outlinePed = playerPed
                local alive = not playerData.roundState.isDead and not IsEntityDead(playerPed)
                SetEntityDrawOutline(playerPed, alive)
                if alive then
                    checkPlayerNameAndBlip(playerPed, playerData)
                elseif playerData.roundState.gamerTag then
                    SetMpGamerTagVisibility(playerData.roundState.gamerTag, 0, false)
                end
            end
        elseif playerData.roundState.outlinePed then
            local previous = playerData.roundState.outlinePed
            if DoesEntityExist(previous) then
                SetEntityDrawOutline(previous, false)
            end
            playerData.roundState.outlinePed = nil
            if playerData.roundState.gamerTag then
                RemoveMpGamerTag(playerData.roundState.gamerTag)
                playerData.roundState.gamerTag = nil
            end
        end
    end
end

---Wrapper to cancel any active progress bar, if one exists.
---Should never technically error, but I don't like the idea of the entire thread being yeeted if no progress exists.
function CancelAnyProgress()
    if ui:progressActive() then
        pcall(function()
            ui:cancelProgress()
        end)
    end
end
