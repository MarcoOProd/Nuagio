--!strict
-- Nuagio : animations des cartes (retournement, pioche, pose, défausse, colonnes).
-- Principe : l'écran est redessiné à chaque mise à jour, puis des « fantômes »
-- de cartes volent par-dessus, de l'ancienne position vers la nouvelle,
-- pendant que la vraie carte d'arrivée reste cachée.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cosmetics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Cosmetics"))
local CardView = require(script.Parent:WaitForChild("CardView"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Animator = {}

export type Box = { pos: Vector2, size: Vector2 }

-- Références vers les éléments affichés (remplies pendant le rendu).
export type Refs = {
	slots: { [number]: { [number]: GuiObject } },
	deck: GuiObject?,
	discard: GuiObject?,
	drawn: GuiObject?,
}

export type Snapshot = {
	slots: { [number]: { [number]: Box } },
	deck: Box?,
	discard: Box?,
	drawn: Box?,
}

local FLY = TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FLIP_HALF = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLIP_OPEN = TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local layer: Frame
local token = 0

function Animator.init(gui: ScreenGui)
	layer = Ui.new("Frame", {
		Name = "Animations",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Parent = gui,
	})
end

function Animator.newRefs(): Refs
	return { slots = {}, deck = nil, discard = nil, drawn = nil }
end

local function box(obj: GuiObject?): Box?
	if obj == nil or obj.Parent == nil then
		return nil
	end
	return { pos = obj.AbsolutePosition, size = obj.AbsoluteSize }
end

-- Mémorise où se trouvaient les cartes avant de redessiner l'écran.
function Animator.snapshot(refs: Refs): Snapshot
	local snap: Snapshot = { slots = {}, deck = box(refs.deck), discard = box(refs.discard), drawn = box(refs.drawn) }
	for playerId, slots in refs.slots do
		snap.slots[playerId] = {}
		for index, obj in slots do
			snap.slots[playerId][index] = box(obj) :: Box
		end
	end
	return snap
end

function Animator.cancel()
	token += 1
	if layer then
		layer:ClearAllChildren()
	end
end

local function center(b: Box): UDim2
	local origin = layer.AbsolutePosition
	return UDim2.fromOffset(b.pos.X - origin.X + b.size.X / 2, b.pos.Y - origin.Y + b.size.Y / 2)
end

local function ghost(data: any, b: Box, back: string?): TextButton
	local card = CardView.create(data, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = center(b),
		Size = UDim2.fromOffset(b.size.X, b.size.Y),
		Active = false,
		Parent = layer,
	}, nil, { back = back, noAspect = true })
	return card
end

local function pause(seconds: number, myToken: number): boolean
	task.wait(seconds)
	return myToken == token
end

-- Une carte vole d'une boîte à l'autre ; `flipTo` la retourne en arrivant.
local function fly(fromBox: Box, toBox: Box, data: any, back: string?, flipTo: any?, myToken: number, hide: GuiObject?)
	if hide then
		hide.Visible = false
	end
	local g = ghost(data, fromBox, back)
	local tween = TweenService:Create(g, FLY, {
		Position = center(toBox),
		Size = UDim2.fromOffset(toBox.size.X, toBox.size.Y),
	})
	tween:Play()
	if not pause(FLY.Time, myToken) then
		return
	end
	if flipTo ~= nil then
		TweenService:Create(g, FLIP_HALF, { Size = UDim2.fromOffset(0, toBox.size.Y) }):Play()
		if not pause(FLIP_HALF.Time, myToken) then
			return
		end
		g:Destroy()
		local face = ghost(flipTo, toBox, back)
		face.Size = UDim2.fromOffset(0, toBox.size.Y)
		TweenService:Create(face, FLIP_OPEN, { Size = UDim2.fromOffset(toBox.size.X, toBox.size.Y) }):Play()
		if not pause(FLIP_OPEN.Time, myToken) then
			return
		end
		face:Destroy()
	else
		g:Destroy()
	end
	if hide and hide.Parent then
		hide.Visible = true
	end
end

-- Particules d'effet (selon l'effet équipé par le joueur).
local function particles(b: Box, effectId: string?, count: number, scale: number)
	local effect = Cosmetics.effect(effectId)
	local c = center(b)
	for i = 1, count do
		local color = effect.colors[((i - 1) % #effect.colors) + 1]
		local size = math.max(4, b.size.X * 0.14 * scale)
		local shard = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = c,
			Size = UDim2.fromOffset(size, if effect.shape == "bar" then size * 2.5 else size),
			Rotation = if effect.shape == "diamond" or effect.shape == "star" then 45 else 0,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Parent = layer,
		})
		if effect.shape == "circle" then
			Ui.round().Parent = shard
		elseif effect.shape == "star" then
			Ui.corner(2).Parent = shard
			-- Deuxième carré tourné : une petite étoile à 8 branches.
			Ui.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
				Rotation = 45,
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				Parent = shard,
			})
		end
		local angle = (i / count) * math.pi * 2 + math.random() * 0.4
		local distance = b.size.X * (0.9 + math.random() * 0.6) * scale
		local offset: UDim2
		if effect.motion == "fall" then
			offset = UDim2.fromOffset(math.cos(angle) * distance * 0.6, distance * (0.8 + math.random()))
		elseif effect.motion == "rise" then
			offset = UDim2.fromOffset(math.cos(angle) * distance * 0.6, -distance * (0.8 + math.random()))
		else
			offset = UDim2.fromOffset(math.cos(angle) * distance, math.sin(angle) * distance)
		end
		local duration = if effect.motion == "burst" then 0.55 else 0.9
		local tween = TweenService:Create(shard, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = c + offset,
			BackgroundTransparency = 1,
			Rotation = shard.Rotation + 180,
			Size = UDim2.fromOffset(size * 0.4, size * 0.4),
		})
		tween:Play()
		for _, child in shard:GetChildren() do
			if child:IsA("Frame") then
				TweenService:Create(child, TweenInfo.new(duration), { BackgroundTransparency = 1 }):Play()
			end
		end
		tween.Completed:Connect(function()
			shard:Destroy()
		end)
	end
