--!strict
-- Nuagio : interface du joueur (menu à onglets, salon, table de jeu).
-- Le client n'envoie que des demandes : le serveur vérifie tout.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local Modes = require(Shared:WaitForChild("Modes"))
local Challenges = require(Shared:WaitForChild("Challenges"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local CardView = require(script.Parent:WaitForChild("CardView"))
local Animator = require(script.Parent:WaitForChild("Animator"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Gamepad = require(script.Parent:WaitForChild("Gamepad"))
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local remotes = Remotes.get()
local C = Ui.Colors

-- État local ----------------------------------------------------------------

local lobby: any = { rooms = {}, myRoom = nil, players = {} }
local view: any = nil -- dernière vue de partie reçue
local profile: any = nil
local profileSaved = true
local leaderboard: { any }? = nil
local tab = "play" -- "play" | "ranked" | "rules" | "collection"
local discardMode = false -- après « Défausser », on choisit une carte à retourner
local createSize = 4
local createPrivate = false
local codeInput = ""
local feedbackKind = "idee"
local feedbackText = ""
local feedbackList: { any }? = nil
local feedbackShowDone = false
local shopCategory = "back"
local chatOpen = false -- panneau du chat rapide ouvert
local seasonView = "rewards" -- onglet Saison : "rewards" | "daily"
local playMode = Modes.DEFAULT -- mode choisi dans l'onglet Jouer
local stealPick: { target: number, slot: number }? = nil -- Voleur : carte adverse choisie
local curCols, curRows = Config.COLUMNS, Config.ROWS -- taille de grille de la partie affichée
local panelRefs: { [number]: GuiObject } = {} -- panneau de chaque joueur (bulles d'émotes)
local refs = Animator.newRefs()
local renderGen = 0
local delayScoreboard = false
local tutorialPrompted = false
local coachNote: { text: string, untilTime: number }? = nil -- message ponctuel du guide
-- Manette : raccourcis et aide de l'écran affiché (remplis à chaque rendu).
local padActions: { [Enum.KeyCode]: () -> () } = {}
local padHints: { Gamepad.Hint } = {}
local function padAction(key: Enum.KeyCode, text: string, fn: () -> ())
	padActions[key] = fn
	table.insert(padHints, { key = key, text = text })
end
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

Ui.setClickHandler(function()
	Sfx.play("click")
end)

-- Racine ---------------------------------------------------------------------

local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
-- Sur téléphone : écran en mode paysage.
playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local gui = Ui.new("ScreenGui", {
	Name = "NuagioGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	-- Évite l'encoche des téléphones et les boutons Roblox en haut de l'écran.
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

local root = Ui.new("Frame", {
	Name = "Root",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundTransparency = 0.15,
	Parent = gui,
}, { Ui.gradient(C.SkyTop, C.SkyBottom, 90) })

-- Mise à l'échelle : l'interface est dessinée pour un écran de 1150 x 640 et
-- rétrécit sur les petits écrans (téléphones) en gardant les mêmes proportions.
local DESIGN_W, DESIGN_H = 1150, 640
local uiScale = Ui.new("UIScale", { Scale = 1, Parent = root })
-- Sur télé, certains écrans coupent les bords : on garde 5 % de marge de chaque côté.
local TV_SAFE = if Gamepad.tenFoot then 0.9 else 1
if Gamepad.tenFoot then
	Ui.new("UIPadding", {
		PaddingLeft = UDim.new(0.05, 0),
		PaddingRight = UDim.new(0.05, 0),
		PaddingTop = UDim.new(0.05, 0),
		PaddingBottom = UDim.new(0.05, 0),
		Parent = root,
	})
	-- Recommandation Roblox pour les consoles : pas de fenêtre de discussion.
	pcall(function()
		game:GetService("TextChatService").ChatWindowConfiguration.Enabled = false
	end)
end
local function updateScale()
	local size = gui.AbsoluteSize * TV_SAFE
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	-- Sur console (télé), l'interface grandit pour rester lisible de loin.
	local maxScale = if Gamepad.tenFoot then 1.7 else 1
	local scale = math.clamp(math.min(size.X / DESIGN_W, size.Y / DESIGN_H), 0.4, maxScale)
	uiScale.Scale = scale
	root.Size = UDim2.fromScale(1 / scale, 1 / scale)
end
updateScale()

-- Taille utile de l'écran, dans les unités de l'interface (après mise à l'échelle).
local function canvasSize(): Vector2
	return gui.AbsoluteSize * TV_SAFE / uiScale.Scale
end

Animator.init(gui)

local toastLabel = Ui.label("", {
	Size = UDim2.new(0.6, 0, 0, 44),
	Position = UDim2.new(0.5, 0, 1, -70),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = C.Panel,
	BackgroundTransparency = 0.1,
	Visible = false,
	ZIndex = 60,
	MaxText = 22,
	Parent = gui,
})
Ui.corner(12).Parent = toastLabel
Ui.padding(8).Parent = toastLabel

local toastToken = 0
local function toast(text: string)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = text
	toastLabel.Visible = true
	task.delay(4, function()
		if token == toastToken then
			toastLabel.Visible = false
		end
	end)
end

local function sendLobby(action: string, payload: any?)
	remotes.LobbyRequest:FireServer(action, payload)
end

local function sendGame(kind: string, slot: number?)
	remotes.GameAction:FireServer({ kind = kind, slot = slot })
end

local function sendSpecial(target: number, slot: number, mySlot: number?)
	stealPick = nil
	remotes.GameAction:FireServer({ kind = "useSpecial", target = target, slot = slot, mySlot = mySlot })
end

local function panel(props: { [string]: any }?): Frame
	local base = {
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
	}
	if props then
		for k, v in props do
			base[k] = v
		end
	end
	return Ui.new("Frame", base, { Ui.corner(16) })
end

-- Panneau d'un joueur avec son thème de grille.
local function themed(frame: Frame, themeId: string?)
	if themeId == nil or themeId == Cosmetics.DEFAULT_THEME then
		return
	end
	local theme = Cosmetics.theme(themeId)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 0.05
	Ui.gradient(theme.top, theme.bottom, 90).Parent = frame
end

-- Libellés mis à jour chaque image (comptes à rebours).
-- Attributs : EndTime (sinon fin du tour), Format ("%d" = secondes restantes), Danger.
local timerLabels: { TextLabel } = {}
local function timerLabel(label: TextLabel, format: string, endTime: number?, danger: boolean?)
	label:SetAttribute("Format", format)
	if endTime then
		label:SetAttribute("EndTime", endTime)
	end
	label:SetAttribute("Danger", danger == true)
	table.insert(timerLabels, label)
end

local render: () -> ()

local function myTier()
	return Ranks.tierFor(if profile then profile.points else 0)
end

-- Onglet : règles ----------------------------------------------------------------

local function section(parent: Instance, order: number, title: string, body: string, height: number)
	local box = panel({
		BackgroundColor3 = C.PanelLight,
		Size = UDim2.new(1, -12, 0, height),
		LayoutOrder = order,
		Parent = parent,
	})
	Ui.padding(12).Parent = box
	Ui.label(title, { Size = UDim2.new(1, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Accent, MaxText = 22, Parent = box })
	Ui.label(body, {
		Size = UDim2.new(1, 0, 1, -30),
		Position = UDim2.fromOffset(0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Font = Ui.FontLight,
		MaxText = 18,
		Parent = box,
	})
	return box
end

local function exampleCards(parent: Instance, order: number, caption: string, cards: { any })
	local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 110), LayoutOrder = order, Parent = parent })
	local holder = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.5, 0, 1, 0), Parent = row })
	Ui.list(Enum.FillDirection.Horizontal, 8).Parent = holder
	for i, c in cards do
		CardView.create(c, { Size = UDim2.fromOffset(66, 92), LayoutOrder = i, Parent = holder })
	end
	Ui.label(caption, {
		Size = UDim2.new(0.5, -10, 1, 0),
		Position = UDim2.new(0.5, 10, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Font = Ui.FontLight,
		MaxText = 18,
		Parent = row,
	})
end

local function renderRules(area: Frame)
	local scroll = Ui.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = area,
	})
	Ui.scrollList(10).Parent = scroll
	Ui.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 12), Parent = scroll })
	section(scroll, 1, "But du jeu", "Finir avec le MOINS de points possible. Les parties normales se jouent en une seule manche : le plus petit score gagne. En classé, on enchaîne les manches jusqu'à ce qu'un joueur atteigne " .. Config.SCORE_LIMIT .. " points, et le plus petit total gagne.", 110)
	section(scroll, 2, "Mise en place", "Chaque joueur reçoit 12 cristaux cachés sous les nuages (4 colonnes x 3 lignes) et en retourne 2. Celui dont les deux cartes valent le plus commence.", 100)
	exampleCards(scroll, 3, "Les cristaux valent de -3 (givre, très précieux) à 12 (orage). Plus c'est bas, mieux c'est !", {
		{ up = true, gone = false, card = -3 },
		{ up = true, gone = false, card = 2 },
		{ up = true, gone = false, card = 6 },
		{ up = true, gone = false, card = 12 },
	})
	section(scroll, 4, "Ton tour", "1. Pioche une carte dans la pioche, OU prends la carte du dessus de la défausse.\n2. Remplace l'une de tes cartes (cachée ou visible) : l'ancienne part à la défausse.\n   Ou, si ta carte vient de la pioche, défausse-la et retourne une de tes cartes cachées.", 140)
	exampleCards(scroll, 5, "Colonne alignée : 3 cartes identiques dans une colonne disparaissent. Elles ne comptent plus aucun point !", {
		{ up = true, gone = false, card = 7 },
		{ up = true, gone = false, card = 7 },
		{ up = true, gone = false, card = 7 },
	})
	exampleCards(scroll, 6, "PRISME : vaut 0 point et remplace n'importe quelle valeur pour aligner une colonne.", {
		{ up = true, gone = false, card = 5 },
		{ up = true, gone = false, card = Config.PRISM },
		{ up = true, gone = false, card = 5 },
	})
	section(scroll, 7, "Fin de manche", "Quand un joueur a retourné toutes ses cartes, chacun des autres joue un dernier tour. Ensuite, toutes les cartes sont révélées et on compte les points.", 100)
	local bonusText = if Config.FINISHER_BONUS < 0 then " S'il a le plus petit score, il gagne " .. Config.FINISHER_BONUS .. " points." else ""
	section(scroll, 8, "Pari du Voyageur", "Celui qui termine la manche prend +" .. Config.FINISHER_PENALTY .. " points s'il n'a pas strictement le plus petit score de la manche." .. bonusText .. " Ne termine pas trop tôt !", 100)
	local modeLines = {}
	for _, m in Modes.LIST do
		table.insert(modeLines, m.name .. " : " .. m.short)
	end
	section(scroll, 10, "Modes de jeu", table.concat(modeLines, "\n") .. "\nVoleur : échange une de tes cartes contre une carte visible d'un adversaire. Bombe : une carte d'un adversaire devient un 12. Si tu ne veux pas t'en servir, défausse-la et retourne une carte.", 230)
	exampleCards(scroll, 11, "Cartes spéciales du mode Stealer & Bomber (jamais posées dans ta grille).", {
		{ up = true, gone = false, card = Config.STEAL },
		{ up = true, gone = false, card = Config.BOMB },
	})
	section(scroll, 9, "Mode classé", "Les parties classées se jouent entre vrais joueurs. Ta place rapporte des points de classement (de +" .. Ranks.WIN_POINTS .. " pour le 1er à " .. Ranks.LAST_POINTS .. " pour le dernier). Abandonner coûte " .. Ranks.LEAVE_POINTS .. " points. Chaque nouveau rang débloque un dos de carte.", 120)
end

-- Onglet : jouer ----------------------------------------------------------------

