--!strict
-- Nuagio : modes de jeu. Chaque mode change la taille de la grille, le rythme
-- ou ajoute des cartes spéciales. Le mode classé utilise toujours « classic ».

local Config = require(script.Parent.Config)

local Modes = {}

export type Mode = {
	id: string,
	name: string,
	short: string, -- description courte (menu)
	columns: number,
	rows: number,
	reveals: number, -- cartes retournées au début de chaque manche
	scoreLimit: number,
	maxRounds: number?, -- la partie s'arrête aussi après ce nombre de manches
	turnTime: number,
	revealTime: number,
	specials: { { number } }?, -- cartes spéciales ajoutées à la pioche : { carte, nombre }
}

Modes.LIST = {
	{
		id = "classic",
		name = "Classique",
		short = "Grille de 4 x 3, partie jusqu'à " .. Config.SCORE_LIMIT .. " points.",
		columns = Config.COLUMNS,
		rows = Config.ROWS,
		reveals = Config.INITIAL_REVEALS,
		scoreLimit = Config.SCORE_LIMIT,
		maxRounds = nil,
		turnTime = Config.TURN_TIME,
		revealTime = Config.REVEAL_TIME,
		specials = nil,
	},
	{
		id = "eclair",
		name = "Partie éclair",
		short = "Grille de 3 x 3, 15 s par tour, 3 manches maximum ou 50 points.",
		columns = 3,
		rows = 3,
		reveals = 2,
		scoreLimit = 50,
		maxRounds = 3,
		turnTime = 15,
		revealTime = 10,
		specials = nil,
	},
	{
		id = "grande",
		name = "Grande grille",
		short = "Grille de 6 x 3 (18 cartes), 3 cartes retournées, partie jusqu'à 150 points.",
		columns = 6,
		rows = 3,
		reveals = 3,
		scoreLimit = 150,
		maxRounds = nil,
		turnTime = 35,
		revealTime = 25,
		specials = nil,
	},
	{
		id = "stealer",
		name = "Stealer & Bomber",
		short = "Cartes Voleur et Bombe dans la pioche : vole une carte ou transforme celle d'un adversaire en 12.",
		columns = Config.COLUMNS,
		rows = Config.ROWS,
		reveals = Config.INITIAL_REVEALS,
		scoreLimit = Config.SCORE_LIMIT,
		maxRounds = nil,
		turnTime = 35,
		revealTime = Config.REVEAL_TIME,
		specials = { { Config.STEAL, 15 }, { Config.BOMB, 15 } },
	},
} :: { Mode }

Modes.DEFAULT = "classic"

function Modes.get(id: any): Mode
	for _, mode in Modes.LIST do
		if mode.id == id then
			return mode
		end
	end
	return Modes.LIST[1]
end

function Modes.isValid(id: any): boolean
	for _, mode in Modes.LIST do
		if mode.id == id then
			return true
		end
	end
	return false
end

function Modes.isSpecial(card: number?): boolean
	return card == Config.STEAL or card == Config.BOMB
end

return Modes
