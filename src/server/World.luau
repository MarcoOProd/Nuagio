--!strict
-- Nuagio : décor d'îles flottantes construit uniquement avec des pièces Roblox.

local Lighting = game:GetService("Lighting")

local World = {}

local rng = Random.new(2026)

local GRASS = Color3.fromRGB(126, 200, 120)
local ROCK = Color3.fromRGB(150, 128, 170)
local CLOUD = Color3.fromRGB(250, 252, 255)
local CRYSTALS = {
	Color3.fromRGB(110, 200, 255),
	Color3.fromRGB(190, 140, 255),
	Color3.fromRGB(255, 170, 220),
	Color3.fromRGB(140, 255, 220),
}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	-- La forme d'abord : changer la forme après la taille peut la modifier.
	if props.Shape then
		p.Shape = props.Shape
	end
	for key, value in props do
		if key ~= "Shape" then
			(p :: any)[key] = value
		end
	end
	p.Parent = parent
	return p
end

local function island(parent: Instance, position: Vector3, radius: number)
	local model = Instance.new("Model")
	model.Name = "Ile"
	-- Dessus d'herbe (cylindre couché).
	part({
		Name = "Herbe",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(4, radius * 2, radius * 2),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = GRASS,
		Material = Enum.Material.Grass,
	}, model)
	-- Roche en cônes empilés sous l'île.
	local layers = 4
	for i = 1, layers do
		local r = radius * (1 - i / (layers + 1))
		part({
			Name = "Roche",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(r * 2, r * 1.2, r * 2),
			Position = position - Vector3.new(0, 2 + i * radius * 0.28, 0),
			Color = ROCK:Lerp(Color3.new(0.3, 0.25, 0.4), i / layers),
			Material = Enum.Material.Slate,
			CanCollide = false,
		}, model)
	end
	-- Quelques cristaux lumineux.
	for _ = 1, math.max(2, math.floor(radius / 6)) do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(radius * 0.3, radius * 0.8)
		local height = rng:NextNumber(3, 7)
		local crystal = part({
			Name = "Cristal",
			Size = Vector3.new(1.4, height, 1.4),
			Color = CRYSTALS[rng:NextInteger(1, #CRYSTALS)],
			Material = Enum.Material.Neon,
			Transparency = 0.15,
			CanCollide = false,
		}, model)
		crystal.CFrame = CFrame.new(position + Vector3.new(math.cos(angle) * dist, 2 + height / 2, math.sin(angle) * dist))
			* CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, math.pi), rng:NextNumber(-0.3, 0.3))
	end
	model.Parent = parent
end

local function cloud(parent: Instance, position: Vector3, size: number)
	local model = Instance.new("Model")
	model.Name = "Nuage"
	for _ = 1, 5 do
		local s = size * rng:NextNumber(0.6, 1.1)
		part({
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(s, s * 0.8, s),
			Position = position + Vector3.new(rng:NextNumber(-size, size), rng:NextNumber(-size * 0.2, size * 0.2), rng:NextNumber(-size * 0.5, size * 0.5)),
			Color = CLOUD,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.1,
			CanCollide = false,
			CastShadow = false,
		}, model)
	end
	model.Parent = parent
end

function World.build()
	-- On retire le sol par défaut du modèle « Baseplate ».
	for _, name in { "Baseplate", "SpawnLocation" } do
		local existing = workspace:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end

	local folder = Instance.new("Folder")
	folder.Name = "IlesNuagio"
	folder.Parent = workspace

	island(folder, Vector3.new(0, 0, 0), 40)
	for i = 1, 7 do
		local angle = (i / 7) * math.pi * 2
		local dist = rng:NextNumber(90, 150)
		island(folder, Vector3.new(math.cos(angle) * dist, rng:NextNumber(-30, 40), math.sin(angle) * dist), rng:NextNumber(10, 22))
	end
	for _ = 1, 25 do
		cloud(folder, Vector3.new(rng:NextNumber(-250, 250), rng:NextNumber(-60, 60), rng:NextNumber(-250, 250)), rng:NextNumber(8, 18))
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Position = Vector3.new(0, 2.5, 0)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Duration = 0
	spawn.Parent = workspace

	-- Ambiance : ciel clair et léger voile bleuté.
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.3
		atmosphere.Color = Color3.fromRGB(200, 225, 255)
		atmosphere.Decay = Color3.fromRGB(150, 170, 230)
		atmosphere.Glare = 0.2
		atmosphere.Haze = 1
		atmosphere.Parent = Lighting
	end

	-- Filet de sécurité : on réapparaît si on tombe de l'île.
	workspace.FallenPartsDestroyHeight = -150
end

return World
