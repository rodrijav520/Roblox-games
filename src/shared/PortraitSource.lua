-- PortraitSource (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > PortraitSource
-- De donde sacan los modelos los retratos del cuaderno (y la carta). El cliente no puede crear un R15 desde una
-- HumanoidDescription, asi que el servidor de la partida (NeighborRig.Init) arma un modelo por vecino y lo deja en
-- ReplicatedStorage.NeighborPortraits/<Id>: anclado, sin scripts ni Humanoid, de pie en el origen mirando hacia -Z
-- (la raiz queda a unos 3 studs del piso, igual que el CharacterBuilder).
--
-- Uso desde un ViewportFrame:
--   local model = PortraitSource.GetPortrait(n.Id)              -- version normal
--   local model = PortraitSource.GetPortrait(n.Id, "Copycat")   -- sonrisa un poco forzada y ojos muy abiertos
--   if model then model.Parent = viewport else <CharacterBuilder.Build(n, false)> end
-- Devuelve nil si el retrato todavia no esta (el servidor los va dejando uno por uno; ver OnPortraitReady).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PortraitSource = {}

local FOLDER = "NeighborPortraits"

local function folder()
	return ReplicatedStorage:FindFirstChild(FOLDER)
end

local function setProps(obj, props)
	for k, v in pairs(props) do
		pcall(function()
			obj[k] = v
		end)
	end
end

-- Cara del Copycat sobre un clon (si la cabeza es dinamica; si no, no cambia nada)
local function copycatFace(model)
	local head = model:FindFirstChild("Head")
	local fc = head and head:FindFirstChildOfClass("FaceControls")
	if fc then
		setProps(fc, {
			LeftLipCornerPuller = 0.6, RightLipCornerPuller = 0.6,
			LeftLipStretcher = 0.3, RightLipStretcher = 0.3,
			LeftCheekRaiser = 0, RightCheekRaiser = 0,
			LeftEyeUpperLidRaiser = 0.35, RightEyeUpperLidRaiser = 0.35,
		})
	end
end

-- Un clon del retrato del vecino, o nil si no esta disponible
-- variant: nil o "Normal" | "Copycat"
function PortraitSource.GetPortrait(neighborId, variant)
	local f = folder()
	local source = f and f:FindFirstChild(neighborId)
	if not source then
		return nil
	end
	local model = source:Clone()
	if variant == "Copycat" then
		copycatFace(model)
	end
	return model, "source"
end

-- true cuando el servidor ya dejo todos los retratos de los vecinos
function PortraitSource.IsReady()
	local f = folder()
	return f ~= nil and f:GetAttribute("Ready") == true
end

-- Espera (hasta timeout segundos) a que esten todos los retratos. Devuelve true si llegaron.
function PortraitSource.WaitReady(timeout)
	local deadline = os.clock() + (timeout or 10)
	while os.clock() < deadline do
		if PortraitSource.IsReady() then
			return true
		end
		task.wait(0.25)
	end
	return PortraitSource.IsReady()
end

-- Avisa cada vez que aparece un retrato nuevo: callback(neighborId). Devuelve un objeto con :Disconnect().
-- Sirve para rehacer una foto que se armo con el CharacterBuilder porque el retrato aun no llegaba.
-- No espera: la carpeta puede tardar (se crea cuando empieza la partida, no al arrancar el servidor).
function PortraitSource.OnPortraitReady(callback)
	local connection = nil
	local function watch(f)
		for _, child in ipairs(f:GetChildren()) do
			task.spawn(callback, child.Name)
		end
		connection = f.ChildAdded:Connect(function(child)
			callback(child.Name)
		end)
	end
	local f = folder()
	if f then
		watch(f)
	else
		connection = ReplicatedStorage.ChildAdded:Connect(function(child)
			if child.Name == FOLDER then
				connection:Disconnect()
				watch(child)
			end
		end)
	end
	local handle = {}
	function handle:Disconnect()
		connection:Disconnect()
	end
	return handle
end

return PortraitSource
