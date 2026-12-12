--!strict
-- Nuagio : interface du joueur (lobby, salon, table de jeu).
-- Le client n'envoie que des demandes : le serveur vérifie tout.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local CardView = require(script.Parent:WaitForChild("CardView"))

local player = Players.LocalPlayer
local remotes = Remotes.get()
local C = Ui.Colors

-- État local ----------------------------------------------------------------

local lobby: any = { rooms = {}, myRoom = nil }
local view: any = nil -- dernière vue de partie reçue
local discardMode = false -- après « Défausser », on choisit une carte à retourner
local createSize = 4
local showRules = false

-- Racine ---------------------------------------------------------------------

local gui = Ui.new("ScreenGui", {
	Name = "NuagioGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})

local root = Ui.new("Frame", {
	Name = "Root",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundTransparency = 0.15,
	Parent = gui,
}, { Ui.gradient(C.SkyTop, C.SkyBottom, 90) })

local toastLabel = Ui.label("", {
	Size = UDim2.new(0.6, 0, 0, 44),
	Position = UDim2.new(0.5, 0, 1, -70),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = C.Panel,
	BackgroundTransparency = 0.1,
	Visible = false,
	ZIndex = 50,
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
	task.delay(3, function()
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

local timerLabels: { TextLabel } = {}

-- Règles -----------------------------------------------------------------------

local RULES_TEXT = table.concat({
	"But : finir avec le MOINS de points possible. La partie s'arrête quand quelqu'un atteint "
		.. Config.SCORE_LIMIT
		.. " points.",
	"",
	"Chaque joueur a 12 cristaux cachés (4 colonnes x 3 lignes) et en retourne 2 au départ.",
	"",
	"À ton tour : pioche une carte dans la pioche OU prends la carte de la défausse.",
	"- Remplace l'une de tes cartes (cachée ou visible) : l'ancienne part à la défausse.",
	"- Ou, si la carte vient de la pioche, défausse-la et retourne une de tes cartes cachées.",
	"",
	"Colonne alignée : 3 cristaux identiques dans une colonne disparaissent (0 point).",
	"PRISME (nouveau) : vaut 0 et compte comme n'importe quelle valeur pour aligner une colonne.",
	"",
	"Quand un joueur a tout retourné, chacun joue un dernier tour, puis on compte.",
	"PARI DU VOYAGEUR (nouveau) : celui qui termine gagne "
		.. Config.FINISHER_BONUS
		.. " points s'il a strictement le plus petit score de la manche, sinon +"
		.. Config.FINISHER_PENALTY
		.. ".",
}, "\n")

local function rulesOverlay()
	local overlay = Ui.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		ZIndex = 20,
		Parent = root,
	})
	local box = panel({
		Size = UDim2.fromScale(0.7, 0.8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 21,
		Parent = overlay,
	})
	Ui.padding(20).Parent = box
	Ui.label("Règles de Nuagio", { Size = UDim2.new(1, 0, 0, 40), ZIndex = 22, TextColor3 = C.Accent, Parent = box })
	Ui.label(RULES_TEXT, {
		Size = UDim2.new(1, 0, 1, -110),
		Position = UDim2.fromOffset(0, 50),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Font = Ui.FontLight,
		ZIndex = 22,
		MaxText = 20,
		Parent = box,
	})
	local close = Ui.button("Fermer", C.Button, nil, {
		Position = UDim2.new(0.5, 0, 1, -50),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = 22,
		Parent = box,
	})
	close.Activated:Connect(function()
		showRules = false
		overlay:Destroy()
	end)
	overlay.Activated:Connect(function()
		showRules = false
		overlay:Destroy()
	end)
end

-- Écran : lobby ----------------------------------------------------------------

local render: () -> ()

local function renderLobby()
	Ui.label("NUAGIO", {
		Size = UDim2.new(1, 0, 0.14, 0),
		Position = UDim2.fromScale(0, 0.05),
		TextColor3 = C.Text,
		TextStrokeTransparency = 0.5,
		MaxText = 96,
		Parent = root,
	})
	Ui.label("Récolte les cristaux des îles flottantes. Le plus petit score gagne !", {
		Size = UDim2.new(0.8, 0, 0.05, 0),
		Position = UDim2.fromScale(0.1, 0.19),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 24,
		Parent = root,
	})

	-- Colonne gauche : actions
	local left = panel({
		Size = UDim2.fromScale(0.36, 0.6),
		Position = UDim2.fromScale(0.08, 0.3),
		Parent = root,
	})
	Ui.padding(18).Parent = left
	Ui.list(Enum.FillDirection.Vertical, 14).Parent = left

	Ui.button("Partie rapide", C.Good, function()
		sendLobby("quick")
	end, { Size = UDim2.new(1, 0, 0, 60), LayoutOrder = 1, TextColor3 = Color3.fromRGB(20, 50, 30), Parent = left })

	Ui.label("Créer une table privée", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 26), TextColor3 = C.TextDim, MaxText = 20, Parent = left })

	local sizeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 3, Parent = left })
	Ui.list(Enum.FillDirection.Horizontal, 10).Parent = sizeRow
	Ui.button("-", C.PanelLight, function()
		createSize = math.max(Config.MIN_PLAYERS, createSize - 1)
		render()
	end, { Size = UDim2.fromOffset(48, 48), LayoutOrder = 1, Parent = sizeRow })
	Ui.label(createSize .. " joueurs", { Size = UDim2.fromOffset(140, 40), LayoutOrder = 2, MaxText = 24, Parent = sizeRow })
	Ui.button("+", C.PanelLight, function()
		createSize = math.min(Config.MAX_PLAYERS, createSize + 1)
		render()
	end, { Size = UDim2.fromOffset(48, 48), LayoutOrder = 3, Parent = sizeRow })

	Ui.button("Créer la table", C.Button, function()
		sendLobby("create", { maxPlayers = createSize })
	end, { Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 4, Parent = left })

	Ui.button("Règles du jeu", C.ButtonAlt, function()
		showRules = true
		rulesOverlay()
	end, { Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 5, Parent = left })

	-- Colonne droite : tables ouvertes
	local right = panel({
		Size = UDim2.fromScale(0.42, 0.6),
		Position = UDim2.fromScale(0.5, 0.3),
		Parent = root,
	})
	Ui.padding(18).Parent = right
	Ui.label("Tables ouvertes", { Size = UDim2.new(1, 0, 0, 32), TextColor3 = C.Accent, Parent = right })
	local scroll = Ui.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -44),
		Position = UDim2.fromOffset(0, 44),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = right,
	})
	Ui.list(Enum.FillDirection.Vertical, 8).Parent = scroll

	local count = 0
	for _, room in lobby.rooms do
		if room.status == "waiting" then
			count += 1
			local row = panel({
				BackgroundColor3 = C.PanelLight,
				Size = UDim2.new(1, -10, 0, 56),
				LayoutOrder = room.id,
				Parent = scroll,
			})
			Ui.label(room.name .. "  (" .. #room.seats .. "/" .. room.maxPlayers .. ")", {
				Size = UDim2.new(0.62, 0, 1, -16),
				Position = UDim2.fromOffset(12, 8),
				TextXAlignment = Enum.TextXAlignment.Left,
				MaxText = 22,
				Parent = row,
			})
			Ui.button("Rejoindre", C.Button, function()
				sendLobby("join", { roomId = room.id })
			end, {
				Size = UDim2.new(0.32, 0, 1, -14),
				Position = UDim2.new(0.66, 0, 0, 7),
				Parent = row,
			})
		end
	end
	if count == 0 then
		Ui.label("Aucune table pour l'instant. Lance une partie rapide !", {
			Size = UDim2.new(1, 0, 0, 30),
			TextColor3 = C.TextDim,
			Font = Ui.FontLight,
			MaxText = 18,
			Parent = scroll,
		})
	end
