--!strict
-- Nuagio : salons (tables), matchmaking, mode classé, invitations et lancement des parties.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local Modes = require(Shared:WaitForChild("Modes"))
local GameSession = require(script.Parent:WaitForChild("GameSession"))
local ProfileStore = require(script.Parent:WaitForChild("ProfileStore"))
local FeedbackStore = require(script.Parent:WaitForChild("FeedbackStore"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local Reconnect = require(script.Parent:WaitForChild("Reconnect"))

type Seat = GameSession.Seat

type Room = {
	id: number,
	name: string,
	hostId: number,
	maxPlayers: number,
	quick: boolean,
	ranked: boolean,
	tutorial: boolean,
	private: boolean,
	code: string,
	seats: { Seat },
	status: string, -- "waiting" | "playing"
	session: GameSession.Session?,
	countdownEnd: number?,
	leavers: { [number]: boolean },
	mode: string, -- mode de jeu (Modes.luau)
}

local RoomManager = {}

local remotes: { [string]: RemoteEvent } = {}
local rooms: { [number]: Room } = {}
local playerRoom: { [number]: number } = {} -- UserId -> id de table
-- Joueurs déconnectés en pleine partie, en attente de leur retour : UserId -> jeton.
local awayPlayers: { [number]: number } = {}
local awayToken = 0
local nextRoomId = 1
-- Les bots ont des identifiants très négatifs : dans Studio, les joueurs de test
-- ont des UserId -1, -2... qu'il ne faut pas confondre avec des bots.
local nextBotId = -1000000

local CODE_LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local codeRng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string)
	remotes.Notify:FireClient(player, text)
end

local function notifyId(userId: number, text: string)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		notify(player, text)
	end
end

local function newCode(): string
	while true do
		local chars = {}
		for i = 1, 4 do
			local index = codeRng:NextInteger(1, #CODE_LETTERS)
			chars[i] = string.sub(CODE_LETTERS, index, index)
		end
		local code = table.concat(chars)
		local used = false
		for _, room in rooms do
			if room.code == code then
				used = true
			end
		end
		if not used then
			return code
		end
	end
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

local function summary(room: Room, forMember: boolean)
	local seats = {}
	for _, seat in room.seats do
		local profile = if seat.isBot then nil else ProfileStore.get(seat.id)
		table.insert(seats, {
			id = seat.id,
			name = seat.name,
			isBot = seat.isBot,
			rank = if profile then Ranks.tierFor(profile.points).name else nil,
		})
	end
	return {
		id = room.id,
		name = room.name,
		hostId = room.hostId,
		maxPlayers = room.maxPlayers,
		quick = room.quick,
		ranked = room.ranked,
		mode = room.mode,
		private = room.private,
		-- Le code d'une table privée n'est envoyé qu'aux joueurs assis à cette table.
		code = if forMember or not room.private then room.code else nil,
		status = room.status,
		seats = seats,
		countdownEnd = room.countdownEnd,
	}
end

local function freePlayers(): { any }
	local list = {}
	for _, p in Players:GetPlayers() do
		local roomId = playerRoom[p.UserId]
		local room = roomId and rooms[roomId]
		if not room or room.status ~= "playing" then
			table.insert(list, { id = p.UserId, name = p.DisplayName, inRoom = roomId ~= nil })
		end
	end
	return list
end

-- Envoie à chacun la liste des tables publiques et sa table actuelle.
local function broadcastLobby()
	local list = {}
	for _, room in rooms do
		if not room.private and not room.ranked then
			table.insert(list, summary(room, false))
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	local others = freePlayers()
	for _, player in Players:GetPlayers() do
		local roomId = playerRoom[player.UserId]
		local room = roomId and rooms[roomId]
		remotes.LobbyUpdate:FireClient(player, {
			rooms = list,
			myRoom = if room then summary(room, true) else nil,
			players = others,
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

local function pickHost(room: Room)
	if Players:GetPlayerByUserId(room.hostId) and playerRoom[room.hostId] == room.id then
		return
	end
	for _, seat in room.seats do
		if not seat.isBot then
			room.hostId = seat.id
			return
		end
	end
end

-- Points de classement en fin de partie classée.
local function applyRankedResults(room: Room, session: GameSession.Session)
	local players = session.state.players
	local count = #players
	for _, p in players do
		if session:isMember(p.id) and not room.leavers[p.id] then
			local place = session:placeOf(p.id)
			local delta = Ranks.pointsForPlace(place, count)
			local gained, before, after, newBack = ProfileStore.applyRanked(p.id, delta, place == 1)
			local text = string.format("Classé : %s%d points (%s)", if gained >= 0 then "+" else "", gained, after)
			if after ~= before then
				text ..= "  |  Nouveau rang : " .. after .. " !"
			end
			notifyId(p.id, text)
			if newBack then
				local backName = Ranks.back(newBack).name
				task.delay(3.5, function()
					notifyId(p.id, "Nouveau dos de carte débloqué : " .. backName .. " (onglet Collection)")
				end)
			end
		end
	end
end

-- Fin de l'attente d'un joueur déconnecté (partie finie) : on oublie sa place.
local function finishAway(userId: number)
	if not awayPlayers[userId] then
		return
	end
	awayPlayers[userId] = nil
	Reconnect.clear(userId)
	if playerRoom[userId] then
		playerRoom[userId] = nil
	end
	if not Players:GetPlayerByUserId(userId) then
		ProfileStore.release(userId)
	end
end

local function onGameEnd(room: Room, session: GameSession.Session)
	if room.tutorial then
		for _, p in session.state.players do
			if not p.isBot then
				ProfileStore.setFlag(p.id, "tutorialDone", true)
			end
		end
		deleteRoom(room)
		broadcastLobby()
		return
	end
	local winners = session.state.winners or {}
	local season = Cosmetics.SEASON
	local count = #session.state.players
	for _, p in session.state.players do
		if session:isMember(p.id) then
			local won = table.find(winners, p.id) ~= nil
			local st = session.stats[p.id]
			local result: ProfileStore.GameResult = {
				won = won,
				place = session:placeOf(p.id),
				players = count,
				total = p.total,
				ranked = room.ranked,
				rounds = if st then st.rounds else 0,
				roundSum = if st then st.roundSum else 0,
				bestRound = if st then st.bestRound else nil,
				columns = if st then st.columns else 0,
				finishes = if st then st.finishes else 0,
				finishWins = if st then st.finishWins else 0,
				lowRounds = if st then st.lowRounds else 0,
				specials = if st then st.specials else 0,
				mode = room.mode,
			}
			ProfileStore.recordGame(p.id, result)
			-- Défis quotidiens réussis grâce à cette partie
			local completed = ProfileStore.updateDaily(p.id, result)
			local challengeXp = 0
			for _, def in completed do
				challengeXp += def.xp
			end
			-- XP du passe de saison
			local xp = season.xpPerGame + (if won then season.xpWinBonus else 0) + (if room.ranked then season.xpRankedBonus else 0)
			local before, after = ProfileStore.addSeasonXp(p.id, xp + challengeXp)
			local text = "+" .. xp .. " XP de saison"
			if after > before then
				text ..= "  |  Niveau " .. after .. " atteint ! (onglet Saison)"
			end
			local userId = p.id
			task.delay(7, function()
				notifyId(userId, text)
			end)
			for i, def in completed do
				task.delay(7 + 4 * i, function()
					notifyId(userId, "Défi du jour réussi : " .. def.text .. "  (+" .. def.xp .. " XP)")
				end)
			end
		end
	end

	-- Les joueurs encore déconnectés : la partie est finie, on libère leur profil.
	local finishedAway = {}
	for _, p in session.state.players do
		if session.away[p.id] then
			table.insert(finishedAway, p.id)
		end
	end

	if room.ranked then
		applyRankedResults(room, session)
		for _, userId in finishedAway do
			finishAway(userId)
		end
		-- Une table classée se ferme après la partie : chacun repasse par la file.
		deleteRoom(room)
		broadcastLobby()
		return
	end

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
	for _, userId in finishedAway do
		finishAway(userId)
	end
	if humanCount(room) == 0 then
		deleteRoom(room)
	else
		pickHost(room)
	end
	broadcastLobby()
end

local function startGame(room: Room)
	if room.status ~= "waiting" or #room.seats < Config.MIN_PLAYERS then
		return
	end
	room.status = "playing"
	room.countdownEnd = nil
	room.leavers = {}
	local seats = table.clone(room.seats)
	room.session = GameSession.new(seats, remotes.GameUpdate, function(session)
		onGameEnd(room, session)
	end, { tutorial = room.tutorial, mode = room.mode })
	broadcastLobby()
end

local function createRoom(host: Player, maxPlayers: number, kind: string, private: boolean, modeId: string?): Room
	local id = nextRoomId
	nextRoomId += 1
	local mode = if kind == "ranked" then Modes.RANKED else Modes.get(modeId)
	local name = "Île de " .. host.DisplayName
	if kind == "quick" then
		name = "Partie rapide #" .. id
		if mode.id ~= Modes.DEFAULT then
			name = mode.name .. " #" .. id
		end
	elseif kind == "ranked" then
		name = "Partie classée #" .. id
	elseif kind == "tutorial" then
		name = "Tutoriel"
	end
	local room: Room = {
		id = id,
		name = name,
		hostId = host.UserId,
		maxPlayers = maxPlayers,
		quick = kind == "quick",
		ranked = kind == "ranked",
		tutorial = kind == "tutorial",
		private = private,
		code = newCode(),
		seats = {},
		status = "waiting",
		session = nil,
		countdownEnd = nil,
		leavers = {},
		mode = mode.id,
	}
	rooms[id] = room
	return room
end

-- Un joueur quitte sa table (bouton Quitter, ou délai de reconnexion dépassé).
local function leaveRoomId(userId: number)
	local roomId = playerRoom[userId]
	if not roomId then
		return
	end
	playerRoom[userId] = nil
	if awayPlayers[userId] then
		awayPlayers[userId] = nil
		Reconnect.clear(userId)
	end
	local room = rooms[roomId]
	if not room then
		return
	end
	for i, seat in room.seats do
		if seat.id == userId then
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
	if room.status == "playing" then
		if room.ranked and not room.leavers[userId] then
			room.leavers[userId] = true
			ProfileStore.applyRanked(userId, Ranks.LEAVE_POINTS, false)
			notifyId(userId, "Abandon en partie classée : " .. Ranks.LEAVE_POINTS .. " points.")
		end
		if room.session then
			room.session:replaceWithBot(userId)
		end
	end
	if humanCount(room) == 0 then
		deleteRoom(room)
	else
		pickHost(room)
	end
	broadcastLobby()
end

local function leaveRoom(player: Player)
	leaveRoomId(player.UserId)
end

-- Déconnexion en pleine partie : on garde la place un moment (Config.RECONNECT_TIME).
-- Renvoie false si le joueur n'était pas dans une partie en cours.
local function markAway(player: Player): boolean
	local userId = player.UserId
	local roomId = playerRoom[userId]
	local room = roomId and rooms[roomId]
	if not room or room.status ~= "playing" or room.tutorial or not room.session then
		return false
	end
	local session = room.session :: GameSession.Session
	if session.closed or session.ended or not session:isMember(userId) then
		return false
	end
	awayToken += 1
	local token = awayToken
	awayPlayers[userId] = token
	session:disconnect(userId)
	ProfileStore.save(userId)
	Reconnect.mark(userId)
	task.delay(Config.RECONNECT_TIME, function()
		if awayPlayers[userId] ~= token then
			return
		end
		-- Trop tard : le bot garde la place (et l'abandon compte en classé).
		local r = playerRoom[userId] and rooms[playerRoom[userId]]
		if r and r.session then
			(r.session :: GameSession.Session):dropAway(userId)
		end
		leaveRoomId(userId)
		if not Players:GetPlayerByUserId(userId) then
			ProfileStore.release(userId)
		end
	end)
	return true
end

-- Retour d'un joueur déconnecté sur ce serveur : il reprend sa partie.
local function tryReconnect(player: Player): boolean
	local userId = player.UserId
	if not awayPlayers[userId] then
		return false
	end
	awayPlayers[userId] = nil
	Reconnect.clear(userId)
	local roomId = playerRoom[userId]
	local room = roomId and rooms[roomId]
	if not room or not room.session or room.status ~= "playing" then
		playerRoom[userId] = nil
		return false
	end
	if not (room.session :: GameSession.Session):reconnect(userId) then
		playerRoom[userId] = nil
		return false
	end
	notify(player, "Te revoilà ! Ta partie continue.")
	broadcastLobby()
	return true
end

-- Le joueur arrive sur un autre serveur alors que sa partie l'attend ailleurs : on l'y renvoie.
local function sendBackToGame(player: Player): boolean
	local data: any = player:GetJoinData().TeleportData
	if type(data) == "table" and data.reconnect then
		return false -- on vient déjà d'essayer
	end
	local job = Reconnect.lookup(player.UserId)
	if not job or job == game.JobId or not player.Parent then
		return false
	end
	notify(player, "Ta partie est toujours en cours : on t'y ramène...")
	local ok, err = pcall(function()
		local options = Instance.new("TeleportOptions")
		options.ServerInstanceId = job
		options:SetTeleportData({ reconnect = true })
		TeleportService:TeleportAsync(game.PlaceId, { player }, options)
	end)
	if not ok then
		warn("[Nuagio] Retour vers la partie impossible :", err)
		notify(player, "Impossible de retrouver ta partie (serveur fermé).")
		Reconnect.clear(player.UserId)
		return false
	end
	return true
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
	if not rooms[room.id] then
		return false
	end
	table.insert(room.seats, { id = player.UserId, name = player.DisplayName, isBot = false })
	playerRoom[player.UserId] = room.id
	return true
end

local function fillWithBots(room: Room)
	while #room.seats < room.maxPlayers do
		table.insert(room.seats, newBotSeat(room))
	end
end

local function startQuickCountdown(room: Room)
	room.countdownEnd = now() + Config.QUICK_COUNTDOWN
	local roomId = room.id
	task.delay(Config.QUICK_COUNTDOWN, function()
		local r = rooms[roomId]
		if not r or r.status ~= "waiting" or not r.quick then
			return
		end
		fillWithBots(r)
		startGame(r)
	end)
end

local function rankedBotsAllowed(): boolean
	return Config.RANKED_BOTS_IN_STUDIO and RunService:IsStudio()
end

-- File classée : démarre dès que la table est pleine, ou après un compte à rebours
-- quand au moins 2 joueurs humains attendent.
local function checkRanked(room: Room)
	if room.status ~= "waiting" then
		return
	end
	if #room.seats >= room.maxPlayers then
		startGame(room)
		return
	end
	local enough = humanCount(room) >= 2 or rankedBotsAllowed()
	if not enough then
		room.countdownEnd = nil
		return
	end
	if room.countdownEnd then
		return
	end
	local token = now() + Config.RANKED_COUNTDOWN
	room.countdownEnd = token
	local roomId = room.id
	task.delay(Config.RANKED_COUNTDOWN, function()
		local r = rooms[roomId]
		if not r or r.status ~= "waiting" or r.countdownEnd ~= token then
			return
		end
		if humanCount(r) < 2 and not rankedBotsAllowed() then
			r.countdownEnd = nil
			broadcastLobby()
			return
		end
		if rankedBotsAllowed() then
			fillWithBots(r)
		end
		startGame(r)
	end)
end

local function findByCode(code: any): Room?
	if type(code) ~= "string" then
		return nil
	end
	local clean = string.upper((string.gsub(code, "%s", "")))
	for _, room in rooms do
		if room.code == clean and not room.ranked and not room.tutorial then
			return room
		end
	end
	return nil
end

local handlers: { [string]: (Player, any) -> () } = {}

local function modeFrom(payload: any): string
	local id = if type(payload) == "table" then payload.mode else nil
	return if Modes.isValid(id) then id else Modes.DEFAULT
end

function handlers.quick(player: Player, payload: any)
	local modeId = modeFrom(payload)
	for _, room in rooms do
		if room.quick and room.mode == modeId and room.status == "waiting" and #room.seats < room.maxPlayers then
			if joinRoom(player, room) then
				if #room.seats >= room.maxPlayers then
					startGame(room)
				end
				return
			end
		end
	end
	local room = createRoom(player, Config.QUICK_ROOM_SIZE, "quick", false, modeId)
	if joinRoom(player, room) then
		startQuickCountdown(room)
	end
end

-- Tutoriel : une partie guidée contre un bot, rejouable à volonté.
function handlers.tutorial(player: Player)
	local room = createRoom(player, 2, "tutorial", true)
	if joinRoom(player, room) then
		local bot = newBotSeat(room)
		bot.name = "Zéphyr (guide)"
		table.insert(room.seats, bot)
		startGame(room)
	else
		rooms[room.id] = nil
	end
end

function handlers.settings(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end
	for _, key in { "sfx", "music" } do
		if type(payload[key]) == "boolean" then
			ProfileStore.setFlag(player.UserId, key, payload[key])
		end
	end
end

function handlers.ranked(player: Player)
	if not ProfileStore.get(player.UserId) then
		notify(player, "Ton profil charge encore, réessaie dans un instant.")
		return
	end
	for _, room in rooms do
		if room.ranked and room.status == "waiting" and #room.seats < room.maxPlayers then
			if joinRoom(player, room) then
				checkRanked(room)
				return
			end
		end
	end
	local room = createRoom(player, Config.RANKED_ROOM_SIZE, "ranked", false)
	if joinRoom(player, room) then
		checkRanked(room)
	end
end

function handlers.create(player: Player, payload: any)
	local maxPlayers = if type(payload) == "table" then payload.maxPlayers else nil
	if type(maxPlayers) ~= "number" then
		maxPlayers = 4
	end
	maxPlayers = math.clamp(math.floor(maxPlayers), Config.MIN_PLAYERS, Config.MAX_PLAYERS)
	local private = type(payload) == "table" and payload.private == true
	local room = createRoom(player, maxPlayers, "custom", private, modeFrom(payload))
	if not joinRoom(player, room) and rooms[room.id] and #room.seats == 0 then
		rooms[room.id] = nil
	end
end

function handlers.join(player: Player, payload: any)
	local id = if type(payload) == "table" then payload.roomId else nil
	local room = if type(id) == "number" then rooms[id] else nil
	if not room or room.private or room.ranked then
		notify(player, "Table introuvable.")
		return
	end
	joinRoom(player, room)
	if room.quick and #room.seats >= room.maxPlayers then
		startGame(room)
	end
end

function handlers.joinCode(player: Player, payload: any)
	local room = findByCode(if type(payload) == "table" then payload.code else nil)
	if not room then
		notify(player, "Aucune table avec ce code sur ce serveur.")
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
	if not room or room.hostId ~= player.UserId or room.status ~= "waiting" or room.ranked or room.quick then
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

function handlers.setPrivate(player: Player, payload: any)
	local room = hostRoom(player)
	if room and type(payload) == "table" and type(payload.private) == "boolean" then
		room.private = payload.private
	end
end

-- L'hôte change le mode de jeu de sa table (avant le lancement).
function handlers.setMode(player: Player, payload: any)
	local room = hostRoom(player)
	if room and room.tutorial == false and type(payload) == "table" and Modes.isValid(payload.mode) then
		room.mode = payload.mode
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

-- Inviter un joueur présent sur ce serveur à rejoindre sa table.
function handlers.invitePlayer(player: Player, payload: any)
	local roomId = playerRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if not room or room.status ~= "waiting" or room.ranked then
		notify(player, "Rejoins d'abord une table pour inviter quelqu'un.")
		return
	end
	local targetId = if type(payload) == "table" then payload.userId else nil
	local target = if type(targetId) == "number" then Players:GetPlayerByUserId(targetId) else nil
	if not target or target == player then
		return
	end
	remotes.Invite:FireClient(target, {
		fromName = player.DisplayName,
		roomName = room.name,
		code = room.code,
	})
	notify(player, "Invitation envoyée à " .. target.DisplayName .. ".")
end

function handlers.equip(player: Player, payload: any)
	local id = if type(payload) == "table" then payload.id else nil
	if type(id) ~= "string" or not ProfileStore.equip(player.UserId, id) then
		notify(player, "Cet objet n'est pas encore débloqué.")
	end
end

function handlers.equipBack(player: Player, payload: any)
	handlers.equip(player, { id = if type(payload) == "table" then payload.back else nil })
end

function handlers.buy(player: Player, payload: any)
	ShopService.prompt(player, if type(payload) == "table" then payload.id else nil)
end

-- Émotes gratuites pendant une partie (liste fixe : pas de texte libre).
local lastEmote: { [number]: number } = {}
-- Émote ou phrase du chat rapide (payload.chat = true). Les phrases sont fixes :
-- aucun texte libre ne circule, c'est sans risque pour les jeunes joueurs.
function handlers.emote(player: Player, payload: any)
	local index = if type(payload) == "table" then payload.index else nil
	local isChat = type(payload) == "table" and payload.chat == true
	local list = if isChat then Cosmetics.QUICK_CHAT else Cosmetics.EMOTES
	if type(index) ~= "number" or not list[index] then
		return
	end
	local nowClock = os.clock()
	if lastEmote[player.UserId] and nowClock - lastEmote[player.UserId] < 1.5 then
		return
	end
	lastEmote[player.UserId] = nowClock
	local roomId = playerRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if not room or room.status ~= "playing" then
		return
	end
	for _, seat in room.seats do
		local target = if seat.isBot then nil else Players:GetPlayerByUserId(seat.id)
		if target then
			remotes.Emote:FireClient(target, player.UserId, index, isChat)
		end
	end
end

function handlers.leaderboard(player: Player)
	task.spawn(function()
		remotes.Leaderboard:FireClient(player, ProfileStore.top())
	end)
end

-- Idées et bugs ------------------------------------------------------------

function handlers.sendFeedback(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end
	task.spawn(function()
		local _, message = FeedbackStore.submit(player, payload.kind, payload.text)
		notify(player, message)
	end)
end

local function sendFeedbackList(player: Player)
	if not FeedbackStore.isAdmin(player) then
		return
	end
	task.spawn(function()
		remotes.Feedback:FireClient(player, FeedbackStore.list())
	end)
end

function handlers.feedbackList(player: Player)
	sendFeedbackList(player)
end

function handlers.feedbackDone(player: Player, payload: any)
	if FeedbackStore.isAdmin(player) and type(payload) == "table" then
		task.spawn(function()
			FeedbackStore.setDone(payload.id, payload.done)
			sendFeedbackList(player)
		end)
	end
end

function handlers.feedbackDelete(player: Player, payload: any)
	if FeedbackStore.isAdmin(player) and type(payload) == "table" then
		task.spawn(function()
			FeedbackStore.remove(payload.id)
			sendFeedbackList(player)
		end)
	end
end

-- Renvoie l'état actuel au client qui le demande.
function handlers.refresh(player: Player)
	local roomId = playerRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if room and room.session and room.status == "playing" then
		room.session:sendTo(player)
	end
	local profile = ProfileStore.public(player.UserId)
	if profile then
		remotes.Profile:FireClient(player, profile, ProfileStore.isSaved())
	end
end

-- Arrivée par une invitation d'ami : on rejoint la table, en changeant de serveur si besoin.
local function handleJoinData(player: Player)
	local data: any = nil
	for _ = 1, 10 do
		local joinData = player:GetJoinData()
		local teleportData: any = joinData.TeleportData
		if type(teleportData) == "table" and teleportData.code then
			data = teleportData
			break
		end
		local launchData: any = joinData.LaunchData
		if type(launchData) == "string" and launchData ~= "" then
			local ok, decoded = pcall(function()
				return HttpService:JSONDecode(launchData)
			end)
			if ok and type(decoded) == "table" then
				data = decoded
			end
			break
		end
		task.wait(0.5)
	end
	if type(data) ~= "table" or type(data.code) ~= "string" or not player.Parent then
		return
	end
	local room = findByCode(data.code)
	if room then
		if joinRoom(player, room) then
			notify(player, "Bienvenue ! Tu as rejoint « " .. room.name .. " ».")
			broadcastLobby()
		end
		return
	end
	local job = data.job
	if type(job) == "string" and job ~= "" and job ~= game.JobId and not data.teleported then
		notify(player, "On t'emmène sur le serveur de ton ami...")
		local ok, err = pcall(function()
			local options = Instance.new("TeleportOptions")
			options.ServerInstanceId = job
			options:SetTeleportData({ code = data.code, teleported = true })
			TeleportService:TeleportAsync(game.PlaceId, { player }, options)
		end)
		if not ok then
			warn("[Nuagio] Téléportation impossible :", err)
			notify(player, "Impossible de rejoindre la table de ton ami (serveur plein ou fermé).")
		end
	else
		notify(player, "La table de ton ami n'existe plus.")
	end
end

function RoomManager.init(r: { [string]: RemoteEvent })
	remotes = r

	FeedbackStore.init()
	ProfileStore.init(function(player)
		remotes.Profile:FireClient(player, ProfileStore.public(player.UserId), ProfileStore.isSaved())
	end)
	ShopService.init(notify)

	remotes.LobbyRequest.OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if type(action) ~= "string" then
			return
		end
		local handler = handlers[action]
		if not handler then
			return
		end
		handler(player, payload)
		local quiet = action == "settings" or action == "leaderboard" or action == "buy" or action == "emote" or action == "sendFeedback" or string.sub(action, 1, 8) == "feedback"
		if not quiet then
			broadcastLobby()
		end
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

	local function onPlayerAdded(player: Player)
		player:SetAttribute("NuagioAdmin", FeedbackStore.isAdmin(player))
		ProfileStore.load(player)
		local isTester = table.find(Config.TESTER_USER_IDS, player.UserId) ~= nil
			or (Config.ADMINS_UNLOCK_ALL and FeedbackStore.isAdmin(player))
		ProfileStore.setTester(player.UserId, isTester)
		ShopService.onPlayerReady(player)
		if player.Parent then
			remotes.Profile:FireClient(player, ProfileStore.public(player.UserId), ProfileStore.isSaved())
		end
		if tryReconnect(player) then
			return
		end
		broadcastLobby()
		if sendBackToGame(player) then
			return
		end
		handleJoinData(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if markAway(player) then
			-- Profil gardé en mémoire : il sera libéré au retour ou à la fin du délai.
			broadcastLobby()
			return
		end
		leaveRoom(player)
		ProfileStore.release(player.UserId)
		broadcastLobby()
	end)

	-- Sauvegarde de tous les profils à la fermeture du serveur.
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			ProfileStore.save(player.UserId)
		end
		for userId in awayPlayers do
			ProfileStore.save(userId)
		end
		task.wait(2)
	end)
end

return RoomManager