local function renderPlay(area: Frame)
	local left = panel({ Size = UDim2.new(0.44, -10, 1, 0), Parent = area })
	Ui.padding(16).Parent = left
	Ui.list(Enum.FillDirection.Vertical, 8).Parent = left

	-- Choix du mode de jeu (pour la partie rapide et les tables créées).
	local mode = Modes.get(playMode)
	local modeIndex = table.find(Modes.LIST, mode) or 1
	local function cycleMode(delta: number)
		local index = (modeIndex - 1 + delta) % #Modes.LIST + 1
		playMode = Modes.LIST[index].id
		render()
	end
	local modeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 1, Parent = left })
	Ui.button("<", C.PanelLight, function()
		cycleMode(-1)
	end, { Size = UDim2.fromOffset(44, 44), Nav = "modePrev", Parent = modeRow })
	Ui.label("Mode : " .. mode.name, {
		Size = UDim2.new(1, -100, 1, -8),
		Position = UDim2.fromOffset(50, 4),
		TextColor3 = C.Accent,
		MaxText = 22,
		Parent = modeRow,
	})
	Ui.button(">", C.PanelLight, function()
		cycleMode(1)
	end, { Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, -44, 0, 0), Nav = "modeNext", Parent = modeRow })
	Ui.label(mode.short, {
		Size = UDim2.new(1, 0, 0, 34),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		TextWrapped = true,
		LayoutOrder = 2,
		MaxText = 15,
		Parent = left,
	})

	Ui.button("Partie rapide", C.Good, function()
		sendLobby("quick", { mode = playMode })
	end, { Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 3, TextColor3 = Color3.fromRGB(20, 50, 30), NavDefault = true, Parent = left })

	local sizeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 4, Parent = left })
	Ui.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left).Parent = sizeRow
	Ui.button("-", C.PanelLight, function()
		createSize = math.max(Config.MIN_PLAYERS, createSize - 1)
		render()
	end, { Size = UDim2.fromOffset(44, 44), LayoutOrder = 1, Parent = sizeRow })
	Ui.label(createSize .. " joueurs", { Size = UDim2.fromOffset(100, 40), LayoutOrder = 2, MaxText = 20, Parent = sizeRow })
	Ui.button("+", C.PanelLight, function()
		createSize = math.min(Config.MAX_PLAYERS, createSize + 1)
		render()
	end, { Size = UDim2.fromOffset(44, 44), LayoutOrder = 3, Parent = sizeRow })
	Ui.button(if createPrivate then "Privée" else "Publique", if createPrivate then C.ButtonAlt else C.PanelLight, function()
		createPrivate = not createPrivate
		render()
	end, { Size = UDim2.new(1, -220, 1, 0), LayoutOrder = 4, Nav = "privacy", Parent = sizeRow })

	Ui.button("Créer la table", C.Button, function()
		sendLobby("create", { maxPlayers = createSize, private = createPrivate, mode = playMode })
	end, { Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 5, Parent = left })

	Ui.label("Rejoindre avec un code", { LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 22), TextColor3 = C.TextDim, MaxText = 20, Parent = left })
	local codeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 7, Parent = left })
	local box = Ui.new("TextBox", {
		Size = UDim2.new(0.55, 0, 1, 0),
		BackgroundColor3 = C.PanelLight,
		TextColor3 = C.Text,
		PlaceholderText = "ex. K7QZ",
		PlaceholderColor3 = C.TextDim,
		Text = codeInput,
		Font = Ui.Font,
		TextScaled = true,
		ClearTextOnFocus = false,
		Parent = codeRow,
	}, { Ui.corner(10), Ui.new("UITextSizeConstraint", { MaxTextSize = 24 }) })
	box:GetPropertyChangedSignal("Text"):Connect(function()
		codeInput = box.Text
	end)
	Ui.button("Rejoindre", C.Button, function()
		sendLobby("joinCode", { code = codeInput })
	end, { Size = UDim2.new(0.42, 0, 1, 0), Position = UDim2.fromScale(0.58, 0), Parent = codeRow })

	-- Tables publiques
	local right = panel({ Size = UDim2.new(0.56, -10, 1, 0), Position = UDim2.new(0.44, 10, 0, 0), Parent = area })
	Ui.padding(18).Parent = right
	Ui.label("Tables ouvertes", { Size = UDim2.new(1, 0, 0, 30), TextColor3 = C.Accent, Parent = right })
	local scroll = Ui.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -40),
		Position = UDim2.fromOffset(0, 40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = right,
	})
	Ui.scrollList(8).Parent = scroll
	local count = 0
	for _, room in lobby.rooms do
		if room.status == "waiting" then
			count += 1
			local row = panel({ BackgroundColor3 = C.PanelLight, Size = UDim2.new(1, -10, 0, 54), LayoutOrder = room.id, Parent = scroll })
			local modeName = if room.mode and room.mode ~= Modes.DEFAULT then "  [" .. Modes.get(room.mode).name .. "]" else ""
			Ui.label(room.name .. "  (" .. #room.seats .. "/" .. room.maxPlayers .. ")" .. modeName, {
				Size = UDim2.new(0.62, 0, 1, -16),
				Position = UDim2.fromOffset(12, 8),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxText = 20,
				Parent = row,
			})
			Ui.button("Rejoindre", C.Button, function()
				sendLobby("join", { roomId = room.id })
			end, { Size = UDim2.new(0.32, 0, 1, -14), Position = UDim2.new(0.66, 0, 0, 7), Parent = row })
		end
	end
	if count == 0 then
		Ui.label("Aucune table publique pour l'instant. Lance une partie rapide !", {
			Size = UDim2.new(1, 0, 0, 30),
			TextColor3 = C.TextDim,
			Font = Ui.FontLight,
			MaxText = 18,
			Parent = scroll,
		})
	end
end

-- Onglet : classé ----------------------------------------------------------------

local function renderRanked(area: Frame)
	local points = if profile then profile.points else 0
	local tier = Ranks.tierFor(points)
	local nextTier = Ranks.nextTier(points)

	local left = panel({ Size = UDim2.new(0.5, -10, 1, 0), Parent = area })
	Ui.padding(18).Parent = left
	Ui.list(Enum.FillDirection.Vertical, 10).Parent = left
	Ui.label("Ton rang", { Size = UDim2.new(1, 0, 0, 24), TextColor3 = C.TextDim, LayoutOrder = 1, MaxText = 20, Parent = left })
	Ui.label(tier.name, { Size = UDim2.new(1, 0, 0, 54), TextColor3 = tier.color, LayoutOrder = 2, MaxText = 52, Parent = left })
	Ui.label(points .. " points de classement", { Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 3, MaxText = 22, Parent = left })

	local bar = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 16), BackgroundColor3 = C.PanelLight, LayoutOrder = 4, Parent = left }, { Ui.round() })
	local progress = 1
	if nextTier then
		progress = (points - tier.minPoints) / (nextTier.minPoints - tier.minPoints)
	end
	Ui.new("Frame", { Size = UDim2.fromScale(math.clamp(progress, 0.03, 1), 1), BackgroundColor3 = tier.color, Parent = bar }, { Ui.round() })
	Ui.label(if nextTier then "Prochain rang : " .. nextTier.name .. " à " .. nextTier.minPoints .. " points" else "Rang maximum atteint !", {
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		LayoutOrder = 5,
		MaxText = 18,
		Parent = left,
	})
	if profile then
		Ui.label(string.format("Parties classées : %d  |  Victoires : %d", profile.rankedGames, profile.rankedWins), {
			Size = UDim2.new(1, 0, 0, 22),
			Font = Ui.FontLight,
			LayoutOrder = 6,
			MaxText = 18,
			Parent = left,
		})
	end
	Ui.button("Chercher une partie classée", C.Accent, function()
		sendLobby("ranked")
	end, { Size = UDim2.new(1, 0, 0, 56), LayoutOrder = 7, TextColor3 = Color3.fromRGB(60, 40, 0), Parent = left })
	Ui.label(string.format("1er : +%d  |  dernier : %d  |  abandon : %d", Ranks.WIN_POINTS, Ranks.LAST_POINTS, Ranks.LEAVE_POINTS), {
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		LayoutOrder = 8,
		MaxText = 16,
		Parent = left,
	})
	if not profileSaved then
		Ui.label("Progression non sauvegardée : active l'accès aux API (voir le README).", {
			Size = UDim2.new(1, 0, 0, 36),
			TextColor3 = C.Bad,
			TextWrapped = true,
			LayoutOrder = 9,
			MaxText = 16,
			Parent = left,
		})
	end

	local right = panel({ Size = UDim2.new(0.5, -10, 1, 0), Position = UDim2.new(0.5, 10, 0, 0), Parent = area })
	Ui.padding(18).Parent = right
	Ui.label("Top 10", { Size = UDim2.new(1, 0, 0, 30), TextColor3 = C.Accent, Parent = right })
	local list = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -40), Position = UDim2.fromOffset(0, 40), Parent = right })
	Ui.list(Enum.FillDirection.Vertical, 6).Parent = list
	if leaderboard == nil then
		Ui.label("Chargement...", { Size = UDim2.new(1, 0, 0, 26), TextColor3 = C.TextDim, MaxText = 18, Parent = list })
	elseif #(leaderboard :: { any }) == 0 then
		Ui.label("Personne n'est encore classé. Sois le premier !", { Size = UDim2.new(1, 0, 0, 26), TextColor3 = C.TextDim, MaxText = 18, Parent = list })
	else
		for i, entry in leaderboard :: { any } do
			if i > 10 then
				break
			end
			local t = Ranks.tierFor(entry.points)
			local row = panel({ BackgroundColor3 = C.PanelLight, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = i, Parent = list })
			Ui.label(i .. ". " .. entry.name, { Size = UDim2.new(0.6, 0, 1, -8), Position = UDim2.fromOffset(10, 4), TextXAlignment = Enum.TextXAlignment.Left, MaxText = 16, Parent = row })
			Ui.label(entry.points .. " pts  " .. t.name, {
				Size = UDim2.new(0.38, -10, 1, -8),
				Position = UDim2.new(0.62, 0, 0, 4),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = t.color,
				MaxText = 16,
				Parent = row,
			})
		end
	end
end

-- Onglet : collection ---------------------------------------------------------------

local function renderCollection(area: Frame)
	local box = panel({ Size = UDim2.fromScale(1, 1), Parent = area })
	Ui.padding(18).Parent = box
	Ui.label("Dos de cartes : monte en classé pour en débloquer de nouveaux !", { Size = UDim2.new(1, 0, 0, 28), TextColor3 = C.TextDim, MaxText = 20, Parent = box })
	local gridFrame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -40), Position = UDim2.fromOffset(0, 40), Parent = box })
	Ui.new("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -12, 1 / 3, -12),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = gridFrame,
	})
	local unlocked = Ranks.unlockedBacks(if profile then profile.best else 0)
	for i, tier in Ranks.TIERS do
		local back = Ranks.back(tier.back)
		local isUnlocked = table.find(unlocked, back.id) ~= nil
		local equipped = profile ~= nil and profile.back == back.id
		local cell = panel({ BackgroundColor3 = if equipped then C.Button else C.PanelLight, LayoutOrder = i, Parent = gridFrame })
		if equipped then
			Ui.stroke(C.Accent, 3).Parent = cell
		end
		local card = CardView.create({ up = false, gone = false }, {
			Size = UDim2.new(0.4, 0, 0.8, 0),
			Position = UDim2.new(0.05, 0, 0.1, 0),
			Parent = cell,
		}, nil, { back = back.id })
		if not isUnlocked then
			Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, ZIndex = 20, Parent = card }, { Ui.corner(8) })
		end
		Ui.label(back.name, { Size = UDim2.new(0.5, 0, 0, 26), Position = UDim2.new(0.48, 0, 0.12, 0), TextXAlignment = Enum.TextXAlignment.Left, MaxText = 20, Parent = cell })
		Ui.label("Rang " .. tier.name, {
			Size = UDim2.new(0.5, 0, 0, 20),
			Position = UDim2.new(0.48, 0, 0.12, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = tier.color,
			Font = Ui.FontLight,
			MaxText = 16,
			Parent = cell,
		})
		local canEquip = isUnlocked and not equipped
		local label = if equipped then "Équipé" elseif isUnlocked then "Équiper" else "Verrouillé"
		Ui.button(label, if canEquip then C.Good else C.Panel, if canEquip then function()
			sendLobby("equip", { id = back.id })
		end else nil, {
			Size = UDim2.new(0.46, 0, 0, 36),
			Position = UDim2.new(0.48, 0, 1, -48),
			AutoButtonColor = canEquip,
			Parent = cell,
		})
	end
end

-- Objets cosmétiques -----------------------------------------------------------------

local function canUse(id: string): boolean
	return profile ~= nil and Cosmetics.canUse(profile, profile.hasPass == true, id)
end

local function isEquipped(id: string): boolean
	if not profile then
		return false
	end
	return profile.back == id or profile.theme == id or profile.effect == id
end

-- Petit aperçu d'un objet (dos, thème ou effet).
local function itemPreview(parent: Instance, id: string, props: { [string]: any }): GuiObject
	local category = Cosmetics.categoryOf(id)
	if category == "back" then
		local card = CardView.create({ up = false, gone = false }, props, nil, { back = id })
		card.Parent = parent
		return card
	end
	local frame = Ui.new("TextButton", { Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1) }, { Ui.corner(10) })
	for k, v in props do
		(frame :: any)[k] = v
	end
	if category == "theme" then
		local theme = Cosmetics.theme(id)
		Ui.gradient(theme.top, theme.bottom, 90).Parent = frame
		Ui.stroke(theme.accent, 2).Parent = frame
		CardView.create({ up = true, gone = false, card = 4 }, {
			Size = UDim2.fromScale(0.42, 0.7),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = frame,
		})
	else
		local effect = Cosmetics.effect(id)
		frame.BackgroundColor3 = Color3.fromRGB(20, 25, 50)
		for i = 1, 7 do
			local angle = (i / 7) * math.pi * 2
			local dot = Ui.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.3, 0.5 + math.sin(angle) * 0.3),
				Size = UDim2.fromOffset(10, if effect.shape == "bar" then 22 else 10),
				Rotation = if effect.shape == "diamond" or effect.shape == "star" then 45 else 0,
				BackgroundColor3 = effect.colors[((i - 1) % #effect.colors) + 1],
				BorderSizePixel = 0,
				Parent = frame,
			})
			if effect.shape == "circle" then
				Ui.round().Parent = dot
			end
		end
		Ui.label("Clique pour voir", { Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -18), TextColor3 = C.TextDim, MaxText = 12, Parent = frame })
		frame.Activated:Connect(function()
			Animator.preview(frame, id)
		end)
	end
	frame.Parent = parent
	return frame