end

-- Écran : salon d'attente ------------------------------------------------------

local function renderRoom(room: any)
	local box = panel({
		Size = UDim2.fromScale(0.6, 0.8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = root,
	})
	Ui.padding(20).Parent = box
	Ui.label(room.name, { Size = UDim2.new(1, 0, 0, 44), TextColor3 = C.Accent, Parent = box })

	local info = Ui.label("", {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.fromOffset(0, 48),
		TextColor3 = C.TextDim,
		Font = Ui.FontLight,
		MaxText = 20,
		Parent = box,
	})
	if room.quick and room.countdownEnd then
		info:SetAttribute("CountdownEnd", room.countdownEnd)
		table.insert(timerLabels, info)
	elseif room.hostId == player.UserId then
		info.Text = "Tu es l'hôte : ajoute des bots ou attends des amis, puis lance la partie."
	else
		info.Text = "En attente du lancement par l'hôte..."
	end

	local seats = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -170),
		Position = UDim2.fromOffset(0, 86),
		Parent = box,
	})
	Ui.new("UIGridLayout", {
		CellSize = UDim2.new(0.48, 0, 0, 48),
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
			text = (if seat.isBot then "[Bot] " else "") .. seat.name .. (if seat.id == room.hostId then "  (hôte)" else "")
			color = if seat.isBot then C.ButtonAlt else C.Button
		end
		local cell = panel({ BackgroundColor3 = color, LayoutOrder = i, Parent = seats })
		Ui.label(text, {
			Size = UDim2.new(1, -20, 1, -14),
			Position = UDim2.fromOffset(10, 7),
			TextColor3 = if seat then C.Text else C.TextDim,
			MaxText = 22,
			Parent = cell,
		})
	end

	local buttons = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 56),
		Position = UDim2.new(0, 0, 1, -60),
		Parent = box,
	})
	Ui.list(Enum.FillDirection.Horizontal, 12).Parent = buttons
	if room.hostId == player.UserId and not room.quick then
		Ui.button("+ Bot", C.ButtonAlt, function()
			sendLobby("addBot")
		end, { Size = UDim2.fromOffset(120, 50), LayoutOrder = 1, Parent = buttons })
		Ui.button("- Bot", C.ButtonAlt, function()
			sendLobby("removeBot")
		end, { Size = UDim2.fromOffset(120, 50), LayoutOrder = 2, Parent = buttons })
		Ui.button("Lancer la partie", C.Good, function()
			sendLobby("start")
		end, { Size = UDim2.fromOffset(220, 50), LayoutOrder = 3, TextColor3 = Color3.fromRGB(20, 50, 30), Parent = buttons })
	end
	Ui.button("Quitter", C.Bad, function()
		view = nil
		sendLobby("leave")
	end, { Size = UDim2.fromOffset(140, 50), LayoutOrder = 4, Parent = buttons })
