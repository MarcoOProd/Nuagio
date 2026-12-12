--!strict
-- Nuagio : objets cosmétiques (dos de cartes, thèmes de grille, effets d'animation),
-- boutique Robux et passe de saison. Aucun objet ne donne d'avantage en jeu.
--
-- Pour vendre un objet : crée un « Developer Product » sur le Creator Dashboard,
-- puis colle son numéro dans `productId` (voir le README). Tant que `productId`
-- vaut 0, le bouton d'achat affiche « bientôt disponible ».

local Ranks = require(script.Parent.Ranks)

local Cosmetics = {}

export type Theme = { id: string, name: string, top: Color3, bottom: Color3, accent: Color3 }
export type Effect = {
	id: string,
	name: string,
	colors: { Color3 },
	shape: string, -- "diamond" | "circle" | "bar" | "star"
	motion: string, -- "burst" | "fall" | "rise"
	onFlip: boolean, -- petit effet aussi quand une carte se retourne
}
export type ShopItem = { id: string, category: string, price: number, productId: number }
export type SeasonLevel = { level: number, free: string?, premium: string? }

-- Dos de cartes en plus des dos de rang (boutique et saison) -----------------------
-- anim : animation du dos. image : image de fond facultative (voir le README),
-- par ex. image = "rbxassetid://1234567890". Laisse "" pour le dessin automatique.

Cosmetics.EXTRA_BACKS = {
	{ id = "galaxie", name = "Galaxie", top = Color3.fromRGB(10, 8, 40), bottom = Color3.fromRGB(45, 25, 110), cloud = Color3.fromRGB(255, 236, 170), anim = "galaxy", image = "" },
	{ id = "arcenciel", name = "Arc-en-ciel", top = Color3.fromRGB(255, 120, 150), bottom = Color3.fromRGB(120, 210, 255), cloud = Color3.fromRGB(255, 255, 255), anim = "rainbow", image = "" },
	{ id = "lave", name = "Lave", top = Color3.fromRGB(60, 15, 10), bottom = Color3.fromRGB(255, 110, 30), cloud = Color3.fromRGB(255, 220, 120), anim = "lava", image = "" },
	{ id = "sakura", name = "Sakura", top = Color3.fromRGB(255, 170, 200), bottom = Color3.fromRGB(255, 235, 240), cloud = Color3.fromRGB(255, 120, 170), anim = "sakura", image = "" },
	-- Saison 1
	{ id = "s1_flocon", name = "Flocon", top = Color3.fromRGB(150, 200, 240), bottom = Color3.fromRGB(235, 248, 255), cloud = Color3.fromRGB(120, 170, 220), anim = "snow" },
	{ id = "s1_aurore", name = "Aurore d'hiver", top = Color3.fromRGB(20, 40, 80), bottom = Color3.fromRGB(90, 220, 200), cloud = Color3.fromRGB(230, 200, 255), anim = "aurora" },
	{ id = "s1_blizzard", name = "Blizzard", top = Color3.fromRGB(70, 90, 120), bottom = Color3.fromRGB(220, 230, 245), cloud = Color3.fromRGB(255, 255, 255), anim = "blizzard" },
	{ id = "s1_cristal", name = "Cœur de glace", top = Color3.fromRGB(30, 80, 160), bottom = Color3.fromRGB(180, 240, 255), cloud = Color3.fromRGB(255, 255, 255), anim = "crystal" },
} :: { Ranks.Back }

-- Thèmes de grille (fond du panneau de chaque joueur) ------------------------------

Cosmetics.THEMES = {
	{ id = "classique", name = "Classique", top = Color3.fromRGB(28, 40, 78), bottom = Color3.fromRGB(48, 66, 120), accent = Color3.fromRGB(255, 205, 90) },
	{ id = "nuit", name = "Nuit étoilée", top = Color3.fromRGB(10, 10, 35), bottom = Color3.fromRGB(45, 35, 100), accent = Color3.fromRGB(255, 240, 160) },
	{ id = "couchant", name = "Coucher de soleil", top = Color3.fromRGB(120, 40, 90), bottom = Color3.fromRGB(240, 130, 70), accent = Color3.fromRGB(255, 230, 150) },
	{ id = "foret", name = "Forêt enchantée", top = Color3.fromRGB(15, 60, 40), bottom = Color3.fromRGB(70, 140, 80), accent = Color3.fromRGB(200, 255, 150) },
	{ id = "lagon", name = "Lagon", top = Color3.fromRGB(10, 80, 110), bottom = Color3.fromRGB(40, 180, 190), accent = Color3.fromRGB(255, 240, 180) },
	-- Saison 1
	{ id = "s1_givre", name = "Givre", top = Color3.fromRGB(60, 100, 150), bottom = Color3.fromRGB(150, 200, 235), accent = Color3.fromRGB(255, 255, 255) },
	{ id = "s1_banquise", name = "Banquise", top = Color3.fromRGB(20, 50, 90), bottom = Color3.fromRGB(110, 170, 220), accent = Color3.fromRGB(190, 240, 255) },
} :: { Theme }

-- Effets d'animation (colonne alignée, et retournement pour certains) -----------------

Cosmetics.EFFECTS = {
	{ id = "cristaux", name = "Éclats de cristal", colors = { Color3.fromRGB(255, 230, 140) }, shape = "diamond", motion = "burst", onFlip = false },
	{ id = "feu", name = "Feu d'artifice", colors = { Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 210, 80), Color3.fromRGB(120, 200, 255) }, shape = "circle", motion = "burst", onFlip = true },
	{ id = "petales", name = "Pluie de pétales", colors = { Color3.fromRGB(255, 160, 200), Color3.fromRGB(255, 220, 235) }, shape = "circle", motion = "fall", onFlip = true },
	{ id = "eclairs", name = "Éclairs", colors = { Color3.fromRGB(255, 240, 90), Color3.fromRGB(255, 255, 255) }, shape = "bar", motion = "burst", onFlip = true },
	-- Saison 1
	{ id = "s1_neige", name = "Flocons", colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 230, 255) }, shape = "star", motion = "fall", onFlip = true },
	{ id = "s1_etoiles", name = "Étoiles filantes", colors = { Color3.fromRGB(255, 250, 200), Color3.fromRGB(180, 220, 255) }, shape = "star", motion = "rise", onFlip = true },
} :: { Effect }