end

-- Retourne une carte sur place (dos -> face).
local function flip(target: GuiObject, face: any, back: string?, myToken: number, effectId: string?)
	local b = box(target)
	if not b then
		return
	end
	if Cosmetics.effect(effectId).onFlip then
		task.delay(FLIP_HALF.Time, particles, b :: Box, effectId, 6, 0.7)
	end
	target.Visible = false
	local g = ghost({ up = false, gone = false }, b :: Box, back)
	TweenService:Create(g, FLIP_HALF, {
		Size = UDim2.fromOffset(0, b.size.Y * 1.08),
	}):Play()
	if not pause(FLIP_HALF.Time, myToken) then
		return
	end
	g:Destroy()
	local f = ghost(face, b :: Box, back)
	f.Size = UDim2.fromOffset(0, b.size.Y * 1.08)
	TweenService:Create(f, FLIP_OPEN, { Size = UDim2.fromOffset(b.size.X, b.size.Y) }):Play()
	if not pause(FLIP_OPEN.Time, myToken) then
		return
	end
	f:Destroy()
	if target.Parent then
		target.Visible = true
	end
end

-- Aperçu d'un effet (boutique) au centre d'un élément d'interface.
function Animator.preview(target: GuiObject, effectId: string)
	local b = box(target)
	if b then
		particles(b :: Box, effectId, 12, 1)
	end
end

local function columnBurst(boxes: { Box }, cards: { number }, effectId: string?, myToken: number)
	for i, b in boxes do
		local g = ghost({ up = true, gone = false, card = cards[i] }, b)
		TweenService:Create(g, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Size = UDim2.fromOffset(b.size.X * 0.2, b.size.Y * 0.2),
			Rotation = 180,
		}):Play()
		particles(b, effectId, 10, 1.2)
		task.delay(0.5, function()
			g:Destroy()
		end)
	end
	pause(0.55, myToken)
end

local function effectOf(view: any, playerId: number?): string?
	for _, p in view.players do
		if p.id == playerId then
			return p.effect
		end
	end
	return nil
end

local function backOf(view: any, playerId: number?): string?
	for _, p in view.players do
		if p.id == playerId then
			return p.back
		end
	end
	return nil
end

local function wasHidden(view: any, playerId: number, slot: number): boolean
	if not view then
		return false
	end
	for _, p in view.players do
		if p.id == playerId then
			local s = p.grid[slot]
			return s ~= nil and not s.up and not s.gone
		end
	end
	return false
end

