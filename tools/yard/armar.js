// Pasa los modelos importados del patio (workspace.Import_Yard*) a ReplicatedStorage.Assets.Yard, cada pieza en su lugar
// del mapa segun docs/modelos/yard/<Grupo>.json. Despues hay que volver a correr map/BuildMap.lua.
//   node tools/yard/armar.js [YardBin YardWall ...]      (sin nombres: todos los grupos)
const fs = require("fs");
const path = require("path");
const { openSession, textOf, firstStudioId } = require("../studio-bridge/mcp.js");
const DEST = path.join(__dirname, "..", "..", "docs", "modelos", "yard");
const groups = process.argv.length > 2 ? process.argv.slice(2) : ["YardGround", "YardWalls", "YardBin", "YardWall", "YardJunk", "YardNeon", "YardKit"];

const LUAU = `
local Assets = game:GetService("ReplicatedStorage").Assets
local yard = Assets:FindFirstChild("Yard") or Instance.new("Folder")
yard.Name, yard.Parent = "Yard", Assets
local info = game:GetService("HttpService"):JSONDecode(JSON).Pieces
local root = workspace:FindFirstChild("Import_" .. GROUP)
if not root then return GROUP .. ": no hay Import_" .. GROUP end
local out, parts = {}, {}
for _, d in root:GetDescendants() do
	if d:IsA("MeshPart") then
		-- el importador puede dejar la malla con el nombre del objeto o del modelo que la envuelve
		local name = if info[d.Name] then d.Name elseif info[d.Parent.Name] then d.Parent.Name else nil
		if name then parts[name] = d else table.insert(out, "sin pareja: " .. d:GetFullName()) end
	end
end
-- Studio inserta el modelo girado hacia donde mira la camara. La malla en su lugar siempre queda a (0, 180, 0): se quita
-- lo demas y se comprueba con la separacion entre dos piezas
local names = {}
for n in parts do table.insert(names, n) end
table.sort(names)
local REST = CFrame.Angles(0, math.pi, 0)
local turn = REST * parts[names[1]].CFrame.Rotation:Inverse()
if #names >= 2 then
	local a, b = names[1], names[2]
	local want = Vector3.new(table.unpack(info[b].Center)) - Vector3.new(table.unpack(info[a].Center))
	local got = turn * (parts[b].Position - parts[a].Position)
	table.insert(out, string.format("%s error=%.3f%s", GROUP, (got - want).Magnitude, if (got - want).Magnitude > 0.05 then "  <- REVISAR" else ""))
end
for n, i in info do
	local p = parts[n]
	if not p then table.insert(out, "falta " .. n) continue end
	local rot = turn * p.CFrame.Rotation
	local size = Vector3.new(table.unpack(i.Size))
	if (p.Size - size).Magnitude > 0.1 then table.insert(out, n .. " mide " .. tostring(p.Size) .. " y deberia " .. tostring(size)) end
	p.CFrame = CFrame.new(table.unpack(i.Center)) * rot
	p.Name = n
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	pcall(function() p.CollisionFidelity = Enum.CollisionFidelity.Box end)
	local skin = p:FindFirstChildOfClass("SurfaceAppearance")
	if skin then skin.MetalnessMap = "" end -- viene vacio y ocupa memoria de video
	if COLORS[n] then p.Color = Color3.fromRGB(table.unpack(COLORS[n])) end -- lo que se ve mientras carga la textura
	local old = yard:FindFirstChild(n)
	if old then old:Destroy() end
	p.Parent = yard
end
root:Destroy()
return table.concat(out, "\\n")
`;
const COLORS = `{Ground1={48,47,46},Ground2={48,47,46},Ground3={48,47,46},WallWest={74,64,54},WallEast={70,52,44},WallBack1={100,98,82},WallBack2={100,98,82},Fence={58,46,36},Dumpster={44,66,52},Lid={34,38,36},Bags={30,31,34},Tires={28,28,29},Pallets={120,96,68},Tree={62,52,44},Copings={118,114,106},TrashBag={30,31,34},Parcel={150,116,78},IceBag={176,204,222}}`;

(async () => {
  const s = openSession({ warmupMs: 2000, timeoutMs: 60000 });
  try {
    await s.ready;
    const studio_id = await firstStudioId(s);
    for (const g of groups) {
      const json = fs.readFileSync(path.join(DEST, g + ".json"), "utf8");
      console.log(textOf(await s.call("execute_luau", { studio_id, datamodel_type: "Edit", code: `local GROUP, COLORS, JSON = "${g}", ${COLORS}, [==[${json}]==]\n${LUAU}` })));
    }
  } catch (e) {
    console.log("FALLO", e.message);
    process.exitCode = 1;
  } finally {
    s.close();
    process.exit();
  }
})();
