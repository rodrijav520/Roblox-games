-- CreatureRig (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > CreatureRig
-- Las criaturas propias (monstruos y mascotas modelados en Blender, ver tools/monsters). Viven en
-- ReplicatedStorage.Assets.Creatures.<Nombre>: una pieza por hueso con el atributo At (donde esta su articulacion respecto de la
-- del padre) y un Motor6D con el mismo nombre. No usan Humanoid ni animaciones grabadas: todo se calcula aqui.
--
-- Como se mueven:
--   * Cada pata planta su punta en un punto del piso y se queda ahi. Cuando el cuerpo se aleja da un paso (sube, avanza y cae),
--     y nunca al mismo tiempo que la del otro grupo. Por eso no patinan, vayan a la velocidad que vayan.
--   * Codos y rodillas salen de cinematica inversa de dos huesos.
--   * Los brazos que cuelgan son pendulos: se quedan atras, se pasan de largo al frenar y vuelven.
--   * Nada llega junto: la cabeza voltea primero, el pecho la sigue tarde y la cadera al final. Al arrancar, frenar o girar el
--     cuerpo se inclina, y cada pisada lo hunde (resortes, ver spring).
--   * Cada quien camina distinto y a disparejo, y de vez en cuando hace algo que nadie espera (GESTURES).
--
-- El servidor solo dice DONDE esta y en que postura (CreatureRig.Pose: raiz suave con AlignPosition y unos pocos atributos).
-- Cada cliente lo anima a los cuadros de su pantalla (CreatureClient llama a CreatureRig.Animate). En un ViewportFrame o en el
-- modo edicion no hay motores: Animate coloca las piezas directamente.
--
-- Posturas (0 a 1): Crouch, Crawl, Prone, Cower (se tapa la cara), Reach (brazos hacia arriba), Air, StepL, StepR,
--   Push (empuja una puerta), Peek (-1 a 1: se asoma de lado). Ademas Agitation, Frozen, Look (punto del mundo), Nod, Tilt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CreatureRig = {}

local ZERO = Vector3.zero
local ID = CFrame.identity
local rad, sin, cos, clamp, exp = math.rad, math.sin, math.cos, math.clamp, math.exp

local function V(x, y, z)
	return Vector3.new(x, y, z)
end

local function A(x, y, z)
	return CFrame.Angles(x or 0, y or 0, z or 0)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

---------------------------------------------------------------------
-- Extremidades. Home = donde descansa la punta (muneca o tobillo) respecto de los pies; Pole = hacia donde se dobla.
-- Free = no pisa: cuelga y sigue al cuerpo con retraso. Group = las del mismo grupo dan el paso juntas.
---------------------------------------------------------------------
local function pair(list, upper, lower, tip, o)
	for _, side in ipairs({"Left", "Right"}) do
		local s = if side == "Left" then -1 else 1
		local h, p = o.Home, o.Pole
		table.insert(list, {
			Upper = side .. upper, Lower = side .. lower, End = tip and (side .. tip), Side = s,
			Home = V(h.X * s, h.Y, h.Z), Pole = V(p.X * s, p.Y, p.Z), Sign = o.Sign or 1,
			Group = if s < 0 then o.Group else 1 - o.Group, Stride = o.Stride or 1.6, Lift = o.Lift or 0.6,
			StepTime = o.StepTime or 0.24, Free = o.Free, Damp = o.Damp or 0.5, Swing = o.Swing or 0, Kind = o.Kind, Hand = o.Hand,
		})
	end
	return list
end

local SPECS = {}

-- Tall Tomas: pesado y cojo. Se hunde sobre la pierna buena, arrastra la otra y los hombros le van de lado a lado; cuando corre baja
-- a cuatro patas y galopa doblando la espalda; al abalanzarse abre los brazos
SPECS.Tomas = {
	Height = 8.6, Hip = 3.92, Eye = V(0, 6.75, -2.2), Weight = 1.5, ChestHz = 1.15, HeadHz = 1.7, Limp = -1,
	Limbs = pair(pair({}, "UpperArm", "LowerArm", "Hand", {
		Home = V(2.35, 1.95, -1.9), Pole = V(1, 0.35, 0.75), Sign = -1, Group = 0, Free = 0.95, Damp = 0.38, Swing = 1.7, Kind = "arm", Hand = 0.35,
		Stride = 2.6, Lift = 1.1,
	}), "UpperLeg", "LowerLeg", "Foot", {
		Home = V(0.72, 0.15, 0), Pole = V(0.25, 0, -1), Group = 1, Stride = 1.9, Lift = 0.75, StepTime = 0.27, Kind = "leg",
	}),
	Body = function(rig, c)
		local T, w, t = c.T, c.W, c.Time
		local rush = clamp((c.Speed - 10) / 4, 0, 1) * (1 - w.Reach) * (1 - w.Cower)
		c.Quad = math.max(rush, w.Crawl)
		local walk = c.Moving * (1 - c.Quad)
		local gallop = c.Quad * clamp(c.Speed / 9, 0, 1)
		local still = 1 - c.Moving
		local ph = c.Phase
		local limp = math.max(0, sin(ph)) ^ 2 * walk          -- se deja caer sobre la pierna buena
		local sniff, crack, loom, trip = c.Gest("Sniff"), c.Gest("Crack"), c.Gest("Loom"), c.Gest("Trip")
		local low = w.Crouch * 0.95 + c.Quad * 1.05 + w.Cower * 0.9 + w.Prone * 3 + limp * 0.34 + trip * 0.75 - loom * 0.4
		local breathe = sin(t * 1.55)
		local shift = sin(t * 0.47) * still                    -- pasa el peso de un pie al otro
		local side = sin(ph) * 0.13 * walk + shift * 0.09
		local twist = sin(ph + 0.4) * 0.17 * walk
		local flex = sin(ph) * 0.3 * gallop                    -- galope: la espalda se dobla y se estira
		T.LowerTorso = CFrame.new(side * 1.9, -low + breathe * 0.05 * still + c.Bounce + cos(ph) * 0.3 * gallop, -trip * 0.35)
			* A(-0.12 - c.Quad * 0.35 - w.Prone * 1.1 + c.LeanF * 0.5 + flex * 0.7, twist * 0.7, side * 0.8 + c.Bank * 0.6)
		local lean = 0.34 + walk * 0.16 + c.Agit * 0.08 + w.Crouch * 0.35 + c.Quad * 0.45 + w.Cower * 0.3 - w.Reach * 0.4 + w.Push * 0.1
			+ trip * 0.45 - loom * 0.42 - sniff * 0.12 + limp * 0.1
		T.UpperTorso = A(-lean + breathe * 0.055 * (0.5 + still) + c.LeanF - flex * 1.2, -twist * 1.9 + c.Lag + c.LookS * 0.3 + c.Peek * -0.25,
			-side * 1.7 + c.Bank + c.Peek * 0.4 + trip * 0.22)
		-- La cabeza cuelga del cuello: se queda quieta mientras el cuerpo se mece, llega tarde y se ladea a tirones
		local tic = c.Tic
		T.Head = A(lean * 0.55 + c.Quad * 0.35 + c.LookP * 0.8 + c.Nod + tic.X - c.Bounce * 0.7 - c.LeanF * 0.8 + flex * 0.5
				+ sniff * (0.42 + sin(t * 11) * 0.05) - trip * 0.3,
			c.LookY * 0.6 + twist * 0.9 + c.HeadLag + tic.Y + sniff * sin(t * 2.6) * 0.6,
			c.Tilt * 0.9 + tic.Z + side * 0.8 + sin(t * 0.9) * 0.07 + crack * 0.95 * c.GestSide)
	end,
}

-- Peekaboo Pete: zancudo. Levanta mucho las rodillas, la cabeza se le queda atras y luego da el tiron, como las palomas, y el
-- cuello de cuatro vertebras ondula. Lleva las manos recogidas en el pecho y al perseguir las lanza por turnos. A ratos se
-- traba como pelicula vieja (Stutter, en rafagas); el resto del tiempo es fluido
SPECS.Pete = {
	Height = 8.9, Hip = 3.4, Eye = V(0, 7.6, -1), Stutter = 1 / 11, Neck = {"Neck1", "Neck2", "Neck3", "Neck4"},
	Weight = 0.55, ChestHz = 2.1, HeadHz = 1.35,
	Limbs = pair(pair({}, "UpperArm", "LowerArm", "Hand", {
		Home = V(1.15, 1.75, -0.35), Pole = V(0.5, 0, 1), Sign = -1, Group = 0, Free = 1.7, Damp = 0.42, Swing = 0.9, Kind = "arm", Hand = 0.15,
	}), "UpperLeg", "LowerLeg", "Foot", {
		Home = V(0.42, 0.145, 0), Pole = V(0.12, 0, -1), Group = 1, Stride = 1.45, Lift = 1.05, StepTime = 0.24, Kind = "leg",
	}),
	Body = function(rig, c)
		local T, w, t = c.T, c.W, c.Time
		local held = c.Held -- postura con la que se quedo congelado: 1 se tapa la cara, 2 extiende las manos, 3 cabeza de lado, 4 agachado
		local crouch = math.max(w.Crouch, held[4] * 0.85)
		c.Quad = w.Crawl
		local ph, m = c.Phase, c.Moving
		local free = 1 - math.max(held[1], held[2], held[3], held[4])
		local spin, giggle, fold = c.Gest("Spin"), c.Gest("Giggle"), c.Gest("Fold")
		local low = crouch * 1.25 + w.Crawl * 1.5 + w.Cower * 0.8 + w.Prone * 2.6 + fold * 1.1
		local sway = sin(ph) * 0.1 * m + sin(t * 0.7) * 0.03 * free * (1 - m)
		local twist = sin(ph + 0.3) * 0.2 * m
		local peek = c.Peek
		local shake = sin(t * 29) * 0.035 * giggle
		T.LowerTorso = CFrame.new(sway * 1.5 + peek * 0.25, -low - 0.1 + c.Bounce + math.abs(sin(ph)) * 0.16 * m + sin(t * 1.3) * 0.03 * free, 0)
			* A(-0.05 - w.Crawl * 0.7 - w.Prone * 1.2 + c.LeanF * 0.5, twist, sway + c.Bank * 0.7)
		local lean = 0.16 + m * 0.2 + crouch * 0.5 + w.Crawl * 0.5 + held[2] * 0.22 - w.Reach * 0.3 + fold * 0.75
		T.UpperTorso = A(-lean + c.LeanF + shake, -twist * 1.8 + c.Lag, -sway * 1.6 - peek * 0.42 + c.Bank + shake)
		-- Paloma: la cabeza se queda quieta en el aire mientras el cuerpo avanza, y luego da el tiron hacia adelante
		local u = (ph / math.pi) % 1
		local peck = (if u < 0.68 then 1 - 2 * u / 0.68 else -1 + 2 * ((u - 0.68) / 0.32) ^ 0.6) * m * (1 - w.Crawl)
		local side = c.Tilt * 0.8 + held[3] * 1.25 * rig.HeldSign + c.Tic.Z
		local fwd = {0.42, 0.22, -0.16, -0.3}
		for i, name in ipairs(rig.Spec.Neck) do
			local roll = side * 0.2 - peek * 0.4 + sway * 0.4 + sin(t * 1.15 - i * 0.75) * 0.05 * free
			local wave = sin(t * 0.95 - i * 0.7) * 0.045 * free    -- onda que sube por el cuello
			T[name] = A(-fwd[i] * (1 + crouch * 0.5) - held[4] * 0.12 + lean * (if i > 2 then 0.45 else 0) + wave
					- peck * (if i < 3 then 0.13 else -0.1) - c.Bounce * 0.25 - fold * 0.16 + shake,
				c.LookY * 0.16 + c.HeadLag * (0.12 + i * 0.1) + spin * 0.34 * c.GestSide, roll)
		end
		T.Head = A(c.LookP * 0.9 + c.Nod + c.Tic.X + w.Crawl * 0.5 - 0.05 + peck * 0.06 - c.LeanF * 0.6 + giggle * (0.14 + sin(t * 17) * 0.07) + fold * 0.5,
			c.LookY * 0.4 + c.Tic.Y + twist * 0.7 + spin * 0.95 * c.GestSide, side * 0.45 + peek * 0.55 + shake * 2)
	end,
}

-- Creaky Carla: seis patas; el cuerpo va colgado entre ellas y se columpia. Se queda inmovil escuchando, tantea el piso con las
-- patas de adelante, gira la mascara de lado hasta donde no deberia y arranca de golpe
SPECS.Carla = {
	Height = 5.2, Hip = 2.75, Eye = V(0, 2.6, -2.4), NoCrawl = true, Weight = 0.4, ChestHz = 1.5, HeadHz = 2.2,
	Limbs = pair(pair(pair({}, "UpperArm", "LowerArm", "HandArm", {
		Home = V(2.0, 0.42, -3.1), Pole = V(0.75, 1, 0.1), Sign = -1, Group = 0, Stride = 1.9, Lift = 1.0, StepTime = 0.16, Kind = "arm", Hand = 1.15,
	}), "UpperMid", "LowerMid", nil, {
		Home = V(2.9, 0, -0.7), Pole = V(0.8, 1, 0), Sign = -1, Group = 1, Stride = 1.9, Lift = 0.85, StepTime = 0.18, Kind = "leg",
	}), "UpperLeg", "LowerLeg", nil, {
		Home = V(2.35, 0, 2.3), Pole = V(0.75, 1, 0.3), Sign = -1, Group = 0, Stride = 1.9, Lift = 0.75, StepTime = 0.2, Kind = "leg",
	}),
	Body = function(rig, c)
		local T, w, t = c.T, c.W, c.Time
		local m, ph = c.Moving, c.Phase
		local listen = (1 - m) * (1 - w.Push) * (1 - w.Prone)
		local owl, feel, rise = c.Gest("Owl"), c.Gest("Feel"), c.Gest("Rise")
		local up = listen * 0.55 * c.Alert + w.Push * 1.1 + rise * 0.9
		local low = w.Prone * 1.8 + w.Crouch * 0.5 + w.Cower * 0.9 + clamp(c.Speed / 14, 0, 1) * 0.35 + feel * 0.45
		local bob = sin(ph * 2) * 0.13 * m + sin(t * 1.4) * 0.07 + c.Bounce
		T.LowerTorso = CFrame.new(sin(ph) * 0.2 * m + sin(t * 0.6) * 0.1 * listen, up - low + bob, sin(ph * 2 + 1) * 0.1 * m)
			* A(w.Push * 0.95 + listen * 0.12 * c.Alert + c.LeanF * 0.9 + rise * 0.5 + sin(ph * 2 + 0.8) * 0.06 * m,
				sin(ph) * 0.13 * m, sin(ph + 0.5) * 0.12 * m + c.Bank + c.Peek * -0.3)
		T.UpperTorso = A(sin(t * 1.1) * 0.05 - c.Bounce * 0.6, c.LookY * 0.12 + c.Lag, sin(ph - 0.5) * 0.08 * m)
		-- La mascara va pareja mientras el cuerpo se mueve debajo
		T.Neck1 = A(0.1 - w.Push * 0.35 + listen * 0.1 - c.LeanF * 0.7 - feel * 0.25, c.LookY * 0.35 + c.HeadLag * 0.5 - sin(ph) * 0.1 * m + c.Tic.Y, c.Tilt * 0.35 - c.Bank * 0.6 + owl * 0.45 * c.GestSide)
		T.Head = A(-w.Push * 0.35 + c.Nod + c.Tic.X + sin(ph * 2 - 0.9) * 0.08 * m - c.Bounce * 0.5 + feel * 0.2, c.LookY * 0.3 + c.HeadLag * 0.5 + c.Tic.Y + feel * sin(t * 2.2) * 0.4,
			c.Tilt * 1.1 + c.Tic.Z - c.Bank * 0.4 + owl * 1.35 * c.GestSide)
	end,
}

-- Lo que hace cada quien de vez en cuando. {nombre, segundos, velocidad maxima, velocidad minima}
local GESTURES = {
	Tomas = {
		{"Sniff", 2.6, 1.5, 0},      -- levanta la cara y olfatea de lado a lado
		{"Crack", 1.3, 9, 0},        -- se truena el cuello
		{"Loom", 1.8, 1.5, 0},       -- se endereza completo y se deja caer
		{"Trip", 0.75, 9.5, 2.5},    -- se va de boca, apoya una mano y sigue
	},
	Pete = {
		{"Spin", 2.0, 4, 0},         -- la cabeza se le va dando la vuelta
		{"Giggle", 1.1, 20, 0},      -- se rie con los hombros
		{"Fold", 1.7, 1.5, 0},       -- se dobla hasta poner la cara a la altura de la tuya
	},
	Carla = {
		{"Owl", 1.9, 3, 0},          -- la mascara de lado, como buho
		{"Feel", 2.2, 1, 0},         -- tantea el piso
		{"Rise", 1.2, 1, 0},         -- se alza sobre las patas de atras
	},
}

-- Mascotas: cuatro patas en diagonal, cola, cabeza que mira al dueno y se sientan al rato de estar quietas (W.Sit)
local function petSpec(o)
	local k = o.K
	return {
		Height = 2.2 * k, Hip = o.Hip, Pet = true, Eye = V(0, o.Hip, -1.2 * k),
		Limbs = pair(pair({}, "UpperFore", "LowerFore", "PawFore", {
			Home = V(o.X, o.Ankle, -o.Front), Pole = V(0, 0, 1), Sign = -1, Group = 0, Stride = o.Stride, Lift = o.Lift, StepTime = o.StepTime, Kind = "leg",
		}), "UpperHind", "LowerHind", "PawHind", {
			Home = V(o.X, o.Ankle, o.Back), Pole = V(0, 0, -1), Group = 1, Stride = o.Stride, Lift = o.Lift, StepTime = o.StepTime, Kind = "leg", Hind = true,
		}),
		Body = function(rig, c)
			local T, t = c.T, c.Time
			local sit, m = c.Sit, c.Moving
			local bob = math.abs(sin(c.Phase)) * o.Bob * m
			T.LowerTorso = CFrame.new(0, bob - sit * o.SitDrop, sit * o.SitBack) * A(sit * o.SitPitch + sin(c.Phase * 2) * 0.03 * m, sin(c.Phase) * 0.05 * m, 0)
			T.UpperTorso = A(-sit * 0.12 + sin(t * 2.2) * 0.012, -sin(c.Phase) * 0.06 * m, 0)
			local pant = sin(t * (if m > 0.3 then 9 else 5)) * o.Pant
			T.Neck1 = A(-sit * o.SitPitch * 0.45 + c.LookP * 0.4 - m * 0.12 + sin(c.Phase * 2) * 0.05 * m, c.LookY * 0.45, 0)
			T.Head = A(-sit * o.SitPitch * 0.4 + c.LookP * 0.5 + pant + c.Nod, c.LookY * 0.5, c.Tilt)
			local wag = sin(t * o.WagSpeed) * (o.Wag * (1 - m * 0.5) * (0.35 + 0.65 * c.Happy))
			for i = 1, o.Tail do
				T["Tail" .. i] = A(o.TailUp[i] - sit * (if i == 1 then o.SitTail else 0), wag * (0.6 + i * 0.25) + sin(t * 1.3 + i) * 0.06, 0)
			end
		end,
	}
end
SPECS.Dog = petSpec({K = 1, Hip = 1.62, X = 0.235, Front = 0.62, Back = 0.66, Ankle = 0.2, Stride = 0.62, Lift = 0.28, StepTime = 0.13, Bob = 0.07,
	SitDrop = 0.62, SitBack = 0.1, SitPitch = 0.62, Pant = 0.03, WagSpeed = 13, Wag = 0.55, Tail = 2, TailUp = {0.35, 0.3}, SitTail = 0.75})
SPECS.Cat = petSpec({K = 0.7, Hip = 0.8, X = 0.125, Front = 0.39, Back = 0.44, Ankle = 0.13, Stride = 0.42, Lift = 0.17, StepTime = 0.12, Bob = 0.03,
	SitDrop = 0.3, SitBack = 0.05, SitPitch = 0.72, Pant = 0.006, WagSpeed = 2.1, Wag = 0.4, Tail = 3, TailUp = {0.75, 0.3, -0.35}, SitTail = 0.9})
CreatureRig.Specs = SPECS

function CreatureRig.Asset(name)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Creatures")
	local model = folder and folder:FindFirstChild(name)
	return if model and model:IsA("Model") and model:FindFirstChild("HumanoidRootPart") then model else nil
end

---------------------------------------------------------------------
-- Armado: lee las articulaciones de un modelo (recien clonado o llegado del servidor)
---------------------------------------------------------------------
-- Una pieza con textura que todavia no baja se dibuja blanca. Se le quita hasta que llegue: mientras, se ve de su color (oscuro)
local ContentProvider = game:GetService("ContentProvider")
local function dress(model)
	local waiting = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("MeshPart") and d.TextureID ~= "" and ContentProvider:GetAssetFetchStatus(d.TextureID) ~= Enum.AssetFetchStatus.Success then
			local id = d.TextureID
			waiting[id] = waiting[id] or {}
			table.insert(waiting[id], d)
			d.TextureID = ""
		end
	end
	for id, parts in pairs(waiting) do
		task.spawn(function()
			local ask = Instance.new("Decal")
			ask.Texture = id
			local stop = os.clock() + 12
			ContentProvider:PreloadAsync({ask})
			while ContentProvider:GetAssetFetchStatus(id) == Enum.AssetFetchStatus.Loading and os.clock() < stop do
				task.wait(0.1)
			end
			ask:Destroy()
			for _, p in ipairs(parts) do
				p.TextureID = id
			end
		end)
	end
end

local function readRig(model, name)
	local rig = {
		Model = model, Mode = "creature", Name = name, Spec = SPECS[name], Root = model:FindFirstChild("HumanoidRootPart"),
		Joints = {}, Order = {}, Parts = {}, Loose = {}, Scale = 1,
		Now = {}, State = {}, Plants = {}, Phase = 0, Vel = ZERO, TicV = ZERO, HeldSign = 1, Held = {0, 0, 0, 0}, HeldGoal = 0,
		Look = {0, 0}, Springs = {}, Clock = 0, Acc = 0, T = {}, World = {},
	}
	local ok, scale = pcall(model.GetScale, model)
	rig.Scale = if ok then scale else 1
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= rig.Root then
			table.insert(rig.Parts, {Part = d, BaseTransparency = d.Transparency})
			local at = d:GetAttribute("At")
			if at then
				rig.Joints[d.Name] = {
					Name = d.Name, Part = d, Parent = d:GetAttribute("Parent"), At = at * rig.Scale,
					Offset = (d:GetAttribute("Offset") or ID), Motor = d:FindFirstChildOfClass("Motor6D"),
				}
			end
		end
	end
	-- Piezas sueltas (cara brillante, pelo, bigotes): van soldadas a su hueso. En un ViewportFrame las soldaduras no actuan y
	-- la cara se quedaba atras, fuera de la cabeza: ahi se colocan a mano (Animate, direct)
	for _, e in ipairs(rig.Parts) do
		local weld = not rig.Joints[e.Part.Name] and e.Part:FindFirstChildOfClass("Weld")
		if weld and weld.Part0 then
			table.insert(rig.Loose, {Part = e.Part, Parent = weld.Part0, Offset = weld.C0 * weld.C1:Inverse()})
		end
	end
	-- El desplazamiento de cada pieza respecto de su articulacion se guardo sin escalar
	for _, j in pairs(rig.Joints) do
		if rig.Scale ~= 1 then
			j.Offset = j.Offset.Rotation + j.Offset.Position * rig.Scale
		end
	end
	local done = {}
	local function visit(name_)
		local j = rig.Joints[name_]
		if not j or done[name_] then
			return
		end
		if j.Parent and rig.Joints[j.Parent] then
			visit(j.Parent)
		end
		done[name_] = true
		table.insert(rig.Order, j)
	end
	for name_ in pairs(rig.Joints) do
		visit(name_)
	end
	local isLimb = {}
	rig.Limbs = {}
	for _, l in ipairs(rig.Spec.Limbs) do
		if rig.Joints[l.Upper] and rig.Joints[l.Lower] then
			local tip = l.End and rig.Joints[l.End]
			local lower = rig.Joints[l.Lower]
			local limb = {
				Def = l, L1 = lower.At.Magnitude,
				L2 = if tip then tip.At.Magnitude else (lower.Part:GetAttribute("Reach") or 3.5) * rig.Scale,
			}
			table.insert(rig.Limbs, limb)
			isLimb[l.Upper], isLimb[l.Lower] = true, true
			if l.End then
				isLimb[l.End] = true
			end
		end
	end
	rig.BodyOrder = {}
	for _, j in ipairs(rig.Order) do
		if not isLimb[j.Name] then
			table.insert(rig.BodyOrder, j)
		end
	end
	if RunService:IsClient() and not RunService:IsServer() then
		dress(model)
	end
	rig.HeadPart = model:FindFirstChild("Head")
	rig.Height = rig.Spec.Height * rig.Scale
	rig.Eye = rig.Spec.Eye * rig.Scale
	rig.Mouth = rig.Eye
	rig.HeadY = rig.Eye.Y
	return rig
end
CreatureRig.Read = readRig

-- Clona la criatura. Devuelve (model, rig) o nil si el place no la trae.
function CreatureRig.Build(name, opts)
	local asset = CreatureRig.Asset(name)
	if not asset then
		return nil
	end
	opts = opts or {}
	local model = asset:Clone()
	model.Name = opts.Name or name
	if opts.Scale and opts.Scale ~= 1 then
		model:ScaleTo(model:GetScale() * opts.Scale)
	end
	model:SetAttribute("Creature", name)
	model.PrimaryPart = model:FindFirstChild("HumanoidRootPart")
	local rig = readRig(model, name)
	return model, rig
end

---------------------------------------------------------------------
-- Servidor: donde esta y en que postura
---------------------------------------------------------------------
local ROOT_UP = 3 -- la raiz va 3 studs (sin escalar) sobre los pies

local function setupPhysics(rig)
	local root = rig.Root
	root.Anchored = false
	local att = Instance.new("Attachment")
	att.Name = "GoalAttachment"
	att.Parent = root
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.ApplyAtCenterOfMass = true
	ap.RigidityEnabled = false
	ap.MaxForce = math.huge
	ap.MaxVelocity = math.huge
	ap.Responsiveness = 60
	ap.Position = root.Position
	ap.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.RigidityEnabled = false
	ao.MaxTorque = math.huge
	ao.MaxAngularVelocity = math.huge
	ao.Responsiveness = 45
	ao.CFrame = root.CFrame
	ao.Parent = root
	rig.AlignPos, rig.AlignOri = ap, ao
	root:SetNetworkOwner(nil)
end

local function placeRoot(rig, goal)
	local root = rig.Root
	if not rig.AlignPos then
		root.CFrame = goal
		setupPhysics(rig)
		return
	end
	if (goal.Position - root.Position).Magnitude > 6 then
		root.CFrame = goal
		root.AssemblyLinearVelocity = ZERO
		root.AssemblyAngularVelocity = ZERO
	end
	rig.AlignPos.Position = goal.Position
	rig.AlignOri.CFrame = goal.Rotation
end

local function r2(v)
	return math.floor((v or 0) * 20 + 0.5) / 20
end

local function publish(rig, name, value)
	local sent = rig.Sent
	if sent[name] ~= value then
		sent[name] = value
		rig.Model:SetAttribute(name, value)
	end
end

-- root = CFrame de los pies. En el workspace mueve la raiz y publica la postura; en otro lado lo dibuja aqui mismo.
function CreatureRig.Pose(rig, root, state)
	local st = state or {}
	if not rig.Model:IsDescendantOf(workspace) then
		rig.State = st
		CreatureRig.Animate(rig, 1 / 30, root, st, true)
		return
	end
	if RunService:IsClient() and not RunService:IsServer() then
		-- Escena local (cinematica): se anima aqui, sin red, con los motores. Colocar las piezas a mano no sirve en el mundo:
		-- estan unidas, y mover una mueve a todas (salian tiesas y torcidas)
		rig.Root.Anchored = true
		rig.Root.CFrame = root * CFrame.new(0, ROOT_UP * rig.Scale, 0)
		rig.Model:SetAttribute("Local", true)
		local now = os.clock()
		CreatureRig.Animate(rig, clamp(now - (rig.LastPose or now), 0, 0.1), root, st, false)
		rig.LastPose = now
		return
	end
	rig.Sent = rig.Sent or {}
	placeRoot(rig, root * CFrame.new(0, ROOT_UP * rig.Scale, 0))
	local now = os.clock()
	if now < (rig.NextSend or 0) then
		return
	end
	rig.NextSend = now + 1 / 15
	publish(rig, "PoseA", V(r2(st.Crouch), r2(st.Crawl), r2(st.Prone)))
	publish(rig, "PoseB", V(r2(st.Cower), r2(st.Reach), r2(st.Air)))
	publish(rig, "PoseC", V(r2(st.StepL), r2(st.StepR), r2(st.Peek)))
	publish(rig, "PoseD", V(r2(st.Push), r2(st.Agitation), if st.Frozen then 1 else 0))
	publish(rig, "PoseE", V(r2(st.Nod), r2(st.Tilt), if st.Lit then 1 else 0))
	publish(rig, "Cling", if (st.Cling or 0) > 0.5 then 1 else nil)
	local look = st.LookAt
	publish(rig, "LookAt", if look then V(math.floor(look.X * 4) / 4, math.floor(look.Y * 4) / 4, math.floor(look.Z * 4) / 4) else nil)
end

-- Lo contrario: los atributos que llegaron, en una tabla de estado
function CreatureRig.ReadState(model, out)
	local a, b, c, d, e = model:GetAttribute("PoseA") or ZERO, model:GetAttribute("PoseB") or ZERO, model:GetAttribute("PoseC") or ZERO,
		model:GetAttribute("PoseD") or ZERO, model:GetAttribute("PoseE") or ZERO
	out.Crouch, out.Crawl, out.Prone = a.X, a.Y, a.Z
	out.Cower, out.Reach, out.Air = b.X, b.Y, b.Z
	out.StepL, out.StepR, out.Peek = c.X, c.Y, c.Z
	out.Push, out.Agitation, out.Frozen = d.X, d.Y, d.Z > 0.5
	out.Nod, out.Tilt, out.Lit = e.X, e.Y, e.Z > 0.5
	out.LookAt = model:GetAttribute("LookAt")
	out.Cling = model:GetAttribute("Cling") or 0
	return out
end

---------------------------------------------------------------------
-- Cinematica inversa de dos huesos. Devuelve los giros en el mundo: el hueso apunta a -Y y se dobla alrededor de X.
---------------------------------------------------------------------
-- keep = lado hacia donde se doblo el cuadro anterior: codos y rodillas giran seguido, nunca se voltean de golpe
local function solve(shoulder, target, l1, l2, pole, sign, keep, blend, last, turn)
	local d = target - shoulder
	local dist = clamp(d.Magnitude, math.abs(l1 - l2) + 0.05, l1 + l2 - 0.02)
	local dir = if d.Magnitude > 0.01 then d.Unit else V(0, -1, 0)
	-- La extremidad gira alrededor del hombro con un tope de velocidad (turn): del techo al piso pasa por fuera, no por en medio
	if last then
		local dot = clamp(last:Dot(dir), -1, 1)
		local ang = math.acos(dot)
		if ang > 0.001 then
			local axis = last:Cross(dir)
			axis = if axis.Magnitude > 0.02 then axis.Unit else keep.Unit
			local spin = CFrame.fromAxisAngle(axis, math.min(ang, turn))
			dir = (spin * last).Unit
			keep = spin * keep
		end
	end
	local n = dir:Cross(pole)
	if n.Magnitude < 0.02 then
		n = dir:Cross(V(0.3, 0.2, 1))
	end
	n = n.Unit
	if keep then
		local was = keep - dir * keep:Dot(dir)
		if was.Magnitude > 0.05 then
			was = was.Unit
			local off = math.atan2(dir:Dot(was:Cross(n)), was:Dot(n))
			n = CFrame.fromAxisAngle(dir, clamp(off * blend, -0.35, 0.35)) * was
		end
	end
	local toPole = n:Cross(dir)
	local ca = clamp((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist), -1, 1)
	local up = dir * ca + toPole * math.sqrt(1 - ca * ca)
	local low = (shoulder + dir * dist - (shoulder + up * l1)).Unit
	local x = n * sign
	return CFrame.fromMatrix(ZERO, x, -up), CFrame.fromMatrix(ZERO, x, -low), low, n, dir
end

-- Resorte: persigue la meta, se pasa un poco y se acomoda. hz = que tan rapido; damp = 1 sin rebote, 0.4 con rebote
local function spring(rig, key, goal, hz, damp, dt)
	local sp = rig.Springs[key]
	if not sp then
		sp = {goal, 0}
		rig.Springs[key] = sp
	end
	local w = hz * 2 * math.pi
	local n = math.max(1, math.ceil(dt * 90))
	local h = dt / n
	for _ = 1, n do
		sp[2] += ((goal - sp[1]) * w * w - sp[2] * 2 * damp * w) * h
		sp[1] += sp[2] * h
	end
	return sp[1]
end

-- Inercia del cuerpo: cuanto se inclina al arrancar, frenar y girar, y cuanto tardan el pecho y la cabeza en seguirlo
local function inertia(rig, dt, root, c)
	local spec, k = rig.Spec, rig.Scale
	local look = root.LookVector
	local yaw = if look.X * look.X + look.Z * look.Z > 0.05 then math.atan2(-look.X, -look.Z) else rig.YawNow or 0
	local turned = (yaw - (rig.YawNow or yaw) + math.pi) % (2 * math.pi) - math.pi
	rig.YawNow = yaw
	if math.abs(turned) > 1.4 then
		turned = 0 -- salto, no giro
	end
	local ahead = rig.Vel:Dot(flat(look)) / k
	local acc = clamp((ahead - (rig.AheadNow or ahead)) / math.max(dt, 1 / 240), -45, 45)
	rig.AheadNow = ahead
	rig.AccNow = (rig.AccNow or 0) + (acc - (rig.AccNow or 0)) * (1 - exp(-dt * 9))
	rig.TurnNow = (rig.TurnNow or 0) + (turned / math.max(dt, 1 / 240) - (rig.TurnNow or 0)) * (1 - exp(-dt * 12))
	c.LeanF = spring(rig, "LeanF", clamp(-rig.AccNow * 0.013, -0.32, 0.34), 1.5, 0.42, dt)
	c.Bank = spring(rig, "Bank", clamp(rig.TurnNow * (0.03 + c.Speed * 0.006), -0.34, 0.34), 1.7, 0.5, dt)
	-- El pecho y la cabeza conservan hacia donde veian y alcanzan a la cadera despues
	for key, hz in pairs({Lag = spec.ChestHz, HeadLag = spec.HeadHz}) do
		local sp = rig.Springs[key]
		if sp then
			sp[1] = clamp(sp[1] - turned * (if key == "Lag" then 0.75 else -0.35), -0.75, 0.75) -- la cabeza se adelanta al giro
		end
		c[key] = spring(rig, key, 0, hz, 0.45, dt)
	end
	-- Cada pisada lo hunde
	local landed = rig.Landed or 0
	local steps = clamp(landed - (rig.LandedSeen or landed), 0, 2)
	rig.LandedSeen = landed
	local b = spring(rig, "Bounce", 0, 2.6, 0.36, dt)
	if steps > 0 then
		rig.Springs.Bounce[2] -= steps * spec.Weight * (0.75 + math.random() * 0.5) * clamp(0.5 + c.Speed * 0.06, 0.5, 1.4)
	end
	c.Bounce = clamp(b, -0.4, 0.25)
	c.LookS = spring(rig, "LookS", c.LookY, 0.9, 0.7, dt)
end

-- Gestos sueltos: nunca durante una postura mandada por el servidor
local function gesture(rig, dt, c, free)
	local list = GESTURES[rig.Name]
	local g = rig.Gesture
	if g then
		g.T += dt
		if g.T >= g.Def[2] or not free or c.Speed > g.Def[3] + 2 then
			g.Out = (g.Out or 0) + dt / 0.22
		end
		if (g.Out or 0) >= 1 then
			rig.Gesture, g = nil, nil
			rig.NextGesture = 1.6 + math.random() * 4.5
		end
	elseif list and free then
		rig.NextGesture = (rig.NextGesture or 1 + math.random() * 2) - dt
		if rig.NextGesture <= 0 then
			local can = {}
			for _, d in ipairs(list) do
				if c.Speed <= d[3] and c.Speed >= d[4] and d[1] ~= rig.LastGesture then
					table.insert(can, d)
				end
			end
			if #can > 0 then
				g = {Def = can[math.random(#can)], T = 0}
				rig.Gesture, rig.LastGesture = g, g.Def[1]
				rig.GestSide = if math.random() < 0.5 then -1 else 1
			else
				rig.NextGesture = 0.6
			end
		end
	end
	c.GestSide = rig.GestSide or 1
	local amount = 0
	if g then
		local a = clamp(g.T / 0.3, 0, 1)
		amount = a * a * (3 - 2 * a) * (1 - (g.Out or 0))
	end
	c.Gest = function(name)
		return if g and g.Def[1] == name then amount else 0
	end
end

local POSE_KEYS = {"Crouch", "Crawl", "Prone", "Cower", "Reach", "Air", "StepL", "StepR", "Push"}

-- Un tiron corto de la cabeza cada tanto
local function twitch(rig, dt, amount)
	rig.NextTic = (rig.NextTic or 1) - dt
	if rig.NextTic <= 0 then
		rig.NextTic = 0.5 + math.random() * 2.4
		rig.TicLeft = 0.07 + math.random() * 0.12
		rig.TicGoal = V((math.random() - 0.5) * 0.5, (math.random() - 0.5) * 0.9, (math.random() - 0.5) * 1.1) * amount
	end
	rig.TicLeft = (rig.TicLeft or 0) - dt
	local goal = if rig.TicLeft > 0 then rig.TicGoal else ZERO
	rig.TicV = rig.TicV:Lerp(goal, 1 - exp(-dt * 40))
	return rig.TicV
end

local function footholds(rig, dt, root, c, still)
	local spec, k = rig.Spec, rig.Scale
	-- Colgada del techo o de una pared (Cling) pisa en el plano de sus pies, no en el piso
	local cling = c.Cling
	local upv = if cling then root.UpVector else V(0, 1, 0)
	local function level(v)
		return if cling then v - upv * v:Dot(upv) else flat(v)
	end
	local vel = rig.Vel
	local busy = {[0] = false, [1] = false}
	for _, limb in ipairs(rig.Limbs) do
		local p = rig.Plants[limb]
		if p and p.Step then
			busy[limb.Def.Group] = true
		end
	end
	for _, limb in ipairs(rig.Limbs) do
		local def = limb.Def
		local home = def.Home
		local free = def.Free ~= nil and c.Quad < 0.5
		if def.Kind == "arm" and def.Free and not free then
			home = V(home.X * 0.85, 0.75, -3.6) -- a cuatro patas las manos caen adelante
		end
		local p = rig.Plants[limb]
		if free then
			-- Cuelga: sigue al cuerpo con retraso y se mece al reves de la pierna de su lado
			local swing = sin(c.Phase + (if def.Group == 0 then 0 else math.pi)) * def.Swing * c.Moving
			-- Quieto tampoco se queda tieso: las manos barren despacio, cada una a su ritmo
			local idle = (1 - c.Moving)
			local drift = V(sin(rig.Clock * 0.53 + def.Side * 1.9) * 0.4, math.max(0, sin(rig.Clock * 0.8 + def.Side)) * 0.3, sin(rig.Clock * 0.71 + def.Side * 0.8) * 0.65) * idle
			local goal = root:PointToWorldSpace((home + drift + V(0, math.abs(swing) * 0.18, swing)) * k)
			if not p or p.Step or not p.V or still or (p.At - goal).Magnitude > 6 * k then
				p = {At = goal, V = ZERO, Free = true}
			else
				local w = def.Free * 2 * math.pi
				local n = math.max(1, math.ceil(dt * 90))
				local h = dt / n
				-- Se mide contra el cuerpo: solo se queda atras una parte de lo que avanza (si no, a buen paso el brazo se iria lejos)
				local carry = vel * 0.55
				for _ = 1, n do
					p.V += ((goal - p.At) * w * w - (p.V - carry) * 2 * def.Damp * w) * h
					p.At += p.V * h
				end
				local low = root.Position.Y + 0.35 * k
				if p.At.Y < low then
					p.At = V(p.At.X, low, p.At.Z)
				end
				p.Free = true
			end
			rig.Plants[limb] = p
		else
			local ideal = root:PointToWorldSpace(home * k)
			local lead = level(vel) * (def.StepTime * 0.9)
			lead = if lead.Magnitude > def.Stride * k then lead.Unit * def.Stride * k else lead
			if not p or p.Free or still or (p.At - ideal).Magnitude > 7 * k then
				p = {At = ideal}
				rig.Plants[limb] = p
			end
			if p.Step then
				local drag = if spec.Limp == def.Side and def.Kind == "leg" and c.Quad < 0.5 then 1 else 0 -- la pierna mala va lenta y a ras
				p.Step += dt / math.max(0.07, def.StepTime * (1 + drag * 0.45) * clamp(1.25 - c.Speed * 0.03, 0.55, 1.1))
				local goal = ideal + lead
				local a = math.min(1, p.Step)
				local e = a * a * (3 - 2 * a)
				p.At = p.From:Lerp(goal, e) + upv * (sin(a * math.pi) * def.Lift * (1 - drag * 0.7) * (p.Vary or 1) * k)
				if a >= 1 then
					p.At = goal
					p.Step = nil
					rig.Landed = (rig.Landed or 0) + 1
				end
			else
				local off = level(p.At - ideal).Magnitude
				local other = busy[1 - def.Group]
				local limit = def.Stride * k * (if c.Moving > 0.2 then 0.62 else 0.3)
				if off > limit and (not other or off > limit * 2.4) then
					p.Step, p.From = 0, p.At
					p.Vary = 0.75 + math.random() * 0.5 -- ningun paso es igual al anterior
					busy[def.Group] = true
					-- El vaiven del cuerpo se acompasa con los pies: 0 al levantar el izquierdo, media vuelta al levantar el derecho
					if def.Upper == "LeftUpperLeg" or def.Upper == "RightUpperLeg" then
						local want = if def.Side < 0 then 0 else math.pi
						local off2 = (want - rig.Phase + math.pi) % (2 * math.pi) - math.pi
						rig.Phase = (rig.Phase + off2 * 0.4) % (2 * math.pi)
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------
-- Un cuadro de animacion. root = CFrame de los pies; direct = coloca las piezas (sin motores)
---------------------------------------------------------------------
function CreatureRig.Animate(rig, dt, root, state, direct)
	local spec = rig.Spec
	-- Cuadro por cuadro (Pete): entre imagen e imagen todo el cuerpo se queda clavado donde estaba
	local real = root
	if spec.Stutter and not direct then
		rig.JamLeft = (rig.JamLeft or 1.5) - dt
		if rig.JamLeft <= 0 then
			rig.Jam = not rig.Jam
			rig.HeldRoot, rig.Acc = nil, 0
			rig.JamLeft = if rig.Jam then 0.25 + math.random() * 0.45 else 1.6 + math.random() * 3
		end
	end
	-- Persiguiendo no se traba: ahi tiene que verse fluido
	if rig.Jam and not direct and flat(rig.Vel).Magnitude < 6 * rig.Scale then
		rig.Acc += dt
		if rig.HeldRoot and rig.Acc < spec.Stutter and (rig.HeldRoot.Position - root.Position).Magnitude < 4 then
			if state.Frozen ~= true or rig.HeldGoal ~= 0 then
				local fix = root:Inverse() * rig.HeldRoot
				local j = rig.Joints.LowerTorso
				if j.Motor then
					j.Motor.Transform = CFrame.new(-j.At) * fix * CFrame.new(j.At) * rig.T.LowerTorso
				end
				return
			end
		end
		dt = math.max(dt, rig.Acc)
		rig.Acc = 0
		rig.HeldRoot = root
	else
		rig.HeldRoot, rig.Acc = nil, 0 -- al volver a trabarse no puede saltar a donde estaba hace rato
	end
	local frozen = state.Frozen == true
	if not frozen then
		rig.Clock += dt -- congelado (Pete, cuando lo miran) no se mueve ni una mano
	end
	local k = rig.Scale

	-- Posturas suavizadas
	local W = rig.Now
	local soft = 1 - exp(-dt * (if direct then 200 else 11))
	for _, key in ipairs(POSE_KEYS) do
		local goal = clamp(state[key] or 0, 0, 1)
		if spec.NoCrawl and key == "Crawl" then
			goal = 0
		end
		W[key] = (W[key] or goal) + (goal - (W[key] or goal)) * soft
	end
	rig.PeekNow = (rig.PeekNow or 0) + ((state.Peek or 0) - (rig.PeekNow or 0)) * soft
	rig.TiltNow = (rig.TiltNow or 0) + ((state.Tilt or 0) - (rig.TiltNow or 0)) * soft
	rig.NodNow = (rig.NodNow or 0) + ((state.Nod or 0) - (rig.NodNow or 0)) * soft
	rig.SitNow = (rig.SitNow or 0) + ((state.Sit or 0) - (rig.SitNow or 0)) * (1 - exp(-dt * 5))
	rig.AgitNow = (rig.AgitNow or 0) + ((state.Agitation or 0) - (rig.AgitNow or 0)) * (1 - exp(-dt * 6))

	-- Velocidad real de la raiz
	local last = rig.LastRoot or root
	local moved = root.Position - last.Position
	rig.LastRoot = root
	if moved.Magnitude < 4 * k then
		rig.Vel = rig.Vel:Lerp(moved / math.max(dt, 1 / 240), 1 - exp(-dt * 10))
	end
	local cling = (state.Cling or 0) > 0.5
	local speed = if direct and state.Speed then state.Speed elseif cling then rig.Vel.Magnitude else flat(rig.Vel).Magnitude
	local moving = clamp(speed / (2.2 * k), 0, 1)
	rig.Phase = (rig.Phase + speed * dt / (spec.Limbs[#spec.Limbs].Stride * 2 * k) * math.pi * 2) % (math.pi * 2)

	-- Congelado (Pete): elige una postura quieta y no respira
	if spec.Neck then
		if frozen and rig.HeldGoal == 0 then
			local near = state.LookAt and (state.LookAt - root.Position).Magnitude < 9
			rig.HeldGoal = if near then 2 else math.random(1, 4)
			rig.HeldSign = if math.random() < 0.5 then -1 else 1
		elseif not frozen then
			rig.HeldGoal = 0
		end
		for i = 1, 4 do
			rig.Held[i] += ((if rig.HeldGoal == i then 1 else 0) - rig.Held[i]) * (1 - exp(-dt * 16))
		end
	end

	-- Hacia donde mira
	local yaw, pitch = 0, 0
	if state.LookAt then
		local rel = root:PointToObjectSpace(state.LookAt) - V(0, rig.HeadY, 0)
		local f = math.sqrt(rel.X * rel.X + rel.Z * rel.Z)
		if f > 0.1 then
			yaw = clamp(math.atan2(-rel.X, -rel.Z), -1.7, 1.7)
			pitch = clamp(math.atan2(rel.Y, f), -0.8, 0.7)
		end
	end
	-- Si aparece alguien de repente, la cabeza da el tiron antes que el resto
	local far = math.abs(yaw - rig.Look[1])
	local lk = 1 - exp(-dt * (if frozen then 14 elseif far > 0.7 then 15 else 5))
	rig.Look[1] += (yaw - rig.Look[1]) * lk
	rig.Look[2] += (pitch - rig.Look[2]) * lk

	local T, World = rig.T, rig.World
	table.clear(T)
	local c = {
		T = T, W = W, Time = if frozen then 0 else rig.Clock, Speed = speed / k, Moving = moving, Phase = rig.Phase, Quad = 0,
		Agit = rig.AgitNow, Peek = rig.PeekNow, Tilt = rig.TiltNow, Nod = rig.NodNow, Sit = rig.SitNow, LookY = rig.Look[1], LookP = rig.Look[2],
		Tic = if frozen or spec.Pet then ZERO else twitch(rig, dt, 0.35 + rig.AgitNow * 0.65), Held = rig.Held,
		Alert = 1, Happy = state.Happy or 0.5, Cling = cling,
	}
	if not spec.Pet then
		-- Congelado no se mueve ni un resorte
		inertia(rig, if frozen then 0 else dt, root, c)
		local busy = W.Crouch + W.Crawl + W.Prone + W.Cower + W.Reach + W.Air + W.StepL + W.StepR + W.Push + math.abs(rig.PeekNow) + rig.AgitNow
		gesture(rig, dt, c, not frozen and not direct and busy < 0.9 and root.UpVector.Y > 0.9)
	end
	spec.Body(rig, c)

	-- Cuerpo: articulaciones en orden (los padres primero)
	for _, j in ipairs(rig.BodyOrder) do
		local base = if j.Parent then World[j.Parent] else root
		local t = T[j.Name]
		if t then
			if k ~= 1 then
				t = t.Rotation + t.Position * k
			end
		else
			t = ID
		end
		T[j.Name] = t
		World[j.Name] = base * CFrame.new(j.At) * t
	end

	-- Patas y brazos
	local upright = root.UpVector.Y > 0.6
	local lifted = root.Position.Y - (rig.FloorY or 0)
	local grounded = cling or (upright and (spec.Pet or math.abs(lifted) < 0.7) and W.Air < 0.5)
	footholds(rig, dt, root, c, not grounded or direct)
	local head = World.Head
	for _, limb in ipairs(rig.Limbs) do
		local def = limb.Def
		local s = def.Side
		local target = rig.Plants[limb].At
		local pole = root:VectorToWorldSpace(def.Pole)
		local curl = def.Hand or 0 -- cuanto se dobla la mano hacia adelante
		local function toward(point, w, bend)
			if w > 0.005 then
				target = target:Lerp(point, w)
				if bend then
					curl += (bend - curl) * w
				end
			end
		end
		local function at(x, y, z)
			return root:PointToWorldSpace(V(x * s, y, z) * k)
		end
		if def.Kind == "arm" then
			local t = rig.Clock
			if rig.Name == "Carla" then
				toward(at(1.1, 6.2 + sin(t * 9 + s) * 0.5, -2.7), W.Push, 0.2)
				toward(at(0.9, 5.6, -2.2), W.Reach, 0)
				toward(at(0.7, 1.6, -3.2), W.Cower, 0.4)
				-- Tantea: una pata y luego la otra, golpecitos adelante
				local tap = math.max(0, sin(t * 7 + s * 1.57))
				toward(at(1.0 + sin(t * 1.7) * 0.7, 0.45 + tap * 1.1, -4.0 - tap * 0.4), c.Gest("Feel") * 0.9, 1.1)
				toward(at(1.5 + sin(t * 5 + s) * 0.3, 4.6 + sin(t * 6.3 + s * 2) * 0.6, -3.0), c.Gest("Rise"), 0.3)
			else
				local tall = rig.Spec.Height
				-- Abalanzarse: brazos abiertos hacia el jugador
				local lunge = clamp((rig.AgitNow - 0.8) / 0.2, 0, 1) * (1 - W.Cower) * (1 - c.Quad) * (if rig.Name == "Tomas" then 1 else 0)
				toward(at(2.7 + sin(t * 3 + s) * 0.25, 5.3 + cos(t * 2.3 + s) * 0.3, -3.6), lunge, 1.0)
				toward(at(0.95, tall * 0.62 + sin(t * 7 + s * 1.4) * 0.35, -2.35), W.Push, 1.35)
				toward(at(0.85, tall + 1.1, -0.9), W.Reach, 0)
				if head then
					toward(head * (V(0.42 * s, if rig.Name == "Pete" then 0.62 else 0.0, -1.15) * k), W.Cower, 1.5)
					toward(head * (V(0.36 * s, 0.75, -1.2) * k), rig.Held[1], 1.45)
				end
				toward(at(0.75, 5.5, -3.4), rig.Held[2], 0.9)
				if rig.Name == "Pete" then
					local open = (1 - W.Cower) * (1 - W.Reach) * (1 - W.Push) * (1 - W.Crawl) * (1 - math.max(rig.Held[1], rig.Held[2], rig.Held[4]))
					local chase = clamp((c.Speed - 7) / 4, 0, 1)
					-- Al acecho: manos recogidas en el pecho, los dedos inquietos. Al perseguir: las lanza por turnos
					toward(at(0.62, 4.5 + sin(t * 2.1 + s) * 0.14, -1.5 + sin(t * 3.3 + s * 2) * 0.12), open * (1 - chase) * 0.8, 1.0)
					local grab = sin(rig.Phase + s * 1.57)
					toward(at(0.95 + grab * 0.25, 5.1 + grab * 0.9, -2.2 - grab * 1.35), open * chase * 0.85, 0.55 + grab * 0.5)
				else
					-- Tropieza: la mano de ese lado alcanza el piso
					if s == (rig.GestSide or 1) then
						toward(at(1.5, 0.55, -3.1), c.Gest("Trip"), 0.9)
					end
					-- Las garras se abren y se cierran mientras acecha
					curl += sin(t * 2.3 + s * 1.3) * 0.14 * (1 - c.Quad)
				end
				toward(at(1.0, 0.9, -1.9), rig.Held[4] * 0.9, 0.9)
				-- Asomado: la mano de ese lado se agarra del borde
				local peek = math.abs(rig.PeekNow)
				if peek > 0.01 and (if rig.PeekNow > 0 then s > 0 else s < 0) then
					toward(at(1.5, tall * 0.6, -0.75), peek, 0.5)
				end
			end
		else
			local step = if s < 0 then W.StepL else W.StepR
			if not spec.Pet then
				toward(at(0.55, 2.7, -1.7), step * (if def.Upper:find("Leg") then 1 else 0))
				toward(at(def.Home.X * s * 1.05, if rig.Name == "Carla" then 0.9 else 1.1, def.Home.Z + 0.6), W.Air)
				toward(at(math.abs(def.Home.X), 0.35, 2.4), W.Prone * 0.9)
			elseif def.Hind then
				toward(at(math.abs(def.Home.X) * 1.45, def.Home.Y, def.Home.Z - 0.42), rig.SitNow)
			end
		end
		local up = rig.Joints[def.Upper]
		local low = rig.Joints[def.Lower]
		local base = World[up.Parent] * CFrame.new(up.At)
		if direct then
			limb.Raw, limb.Bend, limb.Aim, limb.Grip = nil, nil, nil, nil
		else
			-- Si la meta brinca (baja a cuatro patas, suelta la puerta, se congela), la punta viaja hasta alla en vez de aparecer
			-- Un salto es una pisada nueva (footholds crea otra tabla) o algo mas rapido que un paso a la carrera
			local rel = root:PointToObjectSpace(target)
			local plant = rig.Plants[limb]
			if limb.Raw then
				if plant ~= limb.Plant or (rel - limb.Raw).Magnitude > 0.6 * k + 30 * dt then
					limb.Off = limb.Shown - rel
				end
				limb.Off *= exp(-dt * 9)
			else
				limb.Off = ZERO
			end
			limb.Plant = plant
			limb.Raw, limb.Shown = rel, rel + limb.Off
			target = root:PointToWorldSpace(limb.Shown)
		end
		local keep = limb.Bend and root:VectorToWorldSpace(limb.Bend)
		local ru, rl, lowDir, bend, aim = solve(base.Position, target, limb.L1, limb.L2, pole, def.Sign, keep, 1 - exp(-dt * 12),
			limb.Aim and root:VectorToWorldSpace(limb.Aim), 13 * dt)
		if not direct then
			limb.Bend, limb.Aim = root:VectorToObjectSpace(bend), root:VectorToObjectSpace(aim)
		end
		T[def.Upper] = base.Rotation:Inverse() * ru
		World[def.Upper] = ru + base.Position
		local elbow = World[def.Upper] * CFrame.new(low.At)
		T[def.Lower] = ru:Inverse() * rl
		World[def.Lower] = rl + elbow.Position
		if def.End then
			local tip = rig.Joints[def.End]
			local wrist = World[def.Lower] * CFrame.new(tip.At)
			local rot
			if def.Kind == "leg" then
				rot = root.Rotation -- el pie siempre plano
				local p = rig.Plants[limb]
				if p.Step then
					rot = rot * A(-sin(math.min(1, p.Step) * math.pi) * 0.6, 0, 0)
				end
			else
				-- La mano sigue al antebrazo y se dobla hacia adelante: dedos en el piso, en la puerta o en la cara
				local fwd = root.LookVector
				local down = lowDir:Lerp(if curl > 0.6 then (fwd * 0.75 + (if c.W.Push > 0.4 or c.W.Cower > 0.4 or rig.Held[1] > 0.4 then root.UpVector * 0.9 else -root.UpVector * 0.25)) else fwd, clamp(curl, 0, 1))
				down = if down.Magnitude > 0.05 then down.Unit else lowDir
				local right = root.RightVector
				local x = (right - down * right:Dot(down))
				x = if x.Magnitude > 0.05 then x.Unit else World[def.Lower].RightVector
				rot = CFrame.fromMatrix(ZERO, x, -down)
			end
			if not direct then
				local want = root.Rotation:Inverse() * rot
				limb.Grip = if limb.Grip then limb.Grip:Lerp(want, 1 - exp(-dt * 16)) else want
				rot = root.Rotation * limb.Grip
			end
			T[def.End] = rl:Inverse() * rot
			World[def.End] = rot + wrist.Position
		end
	end

	if direct then
		for name, j in pairs(rig.Joints) do
			if World[name] then
				j.Part.CFrame = World[name] * j.Offset
			end
		end
		for _, l in ipairs(rig.Loose) do
			l.Part.CFrame = l.Parent.CFrame * l.Offset
		end
		rig.Model.WorldPivot = real
	else
		for name, j in pairs(rig.Joints) do
			if j.Motor and T[name] then
				j.Motor.Transform = T[name]
			end
		end
	end
end

-- 0 = normal, 1 = invisible
function CreatureRig.SetFade(rig, alpha)
	for _, e in ipairs(rig.Parts) do
		e.Part.Transparency = e.BaseTransparency + (1 - e.BaseTransparency) * alpha
	end
end

CreatureRig.RootUp = ROOT_UP
return CreatureRig
