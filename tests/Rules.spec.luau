-- Tests des règles de Nuagio (exécutés hors de Roblox par tests/run.sh).
local Config = require("./Config")
local Rules = require("./Rules")
local Bot = require("./Bot")
local Modes = require("./Modes")

local passed, failed = 0, 0
local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print("ÉCHEC : " .. name .. "\n  " .. tostring(err))
	end
end
local function eq(a: any, b: any, msg: string?)
	if a ~= b then
		error((msg or "") .. " attendu " .. tostring(b) .. ", obtenu " .. tostring(a), 2)
	end
end

local function seeded(seed: number)
	local r = Random and Random.new(seed)
	if r then
		return function(n: number)
			return r:NextInteger(1, n)
		end
	end
	math.randomseed(seed)
	return function(n: number)
		return math.random(1, n)
	end
end

local deckSize = 0
for _, e in Config.DECK do
	deckSize += e[2]
end

local function infos(n: number)
	local list = {}
	for i = 1, n do
		table.insert(list, { id = -i, name = "Bot" .. i, isBot = true })
	end
	return list
end

test("le paquet contient le bon nombre de cartes", function()
	local expected = 0
	for _, e in Config.DECK do
		expected += e[2]
	end
	eq(#Rules.buildDeck(seeded(1)), expected)
end)

test("le paquet suffit pour 8 joueurs", function()
	local s = Rules.newGame(infos(8), seeded(2))
	eq(#s.players[8].grid, Config.GRID_SIZE)
	assert(#s.deck > 10, "pioche trop petite")
end)

test("cardsMatch gère les Prismes", function()
	assert(Rules.cardsMatch({ 5, 5, 5 }))
	assert(Rules.cardsMatch({ 5, Config.PRISM, 5 }))
	assert(Rules.cardsMatch({ Config.PRISM, Config.PRISM, Config.PRISM }))
	assert(not Rules.cardsMatch({ 5, 4, 5 }))
end)

test("la phase de révélation désigne le joueur de départ", function()
	local s = Rules.newGame(infos(2), seeded(3))
	s.players[1].grid[1].card = 10
	s.players[1].grid[2].card = 10
	s.players[2].grid[1].card = 1
	s.players[2].grid[2].card = 1
	assert(Rules.initialReveal(s, -1, 1))
	assert(Rules.initialReveal(s, -1, 2))
	local ok = Rules.initialReveal(s, -1, 3)
	assert(not ok, "3e révélation refusée")
	assert(Rules.initialReveal(s, -2, 1))
	eq(s.phase, "reveal")
	assert(Rules.initialReveal(s, -2, 2))
	eq(s.phase, "turn")
	eq(s.current, 1)
end)

test("une colonne identique disparaît", function()
	local s = Rules.newGame(infos(2), seeded(4))
	s.phase = "turn"
	s.current = 1
	local p = s.players[1]
	for _, i in Rules.columnSlots(s, 2) do
		p.grid[i].card = 7
		p.grid[i].up = true
	end
	p.grid[10].card = 3 -- on remplace celle du bas par un 7
	s.discard = { 7 }
	assert(Rules.takeDiscard(s, -1))
	assert(Rules.replace(s, -1, 10))
	assert(p.grid[2].gone and p.grid[6].gone and p.grid[10].gone, "colonne retirée")
	eq(s.discard[#s.discard], 7, "défausse")
	eq(s.current, 2)
end)

test("une carte de la défausse ne peut pas être défaussée", function()
	local s = Rules.newGame(infos(2), seeded(5))
	s.phase = "turn"
	s.current = 1
	assert(Rules.takeDiscard(s, -1))
	local ok = Rules.discardAndReveal(s, -1, 1)
	assert(not ok)
end)

test("on ne joue pas hors de son tour", function()
	local s = Rules.newGame(infos(2), seeded(6))
	s.phase = "turn"
	s.current = 1
	assert(not Rules.drawDeck(s, -2))
end)

test("Pari du Voyageur : bonus et pénalité", function()
	local s = Rules.newGame(infos(2), seeded(7), "ranked")
	s.phase = "turn"
	s.current = 1
	local a, b = s.players[1], s.players[2]
	for i, slot in a.grid do
		slot.card = if i <= 4 then 0 else 1
		slot.up = i ~= 12
	end
	a.grid[1].card, a.grid[5].card, a.grid[9].card = 0, 1, 2 -- pas de colonne
	a.grid[2].card, a.grid[6].card, a.grid[10].card = 0, 1, 2
	a.grid[3].card, a.grid[7].card, a.grid[11].card = 0, 1, 2
	a.grid[4].card, a.grid[8].card, a.grid[12].card = 0, 1, 2
	for i, slot in b.grid do
		slot.card = (i % 4) + 5
		slot.up = false
	end
	b.grid[1].card, b.grid[5].card, b.grid[9].card = 6, 7, 8
	assert(Rules.drawDeck(s, -1))
	s.drawn = 0
	assert(Rules.replace(s, -1, 12)) -- dernière carte cachée : A termine
	eq(s.finisher, 1)
	-- B joue son dernier tour
	assert(Rules.drawDeck(s, -2))
	assert(Rules.discardAndReveal(s, -2, 2))
	eq(s.phase, "roundEnd")
	-- A : 0*4 + 1*4 + 2*3 + 0 = 10, plus petit score : bonus éventuel
	eq(a.roundScore, 10 + Config.FINISHER_BONUS, "score de A")
	assert((b.roundScore :: number) > 10)
end)

test("le paquet fait 165 cartes dont 16 valent 0", function()
	local total, zeros = 0, 0
	for _, e in Config.DECK do
		total += e[2]
		if Rules.points(e[1]) == 0 then
			zeros += e[2]
		end
	end
	eq(total, 165)
	eq(zeros, 16)
end)

test("le finisseur qui n'est pas le plus bas prend la pénalité", function()
	local s = Rules.newGame(infos(2), seeded(8))
	s.phase = "turn"
	s.current = 1
	local a, b = s.players[1], s.players[2]
	for i, slot in a.grid do
		slot.card = ((i - 1) // 4) + 9 -- lignes de 9, 10, 11 : aucune colonne
		slot.up = i ~= 12
	end
	a.grid[12].card = 1
	for _, slot in b.grid do
		slot.card = -1
		slot.up = true
	end
	b.grid[1].card, b.grid[5].card, b.grid[9].card = -3, -2, 0 -- pas de colonne pour B
	b.grid[1].up = false
	assert(Rules.drawDeck(s, -1))
	s.drawn = 9
	assert(Rules.replace(s, -1, 12))
	assert(Rules.drawDeck(s, -2))
	assert(Rules.discardAndReveal(s, -2, 1))
	assert(s.phase == "roundEnd" or s.phase == "gameEnd", "manche terminée")
	local raw = 9 * 4 + 10 * 4 + 11 * 3 + 9
	eq(a.roundScore, raw + Config.FINISHER_PENALTY, "score de A")
end)

test("des parties complètes entre bots se terminent", function()
	for seed = 1, 60 do
		local n = (seed % 7) + 2
		local s = Rules.newGame(infos(n), seeded(seed * 13), "ranked")
		local steps = 0
		while s.phase ~= "gameEnd" do
			steps += 1
			assert(steps < 20000, "partie infinie (graine " .. seed .. ")")
			if s.phase == "roundEnd" then
				Rules.startRound(s)
			elseif s.phase == "reveal" then
				for _, p in s.players do
					while p.revealsLeft > 0 and s.phase == "reveal" do
						local action = Bot.decide(s, p.id) :: Bot.Action
						assert(Bot.apply(s, p.id, action))
					end
				end
			else
				local id = s.players[s.current].id
				local action = Bot.decide(s, id)
				assert(action, "aucune action")
				local ok, err = Bot.apply(s, id, action :: Bot.Action)
				assert(ok, err)
			end
			-- invariants : nombre total de cartes constant
			local count = #s.deck + #s.discard + (if s.drawn then 1 else 0)
			for _, p in s.players do
				count += #p.grid
			end
			-- les cartes « gone » restent dans la grille ET vont à la défausse
			local gone = 0
			for _, p in s.players do
				for _, slot in p.grid do
					if slot.gone then
						gone += 1
					end
				end
			end
			if s.phase ~= "roundEnd" and s.phase ~= "gameEnd" then
				eq(count - gone, deckSize, "cartes perdues")
			end
		end
		assert(s.winners and #s.winners >= 1)
	end
end)

test("points de classement selon la place", function()
	local Ranks = require("./Ranks")
	eq(Ranks.pointsForPlace(1, 4), Ranks.WIN_POINTS)
	eq(Ranks.pointsForPlace(4, 4), Ranks.LAST_POINTS)
	eq(Ranks.tierFor(0).id, "fer")
	eq(Ranks.tierFor(260).id, "argent")
	eq(Ranks.tierFor(5000).id, "grandmaster")
	eq(#Ranks.unlockedBacks(460), 4)
	eq(#Ranks.BACKS, #Ranks.TIERS)
end)

test("tutoriel : la partie s'arrête après une manche", function()
	local s = Rules.newGame(infos(2), seeded(11))
	s.maxRounds = 1
	local steps = 0
	while s.phase ~= "gameEnd" do
		steps += 1
		assert(steps < 5000, "trop long")
		assert(s.phase ~= "roundEnd", "pas de 2e manche")
		if s.phase == "reveal" then
			for _, p in s.players do
				while p.revealsLeft > 0 and s.phase == "reveal" do
					assert(Bot.apply(s, p.id, Bot.decide(s, p.id) :: Bot.Action))
				end
			end
		else
			local id = s.players[s.current].id
			assert(Bot.apply(s, id, Bot.decide(s, id) :: Bot.Action))
		end
	end
	eq(s.round, 1)
end)

test("boutique et passe de saison cohérents", function()
	local Cosmetics = require("./Cosmetics")
	local seen = {}
	for _, item in Cosmetics.SHOP do
		assert(Cosmetics.categoryOf(item.id) == item.category, "catégorie de " .. item.id)
		assert(not seen[item.id], "doublon " .. item.id)
		seen[item.id] = true
	end
	for _, entry in Cosmetics.SEASON.levels do
		for _, id in { entry.free, entry.premium } do
			if id then
				assert(Cosmetics.categoryOf(id) ~= nil, "récompense inconnue " .. id)
			end
		end
	end
	local profile = { best = 0, owned = { nuit = true }, seasonId = Cosmetics.SEASON.id, seasonXp = 250 }
	assert(Cosmetics.canUse(profile, false, "fer"), "dos de rang de base")
	assert(Cosmetics.canUse(profile, false, "nuit"), "objet acheté")
	assert(not Cosmetics.canUse(profile, false, "galaxie"), "objet non acheté")
	assert(Cosmetics.canUse(profile, false, "s1_flocon"), "récompense gratuite niveau 2")
	assert(not Cosmetics.canUse(profile, false, "s1_aurore"), "premium sans passe")
	assert(Cosmetics.canUse(profile, true, "s1_aurore"), "premium avec passe")
	assert(not Cosmetics.canUse(profile, true, "s1_givre"), "niveau 5 pas atteint")
	eq(Cosmetics.seasonLevel(99999), Cosmetics.SEASON_MAX_LEVEL)
	local tester = { best = 0, owned = {}, seasonId = Cosmetics.SEASON.id, seasonXp = 0, allAccess = true }
	assert(Cosmetics.canUse(tester, false, "galaxie"), "testeur : boutique")
	assert(Cosmetics.canUse(tester, false, "s1_cristal"), "testeur : saison premium")
	assert(not Cosmetics.canUse(tester, false, "grandmaster"), "testeur : pas les dos de rang")
end)

-- Joue une partie complète entre bots ; renvoie l'état final.
local function playOut(n: number, seed: number, modeId: string?)
	local s = Rules.newGame(infos(n), seeded(seed), modeId)
	local steps = 0
	local specialsUsed = 0
	while s.phase ~= "gameEnd" do
		steps += 1
		assert(steps < 30000, "partie infinie (graine " .. seed .. ", mode " .. tostring(modeId) .. ")")
		if s.phase == "roundEnd" then
			Rules.startRound(s)
		elseif s.phase == "reveal" then
			for _, p in s.players do
				while p.revealsLeft > 0 and s.phase == "reveal" do
					assert(Bot.apply(s, p.id, Bot.decide(s, p.id) :: Bot.Action))
				end
			end
		else
			local id = s.players[s.current].id
			local action = Bot.decide(s, id)
			assert(action, "aucune action")
			if (action :: Bot.Action).kind == "useSpecial" then
				specialsUsed += 1
			end
			local ok, err = Bot.apply(s, id, action :: Bot.Action)
			assert(ok, err)
		end
		-- Les cartes spéciales ne finissent jamais dans une grille ni sur la défausse.
		for _, p in s.players do
			for _, slot in p.grid do
				assert(not Modes.isSpecial(slot.card), "carte spéciale dans une grille")
			end
		end
		for _, card in s.discard do
			assert(not Modes.isSpecial(card), "carte spéciale sur la défausse")
		end
	end
	assert(s.winners and #s.winners >= 1)
	return s, specialsUsed
end

test("chaque mode : parties complètes entre bots", function()
	local used = 0
	for _, mode in Modes.LIST do
		for seed = 1, 12 do
			local n = (seed % 7) + 2
			local s, specials = playOut(n, seed * 31, mode.id)
			eq(#s.players[1].grid, mode.columns * mode.rows, mode.id .. " taille de grille")
			if mode.maxRounds then
				assert(s.round <= mode.maxRounds, mode.id .. " trop de manches")
			end
			used += specials
		end
	end
	assert(used > 0, "les bots n'utilisent jamais les cartes spéciales")
end)

test("modes normaux en une manche, classé jusqu'à 100 points", function()
	for _, mode in Modes.LIST do
		eq(mode.maxRounds, 1, mode.id)
	end
	eq(Modes.get("ranked").maxRounds, nil, "classé")
	eq(Modes.get("ranked").scoreLimit, 100, "classé")
	assert(not Modes.isValid("ranked"), "le classé ne se choisit pas dans le menu")
	local s = playOut(4, 99, "classic")
	eq(s.round, 1, "une seule manche")
end)

test("le paquet suffit pour 8 joueurs en grande grille", function()
	local s = Rules.newGame(infos(8), seeded(5), "grande")
	eq(#s.players[8].grid, 18)
	assert(#s.deck > 5, "pioche trop petite")
end)

test("Bombe : la carte visée devient un 12", function()
	local s = Rules.newGame(infos(2), seeded(6), "stealer")
	s.phase = "turn"
	s.current = 1
	s.drawn = Config.BOMB
	s.drawnFrom = "deck"
	local target = s.players[2]
	target.grid[1].card = -3
	target.grid[1].up = true
	assert(not Rules.replace(s, -1, 1), "une carte spéciale ne se pose pas")
	assert(Rules.useSpecial(s, -1, -2, 1))
	eq(target.grid[1].card, 12)
	assert(target.grid[1].up)
	eq(s.drawn, nil)
	eq(s.players[s.current].id, -2, "tour suivant")
end)

test("Voleur : échange avec une carte visible seulement", function()
	local s = Rules.newGame(infos(2), seeded(7), "stealer")
	s.phase = "turn"
	s.current = 1
	s.drawn = Config.STEAL
	s.drawnFrom = "deck"
	local me, target = s.players[1], s.players[2]
	target.grid[3].up = false
	assert(not Rules.useSpecial(s, -1, -2, 3, 1), "carte cachée")
	target.grid[4].card = -2
	target.grid[4].up = true
	me.grid[5].card = 11
	me.grid[5].up = false
	assert(Rules.useSpecial(s, -1, -2, 4, 5))
	eq(me.grid[5].card, -2)
	assert(me.grid[5].up)
	eq(target.grid[4].card, 11)
	assert(not Rules.useSpecial(s, -2, -2, 4, 5), "pas soi-même")
end)

test("carte spéciale défaussée : elle quitte la partie", function()
	local s = Rules.newGame(infos(2), seeded(8), "stealer")
	s.phase = "turn"
	s.current = 1
	s.drawn = Config.STEAL
	s.drawnFrom = "deck"
	local before = #s.discard
	local hidden = nil
	for i, slot in s.players[1].grid do
		if not slot.up then
			hidden = i
			break
		end
	end
	assert(Rules.discardAndReveal(s, -1, hidden))
	eq(#s.discard, before, "pas sur la défausse")
end)

test("défis quotidiens : 3 défis différents, stables pour un même jour", function()
	local Challenges = require("./Challenges")
	local seenIds = {}
	for day = 20000, 20400 do
		local defs = Challenges.forDay(day)
		eq(#defs, Challenges.PER_DAY, "nombre de défis")
		local groups = {}
		for _, def in defs do
			assert(not groups[def.group], "deux défis du même groupe")
			groups[def.group] = true
			seenIds[def.id] = true
		end
		eq(Challenges.forDay(day)[1].id, defs[1].id, "même tirage")
	end
	for _, def in Challenges.POOL do
		assert(seenIds[def.id], "défi jamais tiré : " .. def.id)
	end
	local result = { won = true, mode = "eclair", ranked = false, columns = 2, lowRounds = 1 }
	eq(Challenges.amount(Challenges.POOL[3], result), 1, "victoire")
	eq(Challenges.amount(Challenges.POOL[5], result), 2, "colonnes")
	eq(Challenges.dayOf(86400 - 3600), 1, "minuit à Paris")
end)

print(string.format("%d réussis, %d échoués", passed, failed))
if failed > 0 then
	error("tests échoués")
end