end

-- Bouton sous un objet : Équipé / Équiper / prix en Robux / verrouillé.
local function itemButton(parent: Instance, id: string, lockedText: string?, props: { [string]: any })
	local text, color, onClick = lockedText or "Verrouillé", C.Panel, nil :: (() -> ())?
	if isEquipped(id) then
		text, color = "Équipé", C.Button
	elseif canUse(id) then
		text, color = "Équiper", C.Good
		onClick = function()
			sendLobby("equip", { id = id })
		end
	else
		local item = Cosmetics.shopItem(id)
		if item and lockedText == nil then
			text, color = "R$ " .. item.price, C.Accent
			onClick = function()
				sendLobby("buy", { id = id })
			end
		end
	end
	local base = { AutoButtonColor = onClick ~= nil, Parent = parent, TextColor3 = if color == C.Good or color == C.Accent then Color3.fromRGB(40, 30, 0) else C.Text }
	for k, v in props do
		base[k] = v
	end
	Ui.button(text, color, onClick, base)
end

-- Onglet : boutique --------------------------------------------------------------------

local SHOP_CATEGORIES = {
	{ id = "back", name = "Dos de cartes" },
	{ id = "theme", name = "Thèmes de grille" },
	{ id = "effect", name = "Effets" },
}

local function renderShop(area: Frame)
	local box = panel({ Size = UDim2.fromScale(1, 1), Parent = area })
	Ui.padding(18).Parent = box
	local bar = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = box })
	Ui.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left).Parent = bar
	for i, cat in SHOP_CATEGORIES do
		local selected = shopCategory == cat.id
		Ui.button(cat.name, if selected then C.Accent else C.PanelLight, function()
			shopCategory = cat.id
			render()
		end, { Size = UDim2.fromOffset(190, 40), LayoutOrder = i, TextColor3 = if selected then Color3.fromRGB(60, 40, 0) else C.Text, Parent = bar })
	end
	Ui.label("Objets décoratifs uniquement : aucun avantage en jeu.", {
		Size = UDim2.new(0.4, 0, 0, 20),
		Position = UDim2.new(0.6, 0, 0, 10),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 14,
		Parent = box,
	})

	local gridFrame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -54), Position = UDim2.fromOffset(0, 54), Parent = box })
	Ui.new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -12, 0.5, -12),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = gridFrame,
	})
	local order = 0
	local function addItem(id: string)
		order += 1
		local cell = panel({ BackgroundColor3 = C.PanelLight, LayoutOrder = order, Parent = gridFrame })
		Ui.padding(10).Parent = cell
		itemPreview(cell, id, { Size = UDim2.new(1, 0, 1, -76), Position = UDim2.fromScale(0.5, 0), AnchorPoint = Vector2.new(0.5, 0) })
		Ui.label(Cosmetics.nameOf(id), { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 1, -70), MaxText = 18, Parent = cell })
		itemButton(cell, id, nil, { Size = UDim2.new(1, 0, 0, 38), Position = UDim2.new(0, 0, 1, -40) })
	end
	if shopCategory == "theme" then
		addItem(Cosmetics.DEFAULT_THEME)
	elseif shopCategory == "effect" then
		addItem(Cosmetics.DEFAULT_EFFECT)
	end
	for _, item in Cosmetics.SHOP do
		if item.category == shopCategory then
			addItem(item.id)
		end
	end
end

-- Onglet : passe de saison -------------------------------------------------------------

local function renderSeason(area: Frame)
	local season = Cosmetics.SEASON
	local xp = if profile and profile.seasonId == season.id then profile.seasonXp else 0
	local level = Cosmetics.seasonLevel(xp)
	local hasPass = profile ~= nil and profile.hasPass == true

	local header = panel({ Size = UDim2.new(1, 0, 0, 110), Parent = area })
	Ui.padding(14).Parent = header
	Ui.label(season.name, { Size = UDim2.new(0.6, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Accent, MaxText = 28, Parent = header })
	Ui.label("Niveau " .. level .. " / " .. Cosmetics.SEASON_MAX_LEVEL .. "   (" .. xp .. " XP)", {
		Size = UDim2.new(0.6, 0, 0, 22),
		Position = UDim2.fromOffset(0, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxText = 18,
		Parent = header,
	})
	local bar = Ui.new("Frame", { Size = UDim2.new(0.6, 0, 0, 14), Position = UDim2.fromOffset(0, 66), BackgroundColor3 = C.PanelLight, Parent = header }, { Ui.round() })
	local inLevel = if level >= Cosmetics.SEASON_MAX_LEVEL then 1 else (xp % season.xpPerLevel) / season.xpPerLevel
	Ui.new("Frame", { Size = UDim2.fromScale(math.clamp(inLevel, 0.03, 1), 1), BackgroundColor3 = C.Accent, Parent = bar }, { Ui.round() })
	Ui.label(string.format("+%d XP par partie, +%d si tu gagnes, +%d en classé", season.xpPerGame, season.xpWinBonus, season.xpRankedBonus), {
		Size = UDim2.new(0.6, 0, 0, 16),
		Position = UDim2.fromOffset(0, 84),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 14,
		Parent = header,
	})
	if hasPass then
		Ui.label("Passe premium actif", { Size = UDim2.new(0.34, 0, 0, 36), Position = UDim2.new(0.66, 0, 0, 0), TextColor3 = C.Good, MaxText = 22, Parent = header })
	else
		Ui.button("Passe premium  R$ " .. season.passPrice, C.Accent, function()
			sendLobby("buy", { id = "seasonPass" })
		end, { Size = UDim2.new(0.34, 0, 0, 38), Position = UDim2.new(0.66, 0, 0, 0), TextColor3 = Color3.fromRGB(60, 40, 0), Parent = header })
	end

	-- Défis du jour : avancement (remis à zéro chaque jour).
	local now = workspace:GetServerTimeNow()
	local today = Challenges.dayOf(now)
	local defs = Challenges.forDay(today)
	local progress = if profile and profile.dailyDay == today and type(profile.dailyProgress) == "table" then profile.dailyProgress else {}
	local doneCount = 0
	for _, def in defs do
		if (progress[def.id] or 0) >= def.target then
			doneCount += 1
		end
	end
	local showDaily = seasonView == "daily"
	Ui.button(if showDaily then "Voir les récompenses" else "Défis du jour (" .. doneCount .. "/" .. #defs .. ")", if showDaily then C.PanelLight else C.Good, function()
		seasonView = if showDaily then "rewards" else "daily"
		render()
	end, {
		Size = UDim2.new(0.34, 0, 0, 36),
		Position = UDim2.new(0.66, 0, 0, 44),
		TextColor3 = if showDaily then C.Text else Color3.fromRGB(20, 50, 30),
		Nav = "seasonView",
		Parent = header,
	})

	if showDaily then
		local box = panel({ Size = UDim2.new(1, 0, 1, -120), Position = UDim2.fromOffset(0, 120), Parent = area })
		Ui.padding(16).Parent = box
		Ui.list(Enum.FillDirection.Vertical, 10).Parent = box
		local left = Challenges.secondsLeft(now)
		Ui.label(string.format("Nouveaux défis dans %d h %02d min. Ils sont les mêmes pour tous les joueurs.", left // 3600, (left % 3600) // 60), {
			Size = UDim2.new(1, 0, 0, 22),
			TextColor3 = C.TextDim,
			Font = Ui.FontLight,
			LayoutOrder = 0,
			MaxText = 16,
			Parent = box,
		})
		for i, def in defs do
			local value = math.min(def.target, progress[def.id] or 0)
			local done = value >= def.target
			local row = panel({ BackgroundColor3 = if done then Color3.fromRGB(40, 95, 70) else C.PanelLight, Size = UDim2.new(1, 0, 0, 74), LayoutOrder = i, Parent = box })
			Ui.padding(10).Parent = row
			Ui.label(def.text, { Size = UDim2.new(0.72, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, MaxText = 20, Parent = row })
			Ui.label(if done then "Réussi !" else "+" .. def.xp .. " XP", {
				Size = UDim2.new(0.26, 0, 0, 26),
				Position = UDim2.new(0.74, 0, 0, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = if done then C.Good else C.Accent,
				MaxText = 20,
				Parent = row,
			})
			local track = Ui.new("Frame", { Size = UDim2.new(0.82, 0, 0, 14), Position = UDim2.new(0, 0, 1, -16), BackgroundColor3 = C.Panel, Parent = row }, { Ui.round() })
			Ui.new("Frame", { Size = UDim2.fromScale(math.clamp(value / def.target, 0.03, 1), 1), BackgroundColor3 = if done then C.Good else C.Accent, Parent = track }, { Ui.round() })
			Ui.label(value .. " / " .. def.target, {
				Size = UDim2.new(0.16, 0, 0, 20),
				Position = UDim2.new(0.84, 0, 1, -20),
				TextXAlignment = Enum.TextXAlignment.Right,
				MaxText = 16,
				Parent = row,
			})
		end
		return
	end

	local track = Ui.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -120),
		Position = UDim2.fromOffset(0, 120),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		Parent = area,
	})
	local layout = Ui.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left)
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Parent = track
	for _, entry in season.levels do
		local reached = level >= entry.level
		local column = panel({
			BackgroundColor3 = if reached then C.PanelLight else C.Panel,
			Size = UDim2.new(0, 170, 1, -14),
			LayoutOrder = entry.level,
			Parent = track,
		})
		if reached then
			Ui.stroke(C.Accent, 2).Parent = column
		end
		Ui.padding(8).Parent = column
		Ui.label("Niveau " .. entry.level, { Size = UDim2.new(1, 0, 0, 22), TextColor3 = if reached then C.Accent else C.TextDim, MaxText = 18, Parent = column })
		local function reward(id: string?, premium: boolean, y: number)
			local slot = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0.5, -20), Position = UDim2.new(0, 0, y, if y == 0 then 26 else 2), Parent = column })
			Ui.label(if premium then "PREMIUM" else "GRATUIT", {
				Size = UDim2.new(1, 0, 0, 14),
				TextColor3 = if premium then C.Accent else C.Good,
				MaxText = 12,
				Parent = slot,
			})
			if not id then
				Ui.label("-", { Size = UDim2.new(1, 0, 0.5, 0), Position = UDim2.fromScale(0, 0.25), TextColor3 = C.TextDim, Parent = slot })
				return
			end
			local rewardId = id :: string
			itemPreview(slot, rewardId, { Size = UDim2.new(1, 0, 1, -78), Position = UDim2.new(0.5, 0, 0, 16), AnchorPoint = Vector2.new(0.5, 0) })
			Ui.label(Cosmetics.nameOf(rewardId), { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -60), MaxText = 15, Parent = slot })
			local lockedText = if not reached then "Niveau " .. entry.level elseif premium and not hasPass then "Premium" else nil
			itemButton(slot, rewardId, lockedText or "Verrouillé", { Size = UDim2.new(1, 0, 0, 34), Position = UDim2.new(0, 0, 1, -38) })
		end
		reward(entry.free, false, 0)
		reward(entry.premium, true, 0.5)
	end
