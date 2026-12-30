local glm = require 'glm'
local config = require 'config.client' ---@type HopOutClientConfig
local shared = require 'config.shared'

local function pingColor(playerData)
    return playerData.color or shared.colors.Green
end

---@type integer?
local duiTextureDictionary = nil

---@param playerData HopOutClientPlayerState
---@param coords vector3
local function setPlayerPingLocation(playerData, coords, vehicle)
    playerData.roundState.pingLocation = coords
    playerData.roundState.pingVehicle = vehicle

    if not playerData.roundState.pingBlip then
        playerData.roundState.pingBlip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipScale(playerData.roundState.pingBlip, 0.5)
    else
        SetBlipCoords(playerData.roundState.pingBlip, coords.x, coords.y, coords.z)
    end
    SetBlipSprite(playerData.roundState.pingBlip, vehicle and 225 or 1)
    SetBlipColour(playerData.roundState.pingBlip, pingColor(playerData).blip)
end

---@param playerData HopOutClientPlayerState
---@return boolean
local function ensurePingTextureReady(playerData)
    local kind = playerData.roundState.pingVehicle and 'vehicle' or 'location'
    local color = pingColor(playerData).hex
    local key = color .. '_' .. kind
    if playerData.pingTexture and playerData.pingTexture.key ~= key then
        DestroyDui(playerData.pingTexture.duiObject)
        playerData.pingTexture = nil
    end
    if playerData.pingTexture == nil then
        playerData.pingTexture = {
            duiObject = CreateDui(
                'https://cfx-nui-hopouts/web/index.html?color=' .. color:sub(2) .. '&kind=' .. kind,
                64,
                64
            ),
            textureName = nil,
            key = key,
        }
    end

    if playerData.pingTexture.textureName then
        return true
    end

    if IsDuiAvailable(playerData.pingTexture.duiObject) then
        if not duiTextureDictionary then
            duiTextureDictionary = CreateRuntimeTxd(config.pingTextureDict)
        end

        local duiHandle = GetDuiHandle(playerData.pingTexture.duiObject)
        CreateRuntimeTextureFromDuiHandle(duiTextureDictionary, key, duiHandle)

        SendDuiMessage(
            playerData.pingTexture.duiObject,
            json.encode({
                type = 'setIconColor',
                color = color,
            })
        )

        playerData.pingTexture.textureName = key
    end

    return false
end

local function getForwardVector()
    local sin, cos = glm.sincos(glm.rad(GetFinalRenderedCamRot(2)))
    return vec3(-sin.z * math.abs(cos.x), cos.z * math.abs(cos.x), sin.x)
end

---@param game HopOutClientState
function HandleLocationPingsCreation(game)
    if not IsControlJustPressed(0, 348) then
        return
    end

    local startCoords = GetGameplayCamCoord()
    local endCoords = startCoords + getForwardVector() * 1000.0

    local stHandle = StartExpensiveSynchronousShapeTestLosProbe(
        startCoords.x,
        startCoords.y,
        startCoords.z,
        endCoords.x,
        endCoords.y,
        endCoords.z,
        -1,
        cache.ped,
        4
    )
    local status, didHit, hitCoords, _, entity = GetShapeTestResult(stHandle)
    if status == 2 and didHit then
        local vehicle = entity
                and entity ~= 0
                and IsEntityAVehicle(entity)
                and NetworkGetEntityIsNetworked(entity)
                and NetworkGetNetworkIdFromEntity(entity)
            or nil
        TriggerServerEvent('hopouts:server:pingLocation', hitCoords, vehicle)
        setPlayerPingLocation(game.localPlayer, hitCoords, vehicle)
    end
end

---@param game HopOutClientState
function HandleLocationPings(game)
    local width, height = GetActualScreenResolution()
    local screenHeightRatio = width / height

    for _, playerData in pairs(game.localTeam.players) do
        local round = playerData.roundState
        if round.pingLocation and round.pingVehicle then
            local vehicle = NetworkGetEntityFromNetworkId(round.pingVehicle)
            if vehicle ~= 0 and DoesEntityExist(vehicle) then
                round.pingLocation = GetEntityCoords(vehicle)
                SetBlipCoords(
                    round.pingBlip,
                    round.pingLocation.x,
                    round.pingLocation.y,
                    round.pingLocation.z
                )
            end
        end
        if playerData.roundState.pingLocation and ensurePingTextureReady(playerData) then
            local onScreen, screenX, screenY = GetScreenCoordFromWorldCoord(
                playerData.roundState.pingLocation.x,
                playerData.roundState.pingLocation.y,
                playerData.roundState.pingLocation.z
            )
            if onScreen then
                local widthX = 0.02
                local widthY = widthX * screenHeightRatio
                DrawSprite(
                    config.pingTextureDict,
                    playerData.pingTexture.textureName,
                    screenX + widthX / 8.0,
                    screenY + widthY / 8.0,
                    widthX,
                    widthY,
                    0.0,
                    255,
                    255,
                    255,
                    255
                )
            end
        end
    end
end

---@param targetSrc Source
---@param coords vector3
RegisterNetEvent('hopouts:pingLocation', function(targetSrc, coords, vehicle)
    local playerData = CurrentGame?.players[targetSrc]
    if playerData then
        setPlayerPingLocation(playerData, coords, vehicle)
    end
end)
