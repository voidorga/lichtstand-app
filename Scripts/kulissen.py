# Erzeugt die Himmel der App aus Rauschen, ohne fremde Bilder. Die Landschaften macht naturkulissen.py. Braucht numpy und Pillow. Aufruf: kulissen.py <Zielordner>
import numpy as np
from PIL import Image, ImageFilter
rng=np.random.default_rng(11)
def noise(h,w,sy,sx,seed):
    r=np.random.default_rng(seed); gy,gx=int(h/sy)+3,int(w/sx)+3
    g=Image.fromarray((r.random((gy,gx))*255).astype('uint8')).resize((int(gx*sx),int(gy*sy)),Image.BICUBIC)
    return np.asarray(g,dtype=float)[:h,:w]/255
def fbm(h,w,sy,sx,seed,octaves=7,gain=.52):
    t=np.zeros((h,w));a=1;n=0
    for o in range(octaves):
        if sy<2 or sx<2: break
        t+=a*noise(h,w,sy,sx,seed+o);n+=a;a*=gain;sy/=2;sx/=2
    return t/n
def smooth(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def mix(a,b,t): return a+(b-a)*t[...,None]
W,H=1206,1200
# Wolken: Deckkraft + Licht. Verzerrung gibt die gerissenen Ränder.
def clouds(seed,low,high,flat=2.6):
    y,x=np.mgrid[0:H,0:W]
    wx=fbm(H,W,240,380,seed+50,5)-.5; wy=fbm(H,W,240,380,seed+90,5)-.5
    big=fbm(H+200,W+200,190,190*flat,seed)
    yy=np.clip(y+wy*150+60,0,H+199).astype(int); xx=np.clip(x+wx*210+90,0,W+199).astype(int)
    d=big[yy,xx]; lit=np.roll(d,-26,axis=0)-d
    return smooth(d,low,high), np.clip(.5+lit*3.2,0,1)
def hexc(s): return np.array([int(s[i:i+2],16) for i in (0,2,4)],float)
def sky(name,top,mid,bottom,cloud,shade,low,high,seed,strength=.95):
    v=np.linspace(0,1,H)[:,None]*np.ones((1,W))
    base=mix(np.broadcast_to(hexc(top),(H,W,3)),hexc(mid),smooth(v,0,.5)); base=mix(base,hexc(bottom),smooth(v,.35,1))
    d,l=clouds(seed,low,high)
    c=mix(np.broadcast_to(hexc(shade),(H,W,3)),hexc(cloud),l)
    out=base+(c-base)*(d*strength)[...,None]
    im=Image.fromarray(np.clip(out,0,255).astype('uint8')).resize((804,800),Image.LANCZOS); im.save(name,quality=84); return im
import sys,os
out=sys.argv[1]; os.makedirs(out,exist_ok=True)
sky(f'{out}/HimmelBedeckt.jpg','3d4258','4b4756','3c3638','807b93','3a3946',.40,.66,3)
sky(f'{out}/HimmelKlar.jpg','2a4a78','4672a0','55708c','b9cde2','5d7d9f',.56,.80,21,.75)
sky(f'{out}/HimmelAbend.jpg','33375c','6a4a63','8a5644','d08d72','4a3a50',.44,.72,37,.85)
sky(f'{out}/HimmelNacht.jpg','14192f','20263f','2a2d42','4c5474','1b2036',.48,.76,55,.8)
