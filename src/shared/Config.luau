--!strict
-- Nuagio : réglages du jeu. Modifie ces valeurs pour équilibrer les parties.

local Config = {}

-- Grille de chaque joueur : 4 colonnes x 3 lignes = 12 cartes.
Config.COLUMNS = 4
Config.ROWS = 3
Config.GRID_SIZE = Config.COLUMNS * Config.ROWS

-- Nombre de cartes que chaque joueur retourne au début d'une manche.
Config.INITIAL_REVEALS = 2

-- La partie s'arrête dès qu'un joueur atteint ce total. Le plus petit total gagne.
Config.SCORE_LIMIT = 100

-- Valeur spéciale du « Prisme » (joker). Il vaut 0 point et complète
-- n'importe quelle colonne. (Variante originale de Nuagio.)
Config.PRISM = 99
Config.PRISM_POINTS = 0

-- Composition du paquet : { valeur, nombre d'exemplaires }.
-- Les « Éclats de givre » (valeurs négatives) sont rares et précieux.
Config.DECK = {
	{ -3, 4 },
	{ -2, 6 },
	{ -1, 8 },
	{ 0, 10 },
	{ 1, 9 },
	{ 2, 9 },
	{ 3, 9 },
	{ 4, 9 },
	{ 5, 9 },
	{ 6, 9 },
	{ 7, 9 },
	{ 8, 9 },
	{ 9, 9 },
	{ 10, 9 },
	{ 99, 5 }, -- Prismes
}

-- « Pari du Voyageur » (variante originale de Nuagio) :
-- le joueur qui termine la manche gagne un bonus s'il a strictement le plus
-- petit score de la manche, sinon il prend une pénalité.
Config.FINISHER_BONUS = -5
Config.FINISHER_PENALTY = 10

-- Salons
Config.MIN_PLAYERS = 2
Config.MAX_PLAYERS = 8
Config.QUICK_ROOM_SIZE = 4 -- partie rapide : complétée par des bots
Config.QUICK_COUNTDOWN = 10 -- secondes avant le lancement d'une partie rapide
Config.RANKED_ROOM_SIZE = 4 -- partie classée : uniquement des joueurs humains
Config.RANKED_COUNTDOWN = 15 -- secondes d'attente dès que 2 joueurs sont prêts
-- Dans Roblox Studio seulement, on complète les parties classées avec des bots
-- pour pouvoir tester seul. Jamais sur le vrai jeu publié.
Config.RANKED_BOTS_IN_STUDIO = true

-- Rythme
Config.TURN_TIME = 30 -- secondes par tour avant que le serveur joue à ta place
Config.REVEAL_TIME = 20 -- secondes pour retourner tes 2 premières cartes
Config.BOT_THINK_TIME = 1.2 -- délai entre deux actions d'un bot
Config.ROUND_END_DELAY = 8 -- secondes d'affichage du tableau des scores

Config.BOT_NAMES = {
	"Zéphyr",
	"Cumulus",
	"Aurore",
	"Stratus",
	"Nimbus",
	"Brise",
	"Céleste",
	"Orage",
	"Mistral",
	"Alizé",
}

return Config
