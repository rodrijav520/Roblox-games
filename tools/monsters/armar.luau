-- Arma una criatura importada. Lo corre tools/monsters/armar.js, que le pone delante:
--   NAME = "Pete", JSON = contenido de docs/modelos/Pete.json, y el GLB ya insertado en workspace como "Import_Pete".
-- Deja ReplicatedStorage.Assets.Creatures.<NAME> con sus articulaciones listas para CreatureRig.
local NAME, JSON = ...
local Http = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local src = assert(workspace:FindFirstChild("Import_" .. NAME), "falta Import_" .. NAME)
local data = Http:JSONDecode(JSON)
local assets = RS:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name, assets.Parent = "Assets", RS
local folder = assets:FindFirstChild("Creatures") or Instance.new("Folder")
folder.Name = "Creatures"
folder.Parent = assets
local BASE = {
	Tomas = Color3.fromRGB(30, 28, 33), Pete = Color3.fromRGB(44, 41, 37), PeteHead = Color3.fromRGB(129, 122, 106),
	Carla = Color3.fromRGB(26, 22, 25), CarlaHead = Color3.fromRGB(140, 130, 122),
	Dog = Color3.fromRGB(134, 78, 36), Cat = Color3.fromRGB(120, 112, 106),
}
local REACH = {Carla = {LowerMid = 3.55, LowerLeg = 3.75}}
local meshes = {}
for _, d in src:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[d.Name] = d
		meshes[string.gsub(d.Name, "[_%.]%d+$", "")] = meshes[string.gsub(d.Name, "[_%.]%d+$", "")] or d
	end
end
local model = Instance.new("Model")
model.Name = NAME
local root = Instance.new("Part")
root.Name = "HumanoidRootPart"
root.Size = Vector3.new(1, 1, 1)
root.Transparency = 1
root.CFrame = CFrame.new(0, 3, 0)
root.Anchored = true
root.CanCollide, root.CanQuery, root.CanTouch, root.CastShadow = false, false, false, false
root.Parent = model
local TURN = CFrame.identity -- el importador ya gira la malla: su frente queda en -Z
local world, offset, made, missing, joints = {}, {}, {}, {}, 0
local function v(t)
	return Vector3.new(t[1], t[2], t[3])
end
local left = table.clone(data.Parts)
while #left > 0 do
	local moved = false
	for i = #left, 1, -1 do
		local e = left[i]
		if not e.Parent or made[e.Parent] or missing[e.Parent] then
			table.remove(left, i)
			moved = true
			local mesh = meshes[e.Name] or meshes[e.Name .. "_mesh"]
			if not mesh or missing[e.Parent] then
				missing[e.Name] = true
			else
				local p = mesh:Clone()
				for _, c in p:GetChildren() do
					if not c:IsA("SurfaceAppearance") then
						c:Destroy()
					end
				end
				p.Name = e.Name
				p.Size = v(e.Size)
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, false, true
				p.CastShadow = not e.Loose
				p.PivotOffset = CFrame.identity
				local parentWorld = if e.Parent then world[e.Parent] else CFrame.identity
				world[e.Name] = parentWorld * CFrame.new(v(e.At))
				offset[e.Name] = CFrame.new(v(e.Center)) * TURN
				p.CFrame = world[e.Name] * offset[e.Name]
				p.Parent = model
				made[e.Name] = p
				if e.Loose then
					local sa = p:FindFirstChildOfClass("SurfaceAppearance")
					if sa then
						sa:Destroy()
					end
					p.TextureID = ""
					p.Color = Color3.fromRGB(e.Color[1], e.Color[2], e.Color[3])
					p.Material = if e.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
					p.DoubleSided = true
					local w = Instance.new("Weld")
					w.Part0, w.Part1 = made[e.Parent], p
					w.C0 = offset[e.Parent]:Inverse() * offset[e.Name]
					w.Parent = p
				else
					-- Mientras la textura carga se ve este color: nunca blanco
					p.Color = BASE[NAME .. "Head"] and e.Name == "Head" and BASE[NAME .. "Head"] or BASE[NAME] or Color3.new(1, 1, 1)
					p.Material = Enum.Material.SmoothPlastic
					local skin = p:FindFirstChildOfClass("SurfaceAppearance")
					if skin then
						skin.MetalnessMap = "" -- viene vacio y ocupa memoria de video
					end
					local m = Instance.new("Motor6D")
					m.Name = e.Name
					m.Part0 = if e.Parent then made[e.Parent] else root
					m.Part1 = p
					m.C0 = if e.Parent then offset[e.Parent]:Inverse() * CFrame.new(v(e.At)) else CFrame.new(v(e.At) - Vector3.new(0, 3, 0))
					m.C1 = offset[e.Name]:Inverse()
					m.Parent = p
					joints += 1
					p:SetAttribute("At", v(e.At))
					p:SetAttribute("Parent", e.Parent)
					p:SetAttribute("Offset", offset[e.Name])
					local reach = REACH[NAME] and REACH[NAME][string.gsub(string.gsub(e.Name, "^Left", ""), "^Right", "")]
					if reach then
						p:SetAttribute("Reach", reach)
					end
				end
			end
		end
	end
	assert(moved, "padres en circulo")
end
model:SetAttribute("JointCount", joints)
model.PrimaryPart = root
model.WorldPivot = CFrame.identity
local lost = {}
for n in missing do
	table.insert(lost, n)
end
if #lost > 0 or joints == 0 then
	-- La que ya estaba en el juego no se toca hasta tener la nueva completa
	model:Destroy()
	error(string.format("%s: faltan piezas [%s]. No se cambio nada", NAME, table.concat(lost, ", ")), 0)
end
local old = folder:FindFirstChild(NAME)
if old then
	old:Destroy()
end
model.Parent = folder
return string.format("%s: %d articulaciones, faltan [%s]", NAME, joints, table.concat(lost, ", "))
