# python3 tools/cloth/make.py <Assets.xcassets> [preview folder]
# The look of woven cloth, 120 mm wide, repeats without a seam: ClothSurface (normal map) and ClothGrain (light and dark around 0.8 of full light).
# With a preview folder also cloth-n.png and cloth-m.png, where 128 means no change.
import json, os, sys
import numpy as np
from PIL import Image
def out(name):
    d=f'{sys.argv[1]}/{name}.imageset'; os.makedirs(d,exist_ok=True)
    json.dump({"images":[{"filename":"c.png","idiom":"universal"}],"info":{"author":"xcode","version":1}},open(d+'/Contents.json','w'),separators=(',',':'))
    return d+'/c.png'
N=1024; MM=120.0; rng=np.random.default_rng(7)
fy=np.fft.fftfreq(N)[:,None]*N; fx=np.fft.fftfreq(N)[None,:]*N
def field(filt):
    z=np.fft.fft2(rng.standard_normal((N,N)))*filt; r=np.real(np.fft.ifft2(z)); return r/r.std()
g=lambda a,b: np.exp(-(fx/a)**2-(fy/b)**2)
# threads 0.8 mm: over and under
c=int(MM/0.8); c-=c%2
y,x=np.mgrid[0:N,0:N]/N*c
u=x+0.16*field(g(6,40)); v=y+0.16*field(g(40,6))
iu=np.floor(u); iv=np.floor(v); over=((iu+iv)%2)==0; fu=u-iu-.5; fv=v-iv-.5
across=np.where(over,fv,fu); along=np.where(over,fu,fv)
thread=(1-4*across**2)*(0.7+0.3*np.cos(along*np.pi))
# every thread is a little thicker or thinner, and slubs run along it
warp=rng.standard_normal(c)[(iu.astype(int))%c]; weft=rng.standard_normal(c)[(iv.astype(int))%c]
sl1=field(g(200,9)); sl2=field(g(9,200)); sl1=np.sign(sl1)*np.abs(sl1)**1.4; sl2=np.sign(sl2)*np.abs(sl2)**1.4
slub=np.where(over,sl2*0+sl1,sl2)
yarn=np.where(over,weft,warp)
lump=field(g(26,26)-g(7,7)); soft=field(np.exp(-((np.hypot(fx,fy)-4)/2.2)**2))
height=thread*0.20+slub*0.035+yarn*0.03+lump*0.035+soft*0.17      # mm
mm=MM/N; k=1.0
dx=(np.roll(height,1,1)-np.roll(height,-1,1))/(2*mm)*k; dy=(np.roll(height,1,0)-np.roll(height,-1,0))/(2*mm)*k
l=np.sqrt(dx*dx+dy*dy+1); n=np.stack([dx/l,dy/l,1/l],-1)
Image.fromarray(((n*.5+.5)*255).round().astype(np.uint8)).save(out('ClothSurface'))
m=0.5*(1+(thread-thread.mean())*0.16+slub*0.022+yarn*0.022+lump*0.012+field(g(60,60))*0.008)
lin=np.clip(m*2*0.8,0,1); srgb=np.where(lin<=0.0031308,lin*12.92,1.055*lin**(1/2.4)-0.055)
Image.fromarray((srgb*255).round().astype(np.uint8)).save(out('ClothGrain'))
if len(sys.argv)>2:
    Image.fromarray((np.clip(m,0,1)*255).round().astype(np.uint8)).save(sys.argv[2]+'/cloth-m.png')
    Image.open(out('ClothSurface')).save(sys.argv[2]+'/cloth-n.png')
print('clipped', float((m*1.6>1).mean()))
