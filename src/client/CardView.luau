--!strict
-- Nuagio : dessin d'une carte « cristal » (uniquement des éléments d'interface Roblox).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Cosmetics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Cosmetics"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local BackAnim = require(script.Parent:WaitForChild("BackAnim"))

local CardView = {}

export type CardData = { up: boolean, gone: boolean, card: number? }

-- Couleur d'un cristal selon sa valeur : givre (négatif) -> ciel -> soleil -> orage.
function CardView.colorFor(value: number): (Color3, Color3)
	if value < 0 then
		return Color3.fromRGB(80, 70, 200), Color3.fromRGB(150, 130, 255)
	elseif value == 0 then
		return Color3.fromRGB(70, 170, 220), Color3.fromRGB(170, 235, 255)
	elseif value <= 3 then
		return Color3.fromRGB(40, 160, 120), Color3.fromRGB(140, 235, 180)
	elseif value <= 6 then
		return Color3.fromRGB(220, 160, 30), Color3.fromRGB(255, 225, 120)
	elseif value <= 8 then
		return Color3.fromRGB(225, 100, 40), Color3.fromRGB(255, 170, 110)
	else
		return Color3.fromRGB(190, 40, 90), Color3.fromRGB(255, 110, 150)
	end
end

local function cloudBack(card: GuiObject, backId: string?)
	local style = Cosmetics.back(backId)
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	Ui.gradient(style.top, style.bottom, 90).Parent = card
	BackAnim.attach(card, style.anim, style.image)
	-- Un petit nuage fait de trois bulles (toujours au-dessus de l'animation).
	local holder = Ui.new("Frame", {
		BackgroundTransparency = 1,
		ZIndex = 10,
		Size = UDim2.fromScale(0.8, 0.4),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = card,
	})
	local bubbles = {
		{ 0.05, 0.35, 0.4, 0.6 },
		{ 0.28, 0.0, 0.5, 0.9 },
		{ 0.55, 0.3, 0.4, 0.65 },
	}
	for _, b in bubbles do
		Ui.new("Frame", {
			BackgroundColor3 = style.cloud,
			BackgroundTransparency = 0.05,
			Position = UDim2.fromScale(b[1], b[2]),
			Size = UDim2.fromScale(b[3], b[4]),
			BorderSizePixel = 0,
			ZIndex = 10,
			Parent = holder,
		}, { Ui.round() })
	end
end

-- Cartes spéciales (mode Stealer & Bomber), dessinées avec des formes simples.
local function specialFace(card: GuiObject, value: number)
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	local isBomb = value == Config.BOMB
	if isBomb then
		Ui.gradient(Color3.fromRGB(255, 150, 60), Color3.fromRGB(170, 30, 40), 90).Parent = card
		-- Bombe : une boule sombre et une mèche allumée.
		Ui.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(35, 30, 45),
			Size = UDim2.fromScale(0.5, 0.5),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
			Position = UDim2.fromScale(0.5, 0.42),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BorderSizePixel = 0,
			Parent = card,
		}, { Ui.round() })
		Ui.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(120, 90, 60),
			Size = UDim2.fromScale(0.05, 0.12),
			Position = UDim2.fromScale(0.62, 0.17),
			Rotation = 30,
			BorderSizePixel = 0,
			Parent = card,
		})
		Ui.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(255, 230, 90),
			Size = UDim2.fromScale(0.12, 0.12),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
			Position = UDim2.fromScale(0.68, 0.1),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BorderSizePixel = 0,
			Parent = card,
		}, { Ui.round() })
	else
		Ui.gradient(Color3.fromRGB(90, 220, 200), Color3.fromRGB(30, 60, 90), 90).Parent = card
		-- Voleur : un loup (bandeau sombre avec deux yeux).
		local mask = Ui.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(25, 25, 40),
			Size = UDim2.fromScale(0.8, 0.18),
			Position = UDim2.fromScale(0.5, 0.4),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BorderSizePixel = 0,
			Parent = card,
		}, { Ui.round() })
		for _, x in { 0.3, 0.7 } do
			Ui.new("Frame", {
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				Size = UDim2.fromScale(0.16, 0.5),
				Position = UDim2.fromScale(x, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				BorderSizePixel = 0,
				Parent = mask,
			}, { Ui.round() })
		end
	end
	Ui.label(if isBomb then "BOMBE" else "VOLEUR", {
		Size = UDim2.fromScale(0.94, 0.18),
		Position = UDim2.fromScale(0.03, 0.66),
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextStrokeTransparency = 0.3,
		MaxText = 20,
		Parent = card,
	})
	Ui.label(if isBomb then "carte -> 12" else "échange", {
		Size = UDim2.fromScale(0.9, 0.12),
		Position = UDim2.fromScale(0.05, 0.84),
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Font = Ui.FontLight,
		MaxText = 14,
		Parent = card,
	})
end

local function crystalFace(card: GuiObject, value: number)
	if value == Config.STEAL or value == Config.BOMB then
		specialFace(card, value)
		return
	end
	if value == Config.PRISM then
		card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		Ui.new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 160)),
				ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 120)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 240, 170)),
				ColorSequenceKeypoint.new(0.75, Color3.fromRGB(120, 190, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 140, 255)),
			}),
			Rotation = 45,
			Parent = card,
		})
		Ui.label("0", {
			Size = UDim2.fromScale(0.9, 0.5),
			Position = UDim2.fromScale(0.05, 0.12),
			TextColor3 = Color3.fromRGB(60, 40, 110),
			MaxText = 60,
			Parent = card,
		})
		Ui.label("PRISME", {
			Size = UDim2.fromScale(0.9, 0.2),
			Position = UDim2.fromScale(0.05, 0.68),
			TextColor3 = Color3.fromRGB(60, 40, 110),
			MaxText = 18,
			Parent = card,
		})
		return
	end

	local dark, light = CardView.colorFor(value)
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	Ui.gradient(light, dark, 90).Parent = card
	-- Losange de cristal en fond.
	Ui.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.75,
		Size = UDim2.fromScale(0.55, 0.55),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = 45,
		BorderSizePixel = 0,
		Parent = card,
	}, { Ui.corner(4) })
	Ui.label(tostring(value), {
		Size = UDim2.fromScale(0.9, 0.6),
		Position = UDim2.fromScale(0.05, 0.2),
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextStrokeTransparency = 0.4,
		MaxText = 64,
		Parent = card,
	})
