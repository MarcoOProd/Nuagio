--!strict
-- Nuagio : profils des joueurs (points de classement, victoires, dos de cartes).
-- Sauvegardés avec DataStoreService. Si les DataStores ne sont pas disponibles
-- (jeu non publié, ou accès aux API désactivé dans Studio), le profil reste en
-- mémoire le temps de la session et le joueur en est prévenu.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ranks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ranks"))
local Cosmetics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Cosmetics"))
local Challenges = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Challenges"))

local ProfileStore = {}

export type Profile = {
	points: number, -- points de classement actuels
	best: number, -- meilleur total atteint (garde les dos débloqués)
	rankedGames: number,
	rankedWins: number,
	games: number,
	wins: number,
	back: string, -- dos de carte équipé
	theme: string, -- thème de grille équipé
	effect: string, -- effet d'animation équipé
	owned: { [string]: boolean }, -- objets achetés en boutique
	receipts: { string }, -- derniers achats déjà traités (évite les doublons)
	seasonId: string,
	seasonXp: number,
	tutorialDone: boolean,
	sfx: boolean, -- sons activés
	music: boolean, -- musique activée
	-- Statistiques détaillées
	rounds: number, -- manches jouées
	roundSum: number, -- somme des scores de manche (pour la moyenne)
	bestRound: number, -- meilleur score de manche (NO_RECORD si aucun)
	bestTotal: number, -- meilleur total final d'une partie (NO_RECORD si aucun)
	columns: number, -- colonnes alignées
	finishes: number, -- fois où le joueur a tout retourné en premier
	finishWins: number, -- ... en ayant le plus petit score
	streak: number, -- victoires d'affilée en cours
	bestStreak: number,
	history: { any }, -- 10 dernières parties
	dailyDay: number, -- jour des défis en cours (Challenges.dayOf)
	dailyProgress: { [string]: number }, -- avancement de chaque défi du jour
}

local NO_RECORD = 9999
ProfileStore.NO_RECORD = NO_RECORD
local HISTORY_SIZE = 10

local STORE_NAME = "NuagioProfiles_v1"
local BOARD_NAME = "NuagioRanked_v1"

local store: DataStore? = nil
local board: OrderedDataStore? = nil
local available = false

local profiles: { [number]: Profile } = {}
local passOwners: { [number]: boolean } = {} -- passe de saison premium (vérifié à chaque connexion)
local testers: { [number]: boolean } = {} -- comptes testeurs : objets payants débloqués (non sauvegardé)
local onChanged: ((Player, Profile) -> ())? = nil

local function default(): Profile
	return {
		points = 0,
		best = 0,
		rankedGames = 0,
		rankedWins = 0,
		games = 0,
		wins = 0,
		back = "fer",
		theme = Cosmetics.DEFAULT_THEME,
		effect = Cosmetics.DEFAULT_EFFECT,
		owned = {},
		receipts = {},
		seasonId = Cosmetics.SEASON.id,
		seasonXp = 0,
		tutorialDone = false,
		sfx = true,
		music = true,
		rounds = 0,
		roundSum = 0,
		bestRound = NO_RECORD,
		bestTotal = NO_RECORD,
		columns = 0,
		finishes = 0,
		finishWins = 0,
		streak = 0,
		bestStreak = 0,
		history = {},
		dailyDay = 0,
		dailyProgress = {},
	}
end

local function sanitize(data: any): Profile
	local p = default()
	if type(data) == "table" then
		for key, value in p do
			if type(data[key]) == type(value) then
				(p :: any)[key] = data[key]
			end
		end
	end
	return p
end

local function retry<T>(fn: () -> T): (boolean, T | string)
	local lastErr: any = nil
	for attempt = 1, 3 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < 3 then
			task.wait(attempt)
		end
	end
	return false, tostring(lastErr)
end

function ProfileStore.init(changed: (Player, Profile) -> ())
	onChanged = changed
	local ok = pcall(function()
		store = DataStoreService:GetDataStore(STORE_NAME)
		board = DataStoreService:GetOrderedDataStore(BOARD_NAME)
	end)
	available = ok and store ~= nil
	if not available then
		warn("[Nuagio] DataStores indisponibles : la progression ne sera pas sauvegardée.")
	end
end

function ProfileStore.isSaved(): boolean
	return available
end

function ProfileStore.load(player: Player): Profile
	-- Profil gardé en mémoire pendant une déconnexion : on le reprend tel quel.
	local kept = profiles[player.UserId]
	if kept then
		return kept
	end
	local profile = default()
	if available and store then
		local s = store :: DataStore
		local ok, result = retry(function()
			return s:GetAsync("u" .. player.UserId)
		end)
		if ok then
			profile = sanitize(result)
		else
			-- Ex. : accès aux API désactivé dans Studio. On continue sans sauvegarde.
			warn("[Nuagio] Chargement du profil impossible :", result)
			available = false
		end
	end
	-- Nouvelle saison : l'XP de saison repart de zéro (les objets gagnés restent).
	if profile.seasonId ~= Cosmetics.SEASON.id then
		profile.seasonId = Cosmetics.SEASON.id
		profile.seasonXp = 0
	end
	profiles[player.UserId] = profile
	return profile
