"""Draws the Anruf launcher icon. Run from the repo root:  python3 tool/make_icon.py  (needs Pillow)."""
import math, sys
from PIL import Image, ImageDraw, ImageFilter
S=2048  # supersampled canvas
def lerp(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))
def hexc(h): return tuple(int(h[i:i+2],16) for i in (1,3,5))
A,B,Cc=hexc('#F6B25E'),hexc('#E96A6A'),hexc('#2E2558')
def gradient(size):
    g=Image.new('RGB',(size,size))
    px=g.load()
    for y in range(size):
        for x in range(size):
            t=(x*0.35+y*0.65)/size
            px[x,y]=lerp(A,B,t/0.5) if t<0.5 else lerp(B,Cc,(t-0.5)/0.5)
    return g
def glyph(size, bubble=True, color_handset=hexc('#1C1A24'), cream=hexc('#FBF3E6'), wave=hexc('#E96A6A'), mono=False):
    """Bubble + handset + waves on transparent canvas, scale 0..1 of size."""
    im=Image.new('RGBA',(size,size),(0,0,0,0)); d=ImageDraw.Draw(im)
    s=size
    cream_c=(255,255,255,255) if mono else cream+(255,)
    if bubble:
        # speech bubble
        d.rounded_rectangle([s*0.17,s*0.19,s*0.83,s*0.73],radius=s*0.2,fill=cream_c)
        d.polygon([(s*0.27,s*0.66),(s*0.22,s*0.84),(s*0.45,s*0.71)],fill=cream_c)
    hc=(0,0,0,0) if mono else color_handset+(255,)
    if mono:
        # monochrome: cut handset out of bubble
        pass
    # handset: a banded arc (polygon, no seams) with radial pads at both ends
    cx,cy,r=s*0.555,s*0.39,s*0.19
    w=s*0.075
    a0,a1=55,215
    outer=[(cx+(r+w/2)*math.cos(math.radians(a)),cy+(r+w/2)*math.sin(math.radians(a))) for a in range(a0,a1+1)]
    inner=[(cx+(r-w/2)*math.cos(math.radians(a)),cy+(r-w/2)*math.sin(math.radians(a))) for a in range(a1,a0-1,-1)]
    d.polygon(outer+inner,fill=hc)
    for a in (a0,a1):
        rad=math.radians(a)
        # pad: rounded rectangle, long along the radius, drawn upright then rotated
        L,T=s*0.13,s*0.105
        pad=Image.new('RGBA',(int(L)+4,int(T)+4),(0,0,0,0))
        ImageDraw.Draw(pad).rounded_rectangle([2,2,L+2,T+2],radius=T*0.3,fill=hc)
        pad=pad.rotate(-a,resample=Image.BICUBIC,expand=True)
        pr=r+w/2-L/2; px=cx+pr*math.cos(rad); py=cy+pr*math.sin(rad)
        im.alpha_composite(pad,(int(px-pad.width/2),int(py-pad.height/2)))
    # sound waves top-right
    wc=(0,0,0,0) if mono else wave+(255,)
    for i,rr in enumerate((s*0.085,s*0.15)):
        bx,by=s*0.555,s*0.39
        d.arc([bx-rr,by-rr,bx+rr,by+rr],start=-80,end=-10,fill=wc,width=int(s*0.032))
    return im
def icon(out, size):
    bg=gradient(S).convert('RGBA')
    mask=Image.new('L',(S,S),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,S-1,S-1],radius=S*0.23,fill=255)
    g=glyph(S)
    # soft shadow under bubble
    sh=Image.new('RGBA',(S,S),(0,0,0,0)); sh.paste((20,10,40,110),mask=g.split()[3])
    sh=sh.filter(ImageFilter.GaussianBlur(S*0.02))
    canvas=Image.new('RGBA',(S,S),(0,0,0,0))
    canvas.alpha_composite(bg); canvas.alpha_composite(sh,(0,int(S*0.015))); canvas.alpha_composite(g)
    final=Image.new('RGBA',(S,S),(0,0,0,0)); final.paste(canvas,mask=mask)
    final.resize((size,size),Image.LANCZOS).save(out)

def all_icons(res, assets):
    import os
    legacy={'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}
    fg_sz={'mdpi':108,'hdpi':162,'xhdpi':216,'xxhdpi':324,'xxxhdpi':432}
    icon(os.path.join(assets,'logo.png'),512)
    g=glyph(S)
    # monochrome: bubble silhouette with handset+waves cut out
    bub=Image.new('L',(S,S),0); bd=ImageDraw.Draw(bub)
    bd.rounded_rectangle([S*0.17,S*0.19,S*0.83,S*0.73],radius=S*0.2,fill=255)
    bd.polygon([(S*0.27,S*0.66),(S*0.22,S*0.84),(S*0.45,S*0.71)],fill=255)
    cut=Image.eval(g.convert('RGB').convert('L'),lambda v:255 if v<200 else 0)  # dark/coral parts
    from PIL import ImageChops
    mono_a=ImageChops.subtract(bub,cut)
    mono=Image.new('RGBA',(S,S),(255,255,255,0)); mono.putalpha(mono_a)
    bg=gradient(S)
    def fit(layer):
        k=0.76; sz=int(S*k)
        out=Image.new('RGBA',(S,S),(0,0,0,0)); out.alpha_composite(layer.resize((sz,sz),Image.LANCZOS),((S-sz)//2,(S-sz)//2+int(S*0.02)))
        return out
    fg=fit(g); mn=fit(mono)
    for d,px in legacy.items():
        icon(os.path.join(res,f'mipmap-{d}','ic_launcher.png'),px)
    for d,px in fg_sz.items():
        fg.resize((px,px),Image.LANCZOS).save(os.path.join(res,f'mipmap-{d}','ic_launcher_foreground.png'))
        mn.resize((px,px),Image.LANCZOS).save(os.path.join(res,f'mipmap-{d}','ic_launcher_monochrome.png'))
        bg.resize((px,px),Image.LANCZOS).save(os.path.join(res,f'mipmap-{d}','ic_launcher_background.png'))

if __name__=='__main__':
    all_icons('android/app/src/main/res','assets/images')
