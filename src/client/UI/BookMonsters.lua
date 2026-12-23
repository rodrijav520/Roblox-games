-- BookMonsters (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > BookMonsters
-- Pestana "Monstruos" del cuaderno: una ficha por monstruo con su foto, que hace y como se va, y abajo donde estar a salvo.
-- Los textos salen de Config.Monsters (Does, Leave), Config.MonsterSafe y Config.MonsterWhy.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Common = require(script.Parent:WaitForChild("Common"))
local BookArt = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BookArt"))
local make, label = Common.make, Common.label

local BookMonsters = {}

local INK = Color3.fromRGB(34, 25, 18)
local INK_SOFT = Color3.fromRGB(92, 68, 46)
local RED_INK = Color3.fromRGB(142, 34, 26)
local GREEN_INK = Color3.fromRGB(38, 82, 48)
local PRINT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local PRINT_BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local HAND_BOLD = Font.new("rbxasset://fonts/families/Kalam.json", Enum.FontWeight.Bold)
local SHE = {Listener = true}
local TILT = {-1.5, 1, -0.8}

local function textBlock(parent, props, min, max)
	local t = label(parent, props)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Top
	Common.fit(t, min, max)
	return t
end

-- Devuelve {Frame, Layout(compact)}. El cuaderno pone el tamano y la visibilidad del Frame.
function BookMonsters.new(root, config)
	local frame = make("Frame", {Name = "Monsters", BackgroundTransparency = 1, Visible = false, ZIndex = 15}, root)
	local cards = {}
	for i, kind in ipairs(config.MonsterOrder) do
		local data = config.Monsters[kind]
		local card = make("Frame", {
			Name = kind,
			BackgroundColor3 = Color3.fromRGB(243, 235, 214),
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 16,
		}, frame)
		Common.corner(card, 4)
		Common.stroke(card, Color3.fromRGB(120, 92, 58), 1, 0.45)
		local print = make("ImageLabel", {Name = "Print", BackgroundTransparency = 1, Image = BookArt.Photo, Rotation = TILT[i], ZIndex = 17}, card)
		local hole = BookArt.PhotoHole
		local photo = make("ImageLabel", {
			Name = "Photo",
			Position = UDim2.fromScale(hole.X, hole.Y),
			Size = UDim2.fromScale(hole.W, hole.H),
			BackgroundColor3 = Color3.fromRGB(18, 17, 20),
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = 18,
		}, print)
		BookArt.Set(photo, kind)
		local name = textBlock(card, {Name = "Title", FontFace = HAND_BOLD, TextColor3 = INK, Text = data.Name, ZIndex = 18}, 14, 30)
		name.TextYAlignment = Enum.TextYAlignment.Center
		local head1 = textBlock(card, {FontFace = PRINT_BOLD, TextColor3 = RED_INK, Text = if SHE[kind] then "WHAT SHE DOES" else "WHAT HE DOES", ZIndex = 18}, 12, 15)
		local does = textBlock(card, {FontFace = PRINT, TextColor3 = INK, Text = data.Does, ZIndex = 18}, 12, 18)
		-- Lo mas importante va en su propia franja verde
		local band = make("Frame", {BackgroundColor3 = Color3.fromRGB(206, 220, 186), BorderSizePixel = 0, ZIndex = 17}, card)
		Common.corner(band, 4)
		local head2 = textBlock(band, {FontFace = PRINT_BOLD, TextColor3 = GREEN_INK, Text = if SHE[kind] then "TO MAKE HER LEAVE" else "TO MAKE HIM LEAVE", ZIndex = 18}, 12, 15)
		local leave = textBlock(band, {FontFace = PRINT_BOLD, TextColor3 = INK, Text = data.Leave, ZIndex = 18}, 12, 18)
		cards[i] = {Card = card, Print = print, Name = name, Head1 = head1, Does = does, Band = band, Head2 = head2, Leave = leave}
	end
	local safe = textBlock(frame, {Name = "Safe", FontFace = PRINT_BOLD, TextColor3 = GREEN_INK, Text = config.MonsterSafe, ZIndex = 17}, 12, 18)
	local why = textBlock(frame, {Name = "Why", FontFace = PRINT, TextColor3 = INK_SOFT, Text = config.MonsterWhy, ZIndex = 17}, 12, 17)
	for _, t in ipairs({safe, why}) do
		t.TextXAlignment = Enum.TextXAlignment.Center
		t.TextYAlignment = Enum.TextYAlignment.Center
	end

	local function layout(c)
		local pad, gap = if c then 6 else 14, if c then 6 else 14
		local foot = if c then 40 else 74
		local n = #cards
		for i, o in ipairs(cards) do
			o.Card.Position = UDim2.new((i - 1) / n, pad, 0, pad)
			o.Card.Size = UDim2.new(1 / n, -pad - (if i == n then pad else gap - pad), 1, -(foot + pad))
			-- Celular: foto chica con el nombre al lado. PC: foto grande arriba a la izquierda.
			local pw = if c then 58 else 118
			local ph = math.floor(pw * 560 / 440)
			o.Print.Position, o.Print.Size = UDim2.fromOffset(if c then 4 else 10, if c then 3 else 10), UDim2.fromOffset(pw, ph)
			local x = pw + (if c then 10 else 22)
			local m = if c then 7 else 14
			local top = ph + (if c then 5 else 18)
			if c then
				-- El hueco al lado de la foto lo usa el nombre y el titulo de lo que hace
				o.Name.Position, o.Name.Size = UDim2.fromOffset(x, 6), UDim2.new(1, -x - 4, 0, 40)
				o.Head1.Position, o.Head1.Size = UDim2.fromOffset(x, 54), UDim2.new(1, -x - 4, 0, 16)
			else
				o.Name.Position, o.Name.Size = UDim2.fromOffset(x, 14), UDim2.new(1, -x - 10, 0, 84)
				o.Head1.Position, o.Head1.Size = UDim2.fromOffset(x, 118), UDim2.new(1, -x - 10, 0, 20)
			end
			o.Does.Position, o.Does.Size = UDim2.new(0, m, 0, top), UDim2.new(1, -m * 2, 0.5, -top / 2 - 4)
			o.Band.Position, o.Band.Size = UDim2.new(0, m - 3, 0.5, top / 2 + 2), UDim2.new(1, -(m - 3) * 2, 0.5, -top / 2 - (if c then 6 else 14))
			o.Head2.Position, o.Head2.Size = UDim2.fromOffset(if c then 5 else 10, if c then 2 else 8), UDim2.new(1, -12, 0, if c then 15 else 20)
			local lt = if c then 18 else 34
			o.Leave.Position, o.Leave.Size = UDim2.fromOffset(if c then 5 else 10, lt), UDim2.new(1, if c then -10 else -20, 1, -lt - 4)
		end
		local half = foot / 2 - 2
		safe.Position, safe.Size = UDim2.new(0, 10, 1, -foot + 2), UDim2.new(1, -20, 0, half)
		why.Position, why.Size = UDim2.new(0, 10, 1, -half - 2), UDim2.new(1, -20, 0, half)
	end
	return {Frame = frame, Layout = layout}
end

return BookMonsters
