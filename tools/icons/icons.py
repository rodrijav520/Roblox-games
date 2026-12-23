import bpy,math,sys
from mathutils import Vector,Matrix
import os; OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'out')+os.sep  # blender -b -P icons.py -- [nombres]
only=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
R=math.radians
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.device='CPU'; s.cycles.samples=48; s.cycles.use_denoising=True
    s.render.film_transparent=True; s.render.resolution_x=s.render.resolution_y=320; s.view_settings.view_transform='Standard'
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True
    bg=next(n for n in w.node_tree.nodes if n.type=='BACKGROUND'); bg.inputs[0].default_value=(.75,.8,.9,1); bg.inputs[1].default_value=.75
    def area(loc,e,size,c):
        l=bpy.data.lights.new('a','AREA'); l.energy=e; l.size=size; l.color=c; o=bpy.data.objects.new('a',l); o.location=loc; s.collection.objects.link(o)
        o.rotation_euler=(-Vector(loc)).to_track_quat('-Z','Y').to_euler()
    area((-4,-5,6),520,3,(1,.95,.86)); area((5,-3,2),130,3,(.85,.92,1)); area((1,5,5),260,2,(1,.9,.75))
M={}
def mat(name,col,rough=.5,metal=0,noise=0,scale=8,emit=0,trans=0,col2=None):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; b=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
    def lin(c): return tuple((x/255)**2.2 for x in c)+(1,)
    b.inputs['Base Color'].default_value=lin(col); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    if trans: b.inputs['Transmission Weight'].default_value=trans; b.inputs['Alpha'].default_value=.35
    if emit: b.inputs['Emission Color'].default_value=lin(col); b.inputs['Emission Strength'].default_value=emit
    if noise:
        t=nt.nodes.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=scale; t.inputs['Detail'].default_value=6
        r=nt.nodes.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=.35; r.color_ramp.elements[1].position=.7
        r.color_ramp.elements[0].color=lin(col2 or tuple(x*(1-noise) for x in col)); r.color_ramp.elements[1].color=lin(col)
        nt.links.new(t.outputs[0],r.inputs[0]); nt.links.new(r.outputs[0],b.inputs['Base Color'])
        bp=nt.nodes.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=.25; nt.links.new(t.outputs[0],bp.inputs['Height']); nt.links.new(bp.outputs[0],b.inputs['Normal'])
    return m
root=None
def fin(o,m,loc=(0,0,0),rot=(0,0,0),sc=(1,1,1),bev=0,smooth=True):
    o.location=loc; o.rotation_euler=[R(a) for a in rot]; o.scale=sc
    bpy.context.view_layer.update()
    if bev:
        bpy.context.view_layer.objects.active=o; o.select_set(True); bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); o.select_set(False)
        b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=4; b.limit_method='ANGLE'
    if smooth:
        for p in o.data.polygons: p.use_smooth=True
        if hasattr(o.data,'set_sharp_from_angle'): o.data.set_sharp_from_angle(angle=R(40))
    if m: o.data.materials.append(m)
    o.parent=root; return o
def box(m,loc,size,rot=(0,0,0),bev=.05):
    bpy.ops.mesh.primitive_cube_add(size=1); return fin(bpy.context.object,m,loc,rot,size,bev)
def cyl(m,loc,r,h,rot=(0,0,0),bev=.04,r2=None,v=64):
    if r2 is None: bpy.ops.mesh.primitive_cylinder_add(radius=r,depth=h,vertices=v)
    else: bpy.ops.mesh.primitive_cone_add(radius1=r,radius2=r2,depth=h,vertices=v)
    return fin(bpy.context.object,m,loc,rot,(1,1,1),bev)
def sph(m,loc,size,rot=(0,0,0)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1,segments=48,ring_count=24); return fin(bpy.context.object,m,loc,rot,size)
def tor(m,loc,r,t,rot=(0,0,0),sc=(1,1,1)):
    bpy.ops.mesh.primitive_torus_add(major_radius=r,minor_radius=t,major_segments=72,minor_segments=20); return fin(bpy.context.object,m,loc,rot,sc)
def curve(m,pts,t,cyc=False):
    c=bpy.data.curves.new('c','CURVE'); c.dimensions='3D'; c.bevel_depth=t; c.bevel_resolution=6; sp=c.splines.new('BEZIER'); sp.bezier_points.add(len(pts)-1); sp.use_cyclic_u=cyc
    for b,p in zip(sp.bezier_points,pts): b.co=p; b.handle_left_type=b.handle_right_type='AUTO'
    o=bpy.data.objects.new('c',c); bpy.context.scene.collection.objects.link(o); c.materials.append(m); o.parent=root; return o
