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
	anim: string?, -- animation du dos (boutique et saison)
	image: string?, -- image de fond facultative, ex. "rbxassetid://123456"
}

-- Dos de cartes (récompenses cosmétiques) : un par rang.
Ranks.BACKS = {
	{ id = "fer", name = "Fer", top = Color3.fromRGB(95, 140, 225), bottom = Color3.fromRGB(165, 210, 255), cloud = Color3.fromRGB(255, 255, 255) },
	{ id = "bronze", name = "Bronze", top = Color3.fromRGB(140, 80, 40), bottom = Color3.fromRGB(215, 150, 95), cloud = Color3.fromRGB(255, 235, 215) },
	{ id = "argent", name = "Argent", top = Color3.fromRGB(120, 130, 145), bottom = Color3.fromRGB(215, 222, 232), cloud = Color3.fromRGB(255, 255, 255) },
	{ id = "or", name = "Or", top = Color3.fromRGB(190, 140, 30), bottom = Color3.fromRGB(255, 225, 120), cloud = Color3.fromRGB(255, 250, 225) },
	{ id = "platine", name = "Platine", top = Color3.fromRGB(60, 140, 150), bottom = Color3.fromRGB(170, 235, 230), cloud = Color3.fromRGB(240, 255, 255) },
	{ id = "diamant", name = "Diamant", top = Color3.fromRGB(50, 90, 200), bottom = Color3.fromRGB(150, 220, 255), cloud = Color3.fromRGB(230, 250, 255) },
	{ id = "emeraude", name = "Émeraude", top = Color3.fromRGB(15, 110, 70), bottom = Color3.fromRGB(80, 220, 140), cloud = Color3.fromRGB(215, 255, 230) },
	{ id = "master", name = "Master", top = Color3.fromRGB(90, 40, 150), bottom = Color3.fromRGB(200, 120, 255), cloud = Color3.fromRGB(245, 225, 255) },
	{ id = "grandmaster", name = "Grand Master", top = Color3.fromRGB(150, 20, 40), bottom = Color3.fromRGB(255, 120, 90), cloud = Color3.fromRGB(255, 215, 100) },
} :: { Back }

-- Paliers de rang, du plus bas au plus haut.
Ranks.TIERS = {
	{ id = "fer", name = "Fer", minPoints = 0, color = Color3.fromRGB(175, 180, 190), back = "fer" },
	{ id = "bronze", name = "Bronze", minPoints = 100, color = Color3.fromRGB(215, 145, 90), back = "bronze" },
	{ id = "argent", name = "Argent", minPoints = 200, color = Color3.fromRGB(215, 222, 232), back = "argent" },
	{ id = "or", name = "Or", minPoints = 350, color = Color3.fromRGB(255, 210, 80), back = "or" },
	{ id = "platine", name = "Platine", minPoints = 500, color = Color3.fromRGB(130, 225, 220), back = "platine" },
	{ id = "diamant", name = "Diamant", minPoints = 700, color = Color3.fromRGB(130, 200, 255), back = "diamant" },
	{ id = "emeraude", name = "Émeraude", minPoints = 950, color = Color3.fromRGB(90, 225, 140), back = "emeraude" },
	{ id = "master", name = "Master", minPoints = 1250, color = Color3.fromRGB(200, 130, 255), back = "master" },
	{ id = "grandmaster", name = "Grand Master", minPoints = 1600, color = Color3.fromRGB(255, 110, 90), back = "grandmaster" },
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
