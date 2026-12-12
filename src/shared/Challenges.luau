--!strict
-- Nuagio : défis quotidiens. Chaque jour, les mêmes 3 défis pour tout le monde,
-- tirés au hasard (mais de façon prévisible) dans la liste ci-dessous.
-- Un défi réussi rapporte de l'XP de saison. Nouveau jour à minuit (heure de Paris en hiver).

local Challenges = {}

-- stat : statistique d'une partie qui fait avancer le défi (voir Challenges.amount).
-- group : deux défis du même groupe ne tombent jamais le même jour.
export type Def = { id: string, text: string, stat: string, target: number, xp: number, group: string }

Challenges.POOL = {
	{ id = "play3", text = "Joue 3 parties", stat = "games", target = 3, xp = 40, group = "play" },
	{ id = "rounds8", text = "Joue 8 manches", stat = "rounds", target = 8, xp = 40, group = "play" },
	{ id = "win1", text = "Gagne 1 partie", stat = "wins", target = 1, xp = 60, group = "win" },
	{ id = "win2", text = "Gagne 2 parties", stat = "wins", target = 2, xp = 90, group = "win" },
	{ id = "columns3", text = "Aligne 3 colonnes", stat = "columns", target = 3, xp = 60, group = "columns" },
	{ id = "finish1", text = "Termine une manche avec le plus petit score", stat = "finishWins", target = 1, xp = 70, group = "finish" },
	{ id = "low1", text = "Fais une manche à 5 points ou moins", stat = "lowRounds", target = 1, xp = 50, group = "low" },
	{ id = "mode1", text = "Joue une partie dans un autre mode que Classique", stat = "otherMode", target = 1, xp = 40, group = "mode" },
	{ id = "ranked1", text = "Joue une partie classée", stat = "ranked", target = 1, xp = 60, group = "mode" },
	{ id = "special2", text = "Utilise 2 cartes Voleur ou Bombe", stat = "specials", target = 2, xp = 60, group = "special" },
} :: { Def }

Challenges.PER_DAY = 3
local DAY_OFFSET = 3600 -- minuit à Paris (UTC+1)

-- Numéro du jour pour un instant donné (secondes depuis 1970).
function Challenges.dayOf(time: number): number
	return math.floor((time + DAY_OFFSET) / 86400)
end

-- Secondes restantes avant le prochain jour.
function Challenges.secondsLeft(time: number): number
	return 86400 - ((time + DAY_OFFSET) % 86400)
end

-- Les défis d'un jour (toujours les mêmes pour un même jour).
function Challenges.forDay(day: number): { Def }
	local seed = (day * 1103515245 + 12345) % 2147483648
	local function nextInt(n: number): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return (seed // 65536) % n + 1
	end
	local remaining = table.clone(Challenges.POOL)
	local picked: { Def } = {}
	local usedGroups: { [string]: boolean } = {}
	while #picked < Challenges.PER_DAY and #remaining > 0 do
		local def = table.remove(remaining, nextInt(#remaining)) :: Def
		if not usedGroups[def.group] then
			usedGroups[def.group] = true
			table.insert(picked, def)
		end
	end
	return picked
end

-- De combien une partie terminée fait avancer un défi.
function Challenges.amount(def: Def, result: { [string]: any }): number
	local stat = def.stat
	if stat == "games" then
		return 1
	elseif stat == "wins" then
		return if result.won then 1 else 0
	elseif stat == "otherMode" then
		return if result.mode ~= nil and result.mode ~= "classic" then 1 else 0
	elseif stat == "ranked" then
		return if result.ranked then 1 else 0
	end
	local value = result[stat]
	return if type(value) == "number" then value else 0
end

return Challenges
