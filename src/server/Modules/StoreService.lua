-- StoreService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > StoreService
-- Maneja la tienda: productos que se agarran, la cortina, la luz y Mr. Bag.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local StoreService = {}

local store = workspace:WaitForChild("Store")
local shutter = store:WaitForChild("Shutter")
local lamp = store:WaitForChild("Lamp")
local markers = store:WaitForChild("Markers")

local shutterUp = shutter.CFrame
local shutterDown = shutterUp - Vector3.new(0, 4.1, 0)
local shutterIsDown = false

local held = {} -- [player] = productId

function StoreService.SetupProducts(onGrab)
	local folder = store:WaitForChild("Products")
	for _, product in ipairs(Config.Products) do
		local part = folder:FindFirstChild(product.Id)
		if part then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Grab"
			prompt.ObjectText = product.Name
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 8
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			prompt.Triggered:Connect(function(player)
				held[player] = product.Id
				if onGrab then
					onGrab(player, product)
				end
			end)
		else
			warn("Missing product part: " .. product.Id)
		end
	end
end

function StoreService.GetHeld(player)
	return held[player]
end

function StoreService.ClearHeld(player)
	held[player] = nil
end

function StoreService.ClearAllHeld()
	held = {}
end

function StoreService.ShutterDown()
	if shutterIsDown then
		return
	end
	shutterIsDown = true
	local tween = TweenService:Create(shutter, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {CFrame = shutterDown})
	tween:Play()
end

function StoreService.ShutterUp()
	if not shutterIsDown then
		return
	end
	shutterIsDown = false
	local tween = TweenService:Create(shutter, TweenInfo.new(1.2, Enum.EasingStyle.Quad), {CFrame = shutterUp})
	tween:Play()
end

function StoreService.Flicker(times)
	local light = lamp:FindFirstChildOfClass("PointLight")
	if not light then
		return
	end
	task.spawn(function()
		local original = light.Brightness
		for _ = 1, times or 6 do
			light.Brightness = 0
			lamp.Material = Enum.Material.SmoothPlastic
			task.wait(0.08 + math.random() * 0.12)
			light.Brightness = original
			lamp.Material = Enum.Material.Neon
			task.wait(0.05 + math.random() * 0.15)
		end
	end)
end

-- Mr. Bag: una figura alta hecha de "bolsas" con un solo ojo grande
local function buildMrBag()
	local model = Instance.new("Model")
	model.Name = "MrBag"

	local function bag(name, size, offset, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color or Color3.fromRGB(235, 235, 225)
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = CFrame.new(offset)
		p.Parent = model
		return p
	end

	local body = bag("Body", Vector3.new(3, 6, 2), Vector3.new(0, 3, 0))
	bag("BagLeft", Vector3.new(1.4, 4, 1.4), Vector3.new(-2, 3.5, 0), Color3.fromRGB(220, 220, 210))
	bag("BagRight", Vector3.new(1.4, 4, 1.4), Vector3.new(2, 3.5, 0), Color3.fromRGB(220, 220, 210))
	bag("Head", Vector3.new(3.4, 3, 2.4), Vector3.new(0, 7.5, 0))
	bag("Knot1", Vector3.new(0.6, 1.2, 0.6), Vector3.new(-0.8, 9.4, 0))
	bag("Knot2", Vector3.new(0.6, 1.2, 0.6), Vector3.new(0.8, 9.4, 0))
	local eye = bag("Eye", Vector3.new(1.6, 1.6, 0.3), Vector3.new(0, 7.6, -1.3), Color3.fromRGB(20, 20, 20))
	eye.Shape = Enum.PartType.Cylinder
	eye.Size = Vector3.new(0.3, 1.8, 1.8)
	eye.CFrame = CFrame.new(Vector3.new(0, 7.6, -1.3)) * CFrame.Angles(0, math.rad(90), 0)
	local pupil = bag("Pupil", Vector3.new(0.2, 0.6, 0.6), Vector3.new(0, 7.6, -1.45), Color3.fromRGB(255, 255, 255))
	pupil.Shape = Enum.PartType.Cylinder
	pupil.Material = Enum.Material.Neon
	pupil.CFrame = CFrame.new(Vector3.new(0, 7.6, -1.45)) * CFrame.Angles(0, math.rad(90), 0)

	model.PrimaryPart = body
	return model
end

function StoreService.ShowMrBag(seconds)
	local spot = markers:WaitForChild("CustomerSpot")
	local model = buildMrBag()
	-- Mira hacia la tienda (+Z)
	local base = Vector3.new(spot.Position.X, spot.Position.Y + 3, spot.Position.Z - 1.5)
	model:PivotTo(CFrame.lookAt(base, base + Vector3.new(0, 0, 1)))
	model.Parent = workspace
	StoreService.Flicker(8)
	task.delay(seconds or 2.5, function()
		model:Destroy()
	end)
end

return StoreService
