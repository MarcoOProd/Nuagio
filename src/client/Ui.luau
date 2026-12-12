--!strict
-- Nuagio : petits outils d'interface et palette de couleurs.

local Ui = {}

Ui.Colors = {
	SkyTop = Color3.fromRGB(70, 110, 190),
	SkyBottom = Color3.fromRGB(150, 195, 245),
	Panel = Color3.fromRGB(28, 40, 78),
	PanelLight = Color3.fromRGB(48, 66, 120),
	Text = Color3.fromRGB(245, 248, 255),
	TextDim = Color3.fromRGB(185, 200, 235),
	Accent = Color3.fromRGB(255, 205, 90),
	Good = Color3.fromRGB(110, 220, 150),
	Bad = Color3.fromRGB(255, 110, 120),
	Button = Color3.fromRGB(90, 140, 255),
	ButtonAlt = Color3.fromRGB(120, 95, 200),
	CardBack = Color3.fromRGB(120, 170, 240),
}

Ui.Font = Enum.Font.GothamBold
Ui.FontLight = Enum.Font.Gotham

function Ui.new(className: string, props: { [string]: any }?, children: { any }?): any
	local inst = Instance.new(className)
	if props then
		for key, value in props do
			if key ~= "Parent" then
				(inst :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Ui.corner(radius: number?): UICorner
	return Ui.new("UICorner", { CornerRadius = UDim.new(0, radius or 10) })
end

function Ui.round(): UICorner
	return Ui.new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

function Ui.stroke(color: Color3, thickness: number?, transparency: number?): UIStroke
	return Ui.new("UIStroke", {
		Color = color,
		Thickness = thickness or 2,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Ui.gradient(a: Color3, b: Color3, rotation: number?): UIGradient
	return Ui.new("UIGradient", {
		Color = ColorSequence.new(a, b),
		Rotation = rotation or 90,
	})
end

function Ui.padding(px: number): UIPadding
	return Ui.new("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
	})
end

function Ui.list(direction: Enum.FillDirection, spacing: number, align: Enum.HorizontalAlignment?): UIListLayout
	return Ui.new("UIListLayout", {
		FillDirection = direction,
		Padding = UDim.new(0, spacing),
		HorizontalAlignment = align or Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

-- Liste verticale pour un ScrollingFrame : alignée en haut (sinon le haut est coupé).
function Ui.scrollList(spacing: number): UIListLayout
	local layout = Ui.list(Enum.FillDirection.Vertical, spacing)
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	return layout
end

function Ui.label(text: string, props: { [string]: any }?): TextLabel
	local base = {
		Text = text,
		BackgroundTransparency = 1,
		TextColor3 = Ui.Colors.Text,
		Font = Ui.Font,
		TextScaled = true,
		Size = UDim2.new(1, 0, 0, 30),
	}
	if props then
		for k, v in props do
			if k ~= "MaxText" then
				base[k] = v
			end
		end
	end
	local label = Ui.new("TextLabel", base)
	Ui.new("UITextSizeConstraint", { MaxTextSize = (props and props.MaxText) or 40, Parent = label })
	return label
end

-- Appelé à chaque clic sur un bouton (pour jouer un son).
local clickHandler: (() -> ())? = nil
function Ui.setClickHandler(fn: () -> ())
	clickHandler = fn
end

function Ui.button(text: string, color: Color3?, onClick: (() -> ())?, props: { [string]: any }?): TextButton
	local base = {
		Text = text,
		BackgroundColor3 = color or Ui.Colors.Button,
		TextColor3 = Ui.Colors.Text,
		Font = Ui.Font,
		TextScaled = true,
		AutoButtonColor = true,
		Size = UDim2.new(0, 220, 0, 48),
	}
	local nav: any = text
	local navDefault = false
	if props then
		for k, v in props do
			if k == "Nav" then
				nav = v
			elseif k == "NavDefault" then
				navDefault = v == true
			else
				base[k] = v
			end
		end
	end
	-- Manette : seuls les boutons actifs sont sélectionnables. « Nav » sert à
	-- retrouver le même bouton après un rafraîchissement de l'écran.
	base.Selectable = onClick ~= nil
	local button = Ui.new("TextButton", base, {
		Ui.corner(12),
		Ui.new("UITextSizeConstraint", { MaxTextSize = 26 }),
		Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }),
	})
	button:SetAttribute("Nav", nav)
	if navDefault then
		button:SetAttribute("NavDefault", true)
	end
	if onClick then
		button.Activated:Connect(function()
			if clickHandler then
				clickHandler()
			end
			onClick()
		end)
	end
	return button
end

function Ui.clear(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIComponent") then
			child:Destroy()
		end
	end
end

return Ui
