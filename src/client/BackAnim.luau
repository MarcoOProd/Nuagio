--!strict
-- Nuagio : dos de cartes animés (boutique et saison).
-- Tout est dessiné avec des éléments d'interface Roblox (dégradés, points, formes),
-- et une seule boucle met à jour toutes les cartes animées à l'écran.
-- Option : une image (Decal) peut servir de fond, voir `image` dans Cosmetics.luau.

local RunService = game:GetService("RunService")

local Ui = require(script.Parent:WaitForChild("Ui"))

local BackAnim = {}

type Updater = (t: number) -> ()
type Entry = { root: GuiObject, update: Updater?, build: () -> Updater, parented: boolean }

local entries: { Entry } = {}

local function frame(props: { [string]: any }): Frame
	local f = Ui.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	})
	for k, v in props do
		(f :: any)[k] = v
	end
	return f
end

-- Générateur pseudo-aléatoire stable (mêmes étoiles à chaque dessin d'une carte).
local function rng(seed: number)
	local r = Random.new(seed)
	return function(a: number, b: number): number
		return r:NextNumber(a, b)
	end
end

-- Bande de nébuleuse : un dégradé coloré, transparent sur les bords.
local function nebula(parent: Instance, colors: { Color3 }, z: number): (Frame, UIGradient)
	local f = frame({ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, ZIndex = z, Parent = parent })
	Ui.corner(8).Parent = f
	local keys = {}
	for i, c in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / math.max(1, #colors - 1), c))
	end
	local g = Ui.new("UIGradient", {
		Color = ColorSequence.new(keys),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.75),
			NumberSequenceKeypoint.new(0.5, 0.35),
			NumberSequenceKeypoint.new(0.7, 0.75),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = f,
	})
	return f, g
end

-- Reflet lumineux qui balaie la carte de temps en temps.
local function shine(parent: Instance, z: number): Updater
	local f = frame({ Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = parent })
	Ui.corner(8).Parent = f
	local g = Ui.new("UIGradient", {
		Rotation = 30,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.45, 1),
			NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = f,
	})
	return function(t: number)
		local cycle = (t % 3.5) / 3.5 -- un passage toutes les 3,5 s
		g.Offset = Vector2.new(-1.2 + cycle * 2.4, 0)
	end
end

-- Étoiles qui scintillent.
local function stars(parent: Instance, count: number, color: Color3, seed: number, z: number, big: boolean): Updater
	local rand = rng(seed)
	local list = {}
	for _ = 1, count do
		local size = if big then rand(5, 8) else rand(1.5, 3.2)
		local star = frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(rand(0.06, 0.94), rand(0.05, 0.95)),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = color,
			ZIndex = z,
			Rotation = 45,
			Parent = parent,
		})
		if not big then
			Ui.round().Parent = star
		else
			-- Étoile à 4 branches : deux fines barres croisées.
			star.BackgroundTransparency = 1
			for _, rot in { 0, 90 } do
				frame({
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.new(0, 2, 2.2, 0),
					Rotation = rot - 45,
					BackgroundColor3 = color,
					ZIndex = z,
					Parent = star,
				})
			end
		end
		table.insert(list, { obj = star, speed = rand(1.5, 4), phase = rand(0, 6.28), big = big })
	end
	return function(t: number)
		for _, s in list do
			local v = 0.5 + 0.5 * math.sin(t * s.speed + s.phase)
			if s.big then
				for _, child in s.obj:GetChildren() do
					(child :: Frame).BackgroundTransparency = 1 - v
				end
				s.obj.Rotation = 45 + t * 20
			else
				s.obj.BackgroundTransparency = 0.85 - v * 0.85
			end
		end
	end
end

-- Particules qui défilent (neige, pétales, bulles de lave...).
local function drift(parent: Instance, count: number, colors: { Color3 }, seed: number, z: number, opts: { [string]: any }): Updater
	local rand = rng(seed)
	local list = {}
	for i = 1, count do
		local size = rand(opts.minSize or 3, opts.maxSize or 6)
		local p = frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size * (opts.stretch or 1), size),
			BackgroundColor3 = colors[((i - 1) % #colors) + 1],
			BackgroundTransparency = opts.transparency or 0.1,
			ZIndex = z,
			Parent = parent,
		})
		Ui.round().Parent = p
		table.insert(list, { obj = p, x = rand(0, 1), phase = rand(0, 1), speed = rand(0.6, 1.4), wobble = rand(0, 6.28) })
	end
	local vx, vy = opts.vx or 0, opts.vy or 0.15
	return function(t: number)
		for _, d in list do
			local progress = (d.phase + t * d.speed * math.abs(vy)) % 1
			local y = if vy >= 0 then progress else 1 - progress
			local x = (d.x + t * vx * d.speed + math.sin(t * 2 + d.wobble) * (opts.sway or 0.04)) % 1
			d.obj.Position = UDim2.fromScale(x, -0.05 + y * 1.1)
			d.obj.Rotation = t * 60 * d.speed
			if opts.pulse then
				d.obj.BackgroundTransparency = 0.2 + 0.4 * (0.5 + 0.5 * math.sin(t * 3 + d.wobble))
			end
		end
	end
