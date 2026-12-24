# Uso: python cards.py carpeta_iconos captura_perro.jpg carpeta_fuentes salida
import sys,os
from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageChops,ImageEnhance
IC,DOG,F,O=sys.argv[1:5]; S=1024; os.makedirs(O,exist_ok=True)
def font(s): return ImageFont.truetype(os.path.join(F,'Oswald-Bold.ttf'),s)
def bg(c1,c2):
    m=Image.new('L',(256,256)); p=m.load()
    for y in range(256):
        for x in range(256): p[x,y]=int(max(0,255*(1-(((x-128)**2+(y-112)**2)**.5)/175)))
    m=m.resize((S,S),Image.BICUBIC); im=Image.composite(Image.new('RGB',(S,S),c1),Image.new('RGB',(S,S),c2),m)
    r=Image.new('L',(S,S),0); d=ImageDraw.Draw(r)
    import math
    for k in range(16):
        a=k*math.pi/8; d.polygon([(512,480),(512+900*math.cos(a),480+900*math.sin(a)),(512+900*math.cos(a+.19),480+900*math.sin(a+.19))],fill=22)
    return Image.composite(Image.new('RGB',(S,S),(255,240,210)),im,r.filter(ImageFilter.GaussianBlur(5))).convert('RGBA')
def ico(n): 
    i=Image.open(os.path.join(IC,n+'.png')).convert('RGBA'); return i.crop(i.getchannel('A').point(lambda v:255 if v>8 else 0).getbbox())
def put(im,i,w,cx,cy,rot=0):
    if rot: i=i.rotate(rot,Image.BICUBIC,expand=True)
    k=w/max(i.size); i=i.resize((int(i.width*k),int(i.height*k)),Image.LANCZOS); x,y=int(cx-i.width/2),int(cy-i.height/2)
    a=i.getchannel('A'); l=Image.new('L',(S,S)); l.paste(a,(x,y))
    glow=l.filter(ImageFilter.MaxFilter(15)); im=Image.composite(Image.new('RGBA',(S,S),(255,246,224,255)),im,glow)
    sh=ImageChops.offset(l,0,34).filter(ImageFilter.GaussianBlur(26)).point(lambda v:int(v*.55)); base=Image.composite(Image.new('RGBA',(S,S),(0,0,0,255)),im,ImageChops.subtract(sh,glow))
    base.paste(i,(x,y),i); return base
def text(im,t,cx,cy,s,fill=(255,238,190)):
    d=ImageDraw.Draw(im); d.text((cx,cy+10),t,font=font(s),fill=(0,0,0),anchor='mm',stroke_width=26,stroke_fill=(0,0,0)); d.text((cx,cy),t,font=font(s),fill=fill,anchor='mm',stroke_width=18,stroke_fill=(30,12,10)); return im
RED=((170,38,34),(34,8,12)); GRN=((44,120,74),(8,26,20)); BLU=((52,92,150),(10,16,34)); GLD=((176,120,34),(38,20,8)); PUR=((112,62,140),(24,10,34))
def save(n,im): im.convert('RGB').resize((512,512),Image.LANCZOS).filter(ImageFilter.UnsharpMask(1,60,2)).save(os.path.join(O,n+'.png'))
im=put(bg(*PUR),ico('VIP'),600,512,400); save('VIP',text(im,'VIP',512,760,270))
save('ProFlashlight',(lambda b:put(b,ico('Light'),720,500,530))(bg(*BLU)))
im=put(bg(*RED),ico('SupplyLife'),620,512,500); save('ExtraLife',im)
h=ico('QuickHands'); im=put(bg(*GRN),h,760,512,660); im=put(im,ico('SupplyLife'),430,512,350); save('ReviveFriend',im)
im=put(bg(*GLD),ico('Coin'),620,512,440); save('Boost2x',text(im,'2X',512,770,280,(255,255,255)))
im=put(bg(*GRN),ico('Coins500'),640,512,410); save('Coins500',text(im,'500',512,780,250))
im=put(bg(*RED),ico('CoinBag'),660,512,400); save('Coins1500',text(im,'1,500',512,800,220))
# perro: fuera el fondo azul de la captura
d=Image.open(DOG).convert('RGB').crop((300,190,1000,764)); r,g,b=d.split(); lum=ImageChops.lighter(r,g)
k=ImageChops.subtract(b,lum).point(lambda v:255 if v<26 else max(0,255-(v-26)*7)); b2=ImageChops.darker(b,ImageChops.add(lum,Image.new('L',d.size,8))); c=Image.merge('RGB',(r,g,b2)); c=ImageEnhance.Brightness(ImageEnhance.Contrast(c).enhance(1.15)).enhance(1.35); c=c.convert('RGBA'); c.putalpha(k.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(.8))); c=c.crop(k.point(lambda v:255 if v>200 else 0).getbbox())
im=put(bg(*BLU),c,900,500,600); save('GuardDog',im)
n=['VIP','GuardDog','ProFlashlight','ExtraLife','ReviveFriend','Boost2x','Coins500','Coins1500']; s=Image.new('RGB',(4*310,2*310),(245,245,245))
for i,x in enumerate(n): s.paste(Image.open(os.path.join(O,x+'.png')).resize((300,300)),(5+i%4*310,5+i//4*310))
s.save(os.path.join(os.path.dirname(O.rstrip('/\\')),'hoja.png'))