Cosmetics.DEFAULT_THEME = "classique"
Cosmetics.DEFAULT_EFFECT = "cristaux"

-- Boutique Robux --------------------------------------------------------------------
-- price : prix affiché (doit correspondre au prix du produit sur Roblox).
-- productId : numéro du Developer Product (0 = pas encore créé).

Cosmetics.SHOP = {
	{ id = "galaxie", category = "back", price = 75, productId = 0 },
	{ id = "arcenciel", category = "back", price = 75, productId = 0 },
	{ id = "lave", category = "back", price = 99, productId = 0 },
	{ id = "sakura", category = "back", price = 99, productId = 0 },
	{ id = "nuit", category = "theme", price = 99, productId = 0 },
	{ id = "couchant", category = "theme", price = 99, productId = 0 },
	{ id = "foret", category = "theme", price = 99, productId = 0 },
	{ id = "lagon", category = "theme", price = 99, productId = 0 },
	{ id = "feu", category = "effect", price = 149, productId = 0 },
	{ id = "petales", category = "effect", price = 149, productId = 0 },
	{ id = "eclairs", category = "effect", price = 149, productId = 0 },
} :: { ShopItem }

-- Passe de saison ---------------------------------------------------------------------
-- XP gagnée à chaque partie ; la piste gratuite est pour tous, la piste premium
-- demande le Game Pass « Passe de saison » (numéro dans `passId`, 0 = pas encore créé).

Cosmetics.SEASON = {
	id = "s1",
	name = "Saison 1 : Vents d'hiver",
	passId = 0,
	passPrice = 199,
	xpPerLevel = 100,
	xpPerGame = 30,
	xpWinBonus = 20,
	xpRankedBonus = 10,
	levels = {
		{ level = 1, free = nil, premium = "s1_aurore" },
		{ level = 2, free = "s1_flocon", premium = nil },
		{ level = 3, free = nil, premium = "s1_banquise" },
		{ level = 4, free = nil, premium = "s1_neige" },
		{ level = 5, free = "s1_givre", premium = nil },
		{ level = 6, free = nil, premium = "s1_cristal" },
		{ level = 7, free = nil, premium = "s1_etoiles" },
		{ level = 8, free = "s1_blizzard", premium = nil },
		{ level = 9, free = nil, premium = "lagon" },
		{ level = 10, free = nil, premium = "feu" },
	} :: { SeasonLevel },
}
Cosmetics.SEASON_MAX_LEVEL = #Cosmetics.SEASON.levels

