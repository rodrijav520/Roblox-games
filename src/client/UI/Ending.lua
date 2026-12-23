-- Ending (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Ending
-- Cinematica final del modo rapido (unos 23 s): amanece en la calle, se cuenta quienes eran los tres vecinos con una foto
-- vieja del barrio y queda la nota de Ms. Alice. Usa el mismo reproductor de planos que la introduccion (UI/Intro),
-- asi que tambien se salta igual. Tono de cuento, para todo publico.

local Intro = require(script.Parent:WaitForChild("Intro"))
local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Ending = {}
Ending.__index = Ending

local SIGN = {"Sign", Vector3.new(0, 10.55, -9)}
local COUNTER = {"Counter", Vector3.new(0, 1.1, -6.5)}
local SEPIA = Color3.fromRGB(238, 208, 162)

-- La nota cambia segun como fue la ultima visita (ids de Config.LichaVariants)
local NOTES = {
	Keys = "You made it to morning.\nThe light stayed on, so they stayed outside.\n\n- Alice",
	Lost = "She sounds just like me, doesn't she?\nAnd still you did not open.\n\n- Alice",
	Count = "Nobody got in. Not even to count the bags.\nGo home and sleep.\n\n- Alice",
}

-- deps: {Sounds, CharacterBuilder, Config}
function Ending.new(deps)
	local self = setmetatable({}, Ending)
	self.Deps = deps
	self.EndingId = "Keys"

	-- Los nombres salen de Config: el nombre de pila es la ultima palabra del apodo ("Tall Tomas" -> "Tomas")
	local config = deps.Config
	local function firstName(kind)
		return string.match(config.MonsterName(kind), "%S+$") or config.MonsterName(kind)
	end
	self.People = {
		{Name = firstName("MrBag"), Scale = 1.12, Look = {Skin = Color3.fromRGB(196, 150, 112), Shirt = "Brown", Pants = "Black", Glasses = false, Hat = true, Pet = "None"}},
		{Name = firstName("Smiler"), Scale = 0.96, Look = {Skin = Color3.fromRGB(226, 182, 148), Shirt = "Yellow", Pants = "Brown", Glasses = true, Hat = false, Pet = "None"}},
		{Name = firstName("Listener"), Scale = 0.9, Look = {Skin = Color3.fromRGB(170, 118, 86), Shirt = "Purple", Pants = "Gray", Glasses = false, Hat = false, Pet = "Cat"}},
	}

	local shots = {
		{Anchor = SIGN, Time = 3.2,
			CamA = Vector3.new(-6, 3.2, -40), CamB = Vector3.new(-2, 8.5, -33), LookA = Vector3.new(0, 7, -9), LookB = Vector3.new(0, 9, -9), FovA = 56, FovB = 48,
			Text = "Five in the morning. The rain stops, and the street turns gold."},
		{Anchor = SIGN, Time = 3.4,
			CamA = Vector3.new(9.2, 2.8, -18), CamB = Vector3.new(5, 3.4, -13), LookA = Vector3.new(0.3, 4.4, -8.6), LookB = Vector3.new(0.3, 4.6, -8.6), FovA = 50, FovB = 44,
			Text = string.format("Long ago, %s, %s and %s were neighbors on this street.", self.People[1].Name, self.People[2].Name, self.People[3].Name)},
		{Anchor = SIGN, Time = 3.6,
			CamA = Vector3.new(-14, 4, -24), CamB = Vector3.new(-10, 4.2, -23), LookA = Vector3.new(0, 5, -9), LookB = Vector3.new(0, 5, -9), FovA = 50, FovB = 46,
			Text = "One cold night they came knocking, and nobody answered.",
			Overlay = function(gui)
				return self:Photo(gui)
			end},
		{Anchor = COUNTER, Time = 3.2,
			CamA = Vector3.new(-6.5, 4.4, -3.2), CamB = Vector3.new(-3.6, 3.9, -3.6), LookA = Vector3.new(1.5, 2.8, -6.6), LookB = Vector3.new(2.4, 2.7, -6.5), FovA = 52, FovB = 46,
			Text = "Since then, Ms. Alice leaves the light on, so they stay outside."},
		{Anchor = COUNTER, Time = 3.6,
			CamA = Vector3.new(-3.6, 3.9, -3.6), CamB = Vector3.new(-2, 3.6, -3.9), LookA = Vector3.new(2.4, 2.7, -6.5), LookB = Vector3.new(2.4, 2.7, -6.5), FovA = 46, FovB = 42,
			Text = "Tonight, every neighbor at the window got an answer.",
			Overlay = function(gui)
				return self:Note(gui)
			end},
		{Anchor = SIGN, Time = 3,
			CamA = Vector3.new(10, 5, -26), CamB = Vector3.new(16, 11, -40), LookA = Vector3.new(0, 8, -9), LookB = Vector3.new(0, 7, -9), FovA = 46, FovB = 52,
			Text = "Sleep well. The little store will keep its light on."},
	}

	self.Player = Intro.new({
		Sounds = deps.Sounds,
		Name = "DTN_Ending",
		Shots = shots,
		Title = "YOU MADE IT TO MORNING",
		Subtitle = "Leave the light on.",
		Dawn = true,
	})
	return self
end

local function card(gui, name, rotation)
	local frame = make("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.6, 0.52),
		Rotation = rotation,
		BackgroundColor3 = Color3.fromRGB(240, 232, 212),
		BorderSizePixel = 0,
		ZIndex = 3,
	}, gui)
	make("UISizeConstraint", {MaxSize = Vector2.new(720, 420)}, frame)
	Common.stroke(frame, Color3.fromRGB(150, 126, 90), 2, 0.1)
	return frame