end

-- Écran : partie ---------------------------------------------------------------

local function findMe(v: any): (any, number)
	for i, p in v.players do
		if p.id == player.UserId then
			return p, i
		end
	end
	return nil, 0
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

local function nameOf(v: any, id: number?): string
	for _, p in v.players do
		if p.id == id then
			return p.name
		end
	end
	return "?"
end

-- Grille de 4x3 cartes. `onSlot(i)` est appelé quand on clique une carte.
local function grid(parent: Instance, p: any, cardWidth: number, selectable: ((number, any) -> boolean)?, onSlot: ((number) -> ())?)
	local frame = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(cardWidth * Config.COLUMNS + 6 * (Config.COLUMNS - 1), cardWidth / 0.72 * Config.ROWS + 6 * (Config.ROWS - 1)),
		Parent = parent,
	})
	Ui.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cardWidth, cardWidth / 0.72),
		CellPadding = UDim2.fromOffset(6, 6),
		FillDirectionMaxCells = Config.COLUMNS,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})
	for i, slot in p.grid do
		local clickable = selectable ~= nil and selectable(i, slot)
		local card = CardView.create(slot, { LayoutOrder = i, Parent = frame }, if clickable and onSlot then function()
			onSlot(i)
		end else nil)
		if clickable then
			CardView.highlight(card)
		end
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
		local next = Ui.label("", {
			Size = UDim2.new(1, 0, 0, 30),
			Position = UDim2.new(0, 0, 1, -40),
			TextColor3 = C.TextDim,
			ZIndex = 12,
			MaxText = 20,
			Parent = box,
		})
		next:SetAttribute("Prefix", "Manche suivante dans ")
		table.insert(timerLabels, next)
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
		end
		return prefix .. "Remplace une de tes cartes, ou défausse la carte piochée."
	end
	return ""
end

