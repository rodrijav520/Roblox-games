-- NeighborRig (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > NeighborRig
-- Vecinos realistas: cada uno es un R15 de verdad (Players:CreateHumanoidModelFromDescription, solo funciona en el
-- servidor) con cuerpo y cabeza dinamica de los paquetes gratis de Roblox, pelo/lentes/gorra del catalogo, ropa por color
-- y animaciones R15 estandar. Si algo falla (sin internet en Studio, bundle que no carga) se usa el armado con piezas
-- (CharacterBuilder + PartsRig) para que el juego nunca se rompa.
--
-- API (la usa CustomerService):
--   NeighborRig.Create(look, isCopycat) -> rig   (rig.Model, rig.Head, rig.Kind = "R15" | "Parts")
--   rig:SetRoot(cf)            cf = CFrame de pie con el torso 3 studs sobre el piso (igual que antes)
--   rig:SetMoving(bool, speed) speed en studs/s, para acompasar la animacion de caminar
--   rig:SetAtWindow(bool)      al llegar a la ventanilla saluda y se queda esperando
--   rig:SetPetVisible(bool)    la mascota solo se ve en la repisa de la ventanilla
--   rig:Destroy()
--   NeighborRig.Init()         precalienta bundles, plantillas y retratos (ReplicatedStorage.NeighborPortraits).
--                              Solo lo llama el servidor que va a jugar (CustomerService.Prepare): la sala no arma modelos.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local AssetService = game:GetService("AssetService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CharacterBuilder = require(Shared:WaitForChild("CharacterBuilder"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local PartsRig = require(script.Parent:WaitForChild("PartsRig"))

local NeighborRig = {}

---------------------------------------------------------------------
-- Catalogo
---------------------------------------------------------------------
-- Bundles gratis: cuerpos y cabezas dinamicas (con cara animada)
local BODY_BUNDLE = {Man = 238, Woman = 239, CityWoman = 337}
local FACE_BUNDLE = {Man = 949, Woman = 948}

local HAIR = {
	Pal = 63690008, Brown = 62234425, Blonde = 376526888, Charmer = 376548738, LongRed = 2956239660,
	BraidedBlack = 7193454569, BraidedBrown = 9244150641, Beautiful = 16630147, DownToEarth = 1772336109,
}
local GLASSES = {Reading = 4197739997, Nerd = 11884330, ThinRound = 12014310349}
-- Las gorras de beisbol se pierden bajo el pelo: Cap solo para quien no tiene (Mr. Hank)
-- Solo armazones oscuros: los dorados finos no se notaban y los lentes son una pista
local HATS = {Cap = 607702162, BlackTrendy = 4904891637, WhiteTrendy = 4904907858, Beanie = 5945411921}
local BEARD = {Stubble = 4995497755, Full = 6351051364}

local GRAY_HAIR = Color3.fromRGB(190, 190, 190)

-- Una ficha por vecino (Config.Neighbors dice si lleva lentes o gorra; aqui van los modelos concretos).
-- Glasses y Hat se usan tanto para el vecino real como para el Copycat al que se le agrega ese detalle.
-- Sleeves: "Long" = brazos del color de la camisa, "Short" = antebrazos de piel.
local STYLES = {
	MrTony = {Body = "Man", Face = "Man", Hair = HAIR.Brown, Glasses = GLASSES.Nerd, Hat = HATS.BlackTrendy, Beard = BEARD.Stubble, Sleeves = "Short"},
	MrsMartha = {Body = "Woman", Face = "Woman", Hair = HAIR.Beautiful, Glasses = GLASSES.Reading, Hat = HATS.Beanie, Sleeves = "Long"},
	Louie = {Body = "Man", Face = "Man", Hair = HAIR.Pal, Glasses = GLASSES.ThinRound, Hat = HATS.Beanie, Sleeves = "Short", Scale = 0.97},
	MrsRose = {Body = "Woman", Face = "Woman", Hair = HAIR.LongRed, Glasses = GLASSES.Reading, Hat = HATS.Beanie, Sleeves = "Short"},
	MrJoe = {Body = "Man", Face = "Man", Hair = HAIR.Charmer, Glasses = GLASSES.ThinRound, Hat = HATS.BlackTrendy, Beard = BEARD.Full, Sleeves = "Long", Scale = 1.03},
	MissJune = {Body = "CityWoman", Face = "Woman", Hair = HAIR.BraidedBrown, Glasses = GLASSES.ThinRound, Hat = HATS.WhiteTrendy, Sleeves = "Short", Scale = 0.98},
	Ned = {Body = "Man", Face = "Man", Hair = HAIR.Blonde, Glasses = GLASSES.Nerd, Hat = HATS.Beanie, Sleeves = "Short"},
	MrsTheresa = {Body = "Woman", Face = "Woman", Hair = HAIR.BraidedBlack, Glasses = GLASSES.Reading, Hat = HATS.Beanie, Sleeves = "Long"},
	MrBob = {Body = "Man", Face = "Man", Hair = HAIR.Brown, Glasses = GLASSES.Nerd, Hat = HATS.BlackTrendy, Beard = BEARD.Stubble, Sleeves = "Short"},
	Penny = {Body = "Woman", Face = "Woman", Hair = HAIR.DownToEarth, Glasses = GLASSES.Nerd, Hat = HATS.WhiteTrendy, Sleeves = "Short", Scale = 0.98},
	ProfRay = {Body = "Man", Face = "Man", Hair = HAIR.Pal, Glasses = GLASSES.Reading, Hat = HATS.Beanie, Beard = BEARD.Full, Sleeves = "Long"},
	-- Grandpa Gus: mas bajo, de pelo gris
	GrandpaGus = {Body = "Man", Face = "Man", Hair = HAIR.Brown, HairTint = GRAY_HAIR, Glasses = GLASSES.Reading, Hat = HATS.BlackTrendy, Sleeves = "Long", Scale = 0.95},
	-- Ronda 7: ocho vecinos mas. Mismos ids de catalogo, combinados distinto y con HairTint para cambiar el color de pelo.
	-- Bald = sin pelo (solo barba o gorra).
	MsDiana = {Body = "Woman", Face = "Woman", Hair = HAIR.Beautiful, HairTint = Color3.fromRGB(42, 30, 24), Glasses = GLASSES.Nerd, Hat = HATS.WhiteTrendy, Sleeves = "Short"},
	MrHank = {Body = "Man", Face = "Man", Bald = true, Glasses = GLASSES.Reading, Hat = HATS.Cap, Beard = BEARD.Full, Sleeves = "Long", Scale = 1.06},
	Lily = {Body = "CityWoman", Face = "Woman", Hair = HAIR.DownToEarth, HairTint = Color3.fromRGB(214, 170, 96), Glasses = GLASSES.Nerd, Hat = HATS.Beanie, Sleeves = "Short", Scale = 0.96},
	Sam = {Body = "Man", Face = "Man", Hair = HAIR.Blonde, HairTint = Color3.fromRGB(172, 88, 46), Glasses = GLASSES.Nerd, Hat = HATS.BlackTrendy, Sleeves = "Short", Scale = 0.88},
	MrsChen = {Body = "Woman", Face = "Woman", Hair = HAIR.LongRed, HairTint = Color3.fromRGB(22, 20, 22), Glasses = GLASSES.Reading, Hat = HATS.Beanie, Sleeves = "Long", Scale = 0.97},
	DrPatel = {Body = "Man", Face = "Man", Hair = HAIR.Charmer, HairTint = Color3.fromRGB(28, 24, 22), Glasses = GLASSES.Reading, Hat = HATS.BlackTrendy, Sleeves = "Long", Scale = 1.02},
	MrOmar = {Body = "Man", Face = "Man", Hair = HAIR.Pal, HairTint = Color3.fromRGB(34, 28, 24), Glasses = GLASSES.ThinRound, Hat = HATS.BlackTrendy, Beard = BEARD.Stubble, Sleeves = "Short"},
	GrannyMae = {Body = "Woman", Face = "Woman", Hair = HAIR.DownToEarth, HairTint = Color3.fromRGB(228, 228, 228), Glasses = GLASSES.Reading, Hat = HATS.Beanie, Sleeves = "Long", Scale = 0.92},
	-- Ronda 9: cuatro vecinos mas, con los mismos ids de catalogo combinados distinto
	MrFrank = {Body = "Man", Face = "Man", Hair = HAIR.Charmer, HairTint = Color3.fromRGB(202, 198, 190), Glasses = GLASSES.Reading, Hat = HATS.WhiteTrendy, Beard = BEARD.Stubble, Sleeves = "Long", Scale = 0.99},
	NurseKim = {Body = "CityWoman", Face = "Woman", Hair = HAIR.BraidedBlack, HairTint = Color3.fromRGB(96, 40, 30), Glasses = GLASSES.ThinRound, Hat = HATS.WhiteTrendy, Sleeves = "Short"},
	Rico = {Body = "Man", Face = "Man", Hair = HAIR.Blonde, HairTint = Color3.fromRGB(40, 30, 24), Glasses = GLASSES.Nerd, Hat = HATS.Beanie, Sleeves = "Short", Scale = 0.91},
	MrsDolores = {Body = "Woman", Face = "Woman", Hair = HAIR.Brown, HairTint = Color3.fromRGB(128, 62, 48), Glasses = GLASSES.Reading, Hat = HATS.BlackTrendy, Sleeves = "Long", Scale = 0.94},
	-- Ms. Alice (la visita final de la noche 5): chal, falda larga y moño gris
	Licha = {Body = "Woman", Face = "Woman", Hair = HAIR.Beautiful, HairTint = GRAY_HAIR, Glasses = GLASSES.Reading, Hat = HATS.Beanie, Sleeves = "Long", Scale = 0.96, IsAlice = true},
}

local BLACK = Color3.fromRGB(18, 18, 20)
local SHOE = Color3.fromRGB(45, 38, 34)
local BELT = Color3.fromRGB(60, 42, 30)
local BUCKLE = Color3.fromRGB(190, 170, 110)
local SUB_HAIR = Color3.fromRGB(70, 45, 28)
local SUB_HAT = Color3.fromRGB(170, 40, 35)
local SHAWL = Color3.fromRGB(115, 38, 62)

local CLASSIC_FACE = 7074786 -- carita sonriente de Roblox (solo si la cabeza no es dinamica)

local ANIM_WALK = "rbxassetid://507777826"
local ANIM_IDLE = "rbxassetid://507766666"
local ANIM_WAVE = "rbxassetid://507770239"
local WALK_ANIM_SPEED = 14.5 -- velocidad (studs/s) a la que la animacion de caminar va a ritmo 1

local RETRY_SECONDS = 60
local CREATE_TIMEOUT = 25
local VISIT_WAIT = 12 -- cuanto espera NewVisit una plantilla antes de usar el plan B

local BODY_PARTS = {
	"Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm",
	"RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}

local function darker(c, f)
	return c:Lerp(Color3.new(0, 0, 0), f)
end

---------------------------------------------------------------------
-- Cache con reintento (los bundles y las plantillas se piden una sola vez)
---------------------------------------------------------------------
local bundleCache, bundleFailedAt, bundleBusy = {}, {}, {}
local templates, templateFailedAt, templateBusy = {}, {}, {}
local activeBuilds = 0

-- Slot de HumanoidDescription segun el tipo de asset del catalogo
local SLOT_BY_ASSET_TYPE = {[17] = "Head", [79] = "Head", [27] = "Torso", [28] = "RightArm", [29] = "LeftArm", [30] = "LeftLeg", [31] = "RightLeg"}

local function slotFor(item)
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(item.Id, Enum.InfoType.Asset)
	end)
	if ok and info and info.AssetTypeId then
		return SLOT_BY_ASSET_TYPE[info.AssetTypeId], info.AssetTypeId == 79
	end
	-- Sin GetProductInfo: se adivina por el nombre
	local n = string.lower(item.Name or "")
	for pattern, slot in pairs({["left arm"] = "LeftArm", ["right arm"] = "RightArm", ["left leg"] = "LeftLeg", ["right leg"] = "RightLeg", ["torso"] = "Torso", ["head"] = "Head"}) do
		if string.find(n, pattern, 1, true) then
			return slot, false
		end
	end
	return nil, false
end

-- Devuelve {Head = id, HeadDynamic = bool, Torso = id, LeftArm = ..., ...} o nil
local function getBundle(bundleId)
	local cached = bundleCache[bundleId]
	if cached then
		return cached
	end
	if cached == false and os.clock() - (bundleFailedAt[bundleId] or 0) < RETRY_SECONDS then
		return nil
	end
	if bundleBusy[bundleId] then
		local waited = 0
		while bundleBusy[bundleId] and waited < 30 do
			task.wait(0.1)
			waited = waited + 0.1
		end
		return bundleCache[bundleId] or nil
	end
	bundleBusy[bundleId] = true
	local result
	local ok, err = pcall(function()
		local details = AssetService:GetBundleDetailsAsync(bundleId)
		local parts = {}
		for _, item in ipairs(details.Items or {}) do
			if item.Type == "Asset" then
				local slot, dynamic = slotFor(item)
				if slot and not parts[slot] then
					parts[slot] = item.Id
					if slot == "Head" then
						parts.HeadDynamic = dynamic
					end
				end
			end
		end
		result = parts
	end)
	bundleBusy[bundleId] = nil
	if not ok or not result then
		warn("[NeighborRig] bundle " .. tostring(bundleId) .. " no cargo: " .. tostring(err))
		bundleCache[bundleId] = false
		bundleFailedAt[bundleId] = os.clock()
		return nil
	end
	bundleCache[bundleId] = result
	return result
end

---------------------------------------------------------------------
-- Piezas finas soldadas (botones, cuello, cinturon, plan B de accesorios)
---------------------------------------------------------------------
local function weldPart(model, base, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = size.Magnitude > 0.6
	p.CFrame = cf
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = base
	weld.Part1 = p
	weld.Parent = p
	p.Parent = model
	return p
end

-- Lentes de piezas (si el accesorio del catalogo no carga). Medidas relativas al tamano de la cabeza.
local function addPartGlasses(model, head)
	local s = head.Size.X / 1.4
	local front = -(head.Size.Z / 2 + 0.02)
	local eyeX = 0.27 * s
	local y = 0.13 * s
	for _, side in ipairs({-1, 1}) do
		local cx = side * eyeX
		local function at(dx, dy)
			return head.CFrame * CFrame.new(cx + dx, y + dy, front)
		end
		weldPart(model, head, "SubGlassesTop", Vector3.new(0.42 * s, 0.07 * s, 0.04), at(0, 0.12 * s), BLACK)
		weldPart(model, head, "SubGlassesBottom", Vector3.new(0.42 * s, 0.05 * s, 0.04), at(0, -0.13 * s), BLACK)
		weldPart(model, head, "SubGlassesSide", Vector3.new(0.05 * s, 0.3 * s, 0.04), at(side * 0.19 * s, 0), BLACK)
		weldPart(model, head, "SubGlassesSide", Vector3.new(0.05 * s, 0.3 * s, 0.04), at(-side * 0.19 * s, 0), BLACK)
		weldPart(model, head, "SubLens", Vector3.new(0.34 * s, 0.2 * s, 0.02), at(0, 0), Color3.fromRGB(190, 215, 235),
			{Material = Enum.Material.Glass, Transparency = 0.55})
		weldPart(model, head, "SubGlassesArm", Vector3.new(0.04, 0.05, 0.75 * s),
			head.CFrame * CFrame.new(side * (head.Size.X / 2 + 0.01), y + 0.07 * s, front + 0.4 * s), BLACK)
	end
	weldPart(model, head, "SubGlassesBridge", Vector3.new(2 * eyeX - 0.38 * s, 0.05 * s, 0.04),
		head.CFrame * CFrame.new(0, y + 0.07 * s, front), BLACK)
end

-- Gorra de piezas
local function addPartHat(model, head)
	local s = head.Size.X / 1.4
	local top = head.Size.Y / 2
	weldPart(model, head, "SubHatTop", Vector3.new(head.Size.X * 1.08, 0.45 * s, head.Size.Z * 1.08),
		head.CFrame * CFrame.new(0, top + 0.05 * s, 0.02), SUB_HAT, {Material = Enum.Material.Fabric})
	weldPart(model, head, "SubHatBand", Vector3.new(head.Size.X * 1.1, 0.12 * s, head.Size.Z * 1.1),
		head.CFrame * CFrame.new(0, top - 0.14 * s, 0.02), darker(SUB_HAT, 0.4), {Material = Enum.Material.Fabric})
	weldPart(model, head, "SubHatBrim", Vector3.new(head.Size.X * 0.95, 0.1 * s, 0.8 * s),
		head.CFrame * CFrame.new(0, top - 0.1 * s, -(head.Size.Z / 2 + 0.3 * s)), SUB_HAT, {Material = Enum.Material.Fabric})
end

-- Pelo de piezas
local function addPartHair(model, head, color)
	local s = head.Size.X / 1.4
	local top = head.Size.Y / 2
	local mat = {Material = Enum.Material.Fabric}
	weldPart(model, head, "SubHairTop", Vector3.new(head.Size.X * 1.05, 0.34 * s, head.Size.Z * 1.05),
		head.CFrame * CFrame.new(0, top, 0.02), color, mat)
	weldPart(model, head, "SubHairBack", Vector3.new(head.Size.X * 0.98, head.Size.Y * 0.7, 0.3 * s),
		head.CFrame * CFrame.new(0, top - head.Size.Y * 0.35, head.Size.Z / 2 + 0.05), color, mat)
	for _, side in ipairs({-1, 1}) do
		weldPart(model, head, "SubHairSide", Vector3.new(0.16 * s, head.Size.Y * 0.4, head.Size.Z * 0.6),
			head.CFrame * CFrame.new(side * (head.Size.X / 2 + 0.01), top - head.Size.Y * 0.25, 0.2 * s), color, mat)
	end
end

---------------------------------------------------------------------
-- Plantilla: un R15 por vecino y combinacion de lentes/gorra (se clona en cada visita)
---------------------------------------------------------------------
local function countAccessories(model)
	local count = {Total = 0, Hair = 0, Hat = 0, Face = 0}
	for _, a in ipairs(model:GetChildren()) do
		if a:IsA("Accessory") then
			count.Total = count.Total + 1
			local t = a.AccessoryType
			if t == Enum.AccessoryType.Hair then
				count.Hair = count.Hair + 1
			elseif t == Enum.AccessoryType.Hat then
				count.Hat = count.Hat + 1
			elseif t == Enum.AccessoryType.Face then
				count.Face = count.Face + 1
			end
		end
	end
	return count
end

local function createModel(desc)
	local result, done = nil, false
	task.spawn(function()
		local ok, res = pcall(function()
			return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		end)
		if ok then
			result = res
		else
			warn("[NeighborRig] CreateHumanoidModelFromDescription fallo: " .. tostring(res))
		end
		done = true
	end)
	local waited = 0
	while not done and waited < CREATE_TIMEOUT do
		task.wait(0.1)
		waited = waited + 0.1
	end
	return result
end

-- Une los ids que no son nil en el formato de HumanoidDescription ("1,2,3")
local function ids(...)
	local out = {}
	for i = 1, select("#", ...) do
		local id = select(i, ...)
		if id then
			table.insert(out, tostring(id))
		end
	end
	return table.concat(out, ",")
end

local function buildTemplate(style, withGlasses, withHat, skin)
	local body = getBundle(BODY_BUNDLE[style.Body])
	if not body or not (body.Torso and body.LeftArm and body.RightArm and body.LeftLeg and body.RightLeg) then
		return nil
	end
	local face = getBundle(FACE_BUNDLE[style.Face])
	local dynamicHead = face ~= nil and face.Head ~= nil and face.HeadDynamic == true

	local desc = Instance.new("HumanoidDescription")
	desc.Torso = body.Torso
	desc.LeftArm = body.LeftArm
	desc.RightArm = body.RightArm
	desc.LeftLeg = body.LeftLeg
	desc.RightLeg = body.RightLeg
	if dynamicHead then
		desc.Head = face.Head
		desc.Face = 0
	else
		desc.Head = body.Head or 0
		desc.Face = CLASSIC_FACE
	end
	local scale = style.Scale or 1
	desc.HeightScale = scale
	desc.WidthScale = scale
	desc.DepthScale = scale
	desc.HeadScale = 1
	desc.HairAccessory = ids(if style.Bald then nil else style.Hair)
	desc.HatAccessory = ids(if withHat then style.Hat else nil)
	desc.FaceAccessory = ids(if withGlasses then style.Glasses else nil, style.Beard)
	local c = skin or Color3.fromRGB(200, 150, 110)
	desc.HeadColor, desc.TorsoColor = c, c
	desc.LeftArmColor, desc.RightArmColor, desc.LeftLegColor, desc.RightLegColor = c, c, c, c

	local model = createModel(desc)
	if not model then
		-- Plan B: sin accesorios de catalogo (los accesorios de piezas los suplen)
		desc.HairAccessory, desc.HatAccessory, desc.FaceAccessory = "", "", ""
		model = createModel(desc)
	end
	desc:Destroy()
	if not model then
		return nil
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp then
		model:Destroy()
		return nil
	end
	for _, name in ipairs(BODY_PARTS) do
		if not model:FindFirstChild(name) then
			warn("[NeighborRig] al R15 de " .. tostring(style.Body) .. " le falta " .. name)
			model:Destroy()
			return nil
		end
	end

	model.Name = "Customer"
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("BodyColors") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			d:Destroy()
		end
	end

	-- Cuerpo liso: el color de la ropa es la pista del juego, asi que se quitan las texturas del torso y las extremidades
	for _, name in ipairs(BODY_PARTS) do
		if name ~= "Head" then
			local part = model[name]
			if part:IsA("MeshPart") then
				part.TextureID = ""
			end
			for _, child in ipairs(part:GetChildren()) do
				if child:IsA("SurfaceAppearance") then
					child:Destroy()
				end
			end
			part.Material = Enum.Material.SmoothPlastic
		end
	end

	local head = model.Head
	local ut, lt = model.UpperTorso, model.LowerTorso

	-- Accesorios: pelo gris si toca, y piezas de reemplazo si el catalogo no los cargo
	local count = countAccessories(model)
	for _, a in ipairs(model:GetChildren()) do
		if a:IsA("Accessory") then
			local handle = a:FindFirstChild("Handle")
			if handle and style.HairTint and a.AccessoryType == Enum.AccessoryType.Hair then
				if handle:IsA("MeshPart") then
					handle.TextureID = ""
				end
				for _, m in ipairs(handle:GetChildren()) do
					if m:IsA("SpecialMesh") then
						m.TextureId = ""
					elseif m:IsA("SurfaceAppearance") then
						m:Destroy()
					end
				end
				handle.Color = style.HairTint
			end
			if handle then
				handle.CanCollide = false
				handle.CanQuery = false
				handle.CanTouch = false
			end
		end
	end
	local expectedTotal = (if style.Bald then 0 else 1) + (if withHat then 1 else 0) + (if withGlasses then 1 else 0) + (if style.Beard then 1 else 0)
	if count.Total < expectedTotal then
		if count.Hair == 0 and not style.Bald then
			addPartHair(model, head, style.HairTint or SUB_HAIR)
		end
		if withHat and count.Hat == 0 then
			addPartHat(model, head)
		end
		local faceExpected = (if withGlasses then 1 else 0) + (if style.Beard then 1 else 0)
		if withGlasses and count.Face < faceExpected then
			addPartGlasses(model, head)
		end
	end

	-- Detalle de la camisa: cuello, botones; cinturon en la cintura
	weldPart(model, ut, "Collar", Vector3.new(0.16, 1.05, 0.85),
		ut.CFrame * CFrame.new(0, ut.Size.Y / 2 - 0.04, 0.02) * CFrame.Angles(0, 0, math.rad(90)), Color3.new(1, 1, 1),
		{Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic})
	for i = 0, 2 do
		weldPart(model, ut, "Button", Vector3.new(0.1, 0.1, 0.1),
			ut.CFrame * CFrame.new(0, ut.Size.Y * 0.3 - i * ut.Size.Y * 0.25, -(ut.Size.Z / 2 + 0.01)), Color3.new(1, 1, 1),
			{Shape = Enum.PartType.Ball})
	end
	weldPart(model, lt, "Belt", Vector3.new(lt.Size.X + 0.05, 0.17, lt.Size.Z + 0.05),
		lt.CFrame * CFrame.new(0, lt.Size.Y / 2 - 0.07, 0), BELT, {Material = Enum.Material.Leather})
	weldPart(model, lt, "Buckle", Vector3.new(0.28, 0.17, 0.05),
		lt.CFrame * CFrame.new(0, lt.Size.Y / 2 - 0.07, -(lt.Size.Z / 2 + 0.04)), BUCKLE, {Material = Enum.Material.Metal})

	if style.IsAlice then
		-- Chal sobre los hombros, falda larga, moño gris y, como pista, una esquina de bolsa plastica
		weldPart(model, ut, "Shawl", Vector3.new(ut.Size.X + 0.55, 0.95, ut.Size.Z + 0.35),
			ut.CFrame * CFrame.new(0, ut.Size.Y / 2 - 0.45, 0), SHAWL, {Material = Enum.Material.Fabric})
		for _, side in ipairs({-1, 1}) do
			weldPart(model, ut, "ShawlDrape", Vector3.new(0.6, 1.4, 0.14),
				ut.CFrame * CFrame.new(side * 0.55, ut.Size.Y / 2 - 1.2, -(ut.Size.Z / 2 + 0.2)), SHAWL, {Material = Enum.Material.Fabric})
		end
		weldPart(model, lt, "Skirt", Vector3.new(lt.Size.X + 0.3, 1.35, lt.Size.Z + 0.3),
			lt.CFrame * CFrame.new(0, -0.75, 0), Color3.new(1, 1, 1), {Material = Enum.Material.SmoothPlastic})
		weldPart(model, head, "Bun", Vector3.new(0.6, 0.6, 0.6),
			head.CFrame * CFrame.new(0, head.Size.Y * 0.38, head.Size.Z * 0.5), GRAY_HAIR,
			{Shape = Enum.PartType.Ball, Material = Enum.Material.Fabric})
		weldPart(model, lt, "BagCorner", Vector3.new(0.45, 0.6, 0.45), lt.CFrame * CFrame.new(lt.Size.X / 2 + 0.1, 0, 0.35),
			Color3.fromRGB(240, 240, 232), {Material = Enum.Material.Fabric, Transparency = 0.1})
		weldPart(model, lt, "BagKnot", Vector3.new(0.15, 0.25, 0.15), lt.CFrame * CFrame.new(lt.Size.X / 2 + 0.1, 0.4, 0.4),
			Color3.fromRGB(230, 230, 222), {Material = Enum.Material.Fabric})
	end

	-- Fisica y humanoide: el vecino camina por CFrame (raiz anclada), asi que no hay colisiones ni cambios de estado
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Anchored = false
		end
	end
	hrp.Anchored = true
	model.PrimaryPart = hrp
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0
	humanoid.BreakJointsOnDeath = false
	humanoid.AutoRotate = false
	humanoid.WalkSpeed = 0
	pcall(function()
		humanoid.EvaluateStateMachine = false
	end)
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end

	-- Medidas: altura de la raiz sobre los pies, y donde cae el hombro (para el perico)
	local function feetBottom(part)
		local rel = hrp.CFrame:ToObjectSpace(part.CFrame)
		return rel.Y - part.Size.Y / 2
	end
	local height = -math.min(feetBottom(model.LeftFoot), feetBottom(model.RightFoot))
	if height < 2.2 or height > 4.5 then
		height = math.max(2.2, humanoid.HipHeight + hrp.Size.Y / 2)
	end
	model:SetAttribute("RootHeight", height)
	local utRel = hrp.CFrame:ToObjectSpace(ut.CFrame)
	model:SetAttribute("Shoulder", Vector3.new(ut.Size.X / 2 + 0.05, utRel.Y + ut.Size.Y / 2 + height + 0.2, 0.05))
	model:SetAttribute("DynamicHead", dynamicHead)
	return model
end

local function templateKey(style, id, withGlasses, withHat)
	return id .. "|" .. (if withGlasses then "g" else "-") .. (if withHat then "h" else "-")
end

-- Crea la plantilla si falta. Se puede llamar desde varios hilos: solo uno la arma.
local function ensureTemplate(style, id, skin, withGlasses, withHat)
	local key = templateKey(style, id, withGlasses, withHat)
	if templates[key] or templateBusy[key] then
		return
	end
	if templates[key] == false and os.clock() - (templateFailedAt[key] or 0) < RETRY_SECONDS then
		return
	end
	templateBusy[key] = true
	while activeBuilds >= 2 do
		task.wait(0.1)
	end
	activeBuilds = activeBuilds + 1
	local ok, result = pcall(buildTemplate, style, withGlasses, withHat, skin)
	activeBuilds = activeBuilds - 1
	templateBusy[key] = nil
	if ok and result then
		templates[key] = result
	else
		if not ok then
			warn("[NeighborRig] plantilla " .. key .. " fallo: " .. tostring(result))
		end
		templates[key] = false
		templateFailedAt[key] = os.clock()
	end
end

-- Espera la plantilla hasta maxWait segundos. nil = usar el plan B.
local function awaitTemplate(look, style, maxWait)
	local id = look.Id or "?"
	local withGlasses, withHat = look.Glasses == true, look.Hat == true
	local key = templateKey(style, id, withGlasses, withHat)
	if templates[key] == false and os.clock() - (templateFailedAt[key] or 0) >= RETRY_SECONDS then
		templates[key] = nil
	end
	if templates[key] == nil and not templateBusy[key] then
		task.spawn(ensureTemplate, style, id, look.Skin, withGlasses, withHat)
	end
	local waited = 0
	while true do
		local t = templates[key]
		if t then
			return t
		elseif t == false then
			return nil
		end
		if waited >= maxWait then
			return nil
		end
		task.wait(0.1)
		waited = waited + 0.1
	end
end

---------------------------------------------------------------------
-- Ropa por color: camisa, pantalon, piel, zapatos
---------------------------------------------------------------------
-- Tela, mezclilla o piel de cada pieza (ReplicatedStorage.Assets.Cloth, un SurfaceAppearance por tipo).
-- Ademas de verse mejor, es necesario: sin SurfaceAppearance, un Humanoid pinta cada extremidad completa de un solo
-- color y las manos salian del color de la camisa y la cadera tambien.
local warnedCloth = false
local function wearTexture(part, kind, color)
	local old = part:FindFirstChildOfClass("SurfaceAppearance")
	if old then
		old:Destroy()
	end
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Cloth")
	local source = folder and folder:FindFirstChild(kind)
	if not source then
		if not warnedCloth then
			warnedCloth = true
			warn("[NeighborRig] falta Assets.Cloth." .. kind .. ": la ropa se vera lisa y con colores mezclados")
		end
		return
	end
	local surface = source:Clone()
	surface.Color = color
	surface.Parent = part
end

local function applyOutfit(model, look, style)
	local skin = look.Skin or Color3.fromRGB(200, 150, 110)
	local shirt = Config.Colors[look.Shirt] or Color3.new(1, 1, 1)
	local pants = Config.Colors[look.Pants] or Color3.new(0.2, 0.2, 0.2)
	local shirtDark = darker(shirt, 0.22)

	local function paint(name, color, cloth)
		local p = model:FindFirstChild(name)
		if p then
			p.Color = color
			if cloth then
				wearTexture(p, cloth, color)
			end
		end
	end
	paint("Head", skin)
	paint("UpperTorso", shirt, "Shirt")
	paint("LowerTorso", pants, "Pants")
	local long = style.Sleeves == "Long"
	for _, side in ipairs({"Left", "Right"}) do
		paint(side .. "UpperArm", shirt, "Shirt")
		paint(side .. "LowerArm", if long then shirt else skin, if long then "Shirt" else "Skin")
		paint(side .. "Hand", skin, "Skin")
		paint(side .. "UpperLeg", pants, "Pants")
		paint(side .. "LowerLeg", pants, "Pants")
		paint(side .. "Foot", SHOE, "Pants")
	end
	for _, d in ipairs(model:GetChildren()) do
		if d.Name == "Collar" then
			d.Color = shirtDark
		elseif d.Name == "Button" then
			d.Color = darker(shirt, 0.35)
		elseif d.Name == "Skirt" then
			d.Color = pants
		end
	end
end

-- Mascota: piezas soldadas a la raiz. Perro y gato en la repisa de la ventanilla, perico en el hombro derecho.
local function attachPet(model, kind)
	if not kind or kind == "None" then
		return
	end
	local hrp = model.PrimaryPart
	local height = model:GetAttribute("RootHeight") or 3
	local parts, placement, seg = CharacterBuilder.CreatePet(kind)
	-- Animales con forma y pelo de verdad (Assets.PetsReal: miran a -Z, patas en y = 0). Sin ellos quedan los de piezas.
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("PetsReal")
	local real = folder and folder:FindFirstChild(kind)
	if real then
		for _, p in ipairs(parts) do
			p:Destroy()
		end
		parts = {}
		for _, p in ipairs(real:GetChildren()) do
			if p:IsA("BasePart") then
				table.insert(parts, p:Clone())
			end
		end
	end
	if kind == "Bird" then
		local shoulder = model:GetAttribute("Shoulder")
		if typeof(shoulder) == "Vector3" then
			placement = CFrame.new(shoulder - Vector3.new(0, if real then 0.22 else 0, 0))
		end
	end
	local feetFrame = hrp.CFrame * CFrame.new(0, -height, 0)
	for _, p in ipairs(parts) do
		p.CFrame = feetFrame * placement * p.CFrame
		p.Anchored = false
		p.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hrp
		weld.Part1 = p
		weld.Parent = p
		p:SetAttribute("Seg", seg)
		p.Parent = model
	end
end

---------------------------------------------------------------------
-- Rig R15 (animado)
---------------------------------------------------------------------
local R15Rig = {}
R15Rig.__index = R15Rig

local function nearestPlayerPos(from)
	local best, bestDist = nil, math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root.Position.Y < 100 then
			local d = (root.Position - from).Magnitude
			if d < bestDist then
				best, bestDist = root.Position, d
			end
		end
	end
	return best
end

local function setProps(obj, props)
	for k, v in pairs(props) do
		pcall(function()
			obj[k] = v
		end)
	end
end

function R15Rig.new(model, isCopycat)
	local self = setmetatable({}, R15Rig)
	self.Kind = "R15"
	self.Model = model
	self.Head = model.Head
	self.IsCopycat = isCopycat == true
	self.Humanoid = model:FindFirstChildOfClass("Humanoid")
	self.HRP = model.PrimaryPart
	self.RootOffset = CFrame.new(0, (model:GetAttribute("RootHeight") or 3) - 3, 0)
	self.Root = self.HRP.CFrame
	-- Solo un Motor6D deja escribir C0 (con articulaciones nuevas puede no serlo)
	local neck = self.Head:FindFirstChild("Neck")
	self.Neck = if neck and neck:IsA("Motor6D") then neck else nil
	self.NeckC0 = if self.Neck then self.Neck.C0 else nil
	-- Avatar con articulaciones nuevas: el giro se publica y lo aplica cada cliente (MonsterClient)
	self.Posed = neck ~= nil and neck:IsA("AnimationConstraint")
	if self.Posed then
		game:GetService("CollectionService"):AddTag(model, "Posed")
	end
	self.FaceControls = self.Head:FindFirstChildOfClass("FaceControls")
	if not self.FaceControls then
		-- Cabeza clasica: se parpadea ocultando la carita un instante
		self.FaceDecal = self.Head:FindFirstChildWhichIsA("Decal")
	end
	self.Moving = false
	self.WalkSpeed = 8
	self.AtWindow = false
	self.Dead = false
	self.T = 0
	self.Acc = 0
	self.StepAcc = 0
	self.Tracks = nil
	self.Yaw, self.Pitch, self.Tilt = 0, 0, 0
	self.AppliedYaw, self.AppliedPitch, self.AppliedTilt = 0, 0, 0
	self.EyeClosed = 0
	self.MaxTilt = (if math.random() < 0.5 then -1 else 1) * (0.1 + math.random() * 0.08)
	self.NextGlance = 4 + math.random() * 4
	self.GlanceUntil, self.GlanceYaw = 0, 0
	self.NextBlink = 1 + math.random() * 2
	self.BlinkStart = nil
	self.NextFidget = 2
	self.FidgetYaw, self.FidgetPitch = 0, 0

	self.Conn = RunService.Heartbeat:Connect(function(dt)
		self:_step(dt)
	end)
	return self
end

function R15Rig:_loadTracks()
	local animator = self.Humanoid and self.Humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		self.Tracks = {}
		return
	end
	local tracks = {}
	local function load(name, id, priority, looped)
		local anim = Instance.new("Animation")
		anim.Name = name
		anim.AnimationId = id
		local ok, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if ok and track then
			track.Priority = priority
			track.Looped = looped
			tracks[name] = track
		end
	end
	load("Idle", ANIM_IDLE, Enum.AnimationPriority.Idle, true)
	load("Walk", ANIM_WALK, Enum.AnimationPriority.Movement, true)
	load("Wave", ANIM_WAVE, Enum.AnimationPriority.Action, false)
	self.Tracks = tracks
	if tracks.Idle then
		tracks.Idle:Play(0.3)
	end
end

function R15Rig:_setEyes(amount)
	amount = math.clamp(amount, 0, 1)
	if math.abs(amount - self.EyeClosed) < 0.01 then
		return
	end
	self.EyeClosed = amount
	local fc = self.FaceControls
	if fc then
		setProps(fc, {LeftEyeClosed = amount, RightEyeClosed = amount})
	elseif self.FaceDecal then
		self.FaceDecal.Transparency = if amount > 0.5 then 1 else 0
	end
end

-- Expresion al llegar a la ventanilla. El Copycat sonrie un poco de mas y con los ojos muy abiertos (pista sutil).
function R15Rig:_setExpression()
	local fc = self.FaceControls
	if not fc then
		return
	end
	if self.IsCopycat then
		setProps(fc, {
			LeftLipCornerPuller = 0.6, RightLipCornerPuller = 0.6,
			LeftLipStretcher = 0.3, RightLipStretcher = 0.3,
			LeftCheekRaiser = 0, RightCheekRaiser = 0,
			LeftEyeUpperLidRaiser = 0.35, RightEyeUpperLidRaiser = 0.35,
		})
	else
		setProps(fc, {
			LeftLipCornerPuller = 0.18, RightLipCornerPuller = 0.18,
			LeftCheekRaiser = 0.12, RightCheekRaiser = 0.12,
		})
	end
end

function R15Rig:_step(dt)
	if self.Dead or not self.Model.Parent then
		return
	end
	if not self.Tracks then
		if not self.Model:IsDescendantOf(workspace) then
			return
		end
		self:_loadTracks()
	end
	self.T = self.T + dt
	local tracks = self.Tracks

	-- Caminar: la animacion va al ritmo de la velocidad real
	local walk = tracks.Walk
	if walk then
		if self.Moving and not walk.IsPlaying then
			walk:Play(0.25)
		elseif not self.Moving and walk.IsPlaying then
			walk:Stop(0.3)
		end
		if self.Moving then
			walk:AdjustSpeed(math.clamp(self.WalkSpeed / WALK_ANIM_SPEED, 0.4, 1.6))
		end
	end
	if self.Moving then
		self.StepAcc = self.StepAcc + dt * math.clamp(self.WalkSpeed / WALK_ANIM_SPEED, 0.4, 1.6)
		if self.StepAcc >= 0.4 then
			self.StepAcc = 0
			Sounds.Play("Footstep", self.HRP, {Volume = 0.25})
		end
	end

	-- La cara y el cuello se actualizan a 30 Hz
	self.Acc = self.Acc + dt
	if self.Acc < 1 / 30 then
		return
	end
	local d = self.Acc
	self.Acc = 0
	local t = self.T

	if self.Moving or not self.AtWindow then
		self.Yaw, self.Pitch, self.Tilt = self.Yaw * 0.8, self.Pitch * 0.8, self.Tilt * 0.8
	elseif self.IsCopycat then
		-- Se queda mirando al jugador mas cercano, inclina la cabeza despacio y nunca parpadea
		local target = nearestPlayerPos(self.Root.Position)
		local wantYaw = 0
		if target then
			local rel = self.Root:PointToObjectSpace(target)
			wantYaw = math.clamp(math.atan2(-rel.X, -rel.Z), -0.8, 0.8)
		end
		if t > self.NextGlance then
			-- De vez en cuando revisa el interior de la tienda, como buscando algo
			self.GlanceYaw = (math.random() * 2 - 1) * 0.7
			self.GlanceUntil = t + 1.5 + math.random() * 1.5
			self.NextGlance = t + 6 + math.random() * 5
		end
		if t < self.GlanceUntil then
			wantYaw = self.GlanceYaw
		end
		self.Yaw = self.Yaw + (wantYaw - self.Yaw) * math.min(1, d * 1.2)
		self.Tilt = self.Tilt + (self.MaxTilt - self.Tilt) * math.min(1, d * 0.15)
		self.Pitch = self.Pitch * 0.9
	else
		-- Parpadea y se mueve un poco: mira a los lados o hacia abajo
		if not self.BlinkStart and t > self.NextBlink then
			self.BlinkStart = t
		end
		if self.BlinkStart then
			local p = (t - self.BlinkStart) / 0.17
			if p >= 1 then
				self.BlinkStart = nil
				self.NextBlink = t + 2.5 + math.random() * 3.5
				self:_setEyes(0)
			else
				self:_setEyes(math.sin(p * math.pi))
			end
		end
		if t > self.NextFidget then
			self.FidgetYaw = (math.random() * 2 - 1) * 0.3
			self.FidgetPitch = if math.random() < 0.3 then 0.2 else 0
			self.NextFidget = t + 2.5 + math.random() * 3
		end
		self.Yaw = self.Yaw + (self.FidgetYaw - self.Yaw) * math.min(1, d * 2.5)
		self.Pitch = self.Pitch + (self.FidgetPitch - self.Pitch) * math.min(1, d * 2.5)
		self.Tilt = self.Tilt * 0.9
	end

	local neck = self.Neck
	if self.Posed and (math.abs(self.Yaw - self.AppliedYaw) > 0.01 or math.abs(self.Pitch - self.AppliedPitch) > 0.01
		or math.abs(self.Tilt - self.AppliedTilt) > 0.01) then
		self.AppliedYaw, self.AppliedPitch, self.AppliedTilt = self.Yaw, self.Pitch, self.Tilt
		self.Model:SetAttribute("Joint_Neck", CFrame.Angles(self.Pitch, self.Yaw, self.Tilt))
	elseif neck and self.NeckC0 then
		if math.abs(self.Yaw - self.AppliedYaw) > 0.003 or math.abs(self.Pitch - self.AppliedPitch) > 0.003
			or math.abs(self.Tilt - self.AppliedTilt) > 0.003 then
			self.AppliedYaw, self.AppliedPitch, self.AppliedTilt = self.Yaw, self.Pitch, self.Tilt
			local ok = pcall(function()
				neck.C0 = self.NeckC0 * CFrame.Angles(self.Pitch, self.Yaw, self.Tilt)
			end)
			if not ok then
				self.NeckC0 = nil -- no se puede mover el cuello: se deja quieto sin llenar la consola
			end
		end
	end
end

function R15Rig:SetRoot(cf)
	self.Root = cf
	if self.Dead then
		return
	end
	self.Model:PivotTo(cf * self.RootOffset)
end

function R15Rig:Snap()
	self.Model:PivotTo(self.Root * self.RootOffset)
end

function R15Rig:SetMoving(moving, speed)
	self.Moving = moving == true
	if speed then
		self.WalkSpeed = speed
	end
end

function R15Rig:SetAtWindow(atWindow)
	self.AtWindow = atWindow == true
	if self.AtWindow then
		self:_setExpression()
		-- Saluda una vez; el Copycat un poco mas tarde y sin ganas
		local delay = if self.IsCopycat then 1.1 else 0.35
		task.delay(delay, function()
			if self.Dead or not self.AtWindow or not self.Tracks then
				return
			end
			local wave = self.Tracks.Wave
			if wave then
				wave:Play(0.2)
			end
		end)
	else
		self:_setEyes(0)
		self.BlinkStart = nil
		local wave = self.Tracks and self.Tracks.Wave
		if wave and wave.IsPlaying then
			wave:Stop(0.2)
		end
	end
end

function R15Rig:SetPetVisible(visible)
	for _, p in ipairs(self.Model:GetChildren()) do
		if p:IsA("BasePart") and p:GetAttribute("Seg") == "Pet" then
			if p:GetAttribute("BaseTransparency") == nil then
				p:SetAttribute("BaseTransparency", p.Transparency)
			end
			p.Transparency = if visible then p:GetAttribute("BaseTransparency") else 1
		end
	end
end

function R15Rig:Destroy()
	self.Dead = true
	if self.Conn then
		self.Conn:Disconnect()
		self.Conn = nil
	end
	if self.Tracks then
		for _, track in pairs(self.Tracks) do
			pcall(function()
				track:Stop(0)
				track:Destroy()
			end)
		end
		self.Tracks = nil
	end
	if self.Model then
		self.Model:Destroy()
	end
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
local function styleFor(look)
	return look and look.Id and STYLES[look.Id] or nil
end

local function createR15(look, isCopycat)
	local style = styleFor(look)
	if not style then
		return nil
	end
	local template = awaitTemplate(look, style, VISIT_WAIT)
	if not template then
		return nil
	end
	local model = template:Clone()
	applyOutfit(model, look, style)
	attachPet(model, look.Pet)
	return R15Rig.new(model, isCopycat)
end

function NeighborRig.Create(look, isCopycat)
	local ok, rig = pcall(createR15, look, isCopycat)
	if ok and rig then
		return rig
	end
	if not ok then
		warn("[NeighborRig] R15 fallo, se usan piezas: " .. tostring(rig))
	end
	local model, head = CharacterBuilder.Build(look, isCopycat)
	return PartsRig.new(model, head, isCopycat)
end

---------------------------------------------------------------------
-- Retratos para el cuaderno: ReplicatedStorage.NeighborPortraits/<Id> (modelos anclados, sin scripts)
---------------------------------------------------------------------
local PORTRAIT_FOLDER = "NeighborPortraits"
local portraitsBuilt = {}

local function buildPortrait(neighbor, style, template, folder)
	local model = template:Clone()
	applyOutfit(model, neighbor, style)
	attachPet(model, neighbor.Pet)
	-- Fuera del Workspace las articulaciones no acomodan las piezas: se deja un momento
	-- en el Workspace (lejos y sin anclar) para que el cuerpo quede armado y luego se ancla
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	model:PivotTo(CFrame.new(0, 4000 + math.random(0, 200), 0))
	if root then
		root.Anchored = true
	end
	model.Parent = workspace
	RunService.Heartbeat:Wait()
	RunService.Heartbeat:Wait()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("BaseScript") or d:IsA("Animator") then
			d:Destroy() -- el Humanoid se queda: sin el, la cara se dibuja blanca y no del color de la piel
		elseif d:IsA("WeldConstraint") then
			d.Enabled = false
		end
	end
	model.Name = neighbor.Id
	model:PivotTo(CFrame.new(0, model:GetAttribute("RootHeight") or 3, 0))
	model.Parent = folder
	return model
end

function NeighborRig.Init()
	if NeighborRig.Started then
		return
	end
	NeighborRig.Started = true
	local folder = ReplicatedStorage:FindFirstChild(PORTRAIT_FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = PORTRAIT_FOLDER
		folder.Parent = ReplicatedStorage
	end
	task.spawn(function()
		-- Primero la version real de cada vecino (es la que se usa casi siempre) y su retrato
		for _, n in ipairs(Config.Neighbors) do
			local style = STYLES[n.Id]
			if style and not portraitsBuilt[n.Id] then
				local template = awaitTemplate(n, style, 60)
				if template then
					local ok, err = pcall(buildPortrait, n, style, template, folder)
					if ok then
						portraitsBuilt[n.Id] = true
					else
						warn("[NeighborRig] retrato de " .. n.Id .. " fallo: " .. tostring(err))
					end
				end
			end
			task.wait()
		end
		folder:SetAttribute("Ready", true)

		-- Despues Ms. Alice y las otras combinaciones de lentes y gorra (para los Copycats)
		local licha = Config.Licha
		if licha and STYLES[licha.Id] then
			awaitTemplate(licha, STYLES[licha.Id], 60)
		end
		for _, n in ipairs(Config.Neighbors) do
			local style = STYLES[n.Id]
			if style then
				for _, combo in ipairs({{true, false}, {false, true}, {true, true}, {false, false}}) do
					local look = {Id = n.Id, Skin = n.Skin, Glasses = combo[1], Hat = combo[2]}
					if not (look.Glasses == (n.Glasses == true) and look.Hat == (n.Hat == true)) then
						awaitTemplate(look, style, 60)
						task.wait(0.2)
					end
				end
			end
		end
	end)
end

return NeighborRig
