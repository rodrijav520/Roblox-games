-- PartsRig (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > PartsRig
-- Animacion del vecino armado con piezas (CharacterBuilder.Build). Es el plan B de NeighborRig:
-- se usa cuando no se puede crear el R15 (sin internet en Studio, bundle que no carga, etc.).
-- Mismo contrato que el rig R15: SetRoot, SetMoving, SetAtWindow, SetPetVisible, Destroy.
-- Los vecinos reales parpadean y se mueven un poco; los Copycats nunca parpadean y se quedan mirando.

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Sounds"))

local PartsRig = {}
PartsRig.__index = PartsRig

local UPDATE_RATE = 1 / 30
local STEP_CADENCE = 11

-- Articulaciones relativas al torso (el torso queda en y = 3 al construir)
local JOINTS = {
	Head = CFrame.new(0, 1.0, 0),
	ArmL = CFrame.new(-1.43, 0.9, 0),
	ArmR = CFrame.new(1.43, 0.9, 0),
	LegL = CFrame.new(-0.5, -0.95, 0),
	LegR = CFrame.new(0.5, -0.95, 0),
}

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

function PartsRig:_setLids(closed)
	for _, lid in ipairs(self.Lids) do
		lid.Transparency = if closed then 0 else 1
	end
end

function PartsRig:_applyPose()
	local pose = self.Pose
	local root = self.Root
	local t = pose.Time
	local swing = if pose.Moving then math.sin(pose.Phase) else 0

	local body
	if pose.Moving then
		body = root * CFrame.new(0, math.abs(swing) * 0.12, 0)
	else
		-- Respiracion y balanceo leve
		body = root * CFrame.new(0, math.sin(t * 1.7) * 0.03, 0) * CFrame.Angles(0, 0, math.sin(t * 0.8) * 0.012)
	end

	local idleArm = if pose.Moving then 0 else math.sin(t * 1.7) * 0.04
	local segs = {
		Torso = CFrame.identity,
		Pet = CFrame.identity,
		Head = CFrame.Angles(pose.HeadPitch, pose.HeadYaw, 0) * CFrame.Angles(0, 0, pose.HeadTilt),
		ArmL = CFrame.Angles(swing * 0.6 + idleArm, 0, 0),
		ArmR = CFrame.Angles(-swing * 0.6 - idleArm, 0, 0),
		LegL = CFrame.Angles(-swing * 0.5, 0, 0),
		LegR = CFrame.Angles(swing * 0.5, 0, 0),
	}
	local segCF = {}
	for seg, rot in pairs(segs) do
		local j = JOINTS[seg]
		segCF[seg] = if j then j * rot * j:Inverse() else rot
	end

	local parts, cfs = {}, {}
	for _, entry in ipairs(self.Rig) do
		local base = if entry.Seg == "Pet" then root else body
		table.insert(parts, entry.Part)
		table.insert(cfs, base * (segCF[entry.Seg] or CFrame.identity) * entry.Base)
	end
	if self.Model:IsDescendantOf(workspace) then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	else
		for i, p in ipairs(parts) do
			p.CFrame = cfs[i]
		end
	end
end

function PartsRig:_updateLife(dt)
	local pose = self.Pose
	local t = pose.Time

	if pose.Moving then
		local before = math.sin(pose.Phase)
		pose.Phase = pose.Phase + dt * STEP_CADENCE
		local after = math.sin(pose.Phase)
		if (before < 0) ~= (after < 0) then
			Sounds.Play("Footstep", self.Model.PrimaryPart, {Volume = 0.25})
		end
		pose.HeadYaw = pose.HeadYaw * 0.8
		pose.HeadTilt = pose.HeadTilt * 0.8
		pose.HeadPitch = pose.HeadPitch * 0.8
		return
	end

	if not pose.AtWindow then
		return
	end

	if self.IsCopycat then
		-- Se queda mirando al jugador mas cercano, inclina la cabeza despacio y nunca parpadea
		local target = nearestPlayerPos(self.Root.Position)
		local wantYaw = 0
		if target then
			local rel = self.Root:PointToObjectSpace(target)
			wantYaw = math.clamp(math.atan2(-rel.X, -rel.Z), -0.8, 0.8)
		end
		if t > pose.NextGlance then
			-- De vez en cuando revisa el interior de la tienda, como buscando algo
			pose.GlanceYaw = (math.random() * 2 - 1) * 0.7
			pose.GlanceUntil = t + 1.5 + math.random() * 1.5
			pose.NextGlance = t + 6 + math.random() * 5
		end
		if t < pose.GlanceUntil then
			wantYaw = pose.GlanceYaw
		end
		pose.HeadYaw = pose.HeadYaw + (wantYaw - pose.HeadYaw) * math.min(1, dt * 1.2)
		pose.HeadTilt = pose.HeadTilt + (pose.MaxTilt - pose.HeadTilt) * math.min(1, dt * 0.15)
		pose.HeadPitch = pose.HeadPitch * 0.9
	else
		-- Parpadea y se mueve un poco: mira a los lados o hacia abajo
		if t > pose.NextBlink then
			self:_setLids(true)
			pose.BlinkUntil = t + 0.12
			pose.NextBlink = t + 2 + math.random() * 3
		elseif pose.BlinkUntil > 0 and t > pose.BlinkUntil then
			self:_setLids(false)
			pose.BlinkUntil = 0
		end
		if t > pose.NextFidget then
			pose.FidgetYaw = (math.random() * 2 - 1) * 0.35
			pose.FidgetPitch = if math.random() < 0.3 then 0.25 else 0
			pose.NextFidget = t + 2.5 + math.random() * 3
		end
		pose.HeadYaw = pose.HeadYaw + (pose.FidgetYaw - pose.HeadYaw) * math.min(1, dt * 3)
		pose.HeadPitch = pose.HeadPitch + (pose.FidgetPitch - pose.HeadPitch) * math.min(1, dt * 3)
		pose.HeadTilt = pose.HeadTilt * 0.9
	end
end

-- model, head: lo que devuelve CharacterBuilder.Build
function PartsRig.new(model, head, isCopycat)
	local self = setmetatable({}, PartsRig)
	self.Kind = "Parts"
	self.Model = model
	self.Head = head
	self.IsCopycat = isCopycat == true

	local origin = model.PrimaryPart.CFrame
	local rig, lids = {}, {}
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			table.insert(rig, {Part = p, Seg = p:GetAttribute("Seg") or "Torso", Base = origin:ToObjectSpace(p.CFrame)})
			if p.Name == "LidL" or p.Name == "LidR" then
				table.insert(lids, p)
			end
		end
	end
	self.Rig = rig
	self.Lids = lids
	self.Root = origin
	self.Pose = {
		Time = 0, Phase = 0, Moving = false, AtWindow = false,
		HeadYaw = 0, HeadTilt = 0, HeadPitch = 0,
		MaxTilt = (if math.random() < 0.5 then -1 else 1) * (0.25 + math.random() * 0.15),
		NextGlance = 4 + math.random() * 4, GlanceUntil = 0, GlanceYaw = 0,
		NextBlink = 1 + math.random() * 2, BlinkUntil = 0,
		NextFidget = 2, FidgetYaw = 0, FidgetPitch = 0,
	}

	local acc = 0
	self.Conn = RunService.Heartbeat:Connect(function(dt)
		if not model.Parent then
			return
		end
		self.Pose.Time = self.Pose.Time + dt
		self:_updateLife(dt)
		acc = acc + dt
		if acc >= UPDATE_RATE then
			acc = 0
			self:_applyPose()
		end
	end)
	return self
end

-- cf: CFrame de pie (torso a 3 studs sobre el piso, mirando hacia donde camina)
function PartsRig:SetRoot(cf)
	self.Root = cf
end

-- Coloca el modelo de inmediato (antes de ponerlo en el workspace)
function PartsRig:Snap()
	self:_applyPose()
end

function PartsRig:SetMoving(moving, _speed)
	self.Pose.Moving = moving == true
end

function PartsRig:SetAtWindow(atWindow)
	self.Pose.AtWindow = atWindow == true
	if not atWindow then
		self:_setLids(false)
	end
end

-- La mascota se muestra solo en la repisa de la ventanilla
function PartsRig:SetPetVisible(visible)
	for _, p in ipairs(self.Model:GetDescendants()) do
		if p:IsA("BasePart") and p:GetAttribute("Seg") == "Pet" then
			if p:GetAttribute("BaseTransparency") == nil then
				p:SetAttribute("BaseTransparency", p.Transparency)
			end
			p.Transparency = if visible then p:GetAttribute("BaseTransparency") else 1
		end
	end
end

function PartsRig:Destroy()
	if self.Conn then
		self.Conn:Disconnect()
		self.Conn = nil
	end
	if self.Model then
		self.Model:Destroy()
	end
end

return PartsRig
