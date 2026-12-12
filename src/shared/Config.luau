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

-- Cartes spéciales du mode « Stealer & Bomber » (jamais posées dans une grille).
Config.STEAL = 101 -- Voleur : échange une de tes cartes contre une carte visible d'un adversaire
Config.BOMB = 102 -- Bombe : transforme une carte d'un adversaire en 12
Config.BOMB_VALUE = 12

-- Composition du paquet : { valeur, nombre d'exemplaires }. 165 cartes au total.
-- Les « Éclats de givre » (valeurs négatives) sont rares et précieux.
Config.DECK = {
	{ -3, 3 },
	{ -2, 3 },
	{ -1, 11 },
	{ 0, 10 },
	{ 1, 11 },
	{ 2, 11 },
	{ 3, 11 },
	{ 4, 11 },
	{ 5, 11 },
	{ 6, 11 },
	{ 7, 11 },
	{ 8, 11 },
	{ 9, 11 },
	{ 10, 11 },
	{ 11, 11 },
	{ 12, 11 },
	{ 99, 6 }, -- Prismes (des « 0 » spéciaux : 16 cartes valent 0 en tout)
}

-- « Pari du Voyageur » : le joueur qui termine la manche prend une pénalité
-- s'il n'a pas strictement le plus petit score de la manche.
-- (Mets un nombre négatif dans FINISHER_BONUS pour récompenser celui qui réussit.)
Config.FINISHER_BONUS = 0
Config.FINISHER_PENALTY = 20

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
Config.RECONNECT_TIME = 120 -- secondes pour revenir dans sa partie après une déconnexion

-- Sons : importe les fichiers du dossier assets/sounds dans Roblox (voir le README),
-- puis colle chaque numéro ici sous la forme "rbxassetid://123456789".
-- Un son laissé vide ("") est simplement muet.
Config.SOUNDS = {
	click = "", -- clic sur un bouton
	flip = "", -- une carte se retourne
	draw = "", -- on pioche
	place = "", -- on pose une carte dans sa grille
	discard = "", -- une carte part à la défausse
	column = "", -- colonne alignée
	turn = "", -- c'est ton tour
	finisher = "", -- dernier tour
	win = "", -- victoire
	lose = "", -- défaite
	pop = "", -- émote
}
Config.MUSIC = "rbxassetid://140722099430139" -- musique d'ambiance en boucle (menus et parties)
Config.MUSIC_VOLUME = 0.25
Config.SOUND_VOLUME = 0.6

-- Administrateurs qui peuvent lire les idées et bugs envoyés par les joueurs.
-- Le créateur du jeu est toujours administrateur. Ajoute ici d'autres UserId Roblox
-- (le numéro dans l'adresse de leur profil), par exemple : { 12345678 }.
Config.ADMIN_USER_IDS = {} :: { number }

-- Comptes testeurs : tous les objets payants (boutique + passe de saison premium)
-- sont débloqués gratuitement, pour tester. Le créateur du jeu et les administrateurs
-- ci-dessus en profitent automatiquement (et tout le monde dans Roblox Studio).
-- Ajoute ici d'autres UserId Roblox, par exemple : { 12345678, 87654321 }.
Config.TESTER_USER_IDS = {} :: { number }
Config.ADMINS_UNLOCK_ALL = true -- mets false pour tester la boutique comme un vrai joueur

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
