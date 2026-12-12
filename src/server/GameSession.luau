--!strict
-- Nuagio : une partie en cours sur une table.
-- Fait avancer les règles, gère les minuteurs, fait jouer les bots
-- et envoie à chaque joueur humain une vue filtrée de la partie.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("Rules"))
local Bot = require(Shared:WaitForChild("Bot"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local ProfileStore = require(script.Parent:WaitForChild("ProfileStore"))

local GameSession = {}
GameSession.__index = GameSession

export type Seat = { id: number, name: string, isBot: boolean }

-- Statistiques d'un joueur pendant une partie (ajoutées à son profil à la fin).
export type GameStats = {
	rounds: number,
	roundSum: number,
	bestRound: number?,
	columns: number,
	finishes: number,
	finishWins: number,
	lowRounds: number, -- manches à 5 points ou moins
	specials: number, -- cartes Voleur / Bombe utilisées
}

export type Session = typeof(setmetatable(
	{} :: {
		state: Rules.State,
		remote: RemoteEvent,
		timerKey: string?,
		deadline: number?,
		botToken: number,
		turnCount: number,
		closed: boolean,
		ended: boolean,
		tutorial: boolean,
		timerSerial: number,
		paused: boolean,
		away: { [number]: boolean },
		stats: { [number]: GameStats },
		onEnd: (Session) -> (),
	},
	GameSession
))

local rng = Random.new()
local function rand(n: number): number
	return rng:NextInteger(1, n)
end

local function now(): number
	return workspace:GetServerTimeNow()
end

export type Options = { tutorial: boolean?, mode: string? }

-- Tutoriel : une seule manche, pas de minuteur, et une bonne carte (-1) sur la défausse
-- pour que le premier conseil du guide ait du sens.
local function setupTutorial(state: Rules.State)
	state.maxRounds = 1
	local index = table.find(state.deck, -1)
	if index and state.discard[1] then
		state.deck[index], state.discard[1] = state.discard[1], state.deck[index]
	end
end

function GameSession.new(seats: { Seat }, remote: RemoteEvent, onEnd: (Session) -> (), options: Options?): Session
	local tutorial = options ~= nil and options.tutorial == true
	local modeId = if options and not tutorial then options.mode else nil
	local state = Rules.newGame(seats, rand, modeId)
	if tutorial then
		setupTutorial(state)
	end
	local self = setmetatable({
		state = state,
		remote = remote,
		timerKey = nil,
		deadline = nil,
		botToken = 0,
		turnCount = 0,
		closed = false,
		ended = false,
		tutorial = tutorial,
		timerSerial = 0,
		paused = false,
		away = {},
		stats = {},
		onEnd = onEnd,
	}, GameSession)
	for _, p in state.players do
		self.stats[p.id] = { rounds = 0, roundSum = 0, bestRound = nil, columns = 0, finishes = 0, finishWins = 0, lowRounds = 0, specials = 0 }
	end
	self:afterChange()
	return self
end

function GameSession.humanIds(self: Session): { number }
	local ids = {}
	for _, p in self.state.players do
		if not p.isBot then
			table.insert(ids, p.id)
		end
	end
	return ids
end

-- Joueurs humains de la table, y compris ceux momentanément déconnectés.
function GameSession.isMember(self: Session, userId: number): boolean
	local p = Rules.findPlayer(self.state, userId)
	return p ~= nil and (not p.isBot or self.away[userId] == true)
end

function GameSession.memberIds(self: Session): { number }
	local ids = {}
	for _, p in self.state.players do
		if self:isMember(p.id) then
			table.insert(ids, p.id)
		end
	end
	return ids
end

-- Classement final d'un joueur (1 = meilleur).
function GameSession.placeOf(self: Session, userId: number): number
	local me = Rules.findPlayer(self.state, userId)
	if not me then
		return 0
	end
	local place = 1
	for _, other in self.state.players do
		if other.total < me.total then
			place += 1
		end
	end
	return place
end

-- Vue filtrée + infos d'affichage (dos de cartes équipés, rangs).
function GameSession.makeView(self: Session): any
	local view = Rules.view(self.state) :: any
	view.deadline = self.deadline
	view.tutorial = self.tutorial
	for _, p in view.players do
		local profile = if p.isBot then nil else ProfileStore.get(p.id)
		p.back = if profile then profile.back else "fer"
		p.theme = if profile then profile.theme else nil
		p.effect = if profile then profile.effect else nil
		p.rank = if profile then Ranks.tierFor(profile.points).name else nil
		p.away = self.away[p.id] == true
	end
	return view
end

function GameSession.broadcast(self: Session, events: { Rules.Event })
	local view = self:makeView()
	for _, id in self:humanIds() do
		local player = Players:GetPlayerByUserId(id)
		if player then
			self.remote:FireClient(player, view, events)
		end
	end
end

function GameSession.sendTo(self: Session, player: Player)
	self.remote:FireClient(player, self:makeView(), {})
end

-- Met à jour les statistiques de la partie à partir des événements des règles.
function GameSession.collectStats(self: Session, events: { Rules.Event })
	for _, e in events do
		local st = if e.player then self.stats[e.player] else nil
		if e.kind == "columnCleared" and st then
			st.columns += 1
		elseif (e.kind == "bomb" or e.kind == "steal") and st then
			st.specials += 1
		elseif e.kind == "finisherResult" and st then
			st.finishes += 1
			if e.success then
				st.finishWins += 1
			end
		elseif e.kind == "roundEnd" or e.kind == "gameEnd" then
			for _, p in self.state.players do
				local ps = self.stats[p.id]
				local score = p.roundScore
				if ps and score then
					ps.rounds += 1
					ps.roundSum += score
					if score <= 5 then
						ps.lowRounds += 1
					end
					ps.bestRound = if ps.bestRound == nil then score else math.min(ps.bestRound :: number, score)
				end
			end
		end
	end
end

function GameSession.afterChange(self: Session)
	if self.closed then
		return
	end
	local s = self.state
	local events = s.events
	s.events = {}
	for _, e in events do
		if e.kind == "turnStart" or e.kind == "roundStart" then
			self.turnCount += 1
		end
	end
	self:collectStats(events)
	if not self.paused then
		self:scheduleTimer()
	end
	self:broadcast(events)
	if not self.paused then
		self:scheduleBots()
	end
	if s.phase == "gameEnd" and not self.ended then
		self.ended = true
		self.onEnd(self)
	end
end

function GameSession.scheduleTimer(self: Session)
	local s = self.state
	local key = s.phase .. ":" .. s.round .. ":" .. self.turnCount
	if key == self.timerKey then
		return
	end
	self.timerKey = key
	local duration: number? = nil
	if self.tutorial and (s.phase == "reveal" or s.phase == "turn") then
		duration = nil -- tutoriel : on prend son temps
	elseif s.phase == "reveal" then
		duration = s.mode.revealTime
	elseif s.phase == "turn" then
		duration = s.mode.turnTime
	elseif s.phase == "roundEnd" then
		duration = Config.ROUND_END_DELAY
	end
	if duration == nil then
		self.deadline = nil
		return
	end
	self.deadline = now() + duration
	self.timerSerial += 1
	local serial = self.timerSerial
	task.delay(duration, function()
		if self.closed or self.paused or self.timerSerial ~= serial then
			return
		end
		self:onTimeout()
	end)
end

-- Fait jouer automatiquement une action (bot ou joueur trop lent).
function GameSession.autoStep(self: Session, id: number): boolean
	local action = Bot.decide(self.state, id)
	if not action then
		return false
	end
	local ok, err = Bot.apply(self.state, id, action)
	if not ok then
		warn("[Nuagio] action automatique refusée :", err)
	end
	return ok
end

function GameSession.onTimeout(self: Session)
	local s = self.state
	if s.phase == "reveal" then
		for _, p in s.players do
			while s.phase == "reveal" and p.revealsLeft > 0 do
				if not self:autoStep(p.id) then
					break
				end
			end
		end
	elseif s.phase == "turn" then
		local id = s.players[s.current].id
		-- Pioche puis pose : deux étapes maximum pour finir le tour.
		for _ = 1, 2 do
			if s.phase ~= "turn" or s.players[s.current].id ~= id then
				break
			end
			if not self:autoStep(id) then
				break
			end
		end
	elseif s.phase == "roundEnd" then
		Rules.startRound(s)
	end
	self:afterChange()
end

function GameSession.scheduleBots(self: Session)
	if self.paused then
		return
	end
	self.botToken += 1
	local token = self.botToken
	local s = self.state
	local botId: number? = nil
	local delay = if self.tutorial then 2.4 else Config.BOT_THINK_TIME
	if s.phase == "reveal" then
		for _, p in s.players do
			if p.isBot and p.revealsLeft > 0 then
				botId = p.id
				delay = 0.35
				break
			end
		end
	elseif s.phase == "turn" then
		local p = s.players[s.current]
		if p.isBot then
			botId = p.id
		end
	end
	if botId == nil then
		return
	end
	local id = botId :: number
	task.delay(delay, function()
		if self.closed or self.botToken ~= token then
			return
		end
		self:autoStep(id)
		self:afterChange()
	end)
end

local VALID = {
	reveal = true,
	drawDeck = true,
	takeDiscard = true,
	replace = true,
	discardAndReveal = true,
	useSpecial = true,
}

local function validSlot(value: any, size: number): boolean
	return type(value) == "number" and value == math.floor(value) and value >= 1 and value <= size
end

-- Action envoyée par un joueur humain (tout est revérifié par les règles).
function GameSession.handleAction(self: Session, player: Player, action: any): (boolean, string?)
	if self.closed then
		return false, "La partie est terminée."
	end
	if type(action) ~= "table" or type(action.kind) ~= "string" or not VALID[action.kind] then
		return false, "Action invalide."
	end
	local size = self.state.mode.columns * self.state.mode.rows
	local slot = action.slot
	if slot ~= nil and not validSlot(slot, size) then
		return false, "Emplacement invalide."
	end
	local mySlot = action.mySlot
	if mySlot ~= nil and not validSlot(mySlot, size) then
		return false, "Emplacement invalide."
	end
	local target = action.target
	if target ~= nil and type(target) ~= "number" then
		return false, "Adversaire invalide."
	end
	if action.kind == "useSpecial" and (slot == nil or target == nil) then
		return false, "Choisis une cible."
	end
	local p = Rules.findPlayer(self.state, player.UserId)
	if not p or p.isBot then
		return false, "Tu ne joues pas à cette table."
	end
	local ok, err = Bot.apply(self.state, player.UserId, { kind = action.kind, slot = slot, target = target, mySlot = mySlot })
	if ok then
		self:afterChange()
	end
	return ok, err
end

local function connectedHumans(self: Session): number
	return #self:humanIds()
end

-- Déconnexion (fermeture du jeu, perte de réseau) : un bot joue à sa place en
-- attendant son retour. S'il n'y a plus aucun humain connecté, la partie se met en pause.
function GameSession.disconnect(self: Session, userId: number)
	local p = Rules.findPlayer(self.state, userId)
	if not p or p.isBot or self.closed then
		return
	end
	p.isBot = true
	p.connected = false
	self.away[userId] = true
	if connectedHumans(self) == 0 then
		self.paused = true
		self.timerSerial += 1
		self.botToken += 1
		self.timerKey = nil
		self.deadline = nil
		return
	end
	self:afterChange()
end

-- Retour d'un joueur déconnecté : il reprend sa place. Renvoie true si c'est fait.
function GameSession.reconnect(self: Session, userId: number): boolean
	local p = Rules.findPlayer(self.state, userId)
	if not p or not self.away[userId] or self.closed then
		return false
	end
	self.away[userId] = nil
	p.isBot = false
	p.connected = true
	if self.paused then
		self.paused = false
		self.timerKey = nil
	end
	self:afterChange()
	return true
end

-- Délai de reconnexion dépassé : le bot garde définitivement la place.
function GameSession.dropAway(self: Session, userId: number)
	local p = Rules.findPlayer(self.state, userId)
	if not p or not self.away[userId] then
		return
	end
	self.away[userId] = nil
	p.name ..= " (bot)"
	if connectedHumans(self) == 0 then
		self:close()
		return
	end
	self:afterChange()
end

-- Un joueur quitte : un bot reprend sa place pour que la partie continue.
function GameSession.replaceWithBot(self: Session, userId: number)
	local p = Rules.findPlayer(self.state, userId)
	if not p or (p.isBot and not self.away[userId]) then
		return
	end
	self.away[userId] = nil
	p.isBot = true
	p.connected = false
	p.name ..= " (bot)"
	if connectedHumans(self) == 0 then
		self:close()
		return
	end
	self:afterChange()
end

function GameSession.close(self: Session)
	self.closed = true
end

return GameSession