def flat(m,pts,depth,loc=(0,0,0),rot=(0,0,0),bev=.05):
    # contorno 2D (x,z) extruido en y
    c=bpy.data.curves.new('f','CURVE'); c.dimensions='2D'; c.fill_mode='BOTH'; c.extrude=depth/2; c.bevel_depth=bev; c.bevel_resolution=5
    sp=c.splines.new('POLY'); sp.points.add(len(pts)-1); sp.use_cyclic_u=True
    for q,p in zip(sp.points,pts): q.co=(p[0],p[1],0,1)
    o=bpy.data.objects.new('f',c); bpy.context.scene.collection.objects.link(o); c.materials.append(m); o.location=loc; o.rotation_euler=[R(90+rot[0]),R(rot[1]),R(rot[2])]; o.parent=root; return o
def render(name,rot=(0,0,0),tilt=16,yaw=24):
    root.rotation_euler=[R(a) for a in rot]; bpy.context.view_layer.update()
    s=bpy.context.scene; dg=bpy.context.evaluated_depsgraph_get(); P=[]
    for o in s.objects:
        if o.type in('MESH','CURVE'):
            e=o.evaluated_get(dg); P+= [e.matrix_world@Vector(v) for v in e.bound_box]
    d=Vector((math.sin(R(yaw))*math.cos(R(tilt)),-math.cos(R(yaw))*math.cos(R(tilt)),math.sin(R(tilt))))
    q=(-d).to_track_quat('-Z','Y'); inv=q.to_matrix().transposed(); L=[inv@p for p in P]
    lo=[min(p[i] for p in L) for i in range(2)]; hi=[max(p[i] for p in L) for i in range(2)]
    c=q.to_matrix()@Vector(((lo[0]+hi[0])/2,(lo[1]+hi[1])/2,sum(p[2] for p in L)/len(L)))
    cam=bpy.data.cameras.new('c'); cam.type='ORTHO'; cam.ortho_scale=max(hi[0]-lo[0],hi[1]-lo[1])*1.1
    o=bpy.data.objects.new('c',cam); o.location=c+d*20; o.rotation_euler=q.to_euler(); s.collection.objects.link(o); s.camera=o
    s.render.filepath=OUT+name+'.png'; bpy.ops.render.render(write_still=True)
def mk():
    global root
    root=bpy.data.objects.new('root',None); bpy.context.scene.collection.objects.link(root)
def pal():
    return dict(gold=mat('g',(236,178,58),.24,1),brass=mat('b',(206,160,82),.3,1),steel=mat('s',(196,200,206),.28,1),dark=mat('d',(44,42,42),.38,.4),wood=mat('w',(134,82,44),.45,0,.45,5),
      leather=mat('l',(122,68,36),.55,0,.35,14),paper=mat('p',(246,236,208),.8,0,.06,6),red=mat('r',(186,40,34),.4),green=mat('gr',(58,140,72),.45),black=mat('k',(24,24,26),.4),cream=mat('c',(244,232,200),.6),
      cloth=mat('cl',(56,104,72),.9,0,.3,40),glass=mat('gl',(226,240,246),.05,0,trans=1),white=mat('wh',(240,240,238),.4),orange=mat('o',(226,120,40),.4,0),blue=mat('bl',(52,104,190),.4),yellow=mat('y',(240,190,50),.6,0,.15,20))
def Book(p):
    box(p['leather'],(0,-.24,0),(2.3,.12,3),bev=.06); box(p['leather'],(0,.24,0),(2.3,.12,3),bev=.06); box(p['leather'],(-1.12,0,0),(.16,.56,3),bev=.07); box(p['paper'],(.05,0,0),(2.1,.38,2.8),bev=.02)
    box(p['gold'],(0,-.31,.55),(1.4,.03,.5),bev=.02)
    for x in(-.75,.95):
        for z in(-1.28,1.28): box(p['brass'],(x if x>0 else -.95,-.31,z),(.34,.05,.34),bev=.04)
    box(p['red'],(.55,-.02,-1.65),(.22,.04,.6),bev=.01)
    return dict(rot=(0,0,-8),yaw=30,tilt=20)
def Report(p):
    tor(p['brass'],(0,0,0),1,.14,(90,0,0)); g=cyl(mat('lens',(196,226,238),.05,0),(0,0,0),.95,.06,(90,0,0),0); cyl(p['brass'],(0,0,-1.28),.15,.36); cyl(p['wood'],(0,0,-2.1),.2,1.35,bev=.09); sph(p['white'],(-.36,-.06,.42),(.3,.03,.13),(0,-38,0))
    return dict(rot=(0,-42,0),yaw=8,tilt=6)