end

-- Onglet : idées et bugs -------------------------------------------------------------

local function renderFeedbackAdmin(right: Frame)
	Ui.label("Messages des joueurs (visible par toi seul)", { Size = UDim2.new(1, 0, 0, 28), TextColor3 = C.Accent, MaxText = 20, Parent = right })
	local tools = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, 32), Parent = right })
	Ui.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left).Parent = tools
	Ui.button("Actualiser", C.Button, function()
		feedbackList = nil
		sendLobby("feedbackList")
		render()
	end, { Size = UDim2.fromOffset(130, 36), LayoutOrder = 1, Parent = tools })
	Ui.button(if feedbackShowDone then "Masquer les traités" else "Voir les traités", C.PanelLight, function()
		feedbackShowDone = not feedbackShowDone
		render()
	end, { Size = UDim2.fromOffset(190, 36), LayoutOrder = 2, Parent = tools })

	local scroll = Ui.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -78),
		Position = UDim2.fromOffset(0, 78),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = right,
	})
	Ui.scrollList(8).Parent = scroll
	if feedbackList == nil then
		Ui.label("Chargement...", { Size = UDim2.new(1, 0, 0, 26), TextColor3 = C.TextDim, MaxText = 18, Parent = scroll })
		return
	end
	local shown = 0
	for i, entry in feedbackList :: { any } do
		if feedbackShowDone or not entry.done then
			shown += 1
			local row = panel({
				BackgroundColor3 = if entry.done then C.Panel else C.PanelLight,
				Size = UDim2.new(1, -10, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = i,
				Parent = scroll,
			})
			Ui.padding(10).Parent = row
			local isBug = entry.kind == "bug"
			local date = os.date("%d/%m/%Y %H:%M", entry.time)
			Ui.label((if isBug then "[BUG] " else "[IDÉE] ") .. tostring(entry.name) .. "  -  " .. tostring(date) .. (if entry.done then "  (traité)" else ""), {
				Size = UDim2.new(1, -230, 0, 20),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = if isBug then C.Bad else C.Good,
				MaxText = 16,
				Parent = row,
			})
			Ui.new("TextLabel", {
				Text = tostring(entry.text),
				BackgroundTransparency = 1,
				TextColor3 = C.Text,
				Font = Ui.FontLight,
				TextSize = 16,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Position = UDim2.fromOffset(0, 26),
				Parent = row,
			})
			Ui.button(if entry.done then "À faire" else "Traité", C.Good, function()
				sendLobby("feedbackDone", { id = entry.id, done = not entry.done })
			end, { Size = UDim2.fromOffset(100, 30), Position = UDim2.new(1, -210, 0, -4), TextColor3 = Color3.fromRGB(20, 50, 30), Parent = row })
			Ui.button("Supprimer", C.Bad, function()
				sendLobby("feedbackDelete", { id = entry.id })
			end, { Size = UDim2.fromOffset(104, 30), Position = UDim2.new(1, -104, 0, -4), Parent = row })
		end
	end
	if shown == 0 then
		Ui.label("Aucun message pour l'instant.", { Size = UDim2.new(1, 0, 0, 26), TextColor3 = C.TextDim, MaxText = 18, Parent = scroll })
	end
end

local function renderFeedback(area: Frame)
	local isAdmin = player:GetAttribute("NuagioAdmin") == true
	local left = panel({ Size = UDim2.new(if isAdmin then 0.4 else 1, -10, 1, 0), Parent = area })
	Ui.padding(18).Parent = left
	Ui.label("Une idée ? Un bug ? Dis-le-nous !", { Size = UDim2.new(1, 0, 0, 30), TextColor3 = C.Accent, MaxText = 24, Parent = left })

	local kinds = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 40), Parent = left })
	Ui.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left).Parent = kinds
	for i, k in { { id = "idee", name = "Idée" }, { id = "bug", name = "Bug" } } do
		local selected = feedbackKind == k.id
		Ui.button(k.name, if selected then C.Accent else C.PanelLight, function()
			feedbackKind = k.id
			render()
		end, { Size = UDim2.fromOffset(130, 42), LayoutOrder = i, TextColor3 = if selected then Color3.fromRGB(60, 40, 0) else C.Text, Parent = kinds })
	end

	local box = Ui.new("TextBox", {
		Size = UDim2.new(1, 0, 1, -200),
		Position = UDim2.fromOffset(0, 94),
		BackgroundColor3 = C.PanelLight,
		TextColor3 = C.Text,
		PlaceholderColor3 = C.TextDim,
		PlaceholderText = if feedbackKind == "bug"
			then "Décris le bug : ce que tu faisais, ce qui s'est passé, ce que tu attendais..."
			else "Décris ton idée pour améliorer Nuagio...",
		Text = feedbackText,
		Font = Ui.FontLight,
		TextSize = 18,
		TextWrapped = true,
		MultiLine = true,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = left,
	}, { Ui.corner(10), Ui.padding(10) } :: { any })
	local counter = Ui.label("", {
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.new(0, 0, 1, -100),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 15,
		Parent = left,
	})
	local function updateCounter()
		local length = utf8.len(feedbackText) or #feedbackText
		counter.Text = length .. " / 500"
		counter.TextColor3 = if length > 500 then C.Bad else C.TextDim
	end
	updateCounter()
	box:GetPropertyChangedSignal("Text"):Connect(function()
		feedbackText = box.Text
		updateCounter()
	end)
	Ui.button("Envoyer", C.Good, function()
		sendLobby("sendFeedback", { kind = feedbackKind, text = feedbackText })
		feedbackText = ""
		render()
	end, { Size = UDim2.new(1, 0, 0, 50), Position = UDim2.new(0, 0, 1, -72), TextColor3 = Color3.fromRGB(20, 50, 30), Parent = left })
	Ui.label("Les messages sont vérifiés par le filtre de Roblox. Merci de ton aide !", {
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 1, -18),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 14,
		Parent = left,
	})

	if isAdmin then
		local right = panel({ Size = UDim2.new(0.6, -10, 1, 0), Position = UDim2.new(0.4, 10, 0, 0), Parent = area })
		Ui.padding(18).Parent = right
		renderFeedbackAdmin(right)
	end
end

-- Onglet : profil et statistiques -----------------------------------------------------

local NO_RECORD = 9999

local function timeAgo(t: any): string
	if type(t) ~= "number" then
		return ""
	end
	local seconds = math.max(0, os.time() - t)
	if seconds < 60 then
		return "à l'instant"
	elseif seconds < 3600 then
		return "il y a " .. math.floor(seconds / 60) .. " min"
	elseif seconds < 86400 then
		return "il y a " .. math.floor(seconds / 3600) .. " h"
	end
	return "il y a " .. math.floor(seconds / 86400) .. " j"
end

local function placeText(place: number): string
	return if place == 1 then "1er" else place .. "e"
end

local avatarCache: string? = nil

