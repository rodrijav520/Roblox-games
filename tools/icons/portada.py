from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageEnhance
import glob,os,sys
# Uso: python portada.py captura.jpg carpeta_de_fuentes carpeta_de_salida  (captura de 1452x764 de la ventanilla con los dos vecinos)
SRC=sys.argv[1]
F=sys.argv[2]
osw=[f for f in glob.glob(F+r'\*swald*') ][0]
O=os.path.join(sys.argv[3],'')
im=Image.open(SRC).convert('RGB'); print(im.size,osw)
def font(s):
    f=ImageFont.truetype(osw,s)
    try: f.set_variation_by_axes([700])
    except Exception: pass
    return f
def vig(im,k):
    w,h=im.size; m=Image.new('L',(w//8,h//8),0); d=ImageDraw.Draw(m); d.ellipse((-w//40,-h//50,w//8+w//40,h//8+h//40),fill=255); m=m.filter(ImageFilter.GaussianBlur(w//60)).resize((w,h))
    return Image.composite(im,ImageEnhance.Brightness(im).enhance(k),m)
def text(im,xy,t,f,fill,anchor='mm'):
    s=Image.new('RGBA',im.size,(0,0,0,0)); d=ImageDraw.Draw(s); d.text((xy[0],xy[1]+f.size*.04),t,font=f,fill=(0,0,0,230),anchor=anchor,stroke_width=int(f.size*.05),stroke_fill=(0,0,0,230)); s=s.filter(ImageFilter.GaussianBlur(f.size*.035))
    im=Image.alpha_composite(im.convert('RGBA'),s); ImageDraw.Draw(im).text(xy,t,font=f,fill=fill,anchor=anchor); return im.convert('RGB')
# miniatura
W,H=1920,1080
x0=(1452-1358)//2; t=im.crop((x0,0,x0+1358,764)).resize((W,H),Image.LANCZOS).filter(ImageFilter.UnsharpMask(2.2,90,3))
g=Image.new('L',(1,H)); [g.putpixel((0,y),int(max(0,215*(1-y/430)))) for y in range(H)]; t=Image.composite(Image.new('RGB',(W,H),(8,8,14)),t,g.resize((W,H)))
t=vig(t,.45)
t=text(t,(W//2,128),"DON'T TRUST",font(150),(246,234,206)); t=text(t,(W//2,282),"THE NEIGHBORS",font(150),(232,62,50))
t.save(O+'miniatura.png')
# icono: las dos caras, partidas por el centro
a=im.crop((318,262,590,578)); b=im.crop((848,272,1120,588))
S=1024; ic=im.crop((336,120,336+644+130,764)) if False else None
c=im.crop((344,250,1104,250+514)); 
def half(box): return im.crop(box).resize((S,S),Image.LANCZOS)
A=half((262,238,262+376,238+376)); B=half((810,238,810+376,238+376))
A=ImageEnhance.Color(A).enhance(.95); ic=Image.new('RGB',(S,S)); ic.paste(A,(0,0)); 
m=Image.new('L',(S,S),0); d=ImageDraw.Draw(m); pts=[(560,0),(500,180),(545,330),(478,520),(540,700),(486,860),(520,S),(S,S),(S,0)]; d.polygon(pts,fill=255); ic=Image.composite(B,ic,m)
d=ImageDraw.Draw(ic); d.line(pts[:7],fill=(255,240,220),width=14,joint='curve')
ic=ic.filter(ImageFilter.UnsharpMask(2.5,80,3)); ic=vig(ic,.5); ic.save(O+'icono.png')
Image.open(O+'icono.png').resize((150,150),Image.LANCZOS).save(O+'icono_150.png')
s=Image.new('RGB',(1500,560),(40,40,46)); s.paste(t.resize((889,500)),(20,30)); s.paste(ic.resize((400,400)),(930,30)); s.paste(ic.resize((110,110),Image.LANCZOS),(1350,30)); s.save(O+'revision.png')