local function renderGame(v: any)
	local me = findMe(v)
	local myTurn = v.phase == "turn" and v.currentId == player.UserId
	if not myTurn or v.drawnFrom ~= "deck" then
		discardMode = false
	end

	-- Barre du haut
	local top = panel({
		Size = UDim2.new(1, -20, 0, 46),
		Position = UDim2.fromOffset(10, 10),
		Parent = root,
	})
	Ui.label("Manche " .. v.round .. "  |  Limite " .. v.scoreLimit .. " pts", {
		Size = UDim2.new(0.3, 0, 1, -12),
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
	end, {
		Size = UDim2.new(0, 100, 1, -10),
		Position = UDim2.new(0.78, 0, 0, 5),
		Parent = top,
	})
	local timer = Ui.label("", {
		Size = UDim2.new(0.12, -14, 1, -12),
		Position = UDim2.new(0.88, 0, 0, 6),
		TextXAlignment = Enum.TextXAlignment.Right,
		MaxText = 22,
		Parent = top,
	})
	table.insert(timerLabels, timer)

	-- Adversaires
	local others = {}
	for _, p in v.players do
		if p.id ~= player.UserId then
			table.insert(others, p)
		end
	end
	local oppArea = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 0.3, 0),
		Position = UDim2.new(0, 10, 0, 64),
		Parent = root,
	})
	Ui.list(Enum.FillDirection.Horizontal, 8).Parent = oppArea
	local viewport = workspace.CurrentCamera.ViewportSize
	local oppWidth = math.min(220, (viewport.X - 40) / math.max(1, #others) - 8)
	local miniCard = math.clamp((oppWidth - 30) / Config.COLUMNS, 14, 34)
	miniCard = math.min(miniCard, (viewport.Y * 0.3 - 60) / Config.ROWS * 0.72 - 4)
	for i, p in others do
		local isCurrent = v.phase == "turn" and p.id == v.currentId
		local box = panel({
			Size = UDim2.new(0, oppWidth, 1, 0),
			BackgroundColor3 = if isCurrent then C.PanelLight else C.Panel,
			LayoutOrder = i,
			Parent = oppArea,
		})
		if isCurrent then
			Ui.stroke(C.Accent, 3).Parent = box
		end
		Ui.label(p.name, { Size = UDim2.new(1, -10, 0, 20), Position = UDim2.fromOffset(5, 4), MaxText = 16, Parent = box })
		Ui.label("Total " .. p.total .. "  |  Visible " .. p.visible, {
			Size = UDim2.new(1, -10, 0, 16),
			Position = UDim2.fromOffset(5, 24),
			TextColor3 = C.TextDim,
			Font = Ui.FontLight,
			MaxText = 13,
			Parent = box,
		})
		local g = grid(box, p, miniCard)
		g.Position = UDim2.new(0.5, 0, 0, 44)
		g.AnchorPoint = Vector2.new(0.5, 0)
	end

	-- Centre : pioche, défausse, carte en main
	local center = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0.17, 0),
		Position = UDim2.new(0, 0, 0.3, 72),
		Parent = root,
	})
	Ui.list(Enum.FillDirection.Horizontal, 24).Parent = center
	local canDraw = myTurn and v.drawn == nil

	local function pile(label: string, data: any, order: number, clickable: boolean, onClick: () -> ())
		local holder = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 110, 1, 0), LayoutOrder = order, Parent = center })
		local card = CardView.create(data, {
			Size = UDim2.new(1, 0, 1, -22),
			Position = UDim2.fromScale(0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0),
			Parent = holder,
		}, if clickable then onClick else nil)
		if clickable then
			CardView.highlight(card)
		end
		Ui.label(label, { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 1, -20), TextColor3 = C.TextDim, MaxText = 16, Parent = holder })
	end

	pile("Pioche (" .. v.deckCount .. ")", { up = false, gone = false }, 1, canDraw, function()
		sendGame("drawDeck")
	end)
	pile("Défausse", if v.discardTop ~= nil then { up = true, gone = false, card = v.discardTop } else nil, 2, canDraw and v.discardTop ~= nil, function()
		sendGame("takeDiscard")
	end)

	if v.drawn ~= nil then
		local holder = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 260, 1, 0), LayoutOrder = 3, Parent = center })
		local card = CardView.create({ up = true, gone = false, card = v.drawn }, {
			Size = UDim2.new(0, 90, 1, -22),
			Parent = holder,
		})
		CardView.highlight(card, C.Good)
		local whose = if myTurn then "Ta carte" else "Carte de " .. nameOf(v, v.currentId)
		Ui.label(whose, { Size = UDim2.new(0, 90, 0, 20), Position = UDim2.new(0, 0, 1, -20), TextColor3 = C.TextDim, MaxText = 16, Parent = holder })
		if myTurn and v.drawnFrom == "deck" and me then
			Ui.button(if discardMode then "Annuler" else "Défausser", if discardMode then C.PanelLight else C.Bad, function()
				if hiddenCount(me) == 0 then
					sendGame("discardAndReveal", nil)
					return
				end
				discardMode = not discardMode
				render()
			end, {
				Size = UDim2.new(0, 150, 0, 46),
				Position = UDim2.new(0, 104, 0.5, -34),
				Parent = holder,
			})
		end
	end

	-- Ma grille
	if me then
		local bottom = panel({
			Size = UDim2.new(0.9, 0, 0.5, -96),
			Position = UDim2.new(0.5, 0, 1, -10),
			AnchorPoint = Vector2.new(0.5, 1),
			BackgroundColor3 = if myTurn then C.PanelLight else C.Panel,
			Parent = root,
		})
		if myTurn then
			Ui.stroke(C.Accent, 3).Parent = bottom
		end
		Ui.label(me.name .. "  |  Total " .. me.total .. "  |  Visible " .. me.visible, {
			Size = UDim2.new(1, -20, 0, 26),
			Position = UDim2.fromOffset(10, 6),
			MaxText = 20,
			Parent = bottom,
		})
		local availableH = math.max(120, viewport.Y * 0.5 - 96 - 50)
		local cardW = math.clamp((availableH - 12) / Config.ROWS * 0.72, 30, 90)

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
			return true
		end
		local function onSlot(i: number)
			if v.phase == "reveal" then
				sendGame("reveal", i)
			elseif discardMode then
				discardMode = false
				sendGame("discardAndReveal", i)
			else
				sendGame("replace", i)
			end
		end
		local g = grid(bottom, me, cardW, selectable, onSlot)
		g.Position = UDim2.new(0.5, 0, 0, 38)
		g.AnchorPoint = Vector2.new(0.5, 0)
	end

	if v.phase == "roundEnd" or v.phase == "gameEnd" then
		scoreboard(v)
	end