def Light(p):
    cyl(p['dark'],(0,0,-.3),.36,2.1); cyl(p['steel'],(0,0,.75),.38,.12); cyl(p['dark'],(0,0,1.12),.38,.66,r2=.62); cyl(p['steel'],(0,0,1.5),.66,.16); cyl(mat('e',(255,232,140),.3,0,emit=2.2),(0,0,1.57),.56,.1); cyl(p['steel'],(0,0,-1.4),.38,.14); box(p['red'],(0,-.37,.2),(.2,.1,.36),bev=.04)
    for z in(-.95,-.75,-.55,-.35): tor(p['black'],(0,0,z),.36,.035)
    return dict(rot=(38,38,0),yaw=0,tilt=14)
def star(r,k=.45,n=5): return [((r if i%2==0 else r*k)*math.sin(i*math.pi/n),(r if i%2==0 else r*k)*math.cos(i*math.pi/n)) for i in range(2*n)]
def Coin(p):
    cyl(p['gold'],(0,0,0),1.4,.28,(90,0,0),.07); tor(p['gold'],(0,-.14,0),1.2,.08,(90,0,0)); flat(p['brass'],star(.72),.1,(0,-.17,0),bev=.04)
    return dict(yaw=22,tilt=10)
def Clock(p):
    cyl(p['brass'],(0,0,0),1.3,.5,(90,0,0),.1); cyl(p['cream'],(0,-.24,0),1.1,.06,(90,0,0),.01)
    for i in range(12): a=i*math.pi/6; box(p['black'],(.92*math.sin(a),-.29,.92*math.cos(a)),(.07,.03,.24 if i%3==0 else .13),(0,math.degrees(a),0),.01)
    box(p['black'],(0,-.31,.33),(.11,.04,.75),bev=.02); box(p['black'],(.25,-.31,.14),(.12,.04,.62),(0,60,0),.02); cyl(p['red'],(0,-.33,0),.1,.08,(90,0,0),.02)
    for s in(-1,1): sph(p['brass'],(s*.72,0,1.35),(.42,.42,.3),(0,s*32,0)); cyl(p['brass'],(s*.8,0,-1.3),.1,.5,(0,-s*28,0))
    curve(p['brass'],[(-.35,0,1.55),(0,0,1.95),(.35,0,1.55)],.07)
    return dict(yaw=16,tilt=8)
def Task(p):
    box(p['wood'],(0,0,0),(2.1,.14,2.9),bev=.07); box(p['paper'],(0,-.1,-.1),(1.8,.04,2.45),bev=.01); box(p['steel'],(0,-.16,1.3),(.95,.18,.34),bev=.07); cyl(p['steel'],(0,-.14,1.52),.16,.14,(90,0,0))
    for i,z in enumerate((.62,-.1,-.82)):
        box(p['dark'],(.28,-.13,z),(.95,.02,.1),bev=.01); curve(p['green'],[(-.68,-.16,z+.02),(-.52,-.16,z-.16),(-.24,-.16,z+.24)],.055)
    return dict(yaw=20,tilt=12)
def Shutter(p):
    for x in(-1.35,1.35): box(p['red'],(x,0,0),(.24,.4,2.7),bev=.05)
    box(p['red'],(0,-.05,1.4),(2.94,.55,.5),bev=.09)
    for i in range(6): cyl(p['steel'],(0,0,.98-i*.3),.17,2.5,(0,90,0),.02)
    box(p['dark'],(0,0,-.86),(2.5,.3,.16),bev=.04); box(p['steel'],(0,-.2,-.82),(.5,.12,.1),bev=.03)
    return dict(yaw=18,tilt=10)
def Sell(p):
    k=mat('kraft',(196,146,90),.85,0,.14,10); box(k,(0,0,-.2),(1.7,1.1,2.2),bev=.05); cyl(p['white'],(-.42,.05,1.1),.3,.9); cyl(p['blue'],(-.42,.05,1.62),.2,.18)
    sph(mat('bread',(206,142,70),.7,0,.25,6),(.4,0,1.12),(.24,.24,.85),(0,14,0)); sph(p['green'],(-.02,-.2,1.05),(.34,.25,.45)); sph(p['red'],(.02,-.3,.98),(.24,.24,.24)); box(p['red'],(0,-.56,-.2),(.9,.03,.62),bev=.02); box(p['cream'],(0,-.58,-.2),(.6,.02,.12),bev=.01)
    return dict(yaw=26,tilt=14)