end

-- Animations par type --------------------------------------------------------------

local builders: { [string]: (canvas: Frame, seed: number, small: boolean) -> { Updater } } = {}

function builders.galaxy(canvas, seed, small)
	local _, g1 = nebula(canvas, { Color3.fromRGB(120, 60, 220), Color3.fromRGB(60, 120, 255), Color3.fromRGB(230, 90, 200) }, 2)
	local _, g2 = nebula(canvas, { Color3.fromRGB(70, 40, 160), Color3.fromRGB(200, 120, 255), Color3.fromRGB(80, 160, 255) }, 2)
	-- Cœur de galaxie spirale qui tourne.
	local core = frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.68, 0.24),
		Size = UDim2.fromScale(0.7, 0.7),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundTransparency = 0,
		ZIndex = 3,
		Parent = canvas,
	})
	Ui.round().Parent = core
	Ui.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 220)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(240, 130, 220)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 70, 220)),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 0.6),
			NumberSequenceKeypoint.new(0.5, 0.1),
			NumberSequenceKeypoint.new(0.65, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = core,
	})
	local glow = frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.22, 0.22),
		BackgroundColor3 = Color3.fromRGB(255, 235, 210),
		ZIndex = 4,
		Parent = core,
	})
	Ui.round().Parent = glow
	local updaters: { Updater } = {
		function(t)
			g1.Rotation = (t * 12) % 360
			g1.Offset = Vector2.new(math.sin(t * 0.4) * 0.25, math.cos(t * 0.3) * 0.2)
			g2.Rotation = (200 - t * 8) % 360
			g2.Offset = Vector2.new(math.cos(t * 0.35) * 0.3, math.sin(t * 0.5) * 0.25)
			core.Rotation = (t * 35) % 360
			local pulse = 0.5 + 0.5 * math.sin(t * 2)
			glow.BackgroundTransparency = 0.1 + pulse * 0.3
			glow.Size = UDim2.fromScale(0.18 + pulse * 0.08, 0.18 + pulse * 0.08)
		end,
		shine(canvas, 6),
	}
	if not small then
		table.insert(updaters, stars(canvas, 18, Color3.fromRGB(255, 255, 255), seed, 5, false))
		table.insert(updaters, stars(canvas, 3, Color3.fromRGB(220, 230, 255), seed + 1, 5, true))
	end
	return updaters
end

function builders.rainbow(canvas, seed, small)
	local f = frame({ Size = UDim2.fromScale(1, 1), ZIndex = 2, BackgroundTransparency = 0.15, Parent = canvas })
	Ui.corner(8).Parent = f
	local g = Ui.new("UIGradient", {
		Rotation = 35,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 120)),
			ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 180, 70)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 240, 90)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(110, 230, 130)),
			ColorSequenceKeypoint.new(0.67, Color3.fromRGB(90, 190, 255)),
			ColorSequenceKeypoint.new(0.83, Color3.fromRGB(170, 120, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 120)),
		}),
		Parent = f,
	})
	local updaters: { Updater } = {
		function(t)
			g.Offset = Vector2.new(((t * 0.25) % 2) - 1, 0)
		end,
		shine(canvas, 6),
	}
	if not small then
		table.insert(updaters, stars(canvas, 10, Color3.fromRGB(255, 255, 255), seed, 5, false))
	end
	return updaters
end

function builders.lava(canvas, seed, small)
	local _, g = nebula(canvas, { Color3.fromRGB(255, 60, 20), Color3.fromRGB(255, 170, 40), Color3.fromRGB(255, 60, 20) }, 2)
	g.Rotation = 90
	local updaters: { Updater } = {
		function(t)
			g.Offset = Vector2.new(0, 0.35 - ((t * 0.15) % 0.7))
		end,
		drift(canvas, if small then 4 else 9, { Color3.fromRGB(255, 200, 60), Color3.fromRGB(255, 110, 30) }, seed, 3, {
			vy = -0.12,
			minSize = 4,
			maxSize = 10,
			sway = 0.03,
			pulse = true,
		}),
		shine(canvas, 6),
	}
	return updaters
end

function builders.sakura(canvas, seed, small)
	return {
		drift(canvas, if small then 4 else 10, { Color3.fromRGB(255, 130, 175), Color3.fromRGB(255, 200, 220) }, seed, 3, {
			vx = 0.05,
			vy = 0.12,
			minSize = 4,
			maxSize = 7,
			stretch = 1.6,
			sway = 0.08,
		}),
		shine(canvas, 6),
	}
end

function builders.snow(canvas, seed, small)
	return {
		drift(canvas, if small then 5 else 14, { Color3.fromRGB(255, 255, 255), Color3.fromRGB(220, 240, 255) }, seed, 3, {
			vy = 0.1,
			minSize = 2,
			maxSize = 5,
			sway = 0.05,
		}),
		shine(canvas, 6),
	}
