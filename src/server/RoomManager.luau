--!strict
-- Nuagio : salons (tables), matchmaking et lancement des parties.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameSession = require(script.Parent:WaitForChild("GameSession"))

type Seat = GameSession.Seat

type Room = {
	id: number,
	name: string,
	hostId: number,
	maxPlayers: number,
	quick: boolean,
	seats: { Seat },
	status: string, -- "waiting" | "playing"
	session: GameSession.Session?,
	countdownEnd: number?,
}

local RoomManager = {}

local remotes: { [string]: RemoteEvent } = {}
local rooms: { [number]: Room } = {}
local playerRoom: { [number]: number } = {} -- UserId -> id de table
local nextRoomId = 1
local nextBotId = -1

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string)
	remotes.Notify:FireClient(player, text)
end

local function humanCount(room: Room): number
	local n = 0
	for _, seat in room.seats do
		if not seat.isBot then
			n += 1
		end
	end
	return n
end

local function newBotSeat(room: Room): Seat
	local used = {}
	for _, seat in room.seats do
		used[seat.name] = true
	end
	local name = "Bot"
	for _, candidate in Config.BOT_NAMES do
		if not used[candidate] then
			name = candidate
			break
		end
	end
	local id = nextBotId
	nextBotId -= 1
	return { id = id, name = name, isBot = true }
end

local function summary(room: Room)
	local seats = {}
	for _, seat in room.seats do
		table.insert(seats, { id = seat.id, name = seat.name, isBot = seat.isBot })
	end
	return {
		id = room.id,
		name = room.name,
		hostId = room.hostId,
		maxPlayers = room.maxPlayers,
		quick = room.quick,
		status = room.status,
		seats = seats,
		countdownEnd = room.countdownEnd,
	}
end

-- Envoie à chacun la liste des tables et sa table actuelle.
local function broadcastLobby()
	local list = {}
	for _, room in rooms do
		table.insert(list, summary(room))
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	for _, player in Players:GetPlayers() do
		local roomId = playerRoom[player.UserId]
		local room = roomId and rooms[roomId]
		remotes.LobbyUpdate:FireClient(player, {
			rooms = list,
			myRoom = if room then summary(room) else nil,
		})
	end
end

local function deleteRoom(room: Room)
	if room.session then
		room.session:close()
	end
	for _, seat in room.seats do
		if playerRoom[seat.id] == room.id then
			playerRoom[seat.id] = nil
		end
	end
	rooms[room.id] = nil
end

local function onGameEnd(room: Room)
	-- La table redevient un salon : l'hôte peut relancer une partie.
	room.status = "waiting"
	room.quick = false
	room.countdownEnd = nil
	local stillHere = {}
	for _, seat in room.seats do
		if seat.isBot or Players:GetPlayerByUserId(seat.id) then
			table.insert(stillHere, seat)
		end
	end
	room.seats = stillHere
	if humanCount(room) == 0 then
		deleteRoom(room)
	elseif not Players:GetPlayerByUserId(room.hostId) then
		for _, seat in room.seats do
			if not seat.isBot then
				room.hostId = seat.id
				break
			end
		end
	end
	broadcastLobby()
end

local function startGame(room: Room)
	if room.status ~= "waiting" then
		return
	end
	if #room.seats < Config.MIN_PLAYERS then
		return
	end
	room.status = "playing"
	room.countdownEnd = nil
	local seats = table.clone(room.seats)
	room.session = GameSession.new(seats, remotes.GameUpdate, function()
		onGameEnd(room)
	end)
	broadcastLobby()
end

local function createRoom(host: Player, maxPlayers: number, quick: boolean): Room
	local id = nextRoomId
	nextRoomId += 1
	local room: Room = {
		id = id,
		name = if quick then "Partie rapide #" .. id else "Île de " .. host.DisplayName,
		hostId = host.UserId,
		maxPlayers = maxPlayers,
		quick = quick,
		seats = {},
		status = "waiting",
		session = nil,
		countdownEnd = nil,
	}
	rooms[id] = room
	return room
end

local function leaveRoom(player: Player)
	local roomId = playerRoom[player.UserId]
	if not roomId then
		return
	end
	playerRoom[player.UserId] = nil
	local room = rooms[roomId]
	if not room then
		return
	end
	for i, seat in room.seats do
		if seat.id == player.UserId then
			if room.status == "playing" then
				-- Un bot prend sa place dans la partie en cours.
				seat.isBot = true
				seat.name ..= " (bot)"
			else
				table.remove(room.seats, i)
			end
			break
		end
	end
	if room.session and room.status == "playing" then
		room.session:replaceWithBot(player.UserId)
	end
	if humanCount(room) == 0 then
		deleteRoom(room)
	elseif room.hostId == player.UserId then
		for _, seat in room.seats do
			if not seat.isBot then
				room.hostId = seat.id
				break
			end
		end
	end
	broadcastLobby()
