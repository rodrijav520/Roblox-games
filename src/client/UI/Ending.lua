-- Ending (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Ending
-- Cinematica final del modo rapido (unos 40 s), al terminar las 5 noches. La cuenta Mr. Frank, el cartero de la calle: el
-- conocio a los tres, y la noche que tocaron todas las puertas el tambien los oyo y no abrio. Al salir el sol los tres
-- estan en la acera de enfrente, ya sin prisa, y se van con la luz. Queda la nota de Ms. Alice.
-- Usa el reproductor de planos de la introduccion (UI/Intro) y sus actores (UI/Stage). Para todo publico.

local Intro = require(script.Parent:WaitForChild("Intro"))
local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label
local Ramp = require(script.Parent:WaitForChild("Stage")).Ramp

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
		-- 1. La calle amanece y se seca
		{Anchor = SIGN, Time = 4.4, Move = "out",
			CamA = Vector3.new(-7, 2.4, -44), CamB = Vector3.new(-2, 8.2, -32), LookA = Vector3.new(0, 5, -9), LookB = Vector3.new(0, 8.8, -9), FovA = 56, FovB = 48,
			Lines = {{At = 0.9, Id = "END_1", Text = "Five in the morning. The rain finally stopped."}}},
		-- 2. Frank en la ventanilla; al final mira calle abajo
		{Anchor = SIGN, Time = 5.4,
			CamA = Vector3.new(6.4, 3.4, -20), CamB = Vector3.new(3.6, 4.0, -16.4), LookA = Vector3.new(0.6, 4.0, -11.4), LookB = Vector3.new(0.6, 4.5, -11.4), FovA = 44, FovB = 36,
			Lines = {{At = 0.5, Id = "END_2", Text = "I'm Frank, the mailman. Thirty years on this street. I knew all three of them."}},
			Act = function(stage, at)
				local frank = stage:Neighbor("MrFrank")
				frank:Place(CFrame.lookAt(at(0.6, 0.2, -11.4), at(3.4, 0.2, -18)))
				return function(t)
					frank:Head(6 * math.sin(t * 0.7) + 48 * Ramp(t, 4.0, 5.2), -3 + 3 * math.sin(t * 1.9), 0)
				end
			end},
		-- 3. La foto vieja: los tres juntos frente a la tienda
		{Anchor = SIGN, Time = 5,
			CamA = Vector3.new(-14, 4, -24), CamB = Vector3.new(-10, 4.2, -23), LookA = Vector3.new(0, 5, -9), LookB = Vector3.new(0, 5, -9), FovA = 50, FovB = 46,
			Lines = {{At = 0.5, Id = "END_3", Text = string.format("%s, %s and %s. One cold night, they knocked on every door.", self.People[1].Name, self.People[2].Name, self.People[3].Name)}},
			Overlay = function(gui)
				return self:Photo(gui)
			end},
		-- 4. En la acera de enfrente, los tres. Tomas levanta una mano y se van con la luz, uno por uno
		{Anchor = SIGN, Time = 6.6, Move = "line",
			CamA = Vector3.new(4.6, 4.9, -9.6), CamB = Vector3.new(3.4, 4.8, -13.5), LookA = Vector3.new(0, 4.2, -46), LookB = Vector3.new(0, 4.4, -46), FovA = 40, FovB = 32,
			Lines = {{At = 0.9, Id = "END_4", Text = "Nobody opened. I was home. I heard them too."}},
			Act = function(stage, at)
				local frank = stage:Neighbor("MrFrank")
				frank:Place(CFrame.lookAt(at(1.4, 0.2, -15.5), at(0.4, 0.2, -46)))
				local cast = {
					{Actor = stage:Monster("Listener"), X = 6.5, Go = 3.6},
					{Actor = stage:Monster("Smiler"), X = -5.5, Go = 4.3},
					{Actor = stage:Monster("MrBag"), X = 0.2, Go = 5.0},
				}
				return function(t)
					frank:Head(0, 9 * Ramp(t, 3.2, 4.2), 0)
					for i, one in ipairs(cast) do
						local pos = at(one.X, 0.1, -47)
						one.Actor:Pose(CFrame.lookAt(pos, at(0.5, 0.1, -12)), {Reach = if i == 3 then 0.45 * Ramp(t, 2.6, 3.6) else 0, Tilt = 0.12 * i, LookAt = at(1.4, 5, -15)})
						one.Actor:Fade(Ramp(t, one.Go, one.Go + 1.3))
					end
				end
			end},
		-- 5. El mostrador: la nota de Ms. Alice junto a la luz
		{Anchor = COUNTER, Time = 5,
			CamA = Vector3.new(-6.5, 4.4, -3.2), CamB = Vector3.new(-3.0, 3.8, -3.8), LookA = Vector3.new(1.5, 2.8, -6.6), LookB = Vector3.new(2.4, 2.7, -6.5), FovA = 50, FovB = 42,
			Lines = {{At = 0.5, Id = "END_5", Text = "That's why Alice keeps a light on. So somebody always answers."}},
			Overlay = function(gui)
				return self:Note(gui)
			end},
		-- 6. La tienda se queda chica en la calle dorada
		{Anchor = SIGN, Time = 5, Move = "out",
			CamA = Vector3.new(12, 4.4, -20), CamB = Vector3.new(24, 12, -34), LookA = Vector3.new(0, 7.5, -9), LookB = Vector3.new(0, 6.5, -9), FovA = 46, FovB = 54,
			Lines = {{At = 0.6, Id = "END_6", Text = "And tonight, that was you. Go home, kid. Get some sleep."}}},
	}

	self.Player = Intro.new({
		Sounds = deps.Sounds,
		CharacterBuilder = deps.CharacterBuilder,
		PortraitSource = deps.PortraitSource,
		Config = config,
		Music = "EndingMusic",
		TitleCues = {{1.4, "ShopBell", {Volume = 0.35}}},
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
		BackgroundColor3 = Color3.fromRGB(238, 235, 228),
		BorderSizePixel = 0,
		ZIndex = 3,
	}, gui)
	make("UISizeConstraint", {MaxSize = Vector2.new(720, 420)}, frame)
	Common.stroke(frame, Color3.fromRGB(150, 126, 90), 2, 0.1)
	return frame
