--!strict
-- Nuagio : rangs du mode classé et récompenses (dos de cartes).
-- Proposition de départ : modifie librement les paliers, les noms et les couleurs.

local Ranks = {}

export type Tier = {
	id: string,
	name: string,
	minPoints: number,
	color: Color3,
	back: string, -- dos de carte débloqué en atteignant ce rang
}

export type Back = {
	id: string,
	name: string,
	top: Color3,
	bottom: Color3,
	cloud: Color3,
}

-- Dos de cartes (récompenses cosmétiques).
Ranks.BACKS = {
	{ id = "ciel", name = "Ciel", top = Color3.fromRGB(95, 140, 225), bottom = Color3.fromRGB(165, 210, 255), cloud = Color3.fromRGB(255, 255, 255) },
	{ id = "aube", name = "Aube", top = Color3.fromRGB(240, 130, 150), bottom = Color3.fromRGB(255, 205, 140), cloud = Color3.fromRGB(255, 250, 240) },
	{ id = "crepuscule", name = "Crépuscule", top = Color3.fromRGB(80, 50, 150), bottom = Color3.fromRGB(200, 110, 190), cloud = Color3.fromRGB(255, 225, 250) },
	{ id = "orage", name = "Orage", top = Color3.fromRGB(45, 50, 70), bottom = Color3.fromRGB(110, 115, 140), cloud = Color3.fromRGB(255, 220, 90) },
	{ id = "boreale", name = "Aurore boréale", top = Color3.fromRGB(20, 70, 90), bottom = Color3.fromRGB(80, 230, 170), cloud = Color3.fromRGB(210, 255, 240) },
	{ id = "celeste", name = "Céleste", top = Color3.fromRGB(205, 160, 50), bottom = Color3.fromRGB(255, 240, 180), cloud = Color3.fromRGB(255, 255, 255) },
} :: { Back }

-- Paliers de rang, du plus bas au plus haut.
Ranks.TIERS = {
	{ id = "brume", name = "Brume", minPoints = 0, color = Color3.fromRGB(190, 200, 215), back = "ciel" },
	{ id = "cumulus", name = "Cumulus", minPoints = 100, color = Color3.fromRGB(240, 160, 170), back = "aube" },
	{ id = "stratus", name = "Stratus", minPoints = 250, color = Color3.fromRGB(190, 130, 230), back = "crepuscule" },
	{ id = "nimbus", name = "Nimbus", minPoints = 450, color = Color3.fromRGB(255, 215, 90), back = "orage" },
	{ id = "aurore", name = "Aurore", minPoints = 700, color = Color3.fromRGB(110, 235, 180), back = "boreale" },
	{ id = "celeste", name = "Céleste", minPoints = 1000, color = Color3.fromRGB(255, 235, 150), back = "celeste" },
} :: { Tier }

Ranks.WIN_POINTS = 30 -- 1re place
Ranks.LAST_POINTS = -10 -- dernière place
Ranks.LEAVE_POINTS = -15 -- abandon en cours de partie

function Ranks.tierFor(points: number): Tier
	local result = Ranks.TIERS[1]
	for _, tier in Ranks.TIERS do
		if points >= tier.minPoints then
			result = tier
		end
	end
	return result
end

function Ranks.nextTier(points: number): Tier?
	for _, tier in Ranks.TIERS do
		if points < tier.minPoints then
			return tier
		end
	end
	return nil
end

function Ranks.back(id: string?): Back
	for _, back in Ranks.BACKS do
		if back.id == id then
			return back
		end
	end
	return Ranks.BACKS[1]
end

-- Dos débloqués pour un nombre de points de classement (meilleur score atteint).
function Ranks.unlockedBacks(bestPoints: number): { string }
	local list = {}
	for _, tier in Ranks.TIERS do
		if bestPoints >= tier.minPoints then
			table.insert(list, tier.back)
		end
	end
	return list
end

-- Points gagnés selon la place (1 = premier) parmi `count` joueurs.
function Ranks.pointsForPlace(place: number, count: number): number
	if count <= 1 then
		return 0
	end
	local t = (place - 1) / (count - 1)
	return math.floor(Ranks.WIN_POINTS + (Ranks.LAST_POINTS - Ranks.WIN_POINTS) * t + 0.5)
end

return Ranks