end

function ProfileStore.setPass(userId: number, owns: boolean)
	passOwners[userId] = owns
end

function ProfileStore.hasPass(userId: number): boolean
	return passOwners[userId] == true or testers[userId] == true
end

function ProfileStore.setTester(userId: number, isTester: boolean)
	testers[userId] = isTester
end

function ProfileStore.isTester(userId: number): boolean
	return testers[userId] == true
end

-- Profil envoyé au client (avec l'info du passe de saison, non sauvegardée).
function ProfileStore.public(userId: number): any
	local profile = profiles[userId]
	if not profile then
		return nil
	end
	local copy: any = table.clone(profile)
	copy.receipts = nil
	copy.hasPass = passOwners[userId] == true or testers[userId] == true
	copy.allAccess = testers[userId] == true
	return copy
end

function ProfileStore.get(userId: number): Profile?
	return profiles[userId]
end

function ProfileStore.save(userId: number)
	local profile = profiles[userId]
	if not profile or not available or not store then
		return
	end
	local s = store :: DataStore
	local copy = table.clone(profile)
	task.spawn(function()
		local ok, err = retry(function()
			return s:SetAsync("u" .. userId, copy)
		end)
		if not ok then
			warn("[Nuagio] Sauvegarde impossible :", err)
		end
		if board then
			local b = board :: OrderedDataStore
			pcall(function()
				b:SetAsync("u" .. userId, copy.points)
			end)
		end
	end)
end

-- Sauvegarde immédiate (utilisée après un achat). Renvoie true si c'est enregistré.
function ProfileStore.saveNow(userId: number): boolean
	local profile = profiles[userId]
	if not profile then
		return false
	end
	if not available or not store then
		return true -- pas de DataStore (Studio sans accès API) : on garde en mémoire
	end
	local s = store :: DataStore
	local copy = table.clone(profile)
	local ok, err = retry(function()
		return s:SetAsync("u" .. userId, copy)
	end)
	if not ok then
		warn("[Nuagio] Sauvegarde après achat impossible :", err)
	end
	return ok
end

function ProfileStore.release(userId: number)
	ProfileStore.save(userId)
	profiles[userId] = nil
	passOwners[userId] = nil
	testers[userId] = nil
end

local function changed(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	local profile = profiles[userId]
	if player and profile and onChanged then
		onChanged(player, profile)
	end
end

-- Petits réglages du joueur (sons, tutoriel terminé).
function ProfileStore.setFlag(userId: number, key: string, value: boolean)
	local profile = profiles[userId]
	if not profile or (key ~= "tutorialDone" and key ~= "sfx" and key ~= "music") then
		return
	end
	(profile :: any)[key] = value
	ProfileStore.save(userId)
	changed(userId)
end

-- Renvoie le profil au joueur (après un changement non sauvegardé, ex. passe de saison).
function ProfileStore.refresh(userId: number)
	changed(userId)
end

-- Résultat d'une partie classée. Renvoie (gain, ancien rang, nouveau rang, dos débloqué ?).
function ProfileStore.applyRanked(userId: number, delta: number, won: boolean): (number, string, string, string?)
	local profile = profiles[userId]
	if not profile then
		return 0, "", "", nil
	end
	local before = Ranks.tierFor(profile.points)
	local oldBest = profile.best
	profile.points = math.max(0, profile.points + delta)
	profile.best = math.max(profile.best, profile.points)
	profile.rankedGames += 1
	if won then
		profile.rankedWins += 1
	end
	local after = Ranks.tierFor(profile.points)
	local newBack: string? = nil
	local bestTier = Ranks.tierFor(profile.best)
	if profile.best > oldBest and Ranks.tierFor(oldBest) ~= bestTier then
		newBack = bestTier.back
	end
	ProfileStore.save(userId)
	changed(userId)
	return delta, before.name, after.name, newBack
end

export type GameResult = {
	won: boolean,
	place: number,
	players: number,
	total: number,
	ranked: boolean,
	rounds: number,
	roundSum: number,
	bestRound: number?,
	columns: number,
	finishes: number,
	finishWins: number,
	lowRounds: number,
	specials: number,
	mode: string,
}

-- Fin d'une partie : victoires, séries, statistiques détaillées et historique.
function ProfileStore.recordGame(userId: number, result: GameResult)
	local profile = profiles[userId]
	if not profile then
		return
	end
	profile.games += 1
	if result.won then
		profile.wins += 1
		profile.streak += 1
		profile.bestStreak = math.max(profile.bestStreak, profile.streak)
	else
		profile.streak = 0
	end
	profile.rounds += result.rounds
	profile.roundSum += result.roundSum
	if result.bestRound then
		profile.bestRound = math.min(profile.bestRound, result.bestRound :: number)
	end
	profile.bestTotal = math.min(profile.bestTotal, result.total)
	profile.columns += result.columns
	profile.finishes += result.finishes
	profile.finishWins += result.finishWins
	table.insert(profile.history, 1, {
		t = os.time(),
		won = result.won,
		place = result.place,
		players = result.players,
		total = result.total,
		ranked = result.ranked,
	})
	while #profile.history > HISTORY_SIZE do
		table.remove(profile.history)
	end
	ProfileStore.save(userId)
	changed(userId)
end

-- Défis quotidiens : avance avec une partie terminée.
-- Renvoie les défis réussis grâce à cette partie (l'XP est donnée par l'appelant).
function ProfileStore.updateDaily(userId: number, result: GameResult): { Challenges.Def }
	local profile = profiles[userId]
	if not profile then
		return {}
	end
	local today = Challenges.dayOf(os.time())
	if profile.dailyDay ~= today then
		profile.dailyDay = today
		profile.dailyProgress = {}
	end
	local completed = {}
	for _, def in Challenges.forDay(today) do
		local before = profile.dailyProgress[def.id] or 0
		if before < def.target then
			local after = math.min(def.target, before + Challenges.amount(def, result :: any))
			profile.dailyProgress[def.id] = after
			if after >= def.target then
				table.insert(completed, def)
			end
		end
	end
	ProfileStore.save(userId)
	changed(userId)
	return completed
end

-- Équipe un objet cosmétique (dos, thème ou effet) si le joueur y a droit.
function ProfileStore.equip(userId: number, id: string): boolean
	local profile = profiles[userId]
	if not profile then
		return false
	end
	local category = Cosmetics.categoryOf(id)
	local check: any = table.clone(profile)
	check.allAccess = testers[userId] == true
	if not category or not Cosmetics.canUse(check, ProfileStore.hasPass(userId), id) then
		return false
	end
	if category == "back" then
		profile.back = id
	elseif category == "theme" then
		profile.theme = id
	else
		profile.effect = id
	end
	ProfileStore.save(userId)
	changed(userId)
	return true
end

-- Achat Robux : ajoute l'objet et mémorise le reçu. Renvoie true une fois sauvegardé.
function ProfileStore.grantPurchase(userId: number, itemId: string, purchaseId: string): boolean
	local profile = profiles[userId]
	if not profile then
		return false
	end
	if table.find(profile.receipts, purchaseId) then
		return true -- déjà traité
	end
	profile.owned[itemId] = true
	table.insert(profile.receipts, purchaseId)
	while #profile.receipts > 50 do
		table.remove(profile.receipts, 1)
	end
	local ok = ProfileStore.saveNow(userId)
	if not ok then
		-- On annule : Roblox redemandera plus tard, l'achat ne sera pas perdu.
		profile.owned[itemId] = nil
		table.remove(profile.receipts)
		return false
	end
	changed(userId)
	return true
end

-- XP du passe de saison. Renvoie (ancien niveau, nouveau niveau).
function ProfileStore.addSeasonXp(userId: number, amount: number): (number, number)
	local profile = profiles[userId]
	if not profile then
		return 0, 0
	end
	local before = Cosmetics.seasonLevel(profile.seasonXp)
	local maxXp = Cosmetics.SEASON_MAX_LEVEL * Cosmetics.SEASON.xpPerLevel
	profile.seasonXp = math.min(maxXp, profile.seasonXp + amount)
	local after = Cosmetics.seasonLevel(profile.seasonXp)
	ProfileStore.save(userId)
	changed(userId)
	return before, after
end

-- Top 10 du classement (vide si les DataStores sont indisponibles).
local cachedTop: { any } = {}
local cachedAt = -math.huge
function ProfileStore.top(): { any }
	if not available or not board then
		-- Sans sauvegarde : classement des joueurs présents sur ce serveur.
		local list = {}
		for userId, profile in profiles do
			local player = Players:GetPlayerByUserId(userId)
			table.insert(list, { name = if player then player.DisplayName else "?", points = profile.points })
		end
		table.sort(list, function(a, b)
			return a.points > b.points
		end)
		return list
	end
	if os.clock() - cachedAt < 60 then
		return cachedTop
	end
	cachedAt = os.clock()
	local b = board :: OrderedDataStore
	local ok, pages = pcall(function()
		return b:GetSortedAsync(false, 10)
	end)
	if not ok then
		return cachedTop
	end
	local list = {}
	for _, entry in (pages :: DataStorePages):GetCurrentPage() do
		local userId = tonumber(string.sub(entry.key, 2)) or 0
		local okName, name = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		table.insert(list, { name = if okName then name else "Joueur", points = entry.value })
	end
	cachedTop = list
	return list
end

return ProfileStore