end

export type Options = { back: string?, noAspect: boolean? }

-- Crée une carte. `onClick` est appelé quand on clique dessus.
-- options.back : dos de carte à afficher ; options.noAspect : pas de ratio imposé (animations).
function CardView.create(data: CardData?, props: { [string]: any }?, onClick: (() -> ())?, options: Options?): TextButton
	local card = Ui.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(60, 84),
	}, { Ui.corner(8) })
	if props then
		for k, v in props do
			(card :: any)[k] = v
		end
	end
	if not (options and options.noAspect) then
		Ui.new("UIAspectRatioConstraint", { AspectRatio = 0.72, Parent = card })
	end

	if data == nil or data.gone then
		card.BackgroundTransparency = 1
		Ui.stroke(Color3.fromRGB(255, 255, 255), 1, 0.75).Parent = card
	elseif data.up and data.card ~= nil then
		crystalFace(card, data.card :: number)
		Ui.stroke(Color3.fromRGB(255, 255, 255), 2, 0.3).Parent = card
	else
		cloudBack(card, options and options.back)
		Ui.stroke(Color3.fromRGB(255, 255, 255), 2, 0.3).Parent = card
	end

	-- Manette : seules les cartes jouables sont sélectionnables.
	card.Selectable = onClick ~= nil
	if onClick then
		card.Activated:Connect(onClick)
	end
	return card
end

-- Ajoute un contour doré pour montrer qu'une carte est cliquable.
function CardView.highlight(card: GuiObject, color: Color3?)
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color or Ui.Colors.Accent
		stroke.Thickness = 3
		stroke.Transparency = 0
	end
end

return CardView