def SupplySlippers(p):
    a=mat('sl',(120,96,140),.95,0,.3,30); f=mat('fl',(236,226,214),1,0,.1,40)
    for s in(-1,1):
        x=s*.68; sph(p['dark'],(x,0,-.12),(.55,1.35,.12)); sph(f,(x,0,.02),(.5,1.28,.13)); sph(a,(x,-.55,.24),(.56,.82,.44)); tor(f,(x,.05,.3),.4,.11,(62,0,0),(1,1,1))
    return dict(rot=(0,0,-14),yaw=24,tilt=42)
def SupplyBattery(p):
    for x,z,r in((-.52,0,-6),(.55,-.05,8)):
        cyl(p['black'],(x,0,z-.25),.46,1.75,(0,r,0),.05); cyl(p['orange'],(x+math.sin(R(r))*.95,0,z+.86),.465,.55,(0,r,0),.05); cyl(p['steel'],(x+math.sin(R(r))*1.3,0,z+1.23),.17,.2,(0,r,0),.03); flat(p['yellow'],[(.1,.5),(-.22,-.06),(0,-.06),(-.1,-.5),(.24,.1),(.02,.1)],.04,(x-.02,-.5,z-.25),bev=.01)
    return dict(yaw=10,tilt=14)
def SupplyCandy(p):
    import random; random.seed(4); cols=[p['red'],p['yellow'],p['green'],p['blue'],p['orange'],mat('pk',(232,110,160),.35)]
    for i in range(46):
        a=random.random()*6.28; r=.78*random.random()**.5; sph(cols[i%6],(r*math.cos(a),r*math.sin(a),-.95+1.45*(i/46)),(.23,.23,.2),(random.random()*90,random.random()*90,0))
    g=mat('jar',(214,232,240),.08,0); b=next(n for n in g.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); b.inputs['Alpha'].default_value=.2
    cyl(g,(0,0,-.2),1.08,2.1,bev=.25); cyl(p['red'],(0,0,1.02),.95,.36,bev=.08); sph(p['red'],(0,0,1.34),(.24,.24,.2))
    return dict(yaw=10,tilt=14)
def heart(n=30,s=.085): return [(s*16*math.sin(t)**3,s*(13*math.cos(t)-5*math.cos(2*t)-2*math.cos(3*t)-math.cos(4*t))) for t in [(i+.5)*2*math.pi/n for i in range(n)]]
def SupplyLife(p):
    flat(mat('h',(206,30,40),.22),heart(),.42,bev=.16); sph(p['white'],(-.62,-.5,.62),(.28,.05,.16),(0,-40,0)); 
    for sz,l in(((.24,.12,.86),0),((.86,.1,.24),0)): box(p['white'],(0.12,-.5,-.05),sz,bev=.04)
    return dict(yaw=14,tilt=8)
def Bell(p):
    cyl(p['wood'],(0,0,-1.05),1.35,.3,bev=.1); bpy.ops.mesh.primitive_uv_sphere_add(radius=1.12,segments=64,ring_count=32); fin(bpy.context.object,p['gold'],(0,0,-.78),(0,0,0),(1,1,.98)); tor(p['gold'],(0,0,-.84),1.12,.1); cyl(p['brass'],(0,0,.42),.12,.3); sph(p['brass'],(0,0,.6),(.24,.24,.15))
    return dict(yaw=10,tilt=16)
def GateCamera(p):
    box(p['white'],(0,0,.3),(1.05,2.3,.95),(0,0,0),.16); box(p['white'],(0,-.1,.86),(1.2,2.55,.1),(0,0,0),.05); cyl(p['black'],(0,-1.2,.3),.4,.3,(90,0,0),.05); cyl(mat('ln',(40,70,130),.08),(0,-1.37,.3),.26,.06,(90,0,0),.02); sph(mat('led',(255,40,30),.3,emit=3),(.36,-1.17,.62),(.07,.05,.07)); cyl(p['dark'],(0,.4,-.5),.13,1); cyl(p['dark'],(0,.4,-1),.42,.14)
    return dict(rot=(0,0,-6),yaw=48,tilt=14)
def Excuse(p):
    box(p['paper'],(0,0,0),(2.5,.08,1.75),bev=.02); flat(p['cream'],[(-1.25,.87),(1.25,.87),(0,-.2)],.03,(0,-.08,0),bev=.01); cyl(p['red'],(0,-.14,-.1),.33,.12,(90,0,0),.05); flat(p['red'],star(.2),.05,(0,-.22,-.1),bev=.02)
    return dict(rot=(0,-8,0),yaw=14,tilt=14)