local function renderProfile(area: Frame)
	local p = profile or {}
	local tier = myTier()
	local bestTier = Ranks.tierFor(p.best or 0)

	-- Identité
	local left = panel({ Size = UDim2.new(0.27, -10, 1, 0), Parent = area })
	Ui.padding(16).Parent = left
	Ui.list(Enum.FillDirection.Vertical, 8).Parent = left
	local avatar = Ui.new("ImageLabel", {
		Size = UDim2.fromOffset(110, 110),
		BackgroundColor3 = C.PanelLight,
		Image = avatarCache or "",
		LayoutOrder = 1,
		Parent = left,
	}, { Ui.round(), Ui.stroke(tier.color, 3) } :: { any })
	if not avatarCache then
		task.spawn(function()
			local ok, image = pcall(function()
				return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			end)
			if ok and type(image) == "string" then
				avatarCache = image
				if avatar.Parent then
					avatar.Image = image
				end
			end
		end)
	end
	Ui.label(player.DisplayName, { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2, MaxText = 26, Parent = left })
	Ui.label("@" .. player.Name, { Size = UDim2.new(1, 0, 0, 18), TextColor3 = C.TextDim, Font = Ui.FontLight, LayoutOrder = 3, MaxText = 15, Parent = left })
	Ui.label(tier.name .. "  |  " .. (p.points or 0) .. " pts", { Size = UDim2.new(1, 0, 0, 26), TextColor3 = tier.color, LayoutOrder = 4, MaxText = 22, Parent = left })
	Ui.label("Meilleur rang : " .. bestTier.name, { Size = UDim2.new(1, 0, 0, 20), TextColor3 = C.TextDim, Font = Ui.FontLight, LayoutOrder = 5, MaxText = 16, Parent = left })
	Ui.label("Saison : niveau " .. Cosmetics.seasonLevel(p.seasonXp or 0) .. " / " .. Cosmetics.SEASON_MAX_LEVEL, {
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		LayoutOrder = 6,
		MaxText = 16,
		Parent = left,
	})
	local backRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 70), LayoutOrder = 7, Parent = left })
	CardView.create({ up = false, gone = false }, { Size = UDim2.fromOffset(50, 70), Parent = backRow }, nil, { back = p.back })
	Ui.label(Cosmetics.nameOf(p.back or "fer"), {
		Size = UDim2.new(1, -60, 0, 22),
		Position = UDim2.new(0, 60, 0.5, -11),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxText = 16,
		Parent = backRow,
	})

	-- Statistiques
	local games = p.games or 0
	local wins = p.wins or 0
	local rounds = p.rounds or 0
	local stats = {
		{ "Parties jouées", tostring(games) },
		{ "Victoires", if games > 0 then string.format("%d (%d %%)", wins, math.floor(wins / games * 100 + 0.5)) else "0" },
		{ "Série en cours", tostring(p.streak or 0) },
		{ "Meilleure série", tostring(p.bestStreak or 0) },
		{ "Manches jouées", tostring(rounds) },
		{ "Score moyen / manche", if rounds > 0 then string.format("%.1f", (p.roundSum or 0) / rounds) else "-" },
		{ "Meilleure manche", if (p.bestRound or NO_RECORD) < NO_RECORD then tostring(p.bestRound) else "-" },
		{ "Meilleur total final", if (p.bestTotal or NO_RECORD) < NO_RECORD then tostring(p.bestTotal) else "-" },
		{ "Colonnes alignées", tostring(p.columns or 0) },
		{ "Fins de manche réussies", string.format("%d / %d", p.finishWins or 0, p.finishes or 0) },
		{ "Parties classées", tostring(p.rankedGames or 0) },
		{ "Victoires classées", tostring(p.rankedWins or 0) },
	}
	local middle = panel({ Size = UDim2.new(0.41, -10, 1, 0), Position = UDim2.new(0.27, 0, 0, 0), Parent = area })
	Ui.padding(14).Parent = middle
	Ui.label("Statistiques", { Size = UDim2.new(1, 0, 0, 28), TextColor3 = C.Accent, MaxText = 22, Parent = middle })
	local tiles = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -36), Position = UDim2.fromOffset(0, 36), Parent = middle })
	Ui.new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -5, 1 / 6, -6),
		CellPadding = UDim2.fromOffset(10, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tiles,
	})
	for i, entry in stats do
		local tile = panel({ BackgroundColor3 = C.PanelLight, LayoutOrder = i, Parent = tiles })
		Ui.label(entry[1], {
			Size = UDim2.new(1, -12, 0.42, 0),
			Position = UDim2.new(0, 6, 0.06, 0),
			TextColor3 = C.TextDim,
			Font = Ui.FontLight,
			MaxText = 14,
			Parent = tile,
		})
		Ui.label(entry[2], { Size = UDim2.new(1, -12, 0.46, 0), Position = UDim2.new(0, 6, 0.48, 0), MaxText = 22, Parent = tile })
	end

	-- Dernières parties
	local right = panel({ Size = UDim2.new(0.32, 0, 1, 0), Position = UDim2.new(0.68, 0, 0, 0), Parent = area })
	Ui.padding(14).Parent = right
	Ui.label("Dernières parties", { Size = UDim2.new(1, 0, 0, 28), TextColor3 = C.Accent, MaxText = 22, Parent = right })
	local list = Ui.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -36),
		Position = UDim2.fromOffset(0, 36),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = right,
	})
	Ui.scrollList(6).Parent = list
	local history = if type(p.history) == "table" then p.history else {}
	if #history == 0 then
		Ui.label("Aucune partie pour l'instant. Lance-toi !", { Size = UDim2.new(1, 0, 0, 26), TextColor3 = C.TextDim, MaxText = 16, Parent = list })
	end
	for i, match in history do
		if type(match) ~= "table" then
			continue
		end
		local won = match.won == true
		local row = panel({ BackgroundColor3 = if won then Color3.fromRGB(40, 95, 70) else C.PanelLight, Size = UDim2.new(1, -8, 0, 44), LayoutOrder = i, Parent = list })
		local place = tonumber(match.place) or 0
		local count = tonumber(match.players) or 0
		Ui.label(string.format("%s / %d%s", placeText(place), count, if match.ranked then "  |  Classée" else ""), {
			Size = UDim2.new(0.62, 0, 0, 20),
			Position = UDim2.fromOffset(8, 3),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = if won then C.Good else C.Text,
			MaxText = 16,
			Parent = row,
		})
		Ui.label(timeAgo(match.t), {
			Size = UDim2.new(0.62, 0, 0, 16),
			Position = UDim2.fromOffset(8, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.TextDim,
			Font = Ui.FontLight,
			MaxText = 13,
			Parent = row,
		})
		Ui.label((tonumber(match.total) or 0) .. " pts", {
			Size = UDim2.new(0.36, -8, 1, -8),
			Position = UDim2.new(0.64, 0, 0, 4),
			TextXAlignment = Enum.TextXAlignment.Right,
			MaxText = 20,
			Parent = row,
		})
	end
end

-- Menu principal -------------------------------------------------------------------

local TABS = {
	{ id = "play", name = "Jouer" },
	{ id = "ranked", name = "Classé" },
	{ id = "profile", name = "Profil" },
	{ id = "season", name = "Saison" },
	{ id = "shop", name = "Boutique" },
	{ id = "collection", name = "Collection" },
	{ id = "rules", name = "Règles" },
	{ id = "feedback", name = "Idées & bugs" },
}

local function renderMenu()
	Ui.label("NUAGIO", {
		Size = UDim2.new(0.5, 0, 0.1, 0),
		Position = UDim2.fromScale(0.25, 0.03),
		TextStrokeTransparency = 0.5,
		MaxText = 80,
		Parent = root,
	})
	Ui.label("Récolte les cristaux des îles flottantes. Le plus petit score gagne !", {
		Size = UDim2.new(0.8, 0, 0.04, 0),
		Position = UDim2.fromScale(0.1, 0.13),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 22,
		Parent = root,
	})

	-- Badge de rang en haut à droite
	local tier = myTier()
	local chip = panel({ Size = UDim2.fromOffset(220, 50), Position = UDim2.new(1, -236, 0, 16), Parent = root })
	Ui.label(player.DisplayName, { Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 4), MaxText = 18, Parent = chip })
	Ui.label(tier.name .. "  |  " .. (if profile then profile.points else 0) .. " pts", {
		Size = UDim2.new(1, -16, 0, 18),
		Position = UDim2.fromOffset(8, 26),
		TextColor3 = tier.color,
		MaxText = 16,
		Parent = chip,
	})

	-- Réglages du son, sous le badge
	local soundRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 34), Position = UDim2.new(1, -236, 0, 72), Parent = root })
	Ui.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right).Parent = soundRow
	Ui.button(if Sfx.effectsOn() then "Sons : oui" else "Sons : non", if Sfx.effectsOn() then C.PanelLight else C.Panel, function()
		sendLobby("settings", { sfx = not Sfx.effectsOn() })
		Sfx.setEnabled(not Sfx.effectsOn(), Sfx.musicOn())
		render()
	end, { Size = UDim2.fromOffset(104, 34), LayoutOrder = 1, Parent = soundRow })
	Ui.button(if Sfx.musicOn() then "Musique : oui" else "Musique : non", if Sfx.musicOn() then C.PanelLight else C.Panel, function()
		sendLobby("settings", { music = not Sfx.musicOn() })
		Sfx.setEnabled(Sfx.effectsOn(), not Sfx.musicOn())
		render()
	end, { Size = UDim2.fromOffset(110, 34), LayoutOrder = 2, Parent = soundRow })

	-- Tutoriel, en haut à gauche
	Ui.button("Tutoriel", C.Good, function()
		sendLobby("tutorial")
	end, { Size = UDim2.fromOffset(160, 50), Position = UDim2.fromOffset(16, 16), TextColor3 = Color3.fromRGB(20, 50, 30), Parent = root })

	local bar = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.84, 0, 0, 48), Position = UDim2.fromScale(0.08, 0.19), Parent = root })
	Ui.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left).Parent = bar
	local function selectTab(id: string)
		tab = id
		if id == "ranked" then
			sendLobby("leaderboard")
		elseif id == "feedback" and player:GetAttribute("NuagioAdmin") then
			sendLobby("feedbackList")
		end
		render()
	end
	local currentIndex = 1
	for i, t in TABS do
		if t.id == tab then
			currentIndex = i
		end
	end
	padAction(Enum.KeyCode.ButtonL1, "Onglet précédent", function()
		Sfx.play("click")
		selectTab(TABS[(currentIndex - 2) % #TABS + 1].id)
	end)
	padAction(Enum.KeyCode.ButtonR1, "Onglet suivant", function()
		Sfx.play("click")
		selectTab(TABS[currentIndex % #TABS + 1].id)
	end)
	for i, t in TABS do
		local selected = tab == t.id
		Ui.button(t.name, if selected then C.Accent else C.Panel, function()
			selectTab(t.id)
		end, {
			Nav = "tab",
			Size = UDim2.new(1 / #TABS, -10 * (#TABS - 1) / #TABS, 0, 46),
			LayoutOrder = i,
			TextColor3 = if selected then Color3.fromRGB(60, 40, 0) else C.Text,
			Parent = bar,
		})
	end

	local area = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(0.84, 0.68), Position = UDim2.fromScale(0.08, 0.28), Parent = root })
	if tab == "ranked" then
		renderRanked(area)
	elseif tab == "rules" then
		renderRules(area)
	elseif tab == "collection" then
		renderCollection(area)
	elseif tab == "feedback" then
		renderFeedback(area)
	elseif tab == "shop" then
		renderShop(area)
	elseif tab == "season" then
		renderSeason(area)
	elseif tab == "profile" then
		renderProfile(area)
	else
		renderPlay(area)
	end
end

-- Écran : salon d'attente ------------------------------------------------------

local function promptFriendInvite(room: any)
	task.spawn(function()
		local ok, canSend = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if not ok or not canSend then
			toast("Invitations indisponibles ici : publie le jeu puis teste depuis Roblox. Donne le code " .. tostring(room.code) .. " à tes amis !")
			return
		end
		local options = Instance.new("ExperienceInviteOptions")
		options.PromptMessage = "Invite tes amis à ta table Nuagio !"
		options.LaunchData = HttpService:JSONEncode({ code = room.code, job = game.JobId })
		local okPrompt, err = pcall(function()
			SocialService:PromptGameInvite(player, options)
		end)
		if not okPrompt then
			warn("[Nuagio] Invitation impossible :", err)
		end
	end)
end

local function renderRoom(room: any)
	local box = panel({
		Size = UDim2.fromScale(if room.ranked then 0.6 else 0.86, 0.84),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = root,
	})
	Ui.padding(20).Parent = box
	local mainWidth = if room.ranked then 1 else 0.64
	local main = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(mainWidth, 1), Parent = box })
	Ui.label(room.name, { Size = UDim2.new(1, 0, 0, 40), TextColor3 = C.Accent, Parent = main })

	local info = Ui.label("", {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 44),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 18,
		Parent = main,
	})
	local isHost = room.hostId == player.UserId and not room.quick and not room.ranked
	if room.ranked then
		if room.countdownEnd then
			timerLabel(info, "Départ dans %d s", room.countdownEnd)
		else
			info.Text = "File classée : en attente d'un autre joueur..."
		end
	elseif room.quick and room.countdownEnd then
		timerLabel(info, "Départ dans %d s (les places vides seront prises par des bots)", room.countdownEnd)
	elseif isHost then
		info.Text = "Tu es l'hôte : invite des amis ou ajoute des bots, puis lance la partie."
	else
		info.Text = "En attente du lancement par l'hôte..."
	end

	if not room.ranked and room.code then
		local roomMode = Modes.get(room.mode)
		if isHost then
			local index = table.find(Modes.LIST, roomMode) or 1
			Ui.button("Mode : " .. roomMode.name .. "  (changer)", C.PanelLight, function()
				sendLobby("setMode", { mode = Modes.LIST[index % #Modes.LIST + 1].id })
			end, { Size = UDim2.new(0.5, 0, 0, 30), Position = UDim2.new(0.5, 0, 0, 72), Nav = "roomMode", Parent = main })
		else
			Ui.label("Mode : " .. roomMode.name, {
				Size = UDim2.new(0.5, 0, 0, 28),
				Position = UDim2.new(0.5, 0, 0, 72),
				TextColor3 = C.Accent,
				MaxText = 20,
				Parent = main,
			})
		end
		Ui.label("Code de la table : " .. room.code .. (if room.private then "   (privée)" else "   (publique)"), {
			Size = UDim2.new(0.5, -8, 0, 28),
			Position = UDim2.fromOffset(0, 72),
			TextColor3 = C.Text,
			MaxText = 22,
			Parent = main,
		})
	end

	local seats = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -180), Position = UDim2.fromOffset(0, 110), Parent = main })
	Ui.new("UIGridLayout", {
		CellSize = UDim2.new(0.48, 0, 0, 46),
		CellPadding = UDim2.fromOffset(10, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = seats,
	})
	for i = 1, room.maxPlayers do
		local seat = room.seats[i]
		local text = "Place libre"
		local color = C.PanelLight
		if seat then
			text = (if seat.isBot then "[Bot] " else "") .. seat.name
			if seat.rank then
				text ..= "  [" .. seat.rank .. "]"
			end
			if seat.id == room.hostId and not room.quick and not room.ranked then
				text ..= "  (hôte)"
			end
			color = if seat.isBot then C.ButtonAlt else C.Button
		end
		local cell = panel({ BackgroundColor3 = color, LayoutOrder = i, Parent = seats })
		Ui.label(text, {
			Size = UDim2.new(1, -20, 1, -14),
			Position = UDim2.fromOffset(10, 7),
			TextColor3 = if seat then C.Text else C.TextDim,
			MaxText = 20,
			Parent = cell,
		})
	end

	local buttons = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), Position = UDim2.new(0, 0, 1, -56), Parent = main })
	Ui.list(Enum.FillDirection.Horizontal, 10).Parent = buttons
	if isHost then
		Ui.button("+ Bot", C.ButtonAlt, function()
			sendLobby("addBot")
		end, { Size = UDim2.fromOffset(90, 48), LayoutOrder = 1, Parent = buttons })
		Ui.button("- Bot", C.ButtonAlt, function()
			sendLobby("removeBot")
		end, { Size = UDim2.fromOffset(90, 48), LayoutOrder = 2, Parent = buttons })
		Ui.button(if room.private then "Rendre publique" else "Rendre privée", C.PanelLight, function()
			sendLobby("setPrivate", { private = not room.private })
		end, { Size = UDim2.fromOffset(170, 48), LayoutOrder = 3, Parent = buttons })
		Ui.button("Lancer", C.Good, function()
			sendLobby("start")
		end, { Size = UDim2.fromOffset(120, 48), LayoutOrder = 4, TextColor3 = Color3.fromRGB(20, 50, 30), Parent = buttons })
	end
	Ui.button("Quitter", C.Bad, function()
		view = nil
		sendLobby("leave")
	end, { Size = UDim2.fromOffset(110, 48), LayoutOrder = 5, Parent = buttons })

	if room.ranked then
		return
	end

	-- Colonne d'invitations
	local side = panel({ BackgroundColor3 = C.PanelLight, Size = UDim2.new(0.34, 0, 1, 0), Position = UDim2.fromScale(0.66, 0), Parent = box })
	Ui.padding(12).Parent = side
	Ui.label("Inviter", { Size = UDim2.new(1, 0, 0, 30), TextColor3 = C.Accent, Parent = side })
	Ui.button("Inviter des amis Roblox", C.Good, function()
		promptFriendInvite(room)
	end, { Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 36), TextColor3 = Color3.fromRGB(20, 50, 30), Parent = side })
	Ui.label("Joueurs sur ce serveur :", {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 92),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 16,
		Parent = side,
	})
	local scroll = Ui.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -122),
		Position = UDim2.fromOffset(0, 120),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = side,
	})
	Ui.scrollList(6).Parent = scroll
	local seated = {}
	for _, seat in room.seats do
		seated[seat.id] = true
	end
	local shown = 0
	for i, other in lobby.players or {} do
		if other.id ~= player.UserId and not seated[other.id] then
			shown += 1
			local row = panel({ BackgroundColor3 = C.Panel, Size = UDim2.new(1, -8, 0, 40), LayoutOrder = i, Parent = scroll })
			Ui.label(other.name, { Size = UDim2.new(0.58, 0, 1, -10), Position = UDim2.fromOffset(8, 5), TextXAlignment = Enum.TextXAlignment.Left, MaxText = 16, Parent = row })
			Ui.button("Inviter", C.Button, function()
				sendLobby("invitePlayer", { userId = other.id })
			end, { Size = UDim2.new(0.38, 0, 1, -10), Position = UDim2.new(0.6, 0, 0, 5), Parent = row })
		end
	end
	if shown == 0 then
		Ui.label("Personne d'autre pour l'instant.", { Size = UDim2.new(1, 0, 0, 24), TextColor3 = C.TextDim, Font = Ui.FontLight, MaxText = 15, Parent = scroll })
	end
