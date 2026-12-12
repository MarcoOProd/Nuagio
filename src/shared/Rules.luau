--!strict
-- Nuagio : règles du jeu (logique pure, sans API Roblox).
-- Le serveur est la seule autorité : il appelle ces fonctions et envoie
-- ensuite à chaque client une vue filtrée (les cartes cachées restent secrètes).

local Config = require(script.Parent.Config)
local Modes = require(script.Parent.Modes)

local Rules = {}

export type Slot = { card: number, up: boolean, gone: boolean }

export type Player = {
	id: number, -- UserId (négatif pour un bot)
	name: string,
	isBot: boolean,
	grid: { Slot },
	total: number,
	roundScore: number?,
	revealsLeft: number,
	connected: boolean,
}

export type Event = { [string]: any }

export type State = {
	players: { Player },
	deck: { number },
	discard: { number },
	phase: string, -- "reveal" | "turn" | "roundEnd" | "gameEnd"
	current: number,
	drawn: number?,
	drawnFrom: string?, -- "deck" | "discard"
	finisher: number?,
	turnsRemaining: number?,
	round: number,
	starter: number?,
	winners: { number }?,
	maxRounds: number?, -- la partie s'arrête après ce nombre de manches (tutoriel, mode éclair)
	mode: Modes.Mode,
	events: { Event },
	rand: (number) -> number,
}

export type PlayerInfo = { id: number, name: string, isBot: boolean }

-- Utilitaires -------------------------------------------------------------

function Rules.points(card: number): number
	if card == Config.PRISM then
		return Config.PRISM_POINTS
	end
	return card
end

local function shuffle(list: { number }, rand: (number) -> number)
	for i = #list, 2, -1 do
		local j = rand(i)
		list[i], list[j] = list[j], list[i]
	end
end

function Rules.buildDeck(rand: (number) -> number): { number }
	local deck = {}
	for _, entry in Config.DECK do
		for _ = 1, entry[2] do
			table.insert(deck, entry[1])
		end
	end
	shuffle(deck, rand)
	return deck
end

function Rules.columnSlots(s: State, column: number): { number }
	local slots = {}
	for row = 0, s.mode.rows - 1 do
		table.insert(slots, row * s.mode.columns + column)
	end
	return slots
end

function Rules.columnOf(s: State, slot: number): number
	return ((slot - 1) % s.mode.columns) + 1
end

