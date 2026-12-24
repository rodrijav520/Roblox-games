-- Ribbon (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Ribbon
-- Cinta del cliente (solo celular): el pedido plegado, abajo al centro. Nombre, lo que pide (con palomita cuando ya lo
-- llevas) y la paciencia en una barra fina. Tocarla abre la comanda completa (la decide UIController).

local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BookArt = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BookArt"))
local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Ribbon = {}
Ribbon.__index = Ribbon

local SLIDE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ITEM = 30

function Ribbon.new(gui, onTap)
	local self = setmetatable({}, Ribbon)
	self.Bottom = 4
	self.Shown = false

	local bar = make("TextButton", {
		Name = "CustomerRibbon",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(330, 46),
		Text = "",
		AutoButtonColor = false,
		Visible = false,
	}, gui)
	Common.plate(bar)
	bar.BackgroundTransparency = 0.2
	bar.Activated:Connect(onTap)
	self.Bar = bar

	self.Name = label(bar, {
		Size = UDim2.new(1, -144, 0, 34),
		Position = UDim2.fromOffset(10, 3),
		FontFace = Common.SERIF,
		TextColor3 = Common.CREAM,
		TextSize = 14,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	local row = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -32, 0, 5),
		Size = UDim2.fromOffset(ITEM * 3 + 8, ITEM),
		BackgroundTransparency = 1,
	}, bar)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, row)
	self.Items = {}
	for i = 1, 3 do
		local photo = make("Frame", {
			Size = UDim2.fromOffset(ITEM, ITEM),
			BackgroundColor3 = Color3.fromRGB(250, 245, 230),
			BorderSizePixel = 0,
			LayoutOrder = i,
			Visible = false,
		}, row)
		Common.corner(photo, 6)
		local image = make("ImageLabel", {
			Size = UDim2.new(1, -4, 1, -4),
			Position = UDim2.fromOffset(2, 2),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
		}, photo)
		-- Pedido raro (algo que no vendemos) o foto que aun no carga
		local blank = label(photo, {Size = UDim2.fromScale(1, 1), Font = Common.UI_BOLD, TextSize = 16, TextColor3 = Common.RED_INK, Text = "?"})
		local function showBlank()
			blank.Visible = image.Image == "" or not image.IsLoaded
		end
		image:GetPropertyChangedSignal("IsLoaded"):Connect(showBlank)
		image:GetPropertyChangedSignal("Image"):Connect(showBlank)
		local check, setDone = Common.checkbox(photo, 15, 5)
		check.AnchorPoint = Vector2.new(1, 1)
		check.Position = UDim2.new(1, 3, 1, 3)
		check.Visible = false
		self.Items[i] = {Photo = photo, Image = image, Check = check, SetDone = setDone, ShowBlank = showBlank}
	end

	local arrow = Common.icon(bar, "up", 14, Common.BRASS)
	arrow.AnchorPoint = Vector2.new(1, 0)
	arrow.Position = UDim2.new(1, -10, 0, 13)

	local back = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -4),
		Size = UDim2.new(1, -20, 0, 4),
		BackgroundColor3 = Common.PLATE_LOW,
		BorderSizePixel = 0,
	}, bar)
	Common.corner(back, 2)
	self.Fill = make("Frame", {Size = UDim2.fromScale(1, 1), BorderSizePixel = 0}, back)
	Common.corner(self.Fill, 2)
	return self
end

function Ribbon:Layout(Z)
	self.Bottom = Z.Bottom
	if Z.CardW then
		self.Bar.Size = UDim2.fromOffset(Z.CardW, Z.CardH)
	end
	self.Bar.Position = UDim2.new(0.5, 0, 1, -Z.Bottom)
end

-- items = {{Id = productId o nil, Done = boolean}} (hasta 3)
function Ribbon:SetOrder(name, items)
	self.Name.Text = name
	for i, part in ipairs(self.Items) do
		local item = items[i]
		part.Photo.Visible = item ~= nil
		if item then
			BookArt.Set(part.Image, item.Id)
			part.Check.Visible = item.Done
			part.SetDone(item.Done)
			part.ShowBlank()
		end
	end
end

function Ribbon:SetPatience(amount, color)
	self.Fill.Size = UDim2.fromScale(math.clamp(amount, 0, 1), 1)
	self.Fill.BackgroundColor3 = color
end

function Ribbon:SetShown(shown)
	if shown == self.Shown then
		return
	end
	self.Shown = shown
	self.Bar.Visible = shown
	if shown and not GuiService.ReducedMotionEnabled then
		local goal = UDim2.new(0.5, 0, 1, -self.Bottom)
		self.Bar.Position = UDim2.new(0.5, 0, 1, -self.Bottom + 16)
		TweenService:Create(self.Bar, SLIDE, {Position = goal}):Play()
	end
end

return Ribbon
