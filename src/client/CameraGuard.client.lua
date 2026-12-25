-- CameraGuard (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > CameraGuard
-- La camara no se mete adentro de los muebles. Los estantes, gondolas y muebles chocan con cajas lisas invisibles (para que
-- nadie los trepe), y la camara de Roblox ignora lo invisible: dandole la espalda a un estante quedaba entre las repisas.
-- Aqui, despues de la camara de siempre, se lanza una esfera desde la cabeza hacia la camara contra esas cajas y, si topa,
-- la camara se acerca. Va despues de CameraMood (+1) y DreadCamera (+3), que tambien la mueven. No cambia nada del mapa. Vale tambien para quien esta de espectador.

local RunService = game:GetService("RunService")

-- Cajas invisibles que tapan (nombres que pone map/BuildMap.lua)
local SOLID = {
	ShelfCollider = true, Root = true, Collision = true, Fridge = true, YardWall = true,
	DumpsterBlock = true, BagBlock = true, GasBlock = true, CrateBlock = true, TireBlock = true, CartBlock = true,
	PalletBlock = true, IceBlock = true, TreeBlock = true,
}
-- Las del patio llegan mas arriba que lo que se ve: de ahi para arriba la camara pasa
local TOP = {
	YardWall = 9.6, DumpsterBlock = 5.2, BagBlock = 2.6, GasBlock = 5, CrateBlock = 3.4, TireBlock = 3.2, CartBlock = 3.6,
	PalletBlock = 3.6, IceBlock = 6.4,
}
local RADIUS = 0.35
local SKIN = 0.15
local HIDE_FROM, HIDE_TO = 2, 0.8 -- distancia a la que el personaje empieza a hacerse transparente y a la que ya no se ve

-- Techo de la tienda y sus cuartos (map/BuildMap.lua: H = 12). Trepado en un mueble la camara quedaba adentro de la losa y se
-- veia todo sin techo: aqui nunca pasa de CEILING mientras el personaje este bajo techo.
local CEILING = 11.45
local INDOORS = {{-34.4, 34.4, 7, 21.4}, {-21, 21, -8.4, 21.4}} -- x0, x1, z0, z1
local function underRoof(p)
	if p.Y > 14 or p.Y < -2 then
		return false
	end
	for _, r in ipairs(INDOORS) do
		if p.X > r[1] and p.X < r[2] and p.Z > r[3] and p.Z < r[4] then
			return true
		end
	end
	return false
end

local store = workspace:WaitForChild("Store")
local cast = RaycastParams.new()
cast.FilterType = Enum.RaycastFilterType.Include
local solids = {}
local dirty = true

local function consider(inst)
	if inst:IsA("BasePart") and SOLID[inst.Name] and inst.CanCollide then
		table.insert(solids, inst)
		dirty = true
	end
end

-- El mapa se puede rehacer entre noches y con streaming llega por partes
local function watch(root)
	store = root
	table.clear(solids)
	dirty = true
	for _, d in ipairs(root:GetDescendants()) do
		consider(d)
	end
	root.DescendantAdded:Connect(consider)
end
watch(store)
workspace.ChildAdded:Connect(function(child)
	if child.Name == "Store" then
		watch(child)
	end
end)

-- Partes del cuerpo que se mira (el propio o el de un companero) para esconderlo si la camara queda pegada
local body, bodyParts, shown = nil, {}, 0
local function setHidden(value)
	if math.abs(value - shown) < 0.02 then
		return
	end
	shown = value
	for _, p in ipairs(bodyParts) do
		if p.Parent then
			p.LocalTransparencyModifier = value
		end
	end
end
local function follow(model)
	if model == body then
		return
	end
	setHidden(0)
	body = model
	table.clear(bodyParts)
	if model then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(bodyParts, d)
			end
		end
	end
end

local function belowCeiling()
	local cam = workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom or cam.CFrame.Position.Y <= CEILING or not underRoof(cam.Focus.Position) then
		return
	end
	local at, from = cam.CFrame.Position, cam.Focus.Position
	-- Se acerca por la misma linea hasta quedar bajo el techo; si el personaje mismo esta pegado al techo, baja derecho
	if from.Y < CEILING - 0.3 then
		at = from:Lerp(at, (CEILING - from.Y) / (at.Y - from.Y))
	else
		at = Vector3.new(at.X, CEILING, at.Z)
	end
	cam.CFrame = cam.CFrame.Rotation + at
end

RunService:BindToRenderStep("CameraCeiling", Enum.RenderPriority.Camera.Value + 5, belowCeiling)
RunService:BindToRenderStep("CameraGuard", Enum.RenderPriority.Camera.Value + 4, function()
	local cam = workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom or #solids == 0 then
		setHidden(0)
		return
	end
	local from = cam.Focus.Position
	local back = cam.CFrame.Position - from
	local dist = back.Magnitude
	if dist < 0.7 or dist > 60 then
		setHidden(0)
		return
	end
	if dirty then
		dirty = false
		cast.FilterDescendantsInstances = solids
	end
	local list = nil
	local allowed = nil
	for _ = 1, 4 do
		local hit = workspace:Spherecast(from, RADIUS, back, cast)
		if not hit then
			break
		end
		local top = TOP[hit.Instance.Name]
		if top and hit.Position.Y > top then
			-- Pasa por encima de lo que se ve: se ignora esa caja solo en esta vuelta
			list = list or table.clone(solids)
			local i = table.find(list, hit.Instance)
			if i then
				table.remove(list, i)
			end
			cast.FilterDescendantsInstances = list
		else
			allowed = math.max(hit.Distance - SKIN, 0.2)
			break
		end
	end
	if list then
		cast.FilterDescendantsInstances = solids
	end
	if not allowed or allowed >= dist then
		setHidden(0)
		return
	end
	cam.CFrame = cam.CFrame.Rotation + from + back.Unit * allowed
	local subject = cam.CameraSubject
	follow(if subject and subject:IsA("Humanoid") then subject.Parent else nil)
	setHidden(math.clamp((HIDE_FROM - allowed) / (HIDE_FROM - HIDE_TO), 0, 1))
end)