end

local function joinRoom(player: Player, room: Room): boolean
	if playerRoom[player.UserId] == room.id then
		return true
	end
	if room.status ~= "waiting" then
		notify(player, "Cette partie a déjà commencé.")
		return false
	end
	if #room.seats >= room.maxPlayers then
		notify(player, "Cette table est complète.")
		return false
	end
	leaveRoom(player)
	table.insert(room.seats, { id = player.UserId, name = player.DisplayName, isBot = false })
	playerRoom[player.UserId] = room.id
	return true
end

local function startQuickCountdown(room: Room)
	room.countdownEnd = now() + Config.QUICK_COUNTDOWN
	local roomId = room.id
	task.delay(Config.QUICK_COUNTDOWN, function()
		local r = rooms[roomId]
		if not r or r.status ~= "waiting" or not r.quick then
			return
		end
		while #r.seats < r.maxPlayers do
			table.insert(r.seats, newBotSeat(r))
		end
		startGame(r)
	end)
end

local handlers: { [string]: (Player, any) -> () } = {}

function handlers.quick(player: Player)
	for _, room in rooms do
		if room.quick and room.status == "waiting" and #room.seats < room.maxPlayers then
			if joinRoom(player, room) then
				if #room.seats >= room.maxPlayers then
					startGame(room)
				end
				return
			end
		end
	end
	local room = createRoom(player, Config.QUICK_ROOM_SIZE, true)
	joinRoom(player, room)
	startQuickCountdown(room)
end

function handlers.create(player: Player, payload: any)
	local maxPlayers = if type(payload) == "table" then payload.maxPlayers else nil
	if type(maxPlayers) ~= "number" then
		maxPlayers = 4
	end
	maxPlayers = math.clamp(math.floor(maxPlayers), Config.MIN_PLAYERS, Config.MAX_PLAYERS)
	local room = createRoom(player, maxPlayers, false)
	joinRoom(player, room)
end

function handlers.join(player: Player, payload: any)
	local id = if type(payload) == "table" then payload.roomId else nil
	local room = if type(id) == "number" then rooms[id] else nil
	if not room then
		notify(player, "Table introuvable.")
		return
	end
	joinRoom(player, room)
	if room.quick and #room.seats >= room.maxPlayers then
		startGame(room)
	end
end

function handlers.leave(player: Player)
	leaveRoom(player)
end

local function hostRoom(player: Player): Room?
	local roomId = playerRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if not room or room.hostId ~= player.UserId or room.status ~= "waiting" then
		notify(player, "Seul l'hôte de la table peut faire ça.")
		return nil
	end
	return room
end

function handlers.addBot(player: Player)
	local room = hostRoom(player)
	if room and #room.seats < room.maxPlayers then
		table.insert(room.seats, newBotSeat(room))
	end
end

function handlers.removeBot(player: Player)
	local room = hostRoom(player)
	if not room then
		return
	end
	for i = #room.seats, 1, -1 do
		if room.seats[i].isBot then
			table.remove(room.seats, i)
			return
		end
	end
end

function handlers.start(player: Player)
	local room = hostRoom(player)
	if not room then
		return
	end
	if #room.seats < Config.MIN_PLAYERS then
		notify(player, "Il faut au moins 2 joueurs (ajoute un bot !).")
		return
	end
	startGame(room)
end

-- Renvoie l'état actuel au client qui le demande (après un retour au salon, etc.).
function handlers.refresh(player: Player)
	local roomId = playerRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if room and room.session and room.status == "playing" then
		room.session:sendTo(player)
	end
end

function RoomManager.init(r: { [string]: RemoteEvent })
	remotes = r

	remotes.LobbyRequest.OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if type(action) ~= "string" then
			return
		end
		local handler = handlers[action]
		if not handler then
			return
		end
		handler(player, payload)
		broadcastLobby()
	end)

	remotes.GameAction.OnServerEvent:Connect(function(player: Player, action: any)
		local roomId = playerRoom[player.UserId]
		local room = roomId and rooms[roomId]
		if not room or not room.session or room.status ~= "playing" then
			return
		end
		local ok, err = room.session:handleAction(player, action)
		if not ok and err then
			notify(player, err)
		end
	end)

	Players.PlayerAdded:Connect(function()
		broadcastLobby()
	end)
	Players.PlayerRemoving:Connect(function(player)
		leaveRoom(player)
	end)
end

return RoomManager