end

-- Invitation reçue d'un joueur du serveur.
local function showInvite(data: any)
	local old = gui:FindFirstChild("InvitePopup")
	if old then
		old:Destroy()
	end
	local popup = panel({
		Name = "InvitePopup",
		Size = UDim2.fromOffset(420, 130),
		Position = UDim2.new(0.5, 0, 0, -140),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = 55,
		BackgroundTransparency = 0.05,
		Parent = gui,
	})
	Ui.stroke(C.Accent, 2).Parent = popup
	Ui.padding(12).Parent = popup
	Ui.label(tostring(data.fromName) .. " t'invite à sa table « " .. tostring(data.roomName) .. " »", {
		Size = UDim2.new(1, 0, 0, 50),
		TextWrapped = true,
		ZIndex = 56,
		MaxText = 20,
		Parent = popup,
	})
	Ui.button("Rejoindre", C.Good, function()
		view = nil
		sendLobby("joinCode", { code = data.code })
		popup:Destroy()
	end, { Size = UDim2.new(0.48, 0, 0, 44), Position = UDim2.new(0, 0, 1, -44), ZIndex = 56, TextColor3 = Color3.fromRGB(20, 50, 30), Parent = popup })
	Ui.button("Ignorer", C.PanelLight, function()
		popup:Destroy()
	end, { Size = UDim2.new(0.48, 0, 0, 44), Position = UDim2.new(0.52, 0, 1, -44), ZIndex = 56, Parent = popup })
	TweenService:Create(popup, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 20) }):Play()
	-- À la manette, on ne vole pas la sélection pendant une partie.
	if view == nil then
		Gamepad.focus(popup)
	end
	task.delay(20, function()
		if popup.Parent then
			popup:Destroy()
		end
	end)
end

-- Écran : partie ---------------------------------------------------------------

local function findMe(v: any): any
	for _, p in v.players do
		if p.id == player.UserId then
			return p
		end
	end
	return nil
end

local function hiddenCount(p: any): number
	local n = 0
	for _, slot in p.grid do
		if not slot.up and not slot.gone then
			n += 1
		end
	end
	return n
end

local function playerById(v: any, id: number?): any
	for _, p in v.players do
		if p.id == id then
			return p
		end
	end
	return nil
end

local function nameOf(v: any, id: number?): string
	local p = playerById(v, id)
	return if p then p.name else "?"
end

-- Grille de 4x3 cartes. `onSlot(i)` est appelé quand on clique une carte.
local function grid(parent: Instance, p: any, cardWidth: number, selectable: ((number, any) -> boolean)?, onSlot: ((number) -> ())?)
	local cardHeight = cardWidth / 0.72
	local frame = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(cardWidth * curCols + 6 * (curCols - 1), cardHeight * curRows + 6 * (curRows - 1)),
		Parent = parent,
	})
	Ui.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cardWidth, cardHeight),
		CellPadding = UDim2.fromOffset(6, 6),
		FillDirectionMaxCells = curCols,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})
	refs.slots[p.id] = {}
	for i, slot in p.grid do
		-- Chaque carte est dans une case : on peut la cacher sans décaler la grille.
		local cell = Ui.new("Frame", { BackgroundTransparency = 1, LayoutOrder = i, Parent = frame })
		local clickable = selectable ~= nil and selectable(i, slot)
		local card = CardView.create(slot, {
			Size = UDim2.fromScale(1, 1),
			Parent = cell,
		}, if clickable and onSlot then function()
			onSlot(i)
		end else nil, { back = p.back })
		if clickable then
			CardView.highlight(card)
		end
		card:SetAttribute("Nav", (if p.id == player.UserId then "slot" else "opp" .. p.id .. "_") .. i)
		if stealPick and stealPick.target == p.id and stealPick.slot == i then
			CardView.highlight(card, Color3.fromRGB(90, 220, 200))
		end
		refs.slots[p.id][i] = card
	end
	return frame
end

local function scoreboard(v: any)
	local overlay = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		ZIndex = 10,
		Parent = root,
	})
	Gamepad.focus(overlay)
	local box = panel({
		Size = UDim2.fromScale(0.55, 0.75),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 11,
		Parent = overlay,
	})
	Ui.padding(20).Parent = box
	local isEnd = v.phase == "gameEnd"
	local titleText = "Fin de la manche " .. v.round
	if isEnd then
		local names = {}
		for _, id in v.winners or {} do
			table.insert(names, nameOf(v, id))
		end
		titleText = "Victoire : " .. table.concat(names, ", ") .. " !"
	end
	Ui.label(titleText, { Size = UDim2.new(1, 0, 0, 44), TextColor3 = C.Accent, ZIndex = 12, Parent = box })

	local list = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -130),
		Position = UDim2.fromOffset(0, 54),
		ZIndex = 12,
		Parent = box,
	})
	Ui.list(Enum.FillDirection.Vertical, 6).Parent = list
	local sorted = table.clone(v.players)
	table.sort(sorted, function(a: any, b: any)
		return a.total < b.total
	end)
	for rank, p: any in sorted do
		local row = panel({
			BackgroundColor3 = if p.id == player.UserId then C.Button else C.PanelLight,
			Size = UDim2.new(1, 0, 0, 40),
			LayoutOrder = rank,
			ZIndex = 12,
			Parent = list,
		})
		local manche = if p.roundScore ~= nil then p.roundScore else 0
		local flag = if p.id == v.finisherId then "  (a terminé)" else ""
		Ui.label(rank .. ". " .. p.name .. flag, {
			Size = UDim2.new(0.6, 0, 1, -10),
			Position = UDim2.fromOffset(12, 5),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 13,
			MaxText = 20,
			Parent = row,
		})
		Ui.label((if manche > 0 then "+" else "") .. manche .. "   =  " .. p.total, {
			Size = UDim2.new(0.35, 0, 1, -10),
			Position = UDim2.new(0.62, 0, 0, 5),
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 13,
			MaxText = 20,
			Parent = row,
		})
	end

	if isEnd then
		Ui.button("Continuer", C.Good, function()
			view = nil
			render()
		end, {
			Position = UDim2.new(0.5, 0, 1, -56),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 12,
			TextColor3 = Color3.fromRGB(20, 50, 30),
			Parent = box,
		})
	else
		local nextLabel = Ui.label("", {
			Size = UDim2.new(1, 0, 0, 30),
			Position = UDim2.new(0, 0, 1, -40),
			TextColor3 = C.TextDim,
			ZIndex = 12,
			MaxText = 20,
			Parent = box,
		})
		timerLabel(nextLabel, "Manche suivante dans %d s")
	end
end

local function statusText(v: any, me: any): string
	if v.phase == "reveal" then
		if me and me.revealsLeft > 0 then
			return "Retourne " .. me.revealsLeft .. " carte(s) de ta grille."
		end
		return "Les autres joueurs retournent leurs cartes..."
	elseif v.phase == "turn" then
		local mine = v.currentId == player.UserId
		local prefix = if v.finisherId then "Dernier tour ! " else ""
		if not mine then
			return prefix .. "Au tour de " .. nameOf(v, v.currentId) .. "."
		end
		if v.drawn == nil then
			return prefix .. "À toi ! Pioche une carte ou prends celle de la défausse."
		elseif v.drawnFrom == "discard" then
			return prefix .. "Choisis la carte de ta grille à remplacer."
		elseif discardMode then
			return prefix .. "Choisis une carte cachée à retourner."
		elseif v.drawn == Config.BOMB then
			return prefix .. "BOMBE ! Choisis une carte d'un adversaire : elle deviendra un 12."
		elseif v.drawn == Config.STEAL then
			if stealPick then
				return prefix .. "Choisis la carte de ta grille à donner en échange."
			end
			return prefix .. "VOLEUR ! Choisis une carte visible d'un adversaire à voler."
		end
		return prefix .. "Remplace une de tes cartes, ou défausse la carte piochée."
	end
	return ""
end

local function displayName(p: any): string
	if p.away then
		return p.name .. " (déconnecté)"
	end
	if p.rank and not p.isBot then
		return p.name .. " [" .. p.rank .. "]"
	end
	return p.name
end

-- Guide du tutoriel ----------------------------------------------------------------

local function coachText(v: any, me: any): string
	if coachNote and os.clock() < coachNote.untilTime then
		return coachNote.text
	end
	if not me then
		return ""
	end
	if v.phase == "reveal" then
		if me.revealsLeft > 0 then
			return "Bienvenue ! Tes 12 cristaux sont cachés sous les nuages. Clique sur " .. me.revealsLeft .. " carte(s) de ta grille pour les retourner."
		end
		return "Parfait ! Le guide retourne aussi ses cartes..."
	elseif v.phase == "turn" then
		if v.currentId ~= player.UserId then
			return "C'est au tour du guide. Regarde ce qu'il fait : il pioche, puis il pose ou défausse une carte."
		end
		if v.drawn == nil then
			local top = v.discardTop
			if top ~= nil and (top == Config.PRISM or top <= 2) then
				return "La défausse montre un " .. (if top == Config.PRISM then "Prisme (0)" else tostring(top)) .. " : c'est une très bonne carte ! Clique sur la DÉFAUSSE pour la prendre."
			end
			return "La défausse montre une carte forte. Clique plutôt sur la PIOCHE pour tirer une carte mystère."
		end
		if v.drawnFrom == "discard" then
			return "Clique sur une de tes cartes pour la remplacer. Vise une carte cachée ou un gros chiffre visible."
		end
		if discardMode then
			return "Choisis une carte cachée à retourner (elle est entourée en doré)."
		end
		if v.drawn == Config.PRISM or v.drawn <= 4 then
			return "Bonne pioche ! Remplace une carte cachée ou une carte qui vaut plus. Astuce : 3 cartes pareilles dans une colonne disparaissent !"
		end
		return "Carte forte... Clique sur DÉFAUSSER, puis retourne une de tes cartes cachées."
	elseif v.phase == "roundEnd" or v.phase == "gameEnd" then
		return "Fin du tutoriel ! Toutes les cartes sont révélées : le plus petit total gagne. Tu es prêt pour une vraie partie !"
	end
	return ""
