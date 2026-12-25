# Filma el video de la pagina dentro del juego, en camara lenta (1/4), con los modelos, animaciones y luces reales.
# Studio solo da unos 11 cuadros por segundo: al acelerar x4 en montar.py quedan ~40 y se ve fluido.
# uso: python peli.py <carpeta de trabajo> <toma>   ->  peli.json para jugar.js
import json, sys
OUT, q = sys.argv[1], sys.argv[2]
Sv = lambda c: {"luau": "Server", "code": c}
C = lambda c: {"luau": "Client", "code": c}
W = lambda s: {"wait": s}
V = lambda on: {"tool": "video_capture", "args": {"is_start": on, "datamodel_type": "Client"}}
INI = '''local D=game.ServerScriptService:WaitForChild("DebugGame",30) local t0=os.clock() repeat task.wait(.3) until #game.Players:GetPlayers()>0 or os.clock()-t0>30
task.wait(2.5) D:Invoke("night",%d) D:Invoke("mode",1) for i=1,60 do task.wait(.2) if string.find(D:Invoke("state"),"Briefing") then break end end D:Invoke("ready") task.wait(1) return D:Invoke("state")'''
# La penumbra de una persecucion sin que haya un monstruo del servidor de por medio
CAZA = '''task.spawn(function() local R=game.ReplicatedStorage.Remotes.State while true do R:FireAllClients({Phase="Night",Night=3,TotalNights=5,Mode=1,GameMode="Quick",Clock="2:40 AM",Coins=0,CoinsBy={},Bank={},Best={},Battery={},Rules={},Ready={},Caught={},Held={},HeldItems={},BookOpen={},Chores={},Discovered={},Weather="Drizzle",Light={[tostring(game.Players:GetPlayers()[1].UserId)]=%s},Monster="MrBag",Chase=true,PlayerCount=1,NightsDone=0,BriefingLeft=0}) task.wait(.05) end end)
require(game.ServerScriptService.Modules.StoreService).SetDim(true) return "caza"'''
LIB = '''game.TextChatService.BubbleChatConfiguration.Enabled=false local K={ts=.25,mons={}} _G.K=K local Run=game:GetService("RunService") local RS=game.ReplicatedStorage local P=game.Players.LocalPlayer local cam=workspace.CurrentCamera
local Rig=require(RS.Shared.CreatureRig) local CL=require(RS.Shared.CreatureLight)
for _,g in P.PlayerGui:GetChildren() do if g:IsA("ScreenGui") and g.Name~="WarmTextures" then g.Enabled=false end end P.PlayerGui.ChildAdded:Connect(function(g) if g:IsA("ScreenGui") then g.Enabled=false end end)
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.All,false) game:GetService("ProximityPromptService").Enabled=false
Run.Heartbeat:Connect(function() for _,h in workspace:GetDescendants() do if h:IsA("Highlight") or h:IsA("BillboardGui") then h.Enabled=false end end end)
for _,d in workspace:GetDescendants() do if d:IsA("ParticleEmitter") then d.TimeScale=K.ts end end
local ch=P.Character local root=ch.HumanoidRootPart root.Anchored=true ch.Animate.Enabled=false for _,d in ch:GetDescendants() do if d:IsA("BillboardGui") then d.Enabled=false end end
for _,t in ch.Humanoid.Animator:GetPlayingAnimationTracks() do t:Stop(0) end
for _,m in workspace:GetDescendants() do if m:IsA("Model") and (m:GetAttribute("Creature")=="Dog" or m:GetAttribute("Creature")=="Cat") then m:Destroy() end end
function K.anim(id,speed) if K.tr then K.tr:Stop(0) end local a=Instance.new("Animation") a.AnimationId="rbxassetid://"..id K.tr=ch.Humanoid.Animator:LoadAnimation(a) K.tr.Looped=true K.tr:Play(0) K.tr:AdjustSpeed((speed or 1)*K.ts) end
function K.yo(x,z,lx,lz) root.CFrame=CFrame.lookAt(Vector3.new(x,3.05,z),Vector3.new(lx,3.05,lz)) end
function K.mon(name) local m,r=Rig.Build(name,{Name="Peli"..name}) m:SetAttribute("Local",true) r.Root.Anchored=true m.Parent=workspace local e={M=m,R=r,N=name,St={},Cf=CFrame.new(0,-60,0)} table.insert(K.mons,e) return e end
local cc=Instance.new("ColorCorrectionEffect") cc.Parent=game.Lighting K.negro=0
function K.cam(p,l,fov,roll) K.c={p,l,fov or 50,roll or 0} end
local function eas(k) k=math.clamp(k,0,1) return k*k*(3-2*k) end K.e=eas function K.r(t,a,b) return eas((t-a)/(b-a)) end
Run:BindToRenderStep("Peli",3000,function(dt) dt=math.min(dt,.15) if not K.f then return end K.t+=dt*K.ts K.f(K.t,dt*K.ts) cc.Brightness=-K.negro
for _,e in K.mons do e.R.Root.CFrame=e.Cf*CFrame.new(0,Rig.RootUp*e.R.Scale,0) Rig.Animate(e.R,dt*K.ts,e.Cf,e.St,false) CL.Update(e.R,e.N,K.c[1]) end
for _,d in ch:GetDescendants() do if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier=K.ver and 0 or 1 end end
local t,w=K.t,K.pulso or .008 cam.CameraType=Enum.CameraType.Scriptable cam.FieldOfView=K.c[3] cam.CFrame=CFrame.lookAt(K.c[1],K.c[2])*CFrame.Angles(math.noise(t*1.7,.2)*w,math.noise(.7,t*1.5)*w,math.rad(K.c[4])+math.noise(t*1.1,4)*w*.6) end)
function K.va(f) K.t=0 K.f=f end return "listo"'''
V3 = 'local V=Vector3.new local K=_G.K '
TOMAS = {
 # nombre: (caza, luz, preparar, segundos, codigo f(t))
 'letrero': (False, False, 'K.ver=false', 2.4, 'K.cam(V(-7+t*.5,5.2,-27+t*.9),V(-1,8.6,-9),46)'),
 'vecino': (False, False, 'K.ver=false K.m=K.mon("Tomas") for _,a in workspace:GetDescendants() do if a:IsA("Animator") then for _,tr in a:GetPlayingAnimationTracks() do tr:AdjustSpeed(K.ts) end end end', 4.2,
   'local s=K.r(t,1,2.7) K.m.Cf=CFrame.lookAt(V(2.5-.6*s,-7*(1-s),-19+3.4*s),V(.4,-7*(1-s),-5)) K.m.St.Crouch=1-s K.m.St.Reach=.35*K.r(t,2.6,3.6) K.m.St.Tilt=.7*K.r(t,3,3.7) K.m.St.LookAt=V(.6,5,-4) K.cam(V(-1.5+.25*t,5.3,-4.7-.12*t),V(.55,5.2+.35*s,-11.5),46)'),
 'carla': (True, True, 'K.ver=true K.m=K.mon("Carla") K.anim(913402848,.55)', 4.4,
   'K.yo(7.2,-1.6+1.2*math.min(t,2.2),5.4,20) if t>2.2 and not K.q then K.q=true K.anim(507766388,.6) end local s=K.r(t,.2,2.8) local p=V(4.6-.2*s,11.2,14-8.6*s) K.m.Cf=CFrame.fromMatrix(p,V(-1,0,0),V(0,-1,0)) K.m.St.Cling=1 K.m.St.Agitation=.5 K.m.St.LookAt=V(5.6,3.4,-5) K.m.St.Tilt=.8*K.r(t,3,3.6) K.cam(V(4.3+.1*t,2.4+.12*t,-4.4+.45*t),V(5.4-.4*s,7+1.6*s,7-1*s),58-9*K.r(t,1.8,4))'),
 'pete': (True, False, 'K.ver=false K.m=K.mon("Pete")', 4.2,
   'local X={-13,-6.5,0,4.6} local i=t<1.2 and 1 or t<2 and 2 or t<2.7 and 3 or 4 local c=9.3 local b=0 for _,k in {1.2,2,2.7} do if math.abs(t-k)<.07 then b=1 end end K.negro=b K.m.Cf=CFrame.lookAt(V(X[i],0,14.6),V(20,0,14.6)) K.m.St.LookAt=V(24,4.5,14.6) K.m.St.Tilt=({.2,-.6,.5,0})[i]+(i==4 and .75*K.r(t,3,3.7) or 0) K.m.St.Reach=i==4 and K.r(t,3.1,4) or 0 K.cam(V(c+.12*t,5.9,14.6),V(-6,i==4 and 10.2 or 6.1,14.6),i==4 and 60 or 44)'),
 'persecucion': (True, False, 'K.ver=true K.m=K.mon("Tomas") K.anim(913376220,1.05) K.pulso=.035', 2.6,
   'local x=-7+9.5*t K.yo(x,15.5+.2*math.sin(t*2),x+5,15.3) local g=7.6-2.6*t K.m.Cf=CFrame.lookAt(V(x-g,0,13.7),V(x+6,0,14.4)) K.m.St.Crawl=.75 K.m.St.Agitation=1 K.m.St.LookAt=V(x+4,4.6,14.2) K.cam(V(x+6.2,2.7,13.6),V(x-4,4.7,14.2),62,3*math.sin(t*3))'),
 'embestida': (True, False, 'K.ver=false K.m=K.mon("Tomas") K.m2=K.mon("Tomas")', 2.3,
   'local a=t<1.5 K.m.Cf=CFrame.lookAt(V(-5,a and 0 or -40,8.5),V(-5,a and 0 or -40,-20)) K.m2.Cf=CFrame.lookAt(V(-5,a and -40 or 0,2.3),V(-5,a and -40 or 0,-20)) K.m.St.LookAt=V(-5,5.4,-1) K.m2.St.LookAt=V(-5,a and -34 or 5.8,-12) K.m.St.Tilt=1.1*K.r(t,.5,1.35) K.m.St.Crouch=.35 local s=K.r(t,1.6,1.98) K.m2.St.Tilt=.25*s K.pulso=a and .008 or .06 K.negro=(t>1.5 and t<1.6 or t>1.98) and 1 or 0 local h=K.m2.M.Head.Position if a then K.cam(V(-5,5.2,-1.6),V(-5,5.7,8),48-6*K.r(t,0,1.4)) else K.cam(V(-5,h.Y-.3,-1.9),h+V(0,-.1,0),62-16*s,5*s) end'),
}
caza, luz, prep, seg, f = TOMAS[q]
p = [C('game.Players.LocalPlayer:SetAttribute("Language","en") return 1'), Sv(INI % (3 if caza else 2)), W(2 if caza else 8)]
p.append(Sv('game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(%s)) return 1' % {'pete': '9,3.2,14.6', 'persecucion': '0,3.2,14.4', 'carla': '6,3.2,0', 'embestida': '-5,3.2,-1'}.get(q, '6,3.2,-4')))
if q == 'vecino': p += [Sv('return tostring(game.ServerScriptService.DebugGame:Invoke("customer"))'), W(9)]
if caza: p += [Sv(CAZA % ('true' if luz else 'false'))]
if luz: p += [W(4), C('game.ReplicatedStorage.Remotes.Flashlight:FireServer("toggle") return 1'), W(1)]
p += [C(LIB), C(V3 + prep + ' K.prep=function(t) K.negro=0 ' + f + ' end K.va(function() K.prep(0) end) return "prep"'), W(9 if caza else 4),
      V(True), C('local K=_G.K K.q=nil K.va(K.prep) return "accion"'), W(seg * 4 + .4), V(False), {"output": 1}]
json.dump(p, open(OUT + '/peli.json', 'w'))