-- Vrai si les cartes forment une colonne « alignée » (même valeur,
-- les Prismes remplaçant n'importe quelle valeur).
function Rules.cardsMatch(cards: { number }): boolean
	local target: number? = nil
	for _, card in cards do
		if card ~= Config.PRISM then
			if target == nil then
				target = card
			elseif target ~= card then
				return false
			end
		end
	end
	return true
end

local function hiddenCount(player: Player): number
	local n = 0
	for _, slot in player.grid do
		if not slot.gone and not slot.up then
			n += 1
		end
	end
	return n
end
Rules.hiddenCount = hiddenCount

function Rules.visibleScore(player: Player): number
	local total = 0
	for _, slot in player.grid do
		if slot.up and not slot.gone then
			total += Rules.points(slot.card)
		end
	end
	return total
end

local function drawFromDeck(s: State): number?
	if #s.deck == 0 then
		-- On remélange la défausse (sauf la carte du dessus) pour refaire une pioche.
		if #s.discard <= 1 then
			return nil
		end
		local top = table.remove(s.discard) :: number
		s.deck = s.discard
		s.discard = { top }
		shuffle(s.deck, s.rand)
		table.insert(s.events, { kind = "reshuffle" })
	end
	return table.remove(s.deck)
end

local function emit(s: State, event: Event)
	table.insert(s.events, event)
end

local function findPlayer(s: State, id: number): (Player?, number?)
	for i, p in s.players do
		if p.id == id then
			return p, i
		end
	end
	return nil, nil
end
Rules.findPlayer = findPlayer

-- Partie et manches ---------------------------------------------------------

function Rules.newGame(infos: { PlayerInfo }, rand: (number) -> number, modeId: string?): State
	local mode = Modes.get(modeId)
	local players = {}
	for _, info in infos do
		table.insert(players, {
			id = info.id,
			name = info.name,
			isBot = info.isBot,
			grid = {},
			total = 0,
			roundScore = nil,
			revealsLeft = 0,
			connected = true,
		})
	end
	local s: State = {
		players = players,
		deck = {},
		discard = {},
		phase = "reveal",
		current = 1,
		drawn = nil,
		drawnFrom = nil,
		finisher = nil,
		turnsRemaining = nil,
		round = 0,
		starter = nil,
		winners = nil,
		maxRounds = mode.maxRounds,
		mode = mode,
		events = {},
		rand = rand,
	}
	Rules.startRound(s)
	return s
end

function Rules.startRound(s: State)
	s.round += 1
	s.deck = Rules.buildDeck(s.rand)
	s.discard = {}
	s.drawn = nil
	s.drawnFrom = nil
	s.finisher = nil
	s.turnsRemaining = nil
	s.phase = "reveal"
	for _, p in s.players do
		p.grid = {}
		p.roundScore = nil
		p.revealsLeft = s.mode.reveals
		for _ = 1, s.mode.columns * s.mode.rows do
			table.insert(p.grid, { card = table.remove(s.deck) :: number, up = false, gone = false })
		end
	end
	table.insert(s.discard, table.remove(s.deck) :: number)
	-- Cartes spéciales : mélangées dans la pioche après la distribution.
	if s.mode.specials then
		for _, entry in s.mode.specials :: { { number } } do
			for _ = 1, entry[2] do
				table.insert(s.deck, entry[1])
			end
		end
		shuffle(s.deck, s.rand)
	end
	emit(s, { kind = "roundStart", round = s.round })
end

local function beginTurns(s: State)
	-- Celui dont les cartes retournées valent le plus commence
	-- (en cas d'égalité, le premier dans l'ordre de la table).
	local best, bestScore = 1, -math.huge
	for i, p in s.players do
		local score = Rules.visibleScore(p)
		if score > bestScore then
			best, bestScore = i, score
		end
	end
	s.phase = "turn"
	s.current = best
	s.starter = best
	emit(s, { kind = "turnStart", player = s.players[best].id })
end

function Rules.initialReveal(s: State, id: number, slotIndex: number): (boolean, string?)
	if s.phase ~= "reveal" then
		return false, "Ce n'est pas la phase de révélation."
	end
	local p = findPlayer(s, id)
	if not p then
		return false, "Joueur inconnu."
	end
	if p.revealsLeft <= 0 then
		return false, "Tu as déjà retourné tes cartes."
	end
	local slot = p.grid[slotIndex]
	if not slot or slot.up then
		return false, "Choisis une carte cachée."
	end
	slot.up = true
	p.revealsLeft -= 1
	emit(s, { kind = "reveal", player = id, slot = slotIndex, card = slot.card })
	for _, other in s.players do
		if other.revealsLeft > 0 then
			return true
		end
	end
	beginTurns(s)
	return true
end

local function checkColumns(s: State, p: Player)
	for column = 1, s.mode.columns do
		local slots = Rules.columnSlots(s, column)
		local cards = {}
		local complete = true
		for _, index in slots do
			local slot = p.grid[index]
			if slot.gone or not slot.up then
				complete = false
				break
			end
			table.insert(cards, slot.card)
		end
		if complete and Rules.cardsMatch(cards) then
			local inOrder = table.clone(cards)
			for _, index in slots do
				p.grid[index].gone = true
			end
			-- La carte « normale » de la colonne finit sur le dessus de la défausse.
			table.sort(cards, function(a, b)
				return (a == Config.PRISM and 0 or 1) < (b == Config.PRISM and 0 or 1)
			end)
			for _, card in cards do
				table.insert(s.discard, card)
			end
			emit(s, { kind = "columnCleared", player = p.id, column = column, slots = slots, cards = inOrder })
		end
	end
end

local function endRound(s: State)
	-- On révèle tout, on vérifie les colonnes une dernière fois, on compte.
	for _, p in s.players do
		for _, slot in p.grid do
			if not slot.gone then
				slot.up = true
			end
		end
		checkColumns(s, p)
		p.roundScore = Rules.visibleScore(p)
	end

	local finisherIndex = s.finisher
	if finisherIndex then
		local f = s.players[finisherIndex]
		local strictlyLowest = true
		for i, p in s.players do
			if i ~= finisherIndex and (p.roundScore :: number) <= (f.roundScore :: number) then
				strictlyLowest = false
			end
		end
		local delta = if strictlyLowest then Config.FINISHER_BONUS else Config.FINISHER_PENALTY
		f.roundScore = (f.roundScore :: number) + delta
		emit(s, { kind = "finisherResult", player = f.id, success = strictlyLowest, delta = delta })
	end

	local gameOver = s.maxRounds ~= nil and s.round >= (s.maxRounds :: number)
	for _, p in s.players do
		p.total += p.roundScore :: number
		if p.total >= s.mode.scoreLimit then
			gameOver = true
		end
	end

	s.drawn = nil
	s.drawnFrom = nil
	if gameOver then
		local lowest = math.huge
		for _, p in s.players do
			lowest = math.min(lowest, p.total)
		end
		local winners = {}
		for _, p in s.players do
			if p.total == lowest then
				table.insert(winners, p.id)
			end
		end
		s.winners = winners
		s.phase = "gameEnd"
		emit(s, { kind = "gameEnd", winners = winners })
	else
		s.phase = "roundEnd"
		emit(s, { kind = "roundEnd", round = s.round })
	end
end

local function endTurn(s: State)
	local p = s.players[s.current]
	checkColumns(s, p)

	if s.finisher == nil and hiddenCount(p) == 0 then
		s.finisher = s.current
		s.turnsRemaining = #s.players - 1
		emit(s, { kind = "finisher", player = p.id })
	elseif s.finisher ~= nil then
		s.turnsRemaining = (s.turnsRemaining :: number) - 1
	end

	if s.finisher ~= nil and (s.turnsRemaining :: number) <= 0 then
		endRound(s)
		return
	end

	s.current = (s.current % #s.players) + 1
	emit(s, { kind = "turnStart", player = s.players[s.current].id })
end

local function checkTurn(s: State, id: number): (Player?, string?)
	if s.phase ~= "turn" then
		return nil, "Ce n'est pas le moment de jouer."
	end
	local p = s.players[s.current]
	if p.id ~= id then
		return nil, "Ce n'est pas ton tour."
	end
	return p, nil
end

-- Actions de tour ------------------------------------------------------------

function Rules.drawDeck(s: State, id: number): (boolean, string?)
	local p, err = checkTurn(s, id)
	if not p then
		return false, err
	end
	if s.drawn ~= nil then
		return false, "Tu as déjà une carte en main."
	end
	local card = drawFromDeck(s)
	if card == nil then
		-- Plus aucune carte nulle part : la manche se termine.
		endRound(s)
		return true
	end
	s.drawn = card
	s.drawnFrom = "deck"
	emit(s, { kind = "draw", player = id, from = "deck", card = card })
	return true
end

function Rules.takeDiscard(s: State, id: number): (boolean, string?)
	local p, err = checkTurn(s, id)
	if not p then
		return false, err
	end
	if s.drawn ~= nil then
		return false, "Tu as déjà une carte en main."
	end
	if #s.discard == 0 then
		return false, "La défausse est vide."
	end
	s.drawn = table.remove(s.discard)
	s.drawnFrom = "discard"
	emit(s, { kind = "draw", player = id, from = "discard", card = s.drawn })
	return true
end

-- Remplace une carte de sa grille par la carte en main.
function Rules.replace(s: State, id: number, slotIndex: number): (boolean, string?)
	local p, err = checkTurn(s, id)
	if not p then
		return false, err
	end
	local drawn = s.drawn
	if drawn == nil then
		return false, "Pioche d'abord une carte."
	end
	if Modes.isSpecial(drawn) then
		return false, "Une carte spéciale ne se pose pas : utilise-la ou défausse-la."
	end
	local slot = p.grid[slotIndex]
	if not slot or slot.gone then
		return false, "Emplacement invalide."
	end
	local old = slot.card
	slot.card = drawn
	slot.up = true
	table.insert(s.discard, old)
	s.drawn = nil
	s.drawnFrom = nil
	emit(s, { kind = "replace", player = id, slot = slotIndex, card = drawn, old = old })
	endTurn(s)
	return true
end

-- Défausse la carte piochée et retourne une carte cachée.
-- (Impossible avec une carte prise dans la défausse.)
function Rules.discardAndReveal(s: State, id: number, slotIndex: number?): (boolean, string?)
	local p, err = checkTurn(s, id)
	if not p then
		return false, err
	end
	local drawn = s.drawn
	if drawn == nil then
		return false, "Pioche d'abord une carte."
	end
	if s.drawnFrom ~= "deck" then
		return false, "Une carte prise dans la défausse doit être posée dans ta grille."
	end
	local hidden = hiddenCount(p)
	local slot = if slotIndex then p.grid[slotIndex] else nil
	if hidden > 0 then
		if not slot or slot.up or slot.gone then
			return false, "Choisis une carte cachée à retourner."
		end
	end
	-- Une carte spéciale défaussée quitte la partie (elle ne va pas sur la défausse).
	if not Modes.isSpecial(drawn) then
		table.insert(s.discard, drawn)
	end
	s.drawn = nil
	s.drawnFrom = nil
	emit(s, { kind = "discard", player = id, card = drawn, special = Modes.isSpecial(drawn) })
	if slot and not slot.up and not slot.gone then
		slot.up = true
		emit(s, { kind = "reveal", player = id, slot = slotIndex, card = slot.card })
	end
	endTurn(s)
	return true
end

-- Utilise la carte spéciale piochée (mode Stealer & Bomber).
-- Bombe : `slot` de l'adversaire `targetId` devient un 12 visible.
-- Voleur : la carte visible `slot` de l'adversaire est échangée avec ta carte `mySlot`
-- (les deux cartes finissent visibles).
function Rules.useSpecial(s: State, id: number, targetId: number, slotIndex: number, mySlot: number?): (boolean, string?)
	local p, err = checkTurn(s, id)
	if not p then
		return false, err
	end
	local drawn = s.drawn
	if drawn == nil or not Modes.isSpecial(drawn) then
		return false, "Tu n'as pas de carte spéciale en main."
	end
	local target = findPlayer(s, targetId)
	if not target or target == p then
		return false, "Choisis un adversaire."
	end
	local slot = target.grid[slotIndex]
	if not slot or slot.gone then
		return false, "Choisis une carte de l'adversaire."
	end
	if drawn == Config.BOMB then
		local old = if slot.up then slot.card else nil
		slot.card = Config.BOMB_VALUE
		slot.up = true
		emit(s, { kind = "bomb", player = id, target = targetId, slot = slotIndex, old = old, card = Config.BOMB_VALUE })
		checkColumns(s, target)
	else
		if not slot.up then
			return false, "Tu ne peux voler qu'une carte visible."
		end
		local mine = if mySlot then p.grid[mySlot] else nil
		if not mine or mine.gone then
			return false, "Choisis la carte de ta grille à échanger."
		end
		local stolen = slot.card
		local given = mine.card
		slot.card = given
		mine.card = stolen
		mine.up = true
		emit(s, { kind = "steal", player = id, target = targetId, slot = slotIndex, mySlot = mySlot, card = stolen, given = given })
		checkColumns(s, target)
	end
	s.drawn = nil
	s.drawnFrom = nil
	endTurn(s)
	return true
end

-- Vue envoyée à un client : les cartes cachées sont retirées.
function Rules.view(s: State)
	local players = {}
	for _, p in s.players do
		local grid = {}
		for i, slot in p.grid do
			grid[i] = {
				up = slot.up,
				gone = slot.gone,
				card = if slot.up and not slot.gone then slot.card else nil,
			}
		end
		table.insert(players, {
			id = p.id,
			name = p.name,
			isBot = p.isBot,
			grid = grid,
			total = p.total,
			roundScore = p.roundScore,
			revealsLeft = p.revealsLeft,
			visible = Rules.visibleScore(p),
			connected = p.connected,
		})
	end
	return {
		players = players,
		deckCount = #s.deck,
		discardTop = s.discard[#s.discard],
		phase = s.phase,
		current = s.current,
		currentId = if s.players[s.current] then s.players[s.current].id else nil,
		drawn = s.drawn,
		drawnFrom = s.drawnFrom,
		finisherId = if s.finisher then s.players[s.finisher].id else nil,
		round = s.round,
		winners = s.winners,
		scoreLimit = s.mode.scoreLimit,
		mode = s.mode.id,
		columns = s.mode.columns,
		rows = s.mode.rows,
		maxRounds = s.maxRounds,
	}
end

return Rules