def QuickHands(p):
    y=p['yellow']; c=mat('cuff',(178,60,40),.9,0,.2,30)
    def hand(s,x,z,r):
        global root; 
        for i,(fx,l,a) in enumerate(((-.42,.62,-9),(-.14,.78,-3),(.14,.74,3),(.42,.58,9))): sph(y,(x+s*fx,0,z+.75+l*.35),(.17,.19,l*.72),(0,s*a,0))
        sph(y,(x,0,z+.2),(.66,.27,.68)); sph(y,(x-s*.7,-.05,z+.28),(.17,.19,.5),(0,-s*42,0)); cyl(c,(x,0,z-.62),.52,.55,bev=.08)
    hand(1,-.75,-.1,0); hand(-1,.8,.05,0)
    return dict(yaw=8,tilt=10)
def Pockets(p):
    a=p['cloth']; flat(a,[(-.55,1.5),(.55,1.5),(.72,.5),(1.25,.3),(1.2,-1.6),(-1.2,-1.6),(-1.25,.3),(-.72,.5)],.1,bev=.05); d=mat('po',(42,82,56),.9,0,.3,40)
    for x in(-.5,.5): box(d,(x,-.14,-.75),(.86,.12,.85),bev=.05); box(p['cream'],(x,-.21,-.4),(.86,.03,.06),bev=.01)
    curve(p['leather'],[(-.48,0,1.48),(-.5,.1,2.05),(0,.15,2.4),(.5,.1,2.05),(.48,0,1.48)],.06)
    for x,z in((-.48,1.4),(.48,1.4)): sph(p['brass'],(x,-.12,z),(.09,.06,.09))
    cyl(p['yellow'],(.7,-.2,-.2),.05,.7,(0,8,0),.01)
    return dict(yaw=16,tilt=8)
def TipJar(p):
    import random; random.seed(2)
    for i in range(34): a=random.random()*6.28; r=.7*random.random()**.5; cyl(p['gold'],(r*math.cos(a),r*math.sin(a),-1.05+1.3*(i/34)),.28,.07,(random.random()*50-25,random.random()*50-25,0),.02,v=32)
    cyl(p['gold'],(.12,0,1.42),.3,.08,(82,0,30),.02)
    g=mat('jar',(214,232,240),.08); b=next(n for n in g.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); b.inputs['Alpha'].default_value=.2
    cyl(g,(0,0,-.1),1.02,2.2,bev=.22); tor(p['steel'],(0,0,.95),.88,.08); box(p['cream'],(0,-1.03,-.25),(1.1,.06,.62),bev=.02); flat(p['red'],heart(40,.016),.03,(0,-1.08,-.22),bev=.01)
    return dict(yaw=10,tilt=16)
def VIP(p):
    pts=[(-1.35,-.75),(1.35,-.75),(1.55,.75),(.75,.05),(0,1.15),(-.75,.05),(-1.55,.75)]; flat(p['gold'],pts,.32,bev=.09); box(p['gold'],(0,0,-.88),(2.9,.62,.34),bev=.1)
    for x,z in((-1.55,.85),(0,1.28),(1.55,.85)): sph(p['red'],(x,0,z),(.19,.19,.19))
    for x,m in((-.8,'blue'),(0,'red'),(.8,'blue')): sph(p[m],(x,-.33,-.88),(.17,.1,.13))
    return dict(yaw=12,tilt=10)
def CoinBag(p):
    k=mat('sack',(176,136,86),.95,0,.28,34); sph(k,(0,0,-.5),(1.3,1.1,1.05)); cyl(k,(0,0,.42),.78,.5,r2=.95); tor(k,(0,0,.68),.93,.13); tor(p['red'],(0,0,.24),.84,.07)
    import random; random.seed(5)
    for i in range(20): a=random.random()*6.28; r=.72*random.random()**.5; cyl(p['gold'],(r*math.cos(a),r*math.sin(a),.78+.32*(1-r)),.3,.08,(random.random()*70-35,random.random()*70-35,0),.02,v=32)
    for x,y,rr in((-1.25,-.7,0),(1.2,-.8,30),(.75,-1.2,0)): cyl(p['gold'],(x,y,-1.45),.32,.09,(6,rr*.3,0),.02,v=32)
    return dict(yaw=8,tilt=20)
for f in (Book,Report,Light,Coin,Clock,Task,Shutter,Sell,SupplySlippers,SupplyBattery,SupplyCandy,SupplyLife,Bell,GateCamera,Excuse,QuickHands,Pockets,TipJar,VIP,CoinBag):
    if only and f.__name__ not in only: continue
    reset(); mk(); 
    try: render(f.__name__,**f(pal())); print('OK',f.__name__)
    except Exception as e:
        import traceback; print('MAL',f.__name__,e); traceback.print_exc()
