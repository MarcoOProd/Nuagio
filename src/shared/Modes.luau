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
		short = "Grille de 4 x 3, en une seule manche.",
		columns = Config.COLUMNS,
		rows = Config.ROWS,
		reveals = Config.INITIAL_REVEALS,
		scoreLimit = Config.SCORE_LIMIT,
		maxRounds = 1,
		turnTime = Config.TURN_TIME,
		revealTime = Config.REVEAL_TIME,
		specials = nil,
	},
	{
		id = "eclair",
		name = "Partie éclair",
		short = "Grille de 3 x 3, 15 s par tour, en une seule manche.",
		columns = 3,
		rows = 3,
		reveals = 2,
		scoreLimit = 50,
		maxRounds = 1,
		turnTime = 15,
		revealTime = 10,
		specials = nil,
	},
	{
		id = "grande",
		name = "Grande grille",
		short = "Grille de 6 x 3 (18 cartes), 3 cartes retournées, en une seule manche.",
		columns = 6,
		rows = 3,
		reveals = 3,
		scoreLimit = 150,
		maxRounds = 1,
		turnTime = 35,
		revealTime = 25,
		specials = nil,
	},
	{
		id = "stealer",
		name = "Stealer & Bomber",
		short = "Cartes Voleur et Bombe dans la pioche, en une seule manche.",
		columns = Config.COLUMNS,
		rows = Config.ROWS,
		reveals = Config.INITIAL_REVEALS,
		scoreLimit = Config.SCORE_LIMIT,
		maxRounds = 1,
		turnTime = 35,
		revealTime = Config.REVEAL_TIME,
		specials = { { Config.STEAL, 15 }, { Config.BOMB, 15 } },
	},
} :: { Mode }

Modes.DEFAULT = "classic"

-- Mode classé (non proposé dans le menu) : grille classique, partie jusqu'à 100 points.
Modes.RANKED = {
	id = "ranked",
	name = "Classé",
	short = "Grille de 4 x 3, partie jusqu'à " .. Config.SCORE_LIMIT .. " points.",
	columns = Config.COLUMNS,
	rows = Config.ROWS,
	reveals = Config.INITIAL_REVEALS,
	scoreLimit = Config.SCORE_LIMIT,
	maxRounds = nil,
	turnTime = Config.TURN_TIME,
	revealTime = Config.REVEAL_TIME,
	specials = nil,
} :: Mode

function Modes.get(id: any): Mode
	if id == "ranked" then
		return Modes.RANKED
	end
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