end

-- La foto vieja del barrio: los tres juntos frente a la tienda, con sus nombres escritos a mano debajo
function Ending:Photo(gui)
	local frame = card(gui, "OldPhoto", -2)
	local photo = make("ViewportFrame", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.new(1, -24, 1, -72),
		BackgroundColor3 = Color3.fromRGB(150, 122, 86),
		BorderSizePixel = 0,
		Ambient = Color3.fromRGB(150, 136, 116),
		LightColor = Color3.fromRGB(255, 232, 196),
		LightDirection = Vector3.new(-0.6, -1, 0.9),
		ImageColor3 = SEPIA,
		ZIndex = 4,
	}, frame)
	make("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 244, 222), Color3.fromRGB(206, 170, 122))}, photo)
	local cam = make("Camera", {FieldOfView = 30}, photo)
	photo.CurrentCamera = cam
	cam.CFrame = CFrame.lookAt(Vector3.new(0.4, 3.6, -13.4), Vector3.new(0, 3.1, 0))
	-- Pared y ventanilla de la tienda al fondo
	local function block(size, pos, color)
		local p = Instance.new("Part")
		p.Anchored, p.Size, p.Position, p.Color, p.Material = true, size, pos, color, Enum.Material.SmoothPlastic
		p.Parent = photo
	end
	block(Vector3.new(30, 16, 0.4), Vector3.new(0, 6, 3), Color3.fromRGB(142, 96, 70))
	block(Vector3.new(7, 4, 0.5), Vector3.new(0, 5.4, 2.8), Color3.fromRGB(232, 208, 150))
	block(Vector3.new(9, 0.7, 1.8), Vector3.new(0, 7.8, 2.2), Color3.fromRGB(150, 60, 50))
	block(Vector3.new(30, 0.4, 14), Vector3.new(0, -0.2, 0), Color3.fromRGB(150, 140, 124))
	for i, person in ipairs(self.People) do
		local model = self.Deps.CharacterBuilder.Build(person.Look, false)
		model:ScaleTo(person.Scale)
		model:PivotTo(CFrame.new((2 - i) * 2.5, 3 * person.Scale, 0) * CFrame.Angles(0, math.rad((i - 2) * 12), 0))
		model.Parent = photo
		local name = label(frame, {
			Size = UDim2.new(1 / 3, -12, 0, 30),
			Position = UDim2.new((i - 1) / 3, 6, 1, -58),
			Font = Common.HAND,
			TextColor3 = Common.INK,
			Text = person.Name,
			ZIndex = 4,
		})
		Common.fit(name, 13, 26)
	end
	local foot = label(frame, {
		Size = UDim2.new(1, -16, 0, 20),
		Position = UDim2.new(0, 8, 1, -27),
		Font = Common.HAND,
		TextColor3 = Common.INK_SOFT,
		Text = "Our street, a long time ago",
		ZIndex = 4,
	})
	Common.fit(foot, 12, 17)
	return frame
end

function Ending:Note(gui)
	local frame = card(gui, "AliceNote", 1.5)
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
