-- NYRA-I community wars: war rooms, team assignment and staff controls.
-- Matches run on the shared hopouts engine (exports.ranked:StartCustomMatch).
local core = exports.core
local Guard = require '@core.modules.guard'
local config = require 'config.server'

local MAX_ROOMS = 20
local rooms = {}          -- [id] = room
local roomOf = {}         -- [src] = id
local subscribers = {}    -- [src] = true (war page open)
local spectating = {}     -- [src] = roomId
local nextRoomId = 1000

local function online(src) return src and src > 0 and GetPlayerPing(src) > 0 end

local function roleOf(src)
    if IsPlayerAceAllowed(src, 'nyra-i.admin') then return 2 end
    if IsPlayerAceAllowed(src, 'nyra-i.waradmin') or Guard.isStaff(src) then return 1 end
    return 0
end

local function mapList()
    local list = {}
    local ok, shared = pcall(require, 'config.shared')
    local maps = ok and shared.maps or {}
    for name in pairs(config.availableMaps or {}) do
        local data = maps[name]
        if data and data.teamSpawns then
            list[#list + 1] = { id = name, label = data.label or name, image = data.image or ('locations/%s.webp'):format(name:lower():gsub('%s+', '_')) }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end
local maps = mapList()
local mapById = {}
for _, map in ipairs(maps) do mapById[map.id] = map end

local function countPlayers(room)
    local n = 0
    for _ in pairs(room.players) do n = n + 1 end
    return n
end

local function teamCount(room, team)
    local n = 0
    for _, p in pairs(room.players) do
        if p.team == team then n = n + 1 end
    end
    return n
end

local function summary(room)
    return { id = room.id, name = room.name, map = room.map, mapLabel = mapById[room.map] and mapById[room.map].label or room.map, phase = room.phase, count = countPlayers(room), size = room.size }
end

local function roomView(room, src)
    local players = {}
    for playerSrc, p in pairs(room.players) do
        players[#players + 1] = { source = playerSrc, userId = p.userId, name = p.name, username = p.name, avatar = p.avatar, team = p.team }
    end
    local view = summary(room)
    view.owner = room.owner
    view.players = players
    view.scores = room.scores
    view.frozen = room.frozen == true
    view.canManage = room.owner == src or roleOf(src) > 0
    return view
end

local function payloadFor(src)
    local list = {}
    for _, room in pairs(rooms) do list[#list + 1] = summary(room) end
    table.sort(list, function(a, b) return a.id < b.id end)
    local room = rooms[roomOf[src] or -1]
    return { maps = maps, rooms = list, role = roleOf(src), source = src, room = room and roomView(room, src) or nil }
end

local function pushAll()
    for src in pairs(subscribers) do
        if online(src) then TriggerClientEvent('wars:update', src, payloadFor(src)) else subscribers[src] = nil end
    end
    for _, room in pairs(rooms) do
        for src in pairs(room.players) do
            if not subscribers[src] and online(src) then TriggerClientEvent('wars:update', src, payloadFor(src)) end
        end
    end
end

local function canManage(src, room)
    return room and (room.owner == src or roleOf(src) > 0)
end

local function stopSpectating(src, silent)
    local roomId = spectating[src]
    if not roomId then return end
    spectating[src] = nil
    core:SetPlayerRoutingBucket(src, 0)
    Player(src).state:set('activityOwner', nil, true)
    if not silent and online(src) then TriggerClientEvent('wars:stopSpectating', src) end
end

local function leaveRoom(src)
    local room = rooms[roomOf[src] or -1]
    roomOf[src] = nil
    if not room then return end
    room.players[src] = nil
    if Player(src).state.activityOwner == 'wars' then Player(src).state:set('activityOwner', nil, true) end
    if online(src) then TriggerClientEvent('wars:leaveStaging', src, true) end
    if room.owner == src then
        local nextOwner = next(room.players)
        if nextOwner then room.owner = nextOwner else rooms[room.id] = nil end
    end
end

local function disband(room, message)
    for src in pairs(room.players) do
        roomOf[src] = nil
        if Player(src).state.activityOwner == 'wars' then Player(src).state:set('activityOwner', nil, true) end
        if online(src) then
            TriggerClientEvent('wars:leaveStaging', src, true)
            if message then TriggerClientEvent('wars:notice', src, message) end
        end
    end
    for src, id in pairs(spectating) do
        if id == room.id then stopSpectating(src) end
    end
    if room.matchId then pcall(function() exports.ranked:EndMatchForStaff(room.matchId) end) end
    rooms[room.id] = nil
end

local function joinRoom(src, room, team)
    local player = core:GetPlayer(src)
    if not player then return false, 'Player not loaded' end
    if roomOf[src] and roomOf[src] ~= room.id then leaveRoom(src) end
    local activity = Player(src).state.activityOwner
    if activity and activity ~= 'wars' then return false, 'Leave your current activity first (/leave).' end
    room.players[src] = room.players[src] or { userId = player.userId, name = player.username, avatar = core:GetAvatar(player), team = team or 'unassigned' }
    roomOf[src] = room.id
    Player(src).state:set('activityOwner', 'wars', true)
    return true
end

local function startWar(src, room, randomTeams)
    if room.phase ~= 'waiting' then return false, 'This war already started.' end
    if not mapById[room.map] then return false, 'Select a map first.' end
    local teamA, teamB = {}, {}
    if randomTeams then
        local pool = {}
        for playerSrc, p in pairs(room.players) do
            if p.team ~= 'spectator' then pool[#pool + 1] = playerSrc end
        end
        for i = #pool, 2, -1 do
            local j = math.random(i)
            pool[i], pool[j] = pool[j], pool[i]
        end
        for i, playerSrc in ipairs(pool) do
            local team = (i % 2 == 1) and 'Blue' or 'Red'
            room.players[playerSrc].team = team
        end
    end
    for playerSrc, p in pairs(room.players) do
        if online(playerSrc) then
            if p.team == 'Blue' then teamA[#teamA + 1] = playerSrc elseif p.team == 'Red' then teamB[#teamB + 1] = playerSrc end
        end
    end
    if #teamA == 0 or #teamB == 0 then return false, 'Both teams need at least one player.' end
    if #teamA > room.size or #teamB > room.size then return false, ('Teams are limited to %s players.'):format(room.size) end

    for _, playerSrc in ipairs(teamA) do Player(playerSrc).state:set('activityOwner', nil, true) end
    for _, playerSrc in ipairs(teamB) do Player(playerSrc).state:set('activityOwner', nil, true) end
    local matchId, err = exports.ranked:StartCustomMatch(teamA, teamB, room.map, 'war:' .. room.id, {
        ranked = true, statMode = 'war', winCoins = randomTeams and (config.randomWarWinCoins or 100) or nil,
    })
    if not matchId then
        for _, playerSrc in ipairs(teamA) do Player(playerSrc).state:set('activityOwner', 'wars', true) end
        for _, playerSrc in ipairs(teamB) do Player(playerSrc).state:set('activityOwner', 'wars', true) end
        return false, err or 'Unable to start the war.'
    end
    room.matchId = matchId
    room.phase = 'active'
    room.scores = { Red = 0, Blue = 0 }
    for _, playerSrc in ipairs(teamA) do TriggerClientEvent('wars:leaveStaging', playerSrc, false) end
    for _, playerSrc in ipairs(teamB) do TriggerClientEvent('wars:leaveStaging', playerSrc, false) end
    core:Log('INFO', ('War "%s" (#%s) started on %s'):format(room.name, room.id, room.map), src)
    return true
end

local function spectate(src, room)
    if not room.matchId then return false, 'This war has not started.' end
    if Player(src).state.activityOwner and not roomOf[src] then return false, 'Leave your current activity first (/leave).' end
    local bucket = exports.ranked:GetMatchBucket(room.matchId)
    local center = exports.ranked:GetMatchCenter(room.matchId)
    if not bucket or not center then return false, 'This war has ended.' end
    spectating[src] = room.id
    core:SetPlayerRoutingBucket(src, bucket)
    Player(src).state:set('activityOwner', 'wars', true)
    local players = {}
    for _, p in ipairs(exports.ranked:GetMatchPlayers(room.matchId) or {}) do
        players[#players + 1] = { source = p.source, name = p.username, team = p.team }
    end
    TriggerClientEvent('wars:spectate', src, { id = room.id, center = { x = center.x, y = center.y, z = center.z }, players = players })
    return true
end

local actions = {}

function actions.unsubscribe(src) subscribers[src] = nil return true end

function actions.create(src, data)
    if roomOf[src] then return false, 'Leave your current war room first.' end
    local count = 0
    for _ in pairs(rooms) do count = count + 1 end
    if count >= MAX_ROOMS then return false, 'Too many wars are running.' end
    local name = Guard.text(data.name, 1, 60)
    if not name then return false, 'Name your war.' end
    if GetResourceState('profanity') == 'started' then name = exports.profanity:Filter(name) end
    if not mapById[data.map] then return false, 'Select a map to start.' end
    local room = {
        id = nextRoomId, name = name, owner = src, map = data.map,
        size = Guard.toInt(data.size, 1, 10) or 5,
        pulls = Guard.toInt(data.pulls, 0, 25) or 15,
        access = data.access == 'queue' and 'queue' or 'everyone',
        phase = 'waiting', players = {}, scores = { Red = 0, Blue = 0 },
    }
    nextRoomId = nextRoomId + 1
    rooms[room.id] = room
    local ok, err = joinRoom(src, room, 'unassigned')
    if not ok then rooms[room.id] = nil return false, err end
    return true
end

function actions.join(src, data)
    local room = rooms[tonumber(data.id) or -1]
    if not room then return false, 'This war is no longer available.' end
    if room.phase ~= 'waiting' then return spectate(src, room) end
    return joinRoom(src, room, 'unassigned')
end

function actions.leave(src)
    stopSpectating(src)
    leaveRoom(src)
    return true
end

function actions.team(src, data)
    local room = rooms[roomOf[src] or -1]
    if not room or room.phase ~= 'waiting' then return false, 'You are not in a war room.' end
    local target = tonumber(data.target)
    local team = data.team
    if team ~= 'Red' and team ~= 'Blue' and team ~= 'unassigned' and team ~= 'spectator' then return false, 'Invalid team.' end
    if not room.players[target] then return false, 'Player not found.' end
    if target ~= src and not canManage(src, room) then return false, 'Only the owner can move players.' end
    if target == src and roleOf(src) == 0 and room.owner ~= src and (team == 'Red' or team == 'Blue') and room.access == 'queue' then
        return false, 'The war admin assigns teams for this war.'
    end
    if (team == 'Red' or team == 'Blue') and teamCount(room, team) >= room.size and room.players[target].team ~= team then
        return false, 'That team is full.'
    end
    room.players[target].team = team
    return true
end

function actions.kick(src, data)
    local room = rooms[roomOf[src] or -1]
    local target = tonumber(data.target)
    if not canManage(src, room) or not room.players[target] or target == room.owner then return false, 'You cannot kick this player.' end
    leaveRoom(target)
    TriggerClientEvent('wars:notice', target, 'You were removed from the war room.')
    return true
end

function actions.maps(src, data)
    local room = rooms[roomOf[src] or -1]
    local mapId = type(data.maps) == 'table' and data.maps[1]
    if not canManage(src, room) or room.phase ~= 'waiting' then return false, 'You cannot change the map.' end
    if not mapById[mapId] then return false, 'Unknown map.' end
    room.map = mapId
    return true
end

function actions.announce(src)
    local room = rooms[roomOf[src] or -1]
    if not canManage(src, room) then return false, 'Only the owner can announce.' end
    if not Guard.rateLimit(src, 'warAnnounce', 1, 60000) then return false, 'You can announce once per minute.' end
    local player = core:GetPlayer(src)
    TriggerClientEvent('gamechat:addMessage', -1, {
        id = os.time() * 1000 + room.id,
        modeId = 'global_chat',
        userId = player.userId,
        username = player.username,
        text = ('%s · %sv%s on %s. Join now!'):format(room.name, room.size, room.size, mapById[room.map] and mapById[room.map].label or room.map),
        warId = room.id,
        isWarAnnouncement = true,
        timestamp = os.time() * 1000,
    })
    return true
end

function actions.start(src) local room = rooms[roomOf[src] or -1]; if not canManage(src, room) then return false, 'Only the owner can start.' end; return startWar(src, room, false) end
function actions.random(src) local room = rooms[roomOf[src] or -1]; if not room or roleOf(src) == 0 then return false, 'Only war admins can start random wars.' end; return startWar(src, room, true) end

local function targetRoom(src, data)
    local id = tonumber(data and data.id)
    return id and rooms[id] or rooms[roomOf[src] or -1]
end

function actions.freeze(src, data)
    local room = targetRoom(src, data)
    if not canManage(src, room) or not room.matchId then return false, 'Nothing to freeze.' end
    room.frozen = exports.ranked:SetMatchFrozen(room.matchId, not room.frozen) == true
    return true
end

function actions.restart(src, data)
    local room = targetRoom(src, data)
    if not canManage(src, room) or not room.matchId then return false, 'Nothing to restart.' end
    return exports.ranked:RestartRound(room.matchId) == true
end

function actions.disband(src, data)
    local room = targetRoom(src, data)
    if not canManage(src, room) then return false, 'You cannot disband this war.' end
    disband(room, 'The war was disbanded.')
    return true
end

function actions.spectate(src, data)
    local room = targetRoom(src, data)
    if not room then return false, 'War not found.' end
    return spectate(src, room)
end

function actions.stopSpectating(src) stopSpectating(src) return true end

function actions.stopAll(src)
    if roleOf(src) < 2 then return false, 'Head war admins only.' end
    for _, room in pairs(rooms) do disband(room, 'All wars were stopped by staff.') end
    return true
end

lib.callback.register('wars:server:get', function(source)
    if not Guard.rateLimit(source, 'warsGet', 5, 5000) then return nil, 'Please wait a moment.' end
    subscribers[source] = true
    return payloadFor(source)
end)

lib.callback.register('wars:server:action', function(source, action, data)
    if type(action) ~= 'string' or not actions[action] then return false, 'Unknown action.' end
    if not Guard.rateLimit(source, 'warsAction', 8, 4000) then return false, 'Please wait a moment.' end
    local ok, result, err = pcall(actions[action], source, type(data) == 'table' and data or {})
    if not ok then
        core:Log('ERROR', ('War action %s failed: %s'):format(action, result), source)
        return false, 'Please retry.'
    end
    if result then pushAll() end
    return result, err
end)

lib.callback.register('wars:server:target', function(source, target)
    local roomId = spectating[source]
    local room = roomId and rooms[roomId]
    target = tonumber(target)
    if not room or not room.matchId or not target then return nil end
    for _, p in ipairs(exports.ranked:GetMatchPlayers(room.matchId) or {}) do
        if p.source == target then
            local ped = GetPlayerPed(target)
            return ped ~= 0 and GetEntityCoords(ped) or nil
        end
    end
    return nil
end)

AddEventHandler('ranked:matchEnded', function(matchId, winner, lobbyId, players)
    if type(lobbyId) ~= 'string' then return end
    local id = tonumber(lobbyId:match('^war:(%d+)$'))
    local room = id and rooms[id]
    if not room or room.matchId ~= matchId then return end
    room.matchId, room.phase, room.frozen = nil, 'waiting', false
    for src, roomId in pairs(spectating) do
        if roomId == room.id then stopSpectating(src) end
    end
    for src, p in pairs(room.players) do
        if online(src) then
            Player(src).state:set('activityOwner', 'wars', true)
            TriggerClientEvent('wars:notice', src, ('%s team won the war.'):format(winner == 'Red' and 'Green' or 'Blue'))
        end
    end
    pushAll()
end)

CreateThread(function()
    while true do
        Wait(1000)
        for src, roomId in pairs(spectating) do
            local room = rooms[roomId]
            local state = room and room.matchId and exports.ranked:GetMatchState(room.matchId)
            if state and online(src) then
                room.scores = state.scores
                TriggerClientEvent('wars:spectatorState', src, state)
            elseif not online(src) then
                spectating[src] = nil
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    subscribers[src] = nil
    spectating[src] = nil
    leaveRoom(src)
end)

exports('LeaveWar', function(src)
    stopSpectating(src)
    leaveRoom(src)
end)