end

function builders.blizzard(canvas, seed, small)
	return {
		drift(canvas, if small then 6 else 18, { Color3.fromRGB(255, 255, 255) }, seed, 3, {
			vx = -0.35,
			vy = 0.35,
			minSize = 2,
			maxSize = 4,
			stretch = 2.5,
			sway = 0.01,
			transparency = 0.25,
		}),
		shine(canvas, 6),
	}
end

function builders.aurora(canvas, seed, small)
	local _, g1 = nebula(canvas, { Color3.fromRGB(60, 255, 170), Color3.fromRGB(80, 200, 255), Color3.fromRGB(200, 120, 255) }, 2)
	local _, g2 = nebula(canvas, { Color3.fromRGB(120, 255, 200), Color3.fromRGB(255, 140, 230) }, 2)
	local updaters: { Updater } = {
		function(t)
			g1.Rotation = 80 + math.sin(t * 0.7) * 25
			g1.Offset = Vector2.new(math.sin(t * 0.9) * 0.3, -0.2)
			g2.Rotation = 100 + math.cos(t * 0.5) * 30
			g2.Offset = Vector2.new(math.cos(t * 0.6) * 0.3, 0.1)
		end,
		shine(canvas, 6),
	}
	if not small then
		table.insert(updaters, stars(canvas, 12, Color3.fromRGB(255, 255, 255), seed, 5, false))
	end
	return updaters
end

function builders.crystal(canvas, seed, small)
	local updaters: { Updater } = { shine(canvas, 6) }
	-- Facettes de glace qui scintillent.
	local rand = rng(seed)
	local facets = {}
	for _ = 1, if small then 3 else 7 do
		local f = frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(rand(0.1, 0.9), rand(0.1, 0.9)),
			Size = UDim2.fromScale(rand(0.15, 0.35), rand(0.15, 0.35)),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
			Rotation = 45,
			BackgroundColor3 = Color3.fromRGB(220, 250, 255),
			ZIndex = 2,
			Parent = canvas,
		})
		table.insert(facets, { obj = f, phase = rand(0, 6.28), speed = rand(1, 2.5) })
	end
	table.insert(updaters, function(t)
		for _, f in facets do
			f.obj.BackgroundTransparency = 0.6 + 0.35 * math.sin(t * f.speed + f.phase)
		end
	end)
	if not small then
		table.insert(updaters, stars(canvas, 3, Color3.fromRGB(255, 255, 255), seed + 7, 5, true))
	end
	return updaters
end

local seedCounter = 0

-- Ajoute l'animation `kind` (et éventuellement une image de fond) sur une carte.
-- Les éléments sont créés au premier affichage (on connaît alors la taille de la carte).
function BackAnim.attach(card: GuiObject, kind: string?, image: string?)
	local hasKind = kind ~= nil and builders[kind :: string] ~= nil
	local hasImage = image ~= nil and image ~= ""
	if not hasKind and not hasImage then
		return
	end
	card.ClipsDescendants = true
	local function build(): Updater
		local canvas = frame({ Name = "Anim", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1, Parent = card })
		local updaters: { Updater } = {}
		if hasImage then
			-- Image de fond qui dérive lentement.
			local img = Ui.new("ImageLabel", {
				Image = image,
				ScaleType = Enum.ScaleType.Crop,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1.25, 1.25),
				ZIndex = 1,
				Parent = canvas,
			})
			table.insert(updaters, function(t)
				img.Position = UDim2.fromScale(0.5 + math.sin(t * 0.2) * 0.08, 0.5 + math.cos(t * 0.15) * 0.08)
			end)
		end
		if hasKind then
			seedCounter += 1
			-- Petites cartes (adversaires) : moins de détails pour rester fluide.
			local small = card.AbsoluteSize.X < 45
			for _, u in builders[kind :: string](canvas, 1000 + seedCounter % 97, small) do
				table.insert(updaters, u)
			end
		end
		return function(t)
			for _, u in updaters do
				u(t)
			end
		end
	end
	table.insert(entries, { root = card, update = nil, build = build, parented = false })
end

-- Une seule boucle pour toutes les cartes animées (environ 30 images par seconde).
local accumulator = 0
RunService.RenderStepped:Connect(function(dt)
	accumulator += dt
	if accumulator < 1 / 30 then
		return
	end
	accumulator = 0
	local t = os.clock()
	for i = #entries, 1, -1 do
		local e = entries[i]
		if e.root.Parent == nil then
			-- Carte détruite (ou pas encore placée : on attend un peu).
			if e.parented then
				table.remove(entries, i)
			end
		else
			e.parented = true
			if e.update == nil and e.root.AbsoluteSize.X > 0 then
				e.update = e.build()
			end
			local update = e.update
			if update and e.root.Visible then
				update(t)
			end
		end
	end
end)

return BackAnim