end

local function renderCoach(v: any, me: any)
	local text = coachText(v, me)
	if text == "" then
		return
	end
	local box = panel({
		Size = UDim2.new(0.25, 0, 0.2, 0),
		Position = UDim2.new(0, 10, 0.3, 66),
		BackgroundColor3 = Color3.fromRGB(255, 248, 225),
		BackgroundTransparency = 0,
		ZIndex = 5,
		Parent = root,
	})
	Ui.stroke(C.Accent, 3).Parent = box
	Ui.padding(10).Parent = box
	Ui.label("Guide", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(190, 120, 0), ZIndex = 6, MaxText = 18, Parent = box })
	Ui.label(text, {
		Size = UDim2.new(1, 0, 1, -24),
		Position = UDim2.fromOffset(0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = Color3.fromRGB(40, 40, 70),
		Font = Ui.Font,
		ZIndex = 6,
		MaxText = 18,
		Parent = box,
	})
	local scale = Ui.new("UIScale", { Scale = 1, Parent = box })
	TweenService:Create(scale, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.03 }):Play()
end

local function renderGame(v: any)
	local me = findMe(v)
	local myTurn = v.phase == "turn" and v.currentId == player.UserId
	if not myTurn or v.drawnFrom ~= "deck" then
		discardMode = false
	end
	curCols = v.columns or Config.COLUMNS
	curRows = v.rows or Config.ROWS
	-- Carte spéciale en main (mode Stealer & Bomber).
	local special = if myTurn and Modes.isSpecial(v.drawn) then v.drawn else nil
	if special ~= Config.STEAL or discardMode then
		stealPick = nil
	end
	local currentPlayer = playerById(v, v.currentId)
	local currentBack = if currentPlayer then currentPlayer.back else nil

	-- Barre du haut
	local top = panel({ Size = UDim2.new(1, -20, 0, 46), Position = UDim2.fromOffset(10, 10), Parent = root })
	local mode = Modes.get(v.mode)
	local roundText = if v.maxRounds == 1 then "Manche unique" else "Manche " .. v.round .. (if v.maxRounds then "/" .. v.maxRounds else "") .. "  |  Limite " .. v.scoreLimit .. " pts"
	Ui.label((if not v.tutorial then mode.name .. "  |  " else "") .. roundText, {
		Size = UDim2.new(0.24, 0, 1, -12),
		Position = UDim2.fromOffset(14, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxText = 20,
		Parent = top,
	})
	Ui.label(statusText(v, me), {
		Size = UDim2.new(0.5, 0, 1, -12),
		Position = UDim2.new(0.26, 0, 0, 6),
		TextColor3 = if myTurn or (me and v.phase == "reveal" and me.revealsLeft > 0) then C.Accent else C.Text,
		MaxText = 22,
		Parent = top,
	})
	Ui.button("Quitter", C.Bad, function()
		view = nil
		sendLobby("leave")
	end, { Size = UDim2.new(0, 100, 1, -10), Position = UDim2.new(0.78, 0, 0, 5), Parent = top })
	local timer = Ui.label("", {
		Size = UDim2.new(0.12, -14, 1, -12),
		Position = UDim2.new(0.88, 0, 0, 6),
		TextXAlignment = Enum.TextXAlignment.Right,
		MaxText = 22,
		Parent = top,
	})
	timerLabel(timer, "%d s", nil, true)

	-- Adversaires
	local others = {}
	for _, p in v.players do
		if p.id ~= player.UserId then
			table.insert(others, p)
		end
	end
	local oppArea = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -20, 0.3, 0), Position = UDim2.new(0, 10, 0, 64), Parent = root })
	Ui.list(Enum.FillDirection.Horizontal, 8).Parent = oppArea
	local viewport = canvasSize()
	local oppWidth = math.min(220, (viewport.X - 40) / math.max(1, #others) - 8)
	local miniCard = math.clamp((oppWidth - 30) / curCols, 14, 34)
	miniCard = math.min(miniCard, (viewport.Y * 0.3 - 60) / curRows * 0.72 - 4)
	local oppDefaultGiven = false
	for i, p in others do
		local isCurrent = v.phase == "turn" and p.id == v.currentId
		local box = panel({
			Size = UDim2.new(0, oppWidth, 1, 0),
			BackgroundColor3 = if isCurrent then C.PanelLight else C.Panel,
			LayoutOrder = i,
			Parent = oppArea,
		})
		themed(box, p.theme)
		panelRefs[p.id] = box
		if isCurrent then
			Ui.stroke(C.Accent, 3).Parent = box
		end
		Ui.label(displayName(p), { Size = UDim2.new(1, -10, 0, 20), Position = UDim2.fromOffset(5, 4), MaxText = 16, Parent = box })
		Ui.label("Total " .. p.total .. "  |  Visible " .. p.visible, {
			Size = UDim2.new(1, -10, 0, 16),
			Position = UDim2.fromOffset(5, 24),
			TextColor3 = C.TextDim,
			Font = Ui.FontLight,
			MaxText = 13,
			Parent = box,
		})
		-- Bombe : n'importe quelle carte adverse. Voleur : une carte adverse visible.
		local oppSelectable: ((number, any) -> boolean)? = nil
		local oppClick: ((number) -> ())? = nil
		if special and not discardMode then
			oppSelectable = function(_i: number, slot: any): boolean
				if slot.gone then
					return false
				end
				return special == Config.BOMB or slot.up
			end
			oppClick = function(i: number)
				if special == Config.BOMB then
					sendSpecial(p.id, i)
				else
					stealPick = { target = p.id, slot = i }
					render()
				end
			end
		end
		local g = grid(box, p, miniCard, oppSelectable, oppClick)
		if oppSelectable and not stealPick then
			for i, slot in p.grid do
				if oppSelectable(i, slot) then
					local card = refs.slots[p.id] and refs.slots[p.id][i]
					if card and not oppDefaultGiven then
						card:SetAttribute("NavDefault", true)
						oppDefaultGiven = true
					end
					break
				end
			end
		end
		g.Position = UDim2.new(0.5, 0, 0, 44)
		g.AnchorPoint = Vector2.new(0.5, 0)
	end

	-- Centre : pioche, défausse, carte en main
	local center = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0.17, 0), Position = UDim2.new(0, 0, 0.3, 72), Parent = root })
	Ui.list(Enum.FillDirection.Horizontal, 24).Parent = center
	local canDraw = myTurn and v.drawn == nil

	local function pile(label: string, data: any, order: number, clickable: boolean, onClick: () -> ()): GuiObject
		local holder = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 110, 1, 0), LayoutOrder = order, Parent = center })
		local card = CardView.create(data, {
			Size = UDim2.new(1, 0, 1, -22),
			Position = UDim2.fromScale(0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0),
			Parent = holder,
		}, if clickable then onClick else nil, { back = currentBack })
		if clickable then
			CardView.highlight(card)
		end
		Ui.label(label, { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 1, -20), TextColor3 = C.TextDim, MaxText = 16, Parent = holder })
		return card
	end

	refs.deck = pile("Pioche (" .. v.deckCount .. ")", { up = false, gone = false }, 1, canDraw, function()
		sendGame("drawDeck")
	end)
	refs.discard = pile("Défausse", if v.discardTop ~= nil then { up = true, gone = false, card = v.discardTop } else nil, 2, canDraw and v.discardTop ~= nil, function()
		sendGame("takeDiscard")
	end)
	local deckCard = refs.deck :: GuiObject
	deckCard:SetAttribute("Nav", "deck");
	(refs.discard :: GuiObject):SetAttribute("Nav", "discard")
	if canDraw then
		deckCard:SetAttribute("NavDefault", true)
		padAction(Enum.KeyCode.ButtonX, "Piocher", function()
			Sfx.play("click")
			sendGame("drawDeck")
		end)
		if v.discardTop ~= nil then
			padAction(Enum.KeyCode.ButtonY, "Prendre la défausse", function()
				Sfx.play("click")
				sendGame("takeDiscard")
			end)
		end
	end

	-- Emplacement de la carte piochée (toujours présent pour garder la mise en page stable).
	local holder = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 260, 1, 0), LayoutOrder = 3, Parent = center })
	if v.drawn ~= nil then
		local card = CardView.create({ up = true, gone = false, card = v.drawn }, { Size = UDim2.new(0, 90, 1, -22), Parent = holder })
		CardView.highlight(card, C.Good)
		refs.drawn = card
		local whose = if myTurn then "Ta carte" else "Carte de " .. nameOf(v, v.currentId)
		Ui.label(whose, { Size = UDim2.new(0, 90, 0, 20), Position = UDim2.new(0, 0, 1, -20), TextColor3 = C.TextDim, MaxText = 16, Parent = holder })
		if myTurn and v.drawnFrom == "deck" and me then
			local function toggleDiscard()
				if hiddenCount(me) == 0 then
					sendGame("discardAndReveal", nil)
					return
				end
				discardMode = not discardMode
				render()
			end
			local discardLabel = if discardMode then "Annuler" elseif special then "Ne pas l'utiliser" else "Défausser"
			Ui.button(discardLabel, if discardMode then C.PanelLight else C.Bad, toggleDiscard, {
				Size = UDim2.new(0, 150, 0, 46),
				Position = UDim2.new(0, 104, 0.5, -34),
				Nav = "discardToggle",
				Parent = holder,
			})
			padAction(Enum.KeyCode.ButtonB, discardLabel, function()
				Sfx.play("click")
				toggleDiscard()
			end)
		end
	else
		-- Repère invisible : c'est ici qu'atterrit la prochaine carte piochée.
		refs.drawn = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 90, 1, -22), Parent = holder }, {
			Ui.new("UIAspectRatioConstraint", { AspectRatio = 0.72 }),
		})
	end

	-- Ma grille
	if me then
		-- À la manette, on laisse la place à la barre d'aide en bas.
		local padSpace = if Gamepad.isActive() then 34 else 0
		local bottom = panel({
			Size = UDim2.new(0.9, 0, 0.5, -96 - padSpace),
			Position = UDim2.new(0.5, 0, 1, -10 - padSpace),
			AnchorPoint = Vector2.new(0.5, 1),
			BackgroundColor3 = if myTurn then C.PanelLight else C.Panel,
			Parent = root,
		})
		themed(bottom, me.theme)
		panelRefs[me.id] = bottom
		if myTurn then
			Ui.stroke(C.Accent, 3).Parent = bottom
		end
		-- Émotes gratuites
		local emotes = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.5, -10, 0, 30), Position = UDim2.new(0.5, 0, 0, 4), Parent = bottom })
		Ui.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right).Parent = emotes
		local function toggleChat()
			chatOpen = not chatOpen
			render()
		end
		Ui.button(if chatOpen then "Fermer" else "Chat", if chatOpen then C.Accent else C.ButtonAlt, toggleChat, {
			Size = UDim2.new(0, 70, 1, 0),
			LayoutOrder = 0,
			Nav = "chatToggle",
			TextColor3 = if chatOpen then Color3.fromRGB(60, 40, 0) else C.Text,
			Parent = emotes,
		})
		padAction(Enum.KeyCode.ButtonL1, if chatOpen then "Fermer le chat" else "Chat rapide", function()
			Sfx.play("click")
			toggleChat()
		end)
		if chatOpen then
			-- Phrases toutes faites, au-dessus de ma grille.
			local chatPanel = panel({
				Size = UDim2.fromOffset(560, 168),
				Position = UDim2.new(1, -10, 0, -8),
				AnchorPoint = Vector2.new(1, 1),
				BackgroundTransparency = 0.02,
				ZIndex = 30,
				Parent = bottom,
			})
			Ui.stroke(C.Accent, 2).Parent = chatPanel
			Ui.padding(8).Parent = chatPanel
			Ui.new("UIGridLayout", {
				CellSize = UDim2.new(1 / 3, -6, 0.25, -6),
				CellPadding = UDim2.fromOffset(6, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = chatPanel,
			})
			for index, phrase in Cosmetics.QUICK_CHAT do
				Ui.button(phrase, C.PanelLight, function()
					chatOpen = false
					sendLobby("emote", { index = index, chat = true })
					render()
				end, { LayoutOrder = index, ZIndex = 31, Parent = chatPanel })
			end
			Gamepad.focus(chatPanel)
		end
		for index, emote in Cosmetics.EMOTES do
			if index > (if isTouch then 4 else 6) then
				break -- moins de boutons sur téléphone, mais plus gros (le reste est dans le chat)
			end
			Ui.button(emote, C.Panel, function()
				sendLobby("emote", { index = index })
			end, { Size = UDim2.new(0, if utf8.len(emote) and (utf8.len(emote) :: number) <= 2 then 34 else 86, 1, 0), LayoutOrder = index, Parent = emotes })
		end
		Ui.label(displayName(me) .. "  |  Total " .. me.total .. "  |  Visible " .. me.visible, {
			Size = UDim2.new(0.5, -20, 0, 26),
			Position = UDim2.fromOffset(10, 6),
			MaxText = 20,
			Parent = bottom,
		})
		local availableH = math.max(120, viewport.Y * 0.5 - 96 - 50 - padSpace)
		local cardW = math.clamp((availableH - 12) / curRows * 0.72, 30, 90)
		cardW = math.min(cardW, (viewport.X * 0.85 - 6 * curCols) / curCols)

		local function selectable(_i: number, slot: any): boolean
			if slot.gone then
				return false
			end
			if v.phase == "reveal" then
				return me.revealsLeft > 0 and not slot.up
			end
			if not myTurn or v.drawn == nil then
				return false
			end
			if discardMode then
				return not slot.up
			end
			if special then
				-- Voleur : après avoir choisi la carte adverse, on choisit la sienne.
				return special == Config.STEAL and stealPick ~= nil
			end
			return true
		end
		local function onSlot(i: number)
			if v.phase == "reveal" then
				sendGame("reveal", i)
			elseif special and stealPick and not discardMode then
				local pick = stealPick :: { target: number, slot: number }
				sendSpecial(pick.target, pick.slot, i)
			elseif discardMode then
				discardMode = false
				sendGame("discardAndReveal", i)
			else
				sendGame("replace", i)
			end
		end
		local g = grid(bottom, me, cardW, selectable, onSlot)
		-- Manette : première carte jouable sélectionnée par défaut.
		for i, slot in me.grid do
			if selectable(i, slot) then
				local card = refs.slots[me.id] and refs.slots[me.id][i]
				if card then
					card:SetAttribute("NavDefault", true)
				end
				break
			end
		end
		g.Position = UDim2.new(0.5, 0, 0, 38)
		g.AnchorPoint = Vector2.new(0.5, 0)
	end

	if v.tutorial then
		renderCoach(v, me)
	end

	if v.phase == "roundEnd" or v.phase == "gameEnd" then
		if delayScoreboard then
			-- On laisse le temps aux cartes de se retourner avant le tableau des scores.
			local gen = renderGen
			task.delay(1.6, function()
				if gen == renderGen and view == v then
					scoreboard(v)
				end
			end)
		else
			scoreboard(v)
		end
	end
end

-- Rendu général ------------------------------------------------------------------

render = function()
	renderGen += 1
	Gamepad.beforeRender()
	padActions = {}
	padHints = {}
	Ui.clear(root)
	table.clear(timerLabels)
	refs = Animator.newRefs()
	table.clear(panelRefs)
	local room = lobby.myRoom
	if view == nil then
		chatOpen = false
	end
	if view ~= nil and (view.phase == "gameEnd" or (room and room.status == "playing")) then
		renderGame(view)
	elseif room then
		renderRoom(room)
	else
		renderMenu()
	end
	Gamepad.afterRender(padActions, padHints)
end

RunService.RenderStepped:Connect(function()
	local nowTime = workspace:GetServerTimeNow()
	for _, label in timerLabels do
		local endTime = label:GetAttribute("EndTime") or (if view then view.deadline else nil)
		if type(endTime) == "number" then
			local left = math.max(0, math.ceil(endTime - nowTime))
			label.Text = string.format(tostring(label:GetAttribute("Format") or "%d"), left)
			if label:GetAttribute("Danger") then
				label.TextColor3 = if left <= 5 then C.Bad else C.Text
			end
		else
			label.Text = ""
		end
	end
end)

-- Grand message animé (colonne, dernier tour, pari).
local function flash(text: string)
	local banner = Ui.label(text, {
		Size = UDim2.new(0.5, 0, 0, 60),
		Position = UDim2.fromScale(0.5, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		TextColor3 = C.Accent,
		TextStrokeTransparency = 0.3,
		ZIndex = 50,
		MaxText = 48,
		Parent = gui,
	})
	local scale = Ui.new("UIScale", { Scale = 0.6, Parent = banner })
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local tween = TweenService:Create(banner, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.38),
	})
	tween:Play()
	tween.Completed:Connect(function()
		banner:Destroy()
	end)