end

-- La foto vieja del barrio: los tres, con su nombre debajo
function Ending:Photo(gui)
	local frame = card(gui, "OldPhoto", -2)
	Common.tape(frame, UDim2.new(0.5, 0, 0, 0), 3, 4)
	for i, person in ipairs(self.People) do
		local photo = make("ViewportFrame", {
			Size = UDim2.new(1 / 3, -8, 1, -58),
			Position = UDim2.new((i - 1) / 3, 6 - (i - 1) * 2, 0, 8),
			BackgroundColor3 = Color3.fromRGB(196, 170, 130),
			BorderSizePixel = 0,
			Ambient = Color3.fromRGB(180, 164, 140),
			LightColor = Color3.fromRGB(240, 220, 185),
			LightDirection = Vector3.new(-0.4, -1, 0.6),
			ImageColor3 = SEPIA,
			ZIndex = 4,
		}, frame)
		local cam = make("Camera", {FieldOfView = 34}, photo)
		photo.CurrentCamera = cam
		cam.CFrame = CFrame.lookAt(Vector3.new(0, 3.3, -11.4), Vector3.new(0, 3.2, 0))
		local model = self.Deps.CharacterBuilder.Build(person.Look, false)
		model:ScaleTo(person.Scale)
		model:PivotTo(CFrame.new(0, 3 * person.Scale, 0))
		model.Parent = photo
		local name = label(frame, {
			Size = UDim2.new(1 / 3, -8, 0, 22),
			Position = UDim2.new((i - 1) / 3, 4, 1, -48),
			Font = Common.HAND,
			TextColor3 = Common.INK,
			Text = person.Name,
			ZIndex = 4,
		})
		Common.fit(name, 12, 22)
	end
	local foot = label(frame, {
		Size = UDim2.new(1, -16, 0, 18),
		Position = UDim2.new(0, 8, 1, -24),
		Font = Common.TYPE,
		TextColor3 = Common.INK_SOFT,
		Text = "Our street, a long time ago",
		ZIndex = 4,
	})
	Common.fit(foot, 12, 16)
	return frame
end

function Ending:Note(gui)
	local frame = card(gui, "AliceNote", 1.5)
	Common.agePaper(frame, 31)
	local text = label(frame, {
		Size = UDim2.new(1, -44, 1, -32),
		Position = UDim2.new(0, 22, 0, 16),
		Font = Common.TYPE,
		TextColor3 = Common.INK,
		Text = NOTES[self.EndingId] or NOTES.Keys,
		ZIndex = 4,
	})
	Common.fit(text, 12, 22)
	return frame
end

-- ending = state.Ending ({Id, Title, Won}). onDone(skipped) al terminar o saltar.
function Ending:Play(ending, onDone)
	self.EndingId = ending and ending.Id or "Keys"
	self.Player:Play(onDone)
end

function Ending:Stop()
	self.Player:Stop()
end

function Ending:IsPlaying()
	return self.Player:IsPlaying()
end

return Ending
