--!strict
-- Nuagio : jouer à la manette (Xbox, PlayStation, manette sur PC).
-- - Garde toujours un bouton sélectionné (la croix directionnelle / le stick gauche
--   se déplacent d'un bouton à l'autre, A / Croix valide).
-- - Après chaque rafraîchissement de l'écran, resélectionne le même bouton.
-- - Raccourcis (X, Y, B, LB, RB) définis par l'écran affiché.
-- - Stick droit : fait défiler les listes.
-- - Barre d'aide en bas de l'écran avec les icônes de la manette du joueur.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent:WaitForChild("Ui"))

local Gamepad = {}

export type Hint = { key: Enum.KeyCode, text: string }

local C = Ui.Colors
local SHORTCUTS = {
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	Enum.KeyCode.ButtonB,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR1,
}

-- Console (Xbox / PlayStation) : interface « à 3 mètres de la télé ».
Gamepad.tenFoot = GuiService:IsTenFootInterface()

local active = false
local gui: ScreenGui? = nil
local root: GuiObject? = nil
local onModeChanged: (() -> ())? = nil
local actions: { [Enum.KeyCode]: () -> () } = {}
local savedNav: string? = nil
local savedOrdinal = 1
local scrollInput = Vector2.zero

local function isGamepadInput(inputType: Enum.UserInputType): boolean
	return inputType.Name:sub(1, 7) == "Gamepad"
end

function Gamepad.isActive(): boolean
	return active
end

-- Image du bouton pour la manette branchée (A Xbox, Croix PlayStation...).
local function keyImage(key: Enum.KeyCode): string
	local ok, image = pcall(function()
		return UserInputService:GetImageForKeyCode(key)
	end)
	if ok and type(image) == "string" then
		return image
	end
	return ""
end

local KEY_TEXT: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonL1] = "LB",
	[Enum.KeyCode.ButtonR1] = "RB",
}

local function isShown(obj: GuiObject): boolean
	local current: Instance? = obj
	while current and current:IsA("GuiObject") do
		if not (current :: GuiObject).Visible then
			return false
		end
		current = current.Parent
	end
	return obj:IsDescendantOf(game)
end

local function canSelect(obj: Instance): boolean
	return obj:IsA("GuiObject") and (obj :: GuiObject).Selectable and isShown(obj :: GuiObject)
end

-- Fenêtre au premier plan (invitation, tutoriel, tableau des scores) : on y reste.
local function modalScope(): Instance?
	local g = gui
	if not g then
		return nil
	end
	local best: GuiObject? = nil
	for _, obj in g:GetDescendants() do
		if obj:IsA("GuiObject") and obj:GetAttribute("NavModal") and isShown(obj) then
			if best == nil or obj.ZIndex >= (best :: GuiObject).ZIndex then
				best = obj
			end
		end
	end
	return best
end

local function candidates(scope: Instance): { GuiObject }
	local list = {}
	for _, obj in scope:GetDescendants() do
		if canSelect(obj) then
			table.insert(list, obj :: GuiObject)
		end
	end
	return list
end

-- Choisit le bouton à sélectionner : celui d'avant, sinon le bouton par défaut
-- de l'écran (attribut NavDefault), sinon le plus en haut à gauche.
local function selectDefault()
	if not active then
		return
	end
	local scope = modalScope() or root
	if not scope then
		return
	end
	local list = candidates(scope)
	if #list == 0 then
		GuiService.SelectedObject = nil
		return
	end
	local target: GuiObject? = nil
	if savedNav then
		local count = 0
		local firstMatch: GuiObject? = nil
		for _, obj in list do
			if obj:GetAttribute("Nav") == savedNav then
				count += 1
				firstMatch = firstMatch or obj
				if count == savedOrdinal then
					target = obj
					break
				end
			end
		end
		target = target or firstMatch
	end
	if not target then
		for _, obj in list do
			if obj:GetAttribute("NavDefault") then
				target = obj
				break
			end
		end
	end
	if not target then
		table.sort(list, function(a, b)
			local pa, pb = a.AbsolutePosition, b.AbsolutePosition
			if math.abs(pa.Y - pb.Y) > 8 then
				return pa.Y < pb.Y
			end
			return pa.X < pb.X
		end)
		target = list[1]
	end
	GuiService.SelectedObject = target
end

-- Mémorise le bouton sélectionné avant de reconstruire l'écran.
function Gamepad.beforeRender()
	local selected = GuiService.SelectedObject
	savedNav = nil
	savedOrdinal = 1
	if not selected or not root or not selected:IsDescendantOf(root :: Instance) then
		return
	end
	local nav = selected:GetAttribute("Nav")
	if type(nav) ~= "string" then
		return
	end
	savedNav = nav
	local ordinal = 0
	for _, obj in candidates(root :: Instance) do
		if obj:GetAttribute("Nav") == nav then
			ordinal += 1
			if obj == selected then
				break
			end
		end
	end
	savedOrdinal = math.max(1, ordinal)
end