end

-- Réseau ---------------------------------------------------------------------------

remotes.LobbyUpdate.OnClientEvent:Connect(function(data: any)
	lobby = data
	if not data.myRoom and view and view.phase ~= "gameEnd" then
		view = nil
	end
	Animator.cancel()
	render()
end)

remotes.GameUpdate.OnClientEvent:Connect(function(newView: any, events: { any })
	local list = (events or {}) :: { any }
	local prev = view
	local snap = Animator.snapshot(refs)
	view = newView
	delayScoreboard = prev ~= nil and prev.phase == "turn" and (newView.phase == "roundEnd" or newView.phase == "gameEnd")
	render()
	Animator.play(prev, newView, list, refs, snap)
	-- Sons
	for _, e in list do
		if e.kind == "draw" then
			Sfx.play("draw")
		elseif e.kind == "replace" then
			Sfx.play("place")
		elseif e.kind == "discard" then
			Sfx.play("discard")
		elseif e.kind == "reveal" then
			Sfx.play("flip")
		elseif e.kind == "columnCleared" then
			Sfx.play("column")
			if newView.tutorial and e.player == player.UserId then
				coachNote = { text = "Bravo ! 3 cartes identiques dans une colonne : elles disparaissent et ne comptent plus !", untilTime = os.clock() + 5 }
			end
		elseif e.kind == "finisher" then
			Sfx.play("finisher")
			if newView.tutorial then
				coachNote = { text = "Un joueur a retourné toutes ses cartes : chacun joue encore un dernier tour, puis on compte !", untilTime = os.clock() + 5 }
			end
		elseif e.kind == "bomb" then
			Sfx.play("column")
		elseif e.kind == "steal" then
			Sfx.play("place")
		elseif e.kind == "turnStart" and e.player == player.UserId then
			Sfx.play("turn")
		elseif e.kind == "roundEnd" then
			Sfx.play("flip")
		elseif e.kind == "gameEnd" then
			Sfx.play(if table.find(e.winners or {}, player.UserId) then "win" else "lose")
		end
	end
	if coachNote then
		local note = coachNote
		task.delay(5.1, function()
			if coachNote == note and view == newView then
				render()
			end
		end)
	end
	for _, e in list do
		if e.kind == "columnCleared" then
			flash(nameOf(newView, e.player) .. " aligne une colonne !")
		elseif e.kind == "finisher" then
			flash(nameOf(newView, e.player) .. " a tout retourné : dernier tour !")
		elseif e.kind == "bomb" then
			flash("BOMBE ! " .. nameOf(newView, e.player) .. " transforme une carte de " .. nameOf(newView, e.target) .. " en 12")
		elseif e.kind == "steal" then
			flash("VOLEUR ! " .. nameOf(newView, e.player) .. " vole un " .. tostring(if e.card == Config.PRISM then "Prisme" else e.card) .. " à " .. nameOf(newView, e.target))
		elseif e.kind == "finisherResult" then
			if e.success then
				flash("Pari réussi : " .. e.delta .. " pts pour " .. nameOf(newView, e.player))
			else
				flash("Pari raté : +" .. e.delta .. " pts pour " .. nameOf(newView, e.player))
			end
		end
	end
end)

remotes.Notify.OnClientEvent:Connect(function(text: string)
	toast(text)
end)

-- Proposition de tutoriel pour les nouveaux joueurs.
local function showTutorialPrompt()
	local popup = panel({
		Name = "TutorialPopup",
		Size = UDim2.fromOffset(440, 150),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 55,
		BackgroundTransparency = 0.02,
		Parent = gui,
	})
	Ui.stroke(C.Accent, 3).Parent = popup
	Ui.padding(14).Parent = popup
	Ui.label("Première fois sur Nuagio ? Apprends à jouer en 2 minutes avec le guide !", {
		Size = UDim2.new(1, 0, 0, 60),
		TextWrapped = true,
		ZIndex = 56,
		MaxText = 22,
		Parent = popup,
	})
	Ui.button("Lancer le tutoriel", C.Good, function()
		sendLobby("tutorial")
		popup:Destroy()
	end, { Size = UDim2.new(0.56, 0, 0, 48), Position = UDim2.new(0, 0, 1, -48), ZIndex = 56, TextColor3 = Color3.fromRGB(20, 50, 30), Parent = popup })
	Ui.button("Plus tard", C.PanelLight, function()
		popup:Destroy()
	end, { Size = UDim2.new(0.4, 0, 0, 48), Position = UDim2.new(0.6, 0, 1, -48), ZIndex = 56, Parent = popup })
	Gamepad.focus(popup)
end

remotes.Profile.OnClientEvent:Connect(function(data: any, saved: boolean)
	profile = data
	profileSaved = saved
	if data then
		Sfx.setEnabled(data.sfx ~= false, data.music ~= false)
		if not tutorialPrompted and data.tutorialDone == false and (data.games or 0) == 0 then
			tutorialPrompted = true
			-- Pas de proposition si le joueur revient dans une partie en cours.
			task.delay(1.5, function()
				if not lobby.myRoom and view == nil then
					showTutorialPrompt()
				end
			end)
		end
	end
	if not lobby.myRoom and view == nil then
		render()
	end
end)

remotes.Leaderboard.OnClientEvent:Connect(function(data: any)
	leaderboard = data
	if tab == "ranked" and not lobby.myRoom and view == nil then
		render()
	end
end)

remotes.Feedback.OnClientEvent:Connect(function(data: any)
	feedbackList = data
	if tab == "feedback" and not lobby.myRoom and view == nil then
		render()
	end
end)

-- Bulle d'émote au-dessus du panneau du joueur.
remotes.Emote.OnClientEvent:Connect(function(userId: number, index: number, isChat: boolean?)
	local target = panelRefs[userId]
	local emote = if isChat then Cosmetics.QUICK_CHAT[index] else Cosmetics.EMOTES[index]
	Sfx.play("pop")
	if not target or not emote or not target.Parent then
		return
	end
	local origin = gui.AbsolutePosition
	local pos = target.AbsolutePosition - origin
	local bubble = Ui.label(emote, {
		Size = UDim2.fromOffset(if isChat then 260 else 130, 40),
		Position = UDim2.fromOffset(pos.X + target.AbsoluteSize.X / 2, pos.Y + 6),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0,
		TextColor3 = Color3.fromRGB(30, 40, 80),
		ZIndex = 45,
		MaxText = 26,
		Parent = gui,
	})
	Ui.round().Parent = bubble
	Ui.padding(4).Parent = bubble
	local scale = Ui.new("UIScale", { Scale = 0.3, Parent = bubble })
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(if isChat then 3.2 else 2.2, function()
		local fade = TweenService:Create(bubble, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1, Position = bubble.Position - UDim2.fromOffset(0, 20) })
		fade:Play()
		fade.Completed:Connect(function()
			bubble:Destroy()
		end)
	end)
end)

remotes.Invite.OnClientEvent:Connect(function(data: any)
	showInvite(data)
end)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	updateScale()
	Animator.cancel()
	render()
end)

Sfx.setEnabled(true, true)
-- Manette : passer de la souris/tactile à la manette redessine l'écran (barre d'aide).
Gamepad.init(gui, root, function()
	render()
end)
render()
sendLobby("refresh")