end

-- Rendu général ------------------------------------------------------------------

render = function()
	Ui.clear(root)
	table.clear(timerLabels)
	local room = lobby.myRoom
	if view ~= nil and (view.phase == "gameEnd" or (room and room.status == "playing")) then
		renderGame(view)
	elseif room then
		renderRoom(room)
	else
		renderLobby()
	end
	if showRules then
		rulesOverlay()
	end
end

-- Minuteurs : mis à jour chaque image sans tout redessiner.
RunService.RenderStepped:Connect(function()
	local nowTime = workspace:GetServerTimeNow()
	for _, label in timerLabels do
		local countdownEnd = label:GetAttribute("CountdownEnd")
		if countdownEnd then
			local left = math.max(0, math.ceil(countdownEnd - nowTime))
			label.Text = "Départ dans " .. left .. " s (les places vides seront prises par des bots)"
		elseif view and view.deadline then
			local left = math.max(0, math.ceil(view.deadline - nowTime))
			local prefix = tostring(label:GetAttribute("Prefix") or "")
			label.Text = prefix .. left .. " s"
			label.TextColor3 = if left <= 5 and prefix == "" then C.Bad else (if prefix == "" then C.Text else C.TextDim)
		else
			label.Text = ""
		end
	end
end)

-- Petite animation quand une colonne disparaît.
local function flash(text: string)
	local banner = Ui.label(text, {
		Size = UDim2.new(0.5, 0, 0, 60),
		Position = UDim2.fromScale(0.5, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		TextColor3 = C.Accent,
		TextStrokeTransparency = 0.3,
		ZIndex = 30,
		MaxText = 48,
		Parent = gui,
	})
	local tween = TweenService:Create(banner, TweenInfo.new(1.6), { TextTransparency = 1, TextStrokeTransparency = 1, Position = UDim2.fromScale(0.5, 0.38) })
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
	render()
end)

remotes.GameUpdate.OnClientEvent:Connect(function(newView: any, events: { any })
	view = newView
	for _, e in (events or {}) :: { any } do
		if e.kind == "columnCleared" then
			flash(nameOf(newView, e.player) .. " aligne une colonne !")
		elseif e.kind == "finisher" then
			flash(nameOf(newView, e.player) .. " a tout retourné : dernier tour !")
		elseif e.kind == "finisherResult" then
			if e.success then
				flash("Pari réussi : " .. e.delta .. " pts pour " .. nameOf(newView, e.player))
			else
				flash("Pari raté : +" .. e.delta .. " pts pour " .. nameOf(newView, e.player))
			end
		end
	end
	render()
end)

remotes.Notify.OnClientEvent:Connect(function(text: string)
	toast(text)
end)

workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
	render()
end)

render()
sendLobby("refresh")
