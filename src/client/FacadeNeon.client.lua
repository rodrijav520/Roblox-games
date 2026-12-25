-- FacadeNeon (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > FacadeNeon
-- El rotulo de neon de la fachada (Workspace.Store.Sign) parpadea apenas: de vez en cuando baja un instante,
-- una o dos veces seguidas, y se queda un rato prendido. Solo cambia la transparencia del texto y la luz del rotulo,
-- asi que no choca con la traduccion ni con la cinematica. El letrero OPEN 24H ya lo parpadea AtmosphereController.

local store = workspace:WaitForChild("Store", 30)
local sign = store and store:WaitForChild("Sign", 10)
if not sign then
	return
end

local gui = sign:FindFirstChildWhichIsA("SurfaceGui")
local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
if not label then
	return
end

local baseStroke = label.TextStrokeTransparency

local function dim(on)
	if on then
		label.TextTransparency = 0.5
		label.TextStrokeTransparency = math.min(1, baseStroke + 0.55)
		sign:SetAttribute("Blink", 0.4) -- la luz la mueve AtmosphereController, que la contiene adentro de la tienda
	else
		label.TextTransparency = 0
		label.TextStrokeTransparency = baseStroke
		sign:SetAttribute("Blink", 1)
	end
end

while sign.Parent do
	task.wait(3 + math.random() * 8)
	for _ = 1, math.random(1, 3) do
		dim(true)
		task.wait(0.04 + math.random() * 0.08)
		dim(false)
		task.wait(0.05 + math.random() * 0.14)
	end
end