-- Recherches ------------------------------------------------------------------------

function Cosmetics.back(id: string?): Ranks.Back
	for _, back in Ranks.BACKS do
		if back.id == id then
			return back
		end
	end
	for _, back in Cosmetics.EXTRA_BACKS do
		if back.id == id then
			return back
		end
	end
	return Ranks.BACKS[1]
end

function Cosmetics.theme(id: string?): Theme
	for _, theme in Cosmetics.THEMES do
		if theme.id == id then
			return theme
		end
	end
	return Cosmetics.THEMES[1]
end

function Cosmetics.effect(id: string?): Effect
	for _, effect in Cosmetics.EFFECTS do
		if effect.id == id then
			return effect
		end
	end
	return Cosmetics.EFFECTS[1]
end

-- Catégorie d'un objet ("back", "theme", "effect") ou nil s'il n'existe pas.
function Cosmetics.categoryOf(id: string): string?
	for _, back in Ranks.BACKS do
		if back.id == id then
			return "back"
		end
	end
	for _, back in Cosmetics.EXTRA_BACKS do
		if back.id == id then
			return "back"
		end
	end
	for _, theme in Cosmetics.THEMES do
		if theme.id == id then
			return "theme"
		end
	end
	for _, effect in Cosmetics.EFFECTS do
		if effect.id == id then
			return "effect"
		end
	end
	return nil
end

function Cosmetics.nameOf(id: string): string
	local category = Cosmetics.categoryOf(id)
	if category == "back" then
		return Cosmetics.back(id).name
	elseif category == "theme" then
		return Cosmetics.theme(id).name
	elseif category == "effect" then
		return Cosmetics.effect(id).name
	end
	return id
end

function Cosmetics.shopItem(id: string): ShopItem?
	for _, item in Cosmetics.SHOP do
		if item.id == id then
			return item
		end
	end
	return nil
end

function Cosmetics.shopItemByProduct(productId: number): ShopItem?
	if productId == 0 then
		return nil
	end
	for _, item in Cosmetics.SHOP do
		if item.productId == productId then
			return item
		end
	end
	return nil
end

function Cosmetics.seasonLevel(xp: number): number
	return math.clamp(math.floor(xp / Cosmetics.SEASON.xpPerLevel), 0, Cosmetics.SEASON_MAX_LEVEL)
end

-- Objet payant (boutique ou récompense du passe de saison) ?
function Cosmetics.isPaid(id: string): boolean
	if Cosmetics.shopItem(id) then
		return true
	end
	for _, entry in Cosmetics.SEASON.levels do
		if entry.free == id or entry.premium == id then
			return true
		end
	end
	return false
end

-- Le joueur peut-il utiliser cet objet ?
-- profile : { best, owned, seasonXp, seasonId } ; hasPass : passe de saison premium.
function Cosmetics.canUse(profile: any, hasPass: boolean, id: string): boolean
	if id == Cosmetics.DEFAULT_THEME or id == Cosmetics.DEFAULT_EFFECT then
		return true
	end
	-- Compte testeur : tous les objets payants sont débloqués.
	if profile.allAccess == true and Cosmetics.isPaid(id) then
		return true
	end
	if table.find(Ranks.unlockedBacks(profile.best or 0), id) then
		return true
	end
	if type(profile.owned) == "table" and profile.owned[id] then
		return true
	end
	local level = if profile.seasonId == Cosmetics.SEASON.id then Cosmetics.seasonLevel(profile.seasonXp or 0) else 0
	for _, entry in Cosmetics.SEASON.levels do
		if entry.level <= level then
			if entry.free == id or (hasPass and entry.premium == id) then
				return true
			end
		end
	end
	return false
end

-- Émotes gratuites (pendant une partie).
-- Chat rapide : phrases toutes faites (gratuites, pas de texte libre).
Cosmetics.QUICK_CHAT = {
	"Bonne chance à tous !",
	"Bien joué !",
	"Merci !",
	"Joli coup !",
	"Oh non, ma colonne !",
	"Je vais gagner cette manche !",
	"C'est serré !",
	"Je réfléchis...",
	"Dépêche-toi un peu !",
	"Désolé !",
	"Bravo au gagnant !",
	"On en refait une ?",
}

Cosmetics.EMOTES = { "👍", "😂", "😮", "😅", "GG !", "Bien joué !", "Aïe...", "Oups !" }

return Cosmetics
