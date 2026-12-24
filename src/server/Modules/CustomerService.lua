-- CustomerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > CustomerService
-- Arma a los clientes (vecinos reales o Copycats), los hace caminar, respirar y hablar.
-- Los vecinos son R15 realistas (ver NeighborRig). Los reales parpadean y se mueven un poco; los Copycats nunca parpadean y se quedan mirando.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local NeighborRig = require(script.Parent:WaitForChild("NeighborRig"))
local GameRandom = require(script.Parent:WaitForChild("GameRandom"))
local R = GameRandom -- el azar de la partida (semilla nueva en cada partida; ver GameRandom)

local CustomerService = {}

local markers = workspace:WaitForChild("Store"):WaitForChild("Markers")

-- Precalienta los modelos R15 de los vecinos y sus retratos para el cuaderno (en segundo plano). Solo lo pide el
-- servidor que va a jugar (GameManager, al empezar la partida): la sala no arma modelos que no usa. Se puede repetir.
function CustomerService.Prepare()
	NeighborRig.Init()
end

local function copyTable(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

local function pickOther(list, current)
	local options = {}
	for _, v in ipairs(list) do
		if v ~= current then
			table.insert(options, v)
		end
	end
	return R.Pick(options)
end


local function applyChange(fake, neighbor, change)
	if change == "Shirt" then
		fake.Shirt = pickOther(Config.ShirtColors, neighbor.Shirt)
	elseif change == "Pants" then
		fake.Pants = pickOther(Config.PantsColors, neighbor.Pants)
	elseif change == "Glasses" then
		fake.Glasses = not neighbor.Glasses
	elseif change == "Hat" then
		fake.Hat = not neighbor.Hat
	elseif change == "Pet" then
		fake.Pet = pickOther(Config.Pets, neighbor.Pet)
	elseif change == "FakeOrder" then
		fake.FakeOrderName = R.Pick(Config.FakeProducts)
	elseif change == "Request" then
		fake.Request = R.Pick(Config.CopycatRequests)
	elseif change == "Owes" then
		-- Debe mas o, si ya debia algo, a veces debe menos
		local step = R.Int(1, 4) * 5
		if (neighbor.Owes or 0) >= step and R.Chance(0.4) then
			fake.Owes = neighbor.Owes - step
		else
			fake.Owes = (neighbor.Owes or 0) + step
		end
	end
end

-- Cambios que se ven a simple vista y cambios dificiles (para las noches avanzadas).
-- El pedido delata de dos formas: algo que la tienda no vende (FakeOrder) o pedir entrar o un favor (Request).
local CLEAR_CHANGES = {"Shirt", "Hat", "Glasses", "Pet", "FakeOrder", "Request"}
local SUBTLE_CHANGES = {"Owes", "Pants"}

-- Uno de los dos productos de su pagina (Order u Order2). Nadie pide otra cosa que si se venda: seria confuso.
local FIRST_CHANCE = 0.6
local function pickOrder(neighbor)
	if not neighbor.Order2 or R.Chance(FIRST_CHANCE) then
		return neighbor.Order
	end
	return neighbor.Order2
end

local shuffled = R.Shuffle

-- Lo que cambio el ultimo Copycat: el siguiente prefiere otros detalles, para que no se repita el patron
local lastChanges = {}
-- Ultimo saludo que dijo cada vecino ([id] = numero), para que no repita el mismo dos veces seguidas
local lastGreet = {}

-- Baraja y manda al final lo que se uso en el Copycat anterior
local function rankedPool(list)
	local fresh, used = {}, {}
	for _, c in ipairs(shuffled(list)) do
		table.insert(if table.find(lastChanges, c) then used else fresh, c)
	end
	for _, c in ipairs(used) do
		table.insert(fresh, c)
	end
	return fresh
end

-- Cambia de 1 a 2 detalles del vecino para crear un Copycat.
-- subtleChance: probabilidad de que cada cambio sea de los dificiles (deuda, pantalon)
local function makeCopycat(neighbor, howMany, subtleChance)
	local fake = copyTable(neighbor)
	local clear = rankedPool(CLEAR_CHANGES)
	local subtle = rankedPool(SUBTLE_CHANGES)
	local changes = {}
	for _ = 1, howMany do
		local pool = if (R.Chance(subtleChance or 0) and #subtle > 0) or #clear == 0 then subtle else clear
		local change = table.remove(pool, 1)
		if change then
			applyChange(fake, neighbor, change)
			table.insert(changes, change)
		end
	end
	lastChanges = changes
	return fake, changes
end

-- Bolsa barajada: todos los vecinos pasan antes de que alguno repita, y nunca el mismo dos veces seguidas.
-- Es de toda la partida (se vuelve a barajar cuando se acaba), asi cada noche viene un grupo distinto en otro orden.
local bag = {}
local lastNeighbor = nil
local copycatStreak, realStreak = 0, 0
local realStreakMax = 4

local function drawNeighbor()
	if #bag == 0 then
		bag = shuffled(Config.Neighbors)
		if bag[#bag] == lastNeighbor and #bag > 1 then
			bag[1], bag[#bag] = bag[#bag], bag[1]
		end
	end
	local n = table.remove(bag)
	lastNeighbor = n
	return n
end

-- Empieza una partida nueva: bolsa y rachas en cero (llamar despues de GameRandom.Reseed)
function CustomerService.ResetRun()
	bag = {}
	lastNeighbor = nil
	lastChanges = {}
	lastGreet = {}
	copycatStreak, realStreak = 0, 0
	realStreakMax = R.Int(4, 5)
end

-- Cuantos vecinos faltan en la bolsa antes de que se vuelva a barajar (para DebugGame "seed")
function CustomerService.BagLeft()
	return #bag
end

-- Globo de dialogo: chico y de tamano fijo en pixeles (no tapa la interfaz en el celular), pegado a la cabeza,
-- solo lo ve quien esta a menos de 45 studs y desaparece solo a los ~7 s. Debajo va una etiqueta chica con la deuda.
local BUBBLE_W, BUBBLE_H, CHIP_W, CHIP_H, CHIP_GAP = 220, 56, 132, 20, 4
local SPEECH_SECONDS = 7

local function buildSpeech(head)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Speech"
	gui.Size = UDim2.fromOffset(BUBBLE_W, BUBBLE_H + CHIP_GAP + CHIP_H)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.MaxDistance = 45
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.Adornee = head
	gui.Parent = head

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.new(1, 0, 0, BUBBLE_H)
	label.BackgroundColor3 = Color3.fromRGB(250, 250, 245)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.fromRGB(25, 25, 25)
	label.Font = Enum.Font.GothamMedium
	label.TextScaled = true -- se achica solo si la frase es larga, sin pasar de 3 renglones
	label.TextWrapped = true
	label.Text = ""
	label.Visible = false
	label.Parent = gui

	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 11
	limit.MaxTextSize = 16
	limit.Parent = label

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = label

	-- Deuda del vecino ("I owe you $5."): se queda mientras esta en la ventanilla; el globo se apaga solo
	local chip = Instance.new("TextLabel")
	chip.Name = "Debt"
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 0, BUBBLE_H + CHIP_GAP)
	chip.Size = UDim2.fromOffset(CHIP_W, CHIP_H)
	chip.BackgroundColor3 = Color3.fromRGB(40, 36, 30)
	chip.BackgroundTransparency = 0.15
	chip.TextColor3 = Color3.fromRGB(245, 235, 205)
	chip.Font = Enum.Font.GothamMedium
	chip.TextSize = 12
	chip.TextWrapped = true
	chip.Text = ""
	chip.Visible = false
	chip.Parent = gui
	local chipCorner = Instance.new("UICorner")
	chipCorner.CornerRadius = UDim.new(0, 8)
	chipCorner.Parent = chip

	return label, chip
end

-- Datos para la voz (la reproduce el cliente, ver Shared/Voice.lua y VoiceController): quien habla y si es Copycat.
-- La frase concreta va en el atributo VoiceLine del globo cada vez que se llama a Say (con VoiceSeq que cambia siempre).
local function tagSpeech(visit)
	pcall(function()
		local gui = visit.Speech.Parent
		gui:SetAttribute("VoiceSpeaker", if visit.IsLicha then "Alice" else visit.Neighbor.Id)
		gui:SetAttribute("VoiceCopy", visit.IsCopycat == true)
		gui:SetAttribute("VoiceFake", visit.IsLicha == true)
		gui:SetAttribute("VoiceLine", "")
		gui:SetAttribute("VoiceSeq", 0)
	end)
end

local function standCFrame(position, lookAtPosition)
	local p = position + Vector3.new(0, 3, 0)
	local l = Vector3.new(lookAtPosition.X, p.Y, lookAtPosition.Z)
	return CFrame.lookAt(p, l)
end

---------------------------------------------------------------------
-- Movimiento: el modelo y su animacion viven en NeighborRig (R15 o piezas); aqui solo se mueve la raiz
---------------------------------------------------------------------
-- Camina (o gira) hasta targetCFrame en "seconds" segundos
local function moveTo(visit, targetCFrame, seconds, walking)
	local rig = visit.Rig
	local startCF = visit.Root
	local distance = (targetCFrame.Position - startCF.Position).Magnitude
	rig:SetMoving(walking == true, if seconds > 0 then distance / seconds else 0)
	local value = Instance.new("CFrameValue")
	value.Value = startCF
	local conn = value.Changed:Connect(function(cf)
		visit.Root = cf
		rig:SetRoot(cf)
	end)
	local tween = TweenService:Create(value, TweenInfo.new(seconds, Enum.EasingStyle.Linear), {Value = targetCFrame})
	tween:Play()
	tween.Completed:Wait()
	conn:Disconnect()
	value:Destroy()
	visit.Root = targetCFrame
	rig:SetRoot(targetCFrame)
	rig:SetMoving(false)
end

-- Frases de cada vecino: 3 saludos cortos (uno al azar, sin repetir el anterior), un "gracias" y un "eh?!" cuando le
-- bajan la cortina. Salen de tools/voice/lines.json y cada una tiene su voz (ids N_<Id>_1..3, N_<Id>_T, N_<Id>_H) y su
-- traduccion exacta en Locale.lua. Aqui NO se arman oraciones pegando pedazos: el pedido va al panel y la deuda a su etiqueta.
-- BEGIN NEIGHBOR LINES (generado por tools/voice/sync_lines.py, no editar a mano)
local NEIGHBOR_LINES = {
	MrTony = {
		Greet = {"Mr. Tony here! Hope your night's going better than my parking.", "Evening! It's Tony. Yes, again. You're welcome.", "Tony at the window! Quick, nobody tell my wife I'm out."},
		Thanks = "Thanks, you're a lifesaver! Goodnight, kid.",
		Huh = "Hey, hey! It's Tony! Why the shutter?!",
	},
	MrsMartha = {
		Greet = {"Hello, sweetheart! Martha here. Isn't it freezing?", "Oh good, you're still awake. Don't work too hard, dear.", "Evening, dear. My knitting club says hi."},
		Thanks = "Thank you, dear. You're an angel!",
		Huh = "Dear? It's me, Martha! Did I do something?",
	},
	Louie = {
		Greet = {"Yo! Louie here. Please say you're open.", "Hey, it's Louie. Quick question: are you a robot?", "Louie here! I ran all the way. Well, walked. Fast."},
		Thanks = "Awesome, thanks! You're the coolest!",
		Huh = "Whoa, whoa! It's me, Louie! Not cool, man!",
	},
	MrsRose = {
		Greet = {"Rose here, darling. Guess what I just heard?", "Good evening! The whole street is buzzing tonight.", "Rose again! Did you miss me? Be honest."},
		Thanks = "Lovely, darling. I'll tell everyone how nice you are.",
		Huh = "Excuse me?! It's Rose! I'm shocked, simply shocked!",
	},
	MrJoe = {
		Greet = {"Joe. Long day. Longer night.", "Evening. If I yawn, it's nothing personal.", "Joe here. I'd say hi twice, but I'm saving energy."},
		Thanks = "Thanks. Now I'm going home to nap for a year.",
		Huh = "Huh? It's Joe. Too tired to argue.",
	},
	MissJune = {
		Greet = {"Good evening! June here. No homework tonight, I promise.", "Hi! Miss June. Did everybody do their reading?", "Hello, hello! Miss June is here for a gold star."},
		Thanks = "A gold star for you! Goodnight!",
		Huh = "Oh no! It's Miss June! Are we in trouble?",
	},
	Ned = {
		Greet = {"Hi, Ned here. Um, hello. Is it okay to talk?", "Ned! I counted forty-two steps to get here. Weird, right?", "Hey, it's Ned. Fun fact: owls can't move their eyes."},
		Thanks = "Whoa, thanks! That went better than I planned.",
		Huh = "Wait, what? It's me, Ned! Did I say something weird?",
	},
	MrsTheresa = {
		Greet = {"Theresa here. Don't dawdle, dear. I'm not getting any younger.", "Good evening. You look tired. Drink some water.", "Theresa, dear. In my day, stores closed at nine."},
		Thanks = "Thank you. Now sit up straight, sweetheart.",
		Huh = "Excuse me, young man! It's Theresa! Lift that shutter!",
	},
	MrBob = {
		Greet = {"Bob. Just Bob. Not Rob. Not Bobby.", "Evening. I forgot why I came. Give me a second.", "Hey, it's Bob. I lost my wallet. Found it. Hi."},
		Thanks = "Thanks. I'll remember this. Probably.",
		Huh = "Hm? It's Bob. Did I forget something again?",
	},
	Penny = {
		Greet = {"Hi, it's Penny! I'm allowed out. Mostly.", "Penny here! I can whistle. Listen... nope, it's gone.", "Hello! It's Penny! I made you a song. It has two words."},
		Thanks = "Yay, thank you! You're my favorite grown-up!",
		Huh = "Hey! It's Penny! I'm not a monster, promise!",
	},
	ProfRay = {
		Greet = {"Professor Ray here. Fun fact: night happens because Earth spins.", "Good evening! Allow me to explain why I'm here. Never mind.", "Ray here! That's R-A-Y, like a ray of sunshine. Or the fish."},
		Thanks = "Excellent! Let me explain why that was excellent.",
		Huh = "Preposterous! I'm Professor Ray! I can prove it!",
	},
	GrandpaGus = {
		Greet = {"Gus here. My knees say hello. Loudly.", "Ohh, my knees. Hi, hi. It's Gus.", "Back in my day, we walked uphill both ways. Evening!"},
		Thanks = "Thanks, son. Now I have to walk home. Ow.",
		Huh = "Hey! It's Gus! My knees came all this way!",
	},
	MsDiana = {
		Greet = {"Diana here. Make it quick, I have a date with my couch.", "Evening, darling. You look sharp. For a night shift.", "Diana. Yes, the one with the great laugh. Hello!"},
		Thanks = "Smooth service. Five stars, darling.",
		Huh = "Excuse me? It's Diana! Do I look suspicious?",
	},
	MrHank = {
		Greet = {"Hank here! Why did the chicken cross the road? Ask me later.", "Evening! Knock knock. Just kidding, there's a window.", "It's Hank! I'd shake your hand, but there's glass in the way."},
		Thanks = "Thanks, pal! I'll be back. That's a promise, not a threat.",
		Huh = "Hey! It's Hank! Is this a joke? I love jokes!",
	},
	Lily = {
		Greet = {"Hi... it's Lily. Sorry. I'm always sorry. Sorry.", "Oh, hi. Lily. I'll be really quiet. Like a mouse.", "Hello. It's Lily. Um... nice night. If you like dark."},
		Thanks = "Thank you so much! I'll tell my friends. Both of them.",
		Huh = "Oh no! It's me, Lily! Did I do something?",
	},
	Sam = {
		Greet = {"Sam here. Chill night, huh? Super chill.", "Hey. Sam. I'd say something clever, but it's late.", "Sam! No rush. Okay, a little rush. It's cold out."},
		Thanks = "Cool, thanks. You're a legend.",
		Huh = "Whoa, hold on. It's Sam. We're cool, right?",
	},
	MrsChen = {
		Greet = {"Mrs. Chen. Please be quick. My show is on.", "Good evening. You look like you need a nap.", "Chen here. I never forget a face. Or a price."},
		Thanks = "Thank you. Good service. Don't let it go to your head.",
		Huh = "Hmph! I'm Mrs. Chen! Raise that shutter, please!",
	},
	DrPatel = {
		Greet = {"Dr. Patel here. Quick checkup: you're awake. Good.", "Good evening. Doctor's orders: drink water and smile.", "Evening! I'm off duty, so no medical advice. Okay, one: sleep."},
		Thanks = "Thank you. Doctor approved! Take care now.",
		Huh = "Oh? I'm Dr. Patel! This is quite alarming.",
	},
	MrOmar = {
		Greet = {"Omar here, my friend! Beautiful night for a walk.", "Good evening! My grandmother always said: be kind to shopkeepers.", "Hello, hello! It's Omar. I told three people about this store."},
		Thanks = "Thank you, my friend! May your night be quiet.",
		Huh = "My friend! It's Omar! There must be a mistake!",
	},
	GrannyMae = {
		Greet = {"Hello, sweetie. It's Granny Mae. Have we met? Kidding.", "Granny Mae! Come closer, dear. My ears are on vacation.", "Evening, sweetie. I napped in the park. Don't tell."},
		Thanks = "Bless your heart, sweetie. You remind me of my grandson.",
		Huh = "Oh my! It's me, Granny Mae! Are you teasing me?",
	},
}
-- END NEIGHBOR LINES

-- Vecinos de la ronda 9. Sus voces son de tools/voice/nuevas.py (ids N_<Id>_1..3, _T, _H y _W1..6 para la impaciencia)
local NEW_LINES = {
	MrFrank = {
		Greet = {"Frank here. I carried mail for thirty years. My feet remember.", "Evening! Frank. No letters tonight, just me.", "It's Frank. I still walk my old route. Habit."},
		Thanks = "Much obliged. I'll deliver myself home now.",
		Huh = "Hey! It's Frank! Return to sender?!",
	},
	NurseKim = {
		Greet = {"Hi, it's Kim. Long shift at the clinic. Please be quick.", "Kim here. I haven't sat down since lunch. Yesterday's lunch.", "Evening! Nurse Kim. You look pale. Or is that the light?"},
		Thanks = "You're a lifesaver. And I would know.",
		Huh = "Excuse me? It's Kim! I just want to go to bed!",
	},
	Rico = {
		Greet = {"Yo, Rico here! I skated all the way. Fell twice.", "What's up? It's Rico. My board squeaks more than I do.", "Rico at the window! Nice pajamas. Oh, that's your uniform."},
		Thanks = "Sweet, thanks! Catch you later!",
		Huh = "Bro! It's Rico! Why are you shutting me out?",
	},
	MrsDolores = {
		Greet = {"Dolores here, honey. I brought no cookies. I ate them.", "Good evening. It's Dolores. My bird never stops talking.", "It's Mrs. Dolores! Did you hear that noise? No? Good."},
		Thanks = "Thank you, honey. Stay warm in there.",
		Huh = "Honey, it's Dolores! Do you need new glasses?",
	},
}

-- Lo que comenta un vecino sobre una anomalia activa (pista dicha; sin voz). Una frase por anomalia, sin decir el
-- lugar cuando cambia de una vez a otra. Para las que no estan aqui se usa la frase de su zona (Config.AnomalyAreas).
local ANOMALY_REMARKS = {
	Calendar = "Whose handprints are those? They're huge.",
	Photo = "Was Alice's picture always upside down?",
	ExtraSoda = "Those drinks look very green. I'll have water.",
	RedLight = "A red light? Are you developing photos?",
	MovedProduct = "You know your groceries are on the floor?",
	MissingProduct = "Sold out already? That was fast.",
	WallClock = "Is that clock supposed to do that?",
	Radio = "Your radio is whispering. Rude.",
	Plant = "Your plant took quite a fall.",
	Chair = "That chair is floating. I'm not asking.",
	Register = "Your register is wide open, you know.",
	HookBag = "Did that plastic bag just breathe?",
	LuckyCat = "Your lucky cat looks... less lucky.",
	Phone = "Aren't you going to answer that phone?",
	PriceBoard = "Who wrote those prices? Scary.",
	GumMachine = "The gumballs are looking at me.",
	Footprints = "Somebody didn't wipe their feet.",
	Puddle = "You've got a leak. I hope it's a leak.",
	FrostedFridge = "Is somebody standing in your fridge?",
	BookColor = "Your notebook had a rough night.",
	Broom = "Nice trick with the broom. Stop it.",
	Candle = "Candles on the floor? Bit early for birthdays.",
	ShelfTilt = "Sounds like a shelf gave up.",
	Poster = "Did you write that on the wall?",
	Basket = "That doll was not there a minute ago.",
	TVShow = "Did your TV just turn on by itself?",
	ClockBackwards = "Your clock is going backwards. Lucky you.",
	SignLetters = "Who taught your signs to spell?",
	PhotoEyes = "That missing poster keeps looking at me.",
	CoatStand = "Is that a coat... or a very quiet friend?",
	CanTower = "Who stacked those cans? An acrobat?",
	FridgeDoor = "Your fridge door has a mind of its own.",
	CeilingFan = "Nice fan. Didn't it break weeks ago?",
	GiantProduct = "I'll take the small size, please.",
	WelcomeMat = "Your doormat is being very rude.",
	FloorShadow = "That shadow on your floor... whose is it?",
	CeilingPrints = "Who walks on your ceiling?",
	RegisterRings = "Your register is ringing up nobody.",
	StoreroomLight = "Is somebody working in your back room?",
}
local AREA_REMARKS = {
	Window = "Something's odd by your window.",
	WallLeft = "Check the wall by your storeroom.",
	WallRight = "Check the wall by your cooler.",
	WallBack = "Something's off on your back wall.",
	Fridge = "Your fridge is acting funny.",
	Ceiling = "You might want to look up.",
	Shelves = "Your shelves don't look right.",
	Corner = "What's going on in that corner?",
	Floor = "Watch your step back there.",
	Counter = "Something's off on your counter.",
}
local VAGUE_REMARK = "Something looks different in there."
local REMARK_CHANCE = 0.6       -- no todos los vecinos se fijan

-- Si alguien agrega un vecino a Config sin guion, dice esto (sin voz)
local GENERIC_LINES = {Greet = {"Good evening!"}, Thanks = "Thank you!", Huh = "Hey! It's me!"}

local DEBT_LINE = "I owe you $%d."
local NO_DEBT_LINE = "I don't owe anything."

-- Devuelve las frases del vecino y si tienen voz grabada
-- Impaciencia. El orden es el de los audios: no moverlas sin regrabar.
local IMPATIENT_REAL = {
	"Hello? I don't have all night.",
	"Could you hurry up a little?",
	"It's cold out here...",
	"Is anyone working tonight?",
	"Everything okay in there?",
	"I'm turning into an icicle out here.",
}
local IMPATIENT_COPY = {
	"I can wait. I can wait a long time.",
	"Open up. Open up. Open up.",
	"Why are you looking at me like that?",
	"Aren't you going to open?",
	"Look at me. Look at me.",
}

-- Vecinas (para saber que voz usa su Copycat)
local FEMALE = {MrsMartha = true, MrsRose = true, MissJune = true, MrsTheresa = true, Penny = true, MsDiana = true, Lily = true,
	Sam = false, MrsChen = true, GrannyMae = true, NurseKim = true, MrsDolores = true}

local function linesFor(neighbor)
	local voiced = NEIGHBOR_LINES[neighbor.Id] or NEW_LINES[neighbor.Id]
	return voiced or GENERIC_LINES, voiced ~= nil
end

local function pickGreeting(neighbor)
	local set, hasVoice = linesFor(neighbor)
	local options = {}
	for i = 1, #set.Greet do
		if i ~= lastGreet[neighbor.Id] or #set.Greet == 1 then
			table.insert(options, i)
		end
	end
	local i = R.Pick(options)
	lastGreet[neighbor.Id] = i
	return set.Greet[i], if hasVoice then string.format("N_%s_%d", neighbor.Id, i) else nil
end

-- Lo que dice al recibir su pedido (con su voz si llama a Say con este texto)
function CustomerService.ThanksLine(visit)
	local set = linesFor(visit.Neighbor)
	return set.Thanks
end

-- Lo que dice cuando le bajan la cortina (para llamar Say(visit, RefuseLine(visit))). La falsa Ms. Alice no dice nada.
function CustomerService.RefuseLine(visit)
	if visit.IsLicha then
		return "..."
	end
	local set = linesFor(visit.Neighbor)
	return set.Huh
end

-- Segundo producto de un pedido doble: el otro de su pagina
local function pickSecondItem(neighbor, firstId)
	return if firstId == neighbor.Order2 then neighbor.Order else neighbor.Order2 or neighbor.Order
end

local function newVisitRecord(neighbor, look, isCopycat, rig)
	local speech, debtLabel = buildSpeech(rig.Head)
	local visit = {
		Neighbor = neighbor,
		Look = look,
		IsCopycat = isCopycat,
		Rig = rig,
		Model = rig.Model,
		Root = rig.Model.PrimaryPart.CFrame,
		Speech = speech,
		DebtLabel = debtLabel,
		Voices = {}, -- texto en ingles -> id de la frase con voz (Say lo usa para avisarle al cliente que voz tocar)
		Decided = false,
	}
	return visit
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
-- Crea una visita: elige vecino, decide si es Copycat, arma el modelo
-- nightParams: lo que devuelve Config.Difficulty(modo, noche)
function CustomerService.NewVisit(nightParams)
	CustomerService.Prepare() -- respaldo: normalmente ya se llamo al empezar la partida
	local neighbor = drawNeighbor()
	local isCopycat = R.Chance(nightParams.CopycatChance)
	-- Sin rachas raras: nunca mas de 2 Copycats seguidos ni mas de 4 vecinos reales seguidos
	if copycatStreak >= 2 then
		isCopycat = false
	elseif realStreak >= realStreakMax and nightParams.CopycatChance > 0 then
		isCopycat = true
	end
	if isCopycat then
		copycatStreak, realStreak = copycatStreak + 1, 0
	else
		copycatStreak, realStreak = 0, realStreak + 1
	end
	local look, changes = copyTable(neighbor), nil
	if isCopycat then
		look, changes = makeCopycat(neighbor, R.Int(nightParams.Changes[1], nightParams.Changes[2]), nightParams.SubtleChance)
	end
	look.Order = pickOrder(neighbor)

	-- Productos del pedido (1 o 2). Un pedido raro (FakeOrderName) no se puede entregar
	local items = {}
	if look.FakeOrderName then
		table.insert(items, {Name = look.FakeOrderName, Fake = true})
	else
		local product = Config.GetProduct(look.Order)
		table.insert(items, {Id = look.Order, Name = product and product.Name or "something", Location = product and product.Location})
	end
	local forceDouble = CustomerService.ForceDouble
	CustomerService.ForceDouble = false
	if forceDouble or R.Chance(nightParams.DoubleOrderChance or 0) then
		local secondId = pickSecondItem(neighbor, items[1].Id)
		local second = Config.GetProduct(secondId)
		if second and second.Id ~= items[1].Id then
			table.insert(items, {Id = second.Id, Name = second.Name, Location = second.Location})
			if R.Chance(0.5) then
				items[1], items[2] = items[2], items[1]
			end
		end
	end
	local names, hasFake, fakeName = {}, false, nil
	for _, it in ipairs(items) do
		table.insert(names, it.Name)
		if it.Fake then
			hasFake, fakeName = true, it.Name
		end
	end
	local orderName = table.concat(names, " and ")

	local visit = newVisitRecord(neighbor, look, isCopycat, NeighborRig.Create(look, isCopycat))
	visit.Changes = changes
	visit.Items = items
	visit.Delivered = {}
	visit.HasFake = hasFake
	visit.FakeName = fakeName
	visit.Request = look.Request          -- lo que pide de mas un Copycat (GameManager lo hace decir)
	visit.OrderId = items[1].Id          -- compatibilidad: primer producto (nil si es un pedido raro)
	visit.OrderName = orderName
	visit.DecisionTime = Config.DecisionTime + (if #items > 1 then Config.DoubleOrderExtraTime else 0)
	-- Lo que dice: un saludo corto con su voz. El pedido va al panel (OrderPayload) y la deuda a la etiqueta del globo
	local greeting, greetingId = pickGreeting(neighbor)
	visit.Line = greeting
	visit.Voices[greeting] = greetingId
	local set, hasVoice = linesFor(neighbor)
	if hasVoice then
		visit.Voices[set.Thanks] = "N_" .. neighbor.Id .. "_T"
		visit.Voices[set.Huh] = "N_" .. neighbor.Id .. "_H"
	end
	visit.HuhText = set.Huh
	visit.HuhId = if hasVoice then "N_" .. neighbor.Id .. "_H" else nil
	-- Al Copycat que pide un favor le cambia la voz (C_M_* o C_F_*): es otra pista
	if isCopycat then
		local kind = if FEMALE[neighbor.Id] then "F" else "M"
		local at = visit.Request and table.find(Config.CopycatRequests, visit.Request)
		if at then
			visit.Voices[visit.Request] = string.format("C_%s_F%d", kind, at)
		end
		for i, line in ipairs(IMPATIENT_COPY) do
			visit.Voices[line] = string.format("C_%s_W%d", kind, i)
		end
	elseif NEW_LINES[neighbor.Id] then
		for i, line in ipairs(IMPATIENT_REAL) do
			visit.Voices[line] = string.format("N_%s_W%d", neighbor.Id, i)
		end
	end
	visit.DebtText = if (look.Owes or 0) > 0 then string.format(DEBT_LINE, look.Owes) else NO_DEBT_LINE
	visit.DebtLabel.Text = visit.DebtText
	tagSpeech(visit)
	return visit
end

-- Lo que ve la interfaz: state.Order = {Items, Names, Delivered, Locations, Double, Fake, Time}
-- Items: ids de producto (o el nombre si es un pedido raro); Delivered/Locations van por id
function CustomerService.OrderPayload(visit)
	if not visit or visit.IsLicha or not visit.Items or #visit.Items == 0 then
		return nil
	end
	local items, names, delivered, locations = {}, {}, {}, {}
	for _, it in ipairs(visit.Items) do
		table.insert(items, it.Id or it.Name)
		table.insert(names, it.Name)
		if it.Id then
			locations[it.Id] = it.Location
			if visit.Delivered[it.Id] then
				delivered[it.Id] = true
			end
		end
	end
	return {Items = items, Names = names, Delivered = delivered, Locations = locations,
		Double = #items > 1, Fake = visit.HasFake == true, Time = visit.DecisionTime,
		Owes = visit.Look and visit.Look.Owes or 0}
end

-- Nombres de lo que todavia falta entregar
function CustomerService.MissingNames(visit)
	local list = {}
	for _, it in ipairs(visit.Items or {}) do
		if not (it.Id and visit.Delivered[it.Id]) then
			table.insert(list, it.Name)
		end
	end
	return list
end

-- Lugares donde todavia hay que buscar ("Cooler + Storeroom"), sin repetir; nil si no falta nada
function CustomerService.MissingPlaces(visit)
	local places = {}
	for _, it in ipairs(visit.Items or {}) do
		if it.Location and not visit.Delivered[it.Id] and not table.find(places, it.Location) then
			table.insert(places, it.Location)
		end
	end
	if #places == 0 then
		return nil
	end
	return table.concat(places, " + ")
end

function CustomerService.IsComplete(visit)
	if not visit.Items or #visit.Items == 0 or visit.HasFake then
		return false
	end
	for _, it in ipairs(visit.Items) do
		if not visit.Delivered[it.Id] then
			return false
		end
	end
	return true
end

-- Entrega los productos que lleva un jugador (lista de ids) y devuelve los ids que sirvieron
function CustomerService.Deliver(visit, heldIds)
	local given = {}
	if visit.HasFake then
		return given
	end
	for _, id in ipairs(heldIds) do
		for _, it in ipairs(visit.Items or {}) do
			if it.Id == id and not visit.Delivered[id] then
				visit.Delivered[id] = true
				table.insert(given, id)
				break
			end
		end
	end
	return given
end

-- La visita final de la noche 5: The Hollow Man disfrazado de Ms. Alice. variant = uno de Config.LichaVariants
-- (lo que pide, la pista que la delata y su frase de impaciencia cambian segun la variante).
function CustomerService.NewLichaVisit(variant)
	CustomerService.Prepare()
	local look = Config.Licha
	local visit = newVisitRecord(look, look, true, NeighborRig.Create(look, true))
	visit.IsLicha = true
	visit.Items = {}
	visit.Delivered = {}
	visit.DecisionTime = Config.DecisionTime
	visit.OrderId = nil
	visit.OrderName = ""
	visit.Line = variant and variant.Line or look.Line
	visit.ImpatientLine = variant and variant.Impatient
	visit.Clue = variant and variant.Clue
	visit.Variant = variant and variant.Id
	visit.SellText = "Open the gate"
	-- Voz de Ms. Alice (ids A_<Variante>_Line / _Impatient / _Clue, ver tools/voice/lines.json)
	local vid = (variant and variant.Id) or "Keys"
	visit.Voices[visit.Line] = "A_" .. vid .. "_Line"
	if visit.ImpatientLine then
		visit.Voices[visit.ImpatientLine] = "A_" .. vid .. "_Impatient"
	end
	if visit.Clue then
		visit.Voices[visit.Clue] = "A_" .. vid .. "_Clue"
	end
	visit.Voices["Thank you, sweetie..."] = "A_Fake_Thanks"
	visit.Voices["Sweetie? ...Fine. I'll wait."] = "A_Fake_Wait"
	visit.DebtLabel.Visible = false
	tagSpeech(visit)
	return visit
end

-- Un vecino comenta una anomalia activa. Devuelve la frase (para Say) o nil: no todos se fijan, cada uno comenta
-- una sola vez y la falsa Ms. Alice nunca ayuda. Copycats y vecinos reales comentan igual (no es pista de quien es).
function CustomerService.AnomalyRemark(visit, anomalyId)
	if not visit or visit.IsLicha or visit.Decided or visit.Remarked or type(anomalyId) ~= "string" then
		return nil
	end
	if visit.Notices == nil then
		visit.Notices = R.Chance(REMARK_CHANCE)
	end
	if not visit.Notices then
		return nil
	end
	visit.Remarked = true
	return ANOMALY_REMARKS[anomalyId] or AREA_REMARKS[Config.AnomalyAreas[anomalyId] or ""] or VAGUE_REMARK
end

function CustomerService.WalkIn(visit)
	local spawnPos = markers.CustomerSpawn.Position
	local spotPos = markers.CustomerSpot.Position
	visit.Root = standCFrame(spawnPos, spotPos)
	visit.Rig:SetRoot(visit.Root)
	visit.Rig:Snap()
	-- La mascota va sentada en la repisa de la ventanilla: mientras su dueno camina por la banqueta no se muestra
	visit.Rig:SetPetVisible(false)
	visit.Model.Parent = workspace
	moveTo(visit, standCFrame(spotPos, spotPos + (spotPos - spawnPos)), Config.WalkTime, true)
	moveTo(visit, standCFrame(spotPos, spotPos + Vector3.new(0, 0, 5)), 0.3, false)
	visit.Rig:SetPetVisible(true)
	visit.Rig:SetAtWindow(true)
	Sounds.Play("CustomerBell", visit.Model.PrimaryPart)
	CustomerService.Say(visit, visit.Line)
end

-- Apaga el globo poco a poco
local function fadeOut(visit)
	local label = visit.Speech
	if not label or not label.Parent then
		return
	end
	local tween = TweenService:Create(label, TweenInfo.new(0.6), {BackgroundTransparency = 1, TextTransparency = 1})
	visit.FadeTween = tween
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and visit.FadeTween == tween and label.Parent then
			label.Visible = false
		end
	end)
	tween:Play()
end

-- Muestra una frase en el globo y avisa al cliente que voz tocar (atributos VoiceLine y VoiceSeq del globo).
-- text: la frase en ingles (cada cliente la traduce). Frases con voz: el saludo, ThanksLine, RefuseLine, las de la
-- falsa Ms. Alice. "Hey! It's really me..." (lo que dice GameManager al bajarle la cortina a un vecino real) se cambia
-- por el "eh?!" propio de ese vecino. Lo demas ("...", quejas, "Thanks! I still need X.") se muestra sin voz.
function CustomerService.Say(visit, text)
	if not (visit and visit.Speech and visit.Speech.Parent) then
		return
	end
	local id = visit.Voices[text]
	if text == "Hey! It's really me..." and visit.HuhText and not visit.IsLicha then
		text, id = visit.HuhText, visit.HuhId
	end
	local label = visit.Speech
	if visit.FadeTween then
		visit.FadeTween:Cancel()
		visit.FadeTween = nil
	end
	visit.SaySeq = (visit.SaySeq or 0) + 1
	local mine = visit.SaySeq
	label.BackgroundTransparency = 0.1
	label.TextTransparency = 0
	label.Text = text
	label.Visible = text ~= ""
	if visit.DebtLabel and not visit.IsLicha then
		visit.DebtLabel.Visible = text ~= ""
	end
	local gui = label.Parent
	gui:SetAttribute("VoiceLine", if text ~= "" and id then id else "")
	gui:SetAttribute("VoiceSeq", mine)
	if text ~= "" then
		task.delay(SPEECH_SECONDS, function()
			if visit.SaySeq == mine then
				fadeOut(visit)
			end
		end)
	end
end

-- El cliente se queja cuando se le acaba la paciencia. Devuelve la frase.
function CustomerService.Impatient(visit)
	local line
	if visit.IsLicha then
		line = visit.ImpatientLine or "Sweetie, it's freezing. Please open the gate."
	elseif visit.IsCopycat then
		line = R.Pick(IMPATIENT_COPY)
	else
		line = R.Pick(IMPATIENT_REAL)
	end
	CustomerService.Say(visit, line)
	return line
end

function CustomerService.WalkOut(visit)
	if not visit.Model.Parent then
		visit.Rig:Destroy()
		return
	end
	local spotPos = markers.CustomerSpot.Position
	local exitPos = markers.CustomerExit.Position
	task.wait(1.2)
	CustomerService.Say(visit, "")
	visit.Rig:SetAtWindow(false)
	visit.Rig:SetPetVisible(false)
	moveTo(visit, standCFrame(spotPos, exitPos), 0.3, false)
	moveTo(visit, standCFrame(exitPos, exitPos + (exitPos - spotPos)), Config.WalkTime, true)
	visit.Rig:Destroy()
end

function CustomerService.Remove(visit)
	if visit then
		if visit.Rig then
			visit.Rig:Destroy()
		elseif visit.Model then
			visit.Model:Destroy()
		end
	end
end

return CustomerService
