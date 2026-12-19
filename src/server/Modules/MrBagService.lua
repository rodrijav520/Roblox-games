-- MrBagService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MrBagService
-- Mr. Bag: figura alta de bolsas plasticas con un solo ojo. Flota, persigue al jugador mas cercano,
-- retrocede con la linterna y no entra a un cuarto si tiene la puerta cerrada.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))

local MrBagService = {}

local BAG = Color3.fromRGB(235, 235, 225)
local BAG_SHADE = Color3.fromRGB(215, 215, 205)

local function build()
	local model = Instance.new("Model")
	model.Name = "MrBag"

	local function bag(name, size, offset, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color or BAG
		p.Material = Enum.Material.Fabric
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CFrame = CFrame.new(offset)
		p.Parent = model
		return p
	end

	bag("Body", Vector3.new(3, 5.5, 2), Vector3.new(0, 3.4, 0))
	bag("Belly", Vector3.new(2.4, 2.2, 2.3), Vector3.new(0, 2.2, 0), BAG_SHADE)
	bag("BagLeft", Vector3.new(1.3, 3.6, 1.3), Vector3.new(-2, 3.6, 0), BAG_SHADE)
	bag("BagRight", Vector3.new(1.3, 3.6, 1.3), Vector3.new(2, 3.6, 0), BAG_SHADE)
	bag("Head", Vector3.new(3.2, 2.6, 2.3), Vector3.new(0, 7.3, 0))
	bag("Knot1", Vector3.new(0.6, 1, 0.6), Vector3.new(-0.8, 9, 0))
	bag("Knot2", Vector3.new(0.6, 1, 0.6), Vector3.new(0.8, 9, 0))
	bag("Tatter1", Vector3.new(0.5, 1.6, 0.1), Vector3.new(-0.9, 0.8, -0.9), BAG_SHADE)
	bag("Tatter2", Vector3.new(0.5, 1.2, 0.1), Vector3.new(0.7, 0.9, -0.9), BAG_SHADE)
	local eye = bag("Eye", Vector3.new(0.3, 1.8, 1.8), Vector3.new(0, 7.4, -1.2), Color3.fromRGB(20, 20, 20))
	eye.Shape = Enum.PartType.Cylinder
	eye.Material = Enum.Material.SmoothPlastic
	eye.CFrame = CFrame.new(Vector3.new(0, 7.4, -1.2)) * CFrame.Angles(0, math.rad(90), 0)
	local pupil = bag("Pupil", Vector3.new(0.2, 0.6, 0.6), Vector3.new(0, 7.4, -1.35), Color3.fromRGB(255, 255, 255))
	pupil.Shape = Enum.PartType.Cylinder
	pupil.Material = Enum.Material.Neon
	pupil.CFrame = CFrame.new(Vector3.new(0, 7.4, -1.35)) * CFrame.Angles(0, math.rad(90), 0)
	local glow = Instance.new("PointLight")
	glow.Range = 8
	glow.Brightness = 1.2
	glow.Color = Color3.fromRGB(255, 255, 255)
	glow.Parent = pupil

	-- El pivote queda a la altura de los "pies"
	model.WorldPivot = CFrame.new()
	return model, pupil
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

function MrBagService.CanStand(p, from)
	local region = StoreService.RegionOf(p, 1)
	if region == "Shop" then
		return true
	end
	if region ~= nil then
		return StoreService.IsDoorOpen(region) or (from ~= nil and StoreService.RegionOf(from, 1) == region)
	end
	for _, room in ipairs({"Bodega", "Cooler"}) do
		local doorPos = StoreService.DoorPoint(room)
		if doorPos and StoreService.IsDoorOpen(room) and (flat(doorPos) - p).Magnitude < 2.2 then
			return true
		end
	end
	return false
end

-- Mr. Bag se asoma por la ventanilla un momento
function MrBagService.PeekWindow(seconds)
	local spot = StoreService.Marker("CustomerSpot").Position
	local model = build()
	local base = Vector3.new(spot.X, 0, spot.Z - 1)
	model:PivotTo(CFrame.lookAt(base, base + Vector3.new(0, 0, 1)))
	model.Parent = workspace
	StoreService.Flicker(8)
	task.delay(seconds or 1.6, function()
		model:Destroy()
	end)
end

-- Persecucion. Bloquea hasta que termina.
-- opts: {Duration, Speed, OnCatch = function(player), ShouldStop = function() -> bool}
function MrBagService.Run(opts)
	MrBagService.PeekWindow(Config.MrBag.WindowTime)
	task.wait(Config.MrBag.WindowTime)
	if opts.ShouldStop and opts.ShouldStop() then
		return
	end

	local model, pupil = build()
	local pos = flat(StoreService.Marker("BagEntry").Position)
	local facing = Vector3.new(0, 0, 1)
	model:PivotTo(CFrame.lookAt(pos, pos + facing))
	model.Parent = workspace
	StoreService.Flicker(10)

	local started = os.clock()
	local t = 0
	while os.clock() - started < opts.Duration do
		local dt = RunService.Heartbeat:Wait()
		t = t + dt
		if opts.ShouldStop and opts.ShouldStop() then
			break
		end

		-- Linterna: si alguien lo alumbra, retrocede
		local push = Vector3.zero
		for _, light in ipairs(PlayerService.LitFlashlights()) do
			local toBag = flat(pos - light.Position)
			local dist = toBag.Magnitude
			if dist > 0.1 and dist < Config.Flashlight.Range then
				local dir = toBag.Unit
				if light.Aim:Dot(dir) > Config.Flashlight.Cone or light.Facing:Dot(dir) > Config.Flashlight.Cone + 0.1 then
					push = push + dir
				end
			end
		end

		local step = Vector3.zero
		local lit = push.Magnitude > 0
		if lit then
			step = push.Unit * opts.Speed * 1.1 * dt
			pupil.Color = Color3.fromRGB(255, 80, 80)
		else
			pupil.Color = Color3.fromRGB(255, 255, 255)
			-- Busca al jugador visible mas cercano
			local best, bestDist = nil, math.huge
			for _, entry in ipairs(PlayerService.Alive()) do
				local p = flat(entry.Root.Position)
				if not StoreService.IsHidden(entry.Root.Position, pos) then
					local dist = (p - pos).Magnitude
					if dist < bestDist then
						best, bestDist = entry, dist
					end
				end
			end
			if best then
				local targetPos = flat(best.Root.Position)
				local myRegion = StoreService.RegionOf(pos) or "Door"
				local targetRegion = StoreService.RegionOf(targetPos)
				local goal = targetPos
				if targetRegion and myRegion ~= "Door" and targetRegion ~= myRegion then
					-- Pasar por la puerta del cuarto (el del jugador o el suyo)
					local room = if targetRegion ~= "Shop" then targetRegion else myRegion
					local doorPos = StoreService.DoorPoint(room)
					if doorPos then
						goal = flat(doorPos)
					end
				end
				local toGoal = goal - pos
				if toGoal.Magnitude > 0.05 then
					facing = toGoal.Unit
					step = facing * math.min(opts.Speed * dt, toGoal.Magnitude)
				end
				if bestDist < Config.MrBag.CatchDistance then
					opts.OnCatch(best.Player)
				end
			end
		end

		-- No atraviesa paredes ni puertas cerradas; si choca, se desliza por la pared
		for _, try in ipairs({step, Vector3.new(step.X, 0, 0), Vector3.new(0, 0, step.Z)}) do
			if try.Magnitude > 0 and MrBagService.CanStand(pos + try, pos) then
				pos = pos + try
				break
			end
		end

		local bob = math.sin(t * 3) * 0.3
		local look = if lit then -push.Unit else facing
		model:PivotTo(CFrame.lookAt(pos + Vector3.new(0, bob, 0), pos + Vector3.new(0, bob, 0) + look))
	end

	-- Se va: se encoge y desaparece
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			TweenService:Create(p, TweenInfo.new(0.6), {Transparency = 1}):Play()
		end
	end
	StoreService.Flicker(4)
	task.wait(0.7)
	model:Destroy()
end

return MrBagService