-- Joue les animations d'une mise à jour. `prev`/`snap` décrivent l'écran d'avant.
function Animator.play(prev: any, view: any, events: { any }, refs: Refs, snap: Snapshot)
	Animator.cancel()
	local myToken = token
	if prev == nil then
		return
	end

	-- On cache tout de suite les cartes d'arrivée, pour éviter qu'elles « clignotent ».
	local pending: { GuiObject } = {}
	local function preHide(obj: GuiObject?)
		if obj then
			obj.Visible = false
			table.insert(pending, obj)
		end
	end
	local revealedHere: { [string]: boolean } = {}
	for _, e in events do
		if e.kind == "draw" then
			preHide(refs.drawn)
		elseif e.kind == "replace" then
			local slots = refs.slots[e.player]
			preHide(slots and slots[e.slot])
			preHide(refs.discard)
		elseif e.kind == "discard" then
			preHide(refs.discard)
		elseif e.kind == "reveal" then
			local slots = refs.slots[e.player]
			preHide(slots and slots[e.slot])
			revealedHere[e.player .. ":" .. e.slot] = true
		end
	end
	-- Fin de manche : toutes les cartes encore cachées se retournent.
	local endFlips: { { obj: GuiObject, face: any, back: string? } } = {}
	if (view.phase == "roundEnd" or view.phase == "gameEnd") and prev.phase == "turn" then
		for _, p in view.players do
			for index, slot in p.grid do
				local obj = refs.slots[p.id] and refs.slots[p.id][index]
				if obj and slot.up and not slot.gone and wasHidden(prev, p.id, index) and not revealedHere[p.id .. ":" .. index] then
					preHide(obj)
					table.insert(endFlips, { obj = obj, face = slot, back = p.back })
				end
			end
		end
	end

	task.spawn(function()
		-- On attend une image : les positions des nouvelles cartes doivent être calculées.
		RunService.RenderStepped:Wait()
		for _, e in events do
			if myToken ~= token then
				return
			end
			local back = backOf(view, e.player)
			if e.kind == "draw" and refs.drawn then
				local face = { up = true, gone = false, card = e.card }
				local target = box(refs.drawn)
				if e.from == "deck" then
					local from = box(refs.deck) or snap.deck
					if from and target then
						fly(from :: Box, target :: Box, { up = false, gone = false }, back, face, myToken, refs.drawn)
					end
				else
					local from = snap.discard or box(refs.discard)
					if from and target then
						fly(from :: Box, target :: Box, face, back, nil, myToken, refs.drawn)
					end
				end
			elseif e.kind == "replace" then
				local slotObj = refs.slots[e.player] and refs.slots[e.player][e.slot]
				local target = box(slotObj)
				local from = snap.drawn or snap.deck
				local discardBox = box(refs.discard)
				if target and from then
					-- L'ancienne carte part vers la défausse pendant que la nouvelle arrive.
					if discardBox then
						local oldFace = { up = true, gone = false, card = e.old }
						task.spawn(fly, target :: Box, discardBox :: Box, oldFace, back, nil, myToken, refs.discard)
					end
					fly(from :: Box, target :: Box, { up = true, gone = false, card = e.card }, back, nil, myToken, slotObj)
				end
			elseif e.kind == "discard" then
				local from = snap.drawn
				local target = box(refs.discard)
				if from and target then
					fly(from :: Box, target :: Box, { up = true, gone = false, card = e.card }, back, nil, myToken, refs.discard)
				end
			elseif e.kind == "reveal" then
				local slotObj = refs.slots[e.player] and refs.slots[e.player][e.slot]
				if slotObj then
					flip(slotObj, { up = true, gone = false, card = e.card }, back, myToken, effectOf(view, e.player))
				end
			elseif e.kind == "columnCleared" then
				local boxes = {}
				for _, index in e.slots or {} do
					local obj = refs.slots[e.player] and refs.slots[e.player][index]
					local b = box(obj)
					if b then
						table.insert(boxes, b)
					end
				end
				if #boxes > 0 then
					columnBurst(boxes, e.cards or {}, effectOf(view, e.player), myToken)
				end
			end
		end
		if myToken ~= token then
			return
		end
		for _, f in endFlips do
			task.spawn(flip, f.obj, f.face, f.back, myToken)
			task.wait(0.04)
		end
		task.wait(0.3)
		-- Sécurité : tout ce qui avait été caché redevient visible.
		if myToken == token then
			for _, obj in pending do
				if obj.Parent then
					obj.Visible = true
				end
			end
		end
	end)
end

return Animator
