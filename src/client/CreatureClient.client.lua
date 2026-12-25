-- CreatureClient (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > CreatureClient
-- Anima en cada pantalla a las criaturas propias (ver CreatureRig): el servidor manda donde estan y en que postura, y aqui se
-- calculan pisadas, codos, rodillas, cuello y cabeza a los cuadros de cada jugador.
-- Tambien mueve a las mascotas: siguen a su dueno sin pasar por la red (antes las arrastraba el servidor a saltos).

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CreatureRig = require(Shared:WaitForChild("CreatureRig"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local CreatureLight = require(Shared:WaitForChild("CreatureLight"))

-- Las texturas de los monstruos se piden desde el arranque. Llevan un solo mapa a proposito (ver tools/monsters/unmapa.py)
task.spawn(function()
	local assets = ReplicatedStorage:WaitForChild("Assets", 30)
	local creatures = assets and assets:WaitForChild("Creatures", 15)
	if creatures then
		-- Bajar la textura no basta: la primera vez que sale en pantalla tarda varios segundos en dibujarse, y el monstruo se
		-- asomaba sin cara. Se dejan puestas las caras en un pixel que no se nota, para que ya esten listas. En celular no: son
		-- 90 MB, y ahi la cinematica del principio ya las dibujo
		local warm = Instance.new("ScreenGui")
		warm.Name, warm.ResetOnSpawn, warm.IgnoreGuiInset, warm.DisplayOrder = "WarmTextures", false, true, -100
		local seen, list = {}, {}
		for _, wanted in ipairs({"Head"}) do
			for _, name in ipairs({"Tomas", "Pete", "Carla"}) do
				local model = creatures:FindFirstChild(name)
				local part = model and model:FindFirstChild(wanted)
				if part and part:IsA("MeshPart") and part.TextureID ~= "" and not seen[part.TextureID] then
					seen[part.TextureID] = true
					local dot = Instance.new("ImageLabel")
					dot.Image, dot.ImageTransparency, dot.BackgroundTransparency = part.TextureID, 0.97, 1
					dot.Size, dot.Position = UDim2.fromOffset(1, 1), UDim2.new(0, #list, 1, -1)
					dot.Parent = warm
					table.insert(list, dot)
				end
			end
		end
		-- PreferredInput tarda un momento en decir Touch al arrancar: por eso se escucha el cambio y no solo se pregunta
		local input = game:GetService("UserInputService")
		local function dropOnTouch()
			if input.PreferredInput == Enum.PreferredInput.Touch then warm:Destroy() end
		end
		warm.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		input:GetPropertyChangedSignal("PreferredInput"):Connect(dropOnTouch)
		dropOnTouch()
		ContentProvider:PreloadAsync(list)
		for _, model in ipairs(creatures:GetChildren()) do
			ContentProvider:PreloadAsync(model:GetDescendants())
		end
	end
end)

local FAR = 130           -- mas lejos que esto no se anima
local rigs = {}           -- [modelo] = rig (monstruos)
local pets = {}           -- [modelo] = {Rig, ...}

---------------------------------------------------------------------
-- Monstruos
---------------------------------------------------------------------
local function rigOf(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	local name = model:GetAttribute("Creature")
	if not name or model:GetAttribute("Local") or not CreatureRig.Specs[name] then
		return nil
	end
	-- Las piezas llegan de a poco por la red: se espera a que esten todas
	local count = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") then
			count += 1
		end
	end
	if count < (model:GetAttribute("JointCount") or 1) or not model:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	rig = CreatureRig.Read(model, name)
	rigs[model] = rig
	return rig
end

RunService.PreSimulation:Connect(function(dt)
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position or Vector3.zero
	for _, model in ipairs(CollectionService:GetTagged("Monster")) do
		if model:GetAttribute("Creature") and model:IsDescendantOf(workspace) then
			local rig = rigOf(model)
			if rig and (rig.Root.Position - eye).Magnitude < FAR then
				local feet = rig.Root.CFrame * CFrame.new(0, -CreatureRig.RootUp * rig.Scale, 0)
				rig.State = CreatureRig.ReadState(model, rig.State)
				CreatureRig.Animate(rig, math.min(dt, 0.1), feet, rig.State, false)
				CreatureLight.Update(rig, model:GetAttribute("Creature"), eye)
			end
		end
	end
	for model, rig in pairs(rigs) do
		if not model:IsDescendantOf(workspace) then
			CreatureLight.Remove(rig)
			rigs[model] = nil
		end
	end
end)

---------------------------------------------------------------------
-- Mascotas: etiqueta "Pet", atributos Creature ("Dog" | "Cat"), OwnerId, Side (-1 izquierda, 1 derecha) y Growl (contador)
---------------------------------------------------------------------
local SIT_AFTER = 3.5

local function groundAt(pos, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(pos + Vector3.new(0, 2.5, 0), Vector3.new(0, -14, 0), params)
	return hit and hit.Position.Y
end

local function petOf(model)
	local pet = pets[model]
	if pet then
		return pet
	end
	local name = model:GetAttribute("Creature")
	if not CreatureRig.Specs[name] then
		return nil
	end
	local count = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") then
			count += 1
		end
	end
	if count < (model:GetAttribute("JointCount") or 1) or not model:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	pet = {Rig = CreatureRig.Read(model, name), Vel = Vector3.zero, Still = 0, Sit = 0, NextGlance = 2, Tilt = 0, Growl = model:GetAttribute("Growl") or 0}
	pets[model] = pet
	return pet
end

local function stepPet(model, pet, dt)
	local owner = Players:GetPlayerByUserId(model:GetAttribute("OwnerId") or 0)
	local char = owner and owner.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or root.Anchored and (root.Position.Y > 90 or root.Position.Y < -60) then
		return
	end
	local rig = pet.Rig
	local k = rig.Scale
	local now = os.clock()
	local side = model:GetAttribute("Side") or 1
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	look = if look.Magnitude > 0.05 then look.Unit else Vector3.new(0, 0, -1)
	local right = Vector3.new(-look.Z, 0, look.X)
	local goal = root.Position + right * (2.6 * side) - look * 2.4
	local floorY = pet.FloorY or (root.Position.Y - 3)
	if now >= (pet.NextGround or 0) then
		pet.NextGround = now + 0.12
		local y = groundAt(pet.Pos or goal, {char, model})
		pet.GroundY = if y and math.abs(y - (root.Position.Y - 3)) < 7 then y else root.Position.Y - 3
	end
	floorY += ((pet.GroundY or floorY) - floorY) * math.min(1, dt * 12)
	pet.FloorY = floorY
	if not pet.Pos or (pet.Pos - root.Position).Magnitude > 26 then
		pet.Pos = goal
		pet.Heading = look
		rig.Plants = {}
	end
	local to = Vector3.new(goal.X - pet.Pos.X, 0, goal.Z - pet.Pos.Z)
	local dist = to.Magnitude
	-- Arranca cuando el dueno ya se alejo y frena al llegar: no va pegado a el como un iman
	if pet.Going then
		pet.Going = dist > 0.7
	else
		pet.Going = dist > 2.4
	end
	local wantSpeed = if pet.Going then math.clamp(dist * 3.1, 3, 25) else 0
	local want = if dist > 0.05 then to.Unit * wantSpeed else Vector3.zero
	pet.Vel = pet.Vel:Lerp(want, 1 - math.exp(-dt * 7))
	pet.Pos = Vector3.new(pet.Pos.X + pet.Vel.X * dt, floorY, pet.Pos.Z + pet.Vel.Z * dt)
	local speed = Vector3.new(pet.Vel.X, 0, pet.Vel.Z).Magnitude
	local facing = if speed > 1 then pet.Vel.Unit elseif pet.Sit > 0.3 then pet.Heading else look
	local turn = pet.Heading:Lerp(facing, 1 - math.exp(-dt * (if speed > 1 then 9 else 3)))
	pet.Heading = if turn.Magnitude > 0.05 then turn.Unit else facing

	pet.Still = if speed < 0.6 then pet.Still + dt else 0
	pet.Sit = if pet.Still > SIT_AFTER then 1 else 0
	-- Mira al dueno, a lo lejos o ladea la cabeza
	if now >= pet.NextGlance then
		pet.NextGlance = now + 1.5 + math.random() * 3.5
		local r = math.random()
		pet.LookOwner = r < 0.5
		pet.LookOff = Vector3.new(math.random() - 0.5, math.random() * 0.25, -1)
		pet.Tilt = if r < 0.18 then (math.random() - 0.5) * 0.9 else 0
	end
	local feet = CFrame.lookAt(pet.Pos, pet.Pos + pet.Heading)
	-- Con un monstruo cerca se pone tenso: baja el cuerpo, deja de mover la cola y lo mira
	local threat, threatDist = nil, 32
	for _, m in ipairs(CollectionService:GetTagged("Monster")) do
		if m:IsDescendantOf(workspace) then
			local d = (m:GetPivot().Position - pet.Pos).Magnitude
			if d < threatDist then
				threat, threatDist = m, d
			end
		end
	end
	local target
	if threat then
		target = threat:GetPivot().Position + Vector3.new(0, 2, 0)
	elseif pet.LookOwner then
		target = root.Position + Vector3.new(0, 1.5, 0)
	else
		target = feet:PointToWorldSpace((pet.LookOff or Vector3.new(0, 0, -1)) * 8 + Vector3.new(0, 1.5 * k, 0))
	end
	local st = rig.State
	st.LookAt, st.Tilt, st.Sit = target, pet.Tilt, if threat then 0 else pet.Sit
	st.Happy = if threat then 0 else (if pet.LookOwner then 1 else 0.4)
	st.Nod = if threat then 0.18 else 0
	rig.Root.CFrame = feet * CFrame.new(0, CreatureRig.RootUp * k, 0)
	CreatureRig.Animate(rig, dt, feet, st, false)
	local growl = model:GetAttribute("Growl") or 0
	if growl ~= pet.Growl then
		pet.Growl = growl
		Sounds.Play("Bark", rig.HeadPart, {Volume = 0.5, PlaybackSpeed = 0.62, Duration = 1.2})
	end
end

RunService.PreSimulation:Connect(function(dt)
	dt = math.min(dt, 0.1)
	for _, model in ipairs(CollectionService:GetTagged("Pet")) do
		if model:IsDescendantOf(workspace) then
			local pet = petOf(model)
			if pet then
				stepPet(model, pet, dt)
			end
		end
	end
	for model in pairs(pets) do
		if not model.Parent then
			pets[model] = nil
		end
	end
end)
