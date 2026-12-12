--!strict
-- Nuagio : intelligence artificielle simple pour les bots
-- (sert aussi à jouer à la place d'un joueur qui laisse filer son temps).

local Config = require(script.Parent.Config)
local Rules = require(script.Parent.Rules)
local Modes = require(script.Parent.Modes)

local Bot = {}

export type Action = { kind: string, slot: number?, target: number?, mySlot: number? }

local HIDDEN_ESTIMATE = 5 -- valeur moyenne supposée d'une carte cachée

local function slotValue(slot: Rules.Slot): number
	if slot.up then
		return Rules.points(slot.card)
	end
	return HIDDEN_ESTIMATE
end

-- Estimation du score des adversaires (cartes visibles + cartes cachées estimées).
local function bestOpponentEstimate(s: Rules.State, me: Rules.Player): number
	local best = math.huge
	for _, p in s.players do
		if p ~= me then
			local est = Rules.visibleScore(p) + Rules.hiddenCount(p) * HIDDEN_ESTIMATE
			best = math.min(best, est)
		end
	end
	return best
end

-- Gain estimé si on pose `card` à l'emplacement `index`.
local function gainFor(s: Rules.State, p: Rules.Player, card: number, index: number): number
	local slot = p.grid[index]
	local column = Rules.columnOf(s, index)
	local before = 0
	local cards = {}
	local allUp = true
	for _, i in Rules.columnSlots(s, column) do
		local other = p.grid[i]
		if not other.gone then
			before += slotValue(other)
		end
		if i == index then
			table.insert(cards, card)
		elseif other.up and not other.gone then
			table.insert(cards, other.card)
		else
			allUp = false
		end
	end

	local after = before - slotValue(slot) + Rules.points(card)
	if allUp and #cards == s.mode.rows and Rules.cardsMatch(cards) then
		after = 0 -- la colonne disparaît
	elseif Rules.points(card) > 0 and #cards >= 2 and Rules.cardsMatch(cards) then
		after -= 1.5 -- on prépare une colonne
	end
	local gain = before - after

	-- Ne pas terminer la manche si on risque de ne pas être le plus bas.
	if not slot.up and Rules.hiddenCount(p) == 1 then
		local myFinal = Rules.visibleScore(p) + Rules.points(card)
		if myFinal >= bestOpponentEstimate(s, p) then
			gain -= 14
		end
	end
	return gain
end

local function bestPlacement(s: Rules.State, p: Rules.Player, card: number): (number?, number)
	local bestIndex, bestGain = nil, -math.huge
	for index, slot in p.grid do
		if not slot.gone then
			local gain = gainFor(s, p, card, index)
			if gain > bestGain then
				bestIndex, bestGain = index, gain
			end
		end
	end
	return bestIndex, bestGain
end

local function randomHidden(s: Rules.State, p: Rules.Player): number?
	local hidden = {}
	for index, slot in p.grid do
		if not slot.up and not slot.gone then
			table.insert(hidden, index)
		end
	end
	if #hidden == 0 then
		return nil
	end
	return hidden[s.rand(#hidden)]
end

local function estimate(p: Rules.Player): number
	return Rules.visibleScore(p) + Rules.hiddenCount(p) * HIDDEN_ESTIMATE
end

-- Carte spéciale en main : on choisit la meilleure cible (ou on la défausse).
local function decideSpecial(s: Rules.State, p: Rules.Player, card: number): Action
	if card == Config.BOMB then
		-- On vise l'adversaire le mieux placé, sur sa carte la plus basse.
		local target: Rules.Player? = nil
		for _, other in s.players do
			if other ~= p and (target == nil or estimate(other) < estimate(target :: Rules.Player)) then
				target = other
			end
		end
		if target then
			local bestSlot, bestDamage = nil, -math.huge
			for index, slot in target.grid do
				if not slot.gone then
					local damage = Config.BOMB_VALUE - slotValue(slot)
					if damage > bestDamage then
						bestSlot, bestDamage = index, damage
					end
				end
			end
			if bestSlot and bestDamage > 0 then
				return { kind = "useSpecial", target = target.id, slot = bestSlot }
			end
		end
	else
		-- Voleur : on prend la carte visible d'un adversaire qui nous rapporte le plus.
		local best: Action? = nil
		local bestGain = 2
		for _, other in s.players do
			if other ~= p then
				for index, slot in other.grid do
					if slot.up and not slot.gone then
						local mySlot, gain = bestPlacement(s, p, slot.card)
						if mySlot and gain > bestGain then
							best = { kind = "useSpecial", target = other.id, slot = index, mySlot = mySlot }
							bestGain = gain
						end
					end
				end
			end
		end
		if best then
			return best
		end
	end
	return { kind = "discardAndReveal", slot = randomHidden(s, p) }
end

function Bot.decide(s: Rules.State, id: number): Action?
	local p = Rules.findPlayer(s, id)
	if not p then
		return nil
	end

	if s.phase == "reveal" then
		if p.revealsLeft > 0 then
			return { kind = "reveal", slot = randomHidden(s, p) }
		end
		return nil
	end

	if s.phase ~= "turn" or s.players[s.current] ~= p then
		return nil
	end

	local drawn = s.drawn
	if drawn == nil then
		local top = s.discard[#s.discard]
		if top ~= nil then
			local _, gain = bestPlacement(s, p, top)
			if gain >= 3 or (top == Config.PRISM and gain > 0) then
				return { kind = "takeDiscard" }
			end
		end
		return { kind = "drawDeck" }
	end

	if Modes.isSpecial(drawn) then
		return decideSpecial(s, p, drawn)
	end
	local index, gain = bestPlacement(s, p, drawn)
	if s.drawnFrom == "discard" then
		return { kind = "replace", slot = index }
	end
	if gain >= 2 and index then
		return { kind = "replace", slot = index }
	end
	local hidden = randomHidden(s, p)
	if hidden == nil and gain > 0 and index then
		return { kind = "replace", slot = index }
	end
	return { kind = "discardAndReveal", slot = hidden }
end

-- Applique une action (utilisé par le serveur pour les bots et les délais dépassés).
function Bot.apply(s: Rules.State, id: number, action: Action): (boolean, string?)
	if action.kind == "reveal" then
		return Rules.initialReveal(s, id, action.slot :: number)
	elseif action.kind == "drawDeck" then
		return Rules.drawDeck(s, id)
	elseif action.kind == "takeDiscard" then
		return Rules.takeDiscard(s, id)
	elseif action.kind == "replace" then
		return Rules.replace(s, id, action.slot :: number)
	elseif action.kind == "discardAndReveal" then
		return Rules.discardAndReveal(s, id, action.slot)
	elseif action.kind == "useSpecial" then
		return Rules.useSpecial(s, id, action.target :: number, action.slot :: number, action.mySlot)
	end
	return false, "Action inconnue."
end

return Bot