-- Après la reconstruction : resélection, raccourcis et barre d'aide.
function Gamepad.afterRender(newActions: { [Enum.KeyCode]: () -> () }, hints: { Hint })
	actions = newActions
	local r = root
	if not r then
		return
	end
	local old = r:FindFirstChild("GamepadHints")
	if old then
		old:Destroy()
	end
	if not active then
		return
	end
	local fullHints: { Hint } = { { key = Enum.KeyCode.ButtonA, text = "Valider" } }
	for _, hint in hints do
		table.insert(fullHints, hint)
	end
	local bar = Ui.new("Frame", {
		Name = "GamepadHints",
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.25,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		Position = UDim2.new(0.5, 0, 1, -4),
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = 40,
		Parent = r,
	}, { Ui.round(), Ui.padding(4) } :: { any })
	Ui.list(Enum.FillDirection.Horizontal, 14).Parent = bar
	for i, hint in fullHints do
		local item = Ui.new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), LayoutOrder = i, ZIndex = 40, Parent = bar })
		Ui.list(Enum.FillDirection.Horizontal, 5).Parent = item
		local image = keyImage(hint.key)
		if image ~= "" then
			Ui.new("ImageLabel", { BackgroundTransparency = 1, Image = image, Size = UDim2.fromOffset(26, 26), LayoutOrder = 1, ZIndex = 40, Parent = item })
		else
			Ui.label(KEY_TEXT[hint.key] or "?", {
				Size = UDim2.fromOffset(30, 26),
				BackgroundColor3 = C.PanelLight,
				BackgroundTransparency = 0,
				LayoutOrder = 1,
				ZIndex = 40,
				MaxText = 16,
				Parent = item,
			})
		end
		local label = Ui.label(hint.text, { AutomaticSize = Enum.AutomaticSize.X, TextScaled = false, TextSize = 18, Size = UDim2.fromOffset(0, 26), LayoutOrder = 2, ZIndex = 40, Parent = item })
		label.TextXAlignment = Enum.TextXAlignment.Left
	end
	task.defer(selectDefault)
end

-- Met le focus sur une fenêtre qui vient d'apparaître (invitation, tutoriel).
function Gamepad.focus(container: GuiObject)
	container:SetAttribute("NavModal", true)
	container.SelectionGroup = true
	container.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	container.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	container.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	container.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	savedNav = nil
	task.defer(selectDefault)
	-- Quand la fenêtre se ferme, on revient sur l'écran principal.
	container.Destroying:Connect(function()
		task.defer(selectDefault)
	end)
end

local function setActive(value: boolean)
	if value == active then
		return
	end
	active = value
	if not active then
		GuiService.SelectedObject = nil
	end
	if onModeChanged then
		onModeChanged()
	end
end

function Gamepad.init(screenGui: ScreenGui, rootFrame: GuiObject, changed: () -> ())
	gui = screenGui
	root = rootFrame
	onModeChanged = changed

	-- Cadre de sélection bien visible (jaune, arrondi) à la place du cadre par défaut.
	local selection = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Ui.corner(12),
		Ui.stroke(C.Accent, 4),
	} :: { any })
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	playerGui.SelectionImageObject = selection

	active = UserInputService.GamepadEnabled and (Gamepad.tenFoot or isGamepadInput(UserInputService:GetLastInputType()))
	UserInputService.LastInputTypeChanged:Connect(function(inputType)
		if isGamepadInput(inputType) then
			setActive(true)
		elseif inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.Keyboard or inputType == Enum.UserInputType.Touch then
			if not Gamepad.tenFoot then
				setActive(false)
			end
		end
	end)

	-- La sélection ne doit jamais se perdre (ex. bouton détruit).
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		if active and GuiService.SelectedObject == nil then
			task.defer(selectDefault)
		end
	end)

	-- Raccourcis : priorité haute pour passer avant les contrôles du personnage.
	ContextActionService:BindActionAtPriority("NuagioPad", function(_name, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local fn = actions[input.KeyCode]
		if not fn then
			return Enum.ContextActionResult.Pass
		end
		setActive(true)
		fn()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(SHORTCUTS))

	-- Stick droit : défilement des listes.
	UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local v = Vector2.new(input.Position.X, input.Position.Y)
			scrollInput = if v.Magnitude > 0.2 then v else Vector2.zero
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		if not active or scrollInput == Vector2.zero then
			return
		end
		local target: Instance? = GuiService.SelectedObject
		while target and not target:IsA("ScrollingFrame") do
			target = target.Parent
		end
		if not target then
			local scope = modalScope() or root
			if scope then
				for _, obj in scope:GetDescendants() do
					if obj:IsA("ScrollingFrame") and isShown(obj) and obj.AbsoluteCanvasSize.Y > obj.AbsoluteWindowSize.Y then
						target = obj
						break
					end
				end
			end
		end
		if target then
			local frame = target :: ScrollingFrame
			local maxY = math.max(0, frame.AbsoluteCanvasSize.Y - frame.AbsoluteWindowSize.Y)
			local y = math.clamp(frame.CanvasPosition.Y - scrollInput.Y * 900 * dt, 0, maxY)
			frame.CanvasPosition = Vector2.new(frame.CanvasPosition.X, y)
		end
	end)
end

return Gamepad
