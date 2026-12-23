"""Grounds of the store pictures: linen, leather and saddle stitches as in the app icon. ground.py <W> <H> <out folder>"""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as blur
from scipy.spatial import cKDTree
W,H,D=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3]
Z=2  # texture is drawn once and repeats every panel, so a row of panels joins up
S=W/1320
yy,xx=np.mgrid[0:H,0:W].astype(np.float32)
wrap=lambda a,s: blur(a,s,mode=['nearest','wrap'])
def noise(seed,s):
    r=np.random.default_rng(seed); a=wrap(r.normal(size=(H,W)).astype(np.float32),s); return a/a.std()
def grain(cell,seed):
    r=np.random.default_rng(seed); n=int(W*H/cell**2); p=r.uniform(0,1,(n,2))*[H+80,W]-[40,0]
    p=np.vstack([p,p+[0,W],p-[0,W]]); p=p[(p[:,1]>-60)&(p[:,1]<W+60)]
    d,_=cKDTree(p).query(np.stack([yy.ravel(),xx.ravel()],1),k=2,workers=-1)
    return (d[:,1]-d[:,0]).reshape(H,W).astype(np.float32)/cell
g=blur(np.clip(grain(11*S,1)*2.2,0,1)+np.clip(grain(21*S,2)*2.0,0,1)*0.7,1.3*S)
cloud=noise(3,95*S)
c=W/round(W/(8.4*S)); u,v=xx/c,yy/c; over=(np.floor(u)+np.floor(v))%2==0
fu,fv=u-np.floor(u)-.5,v-np.floor(v)-.5
linen=np.where(over,(1-4*fv**2)*(.7+.3*np.cos(fu*np.pi)),(1-4*fu**2)*(.7+.3*np.cos(fv*np.pi))).astype(np.float32)
slub=noise(4,(1.2*S,46*S))+noise(5,(46*S,1.2*S)); slub/=slub.std()
lit=np.array([-0.42,-0.62,0.66]); lit/=np.linalg.norm(lit); half=lit+[0,0,1]; half/=np.linalg.norm(half)
def shade(h,z):
    gy=np.gradient(h,axis=0); gx=(np.roll(h,-1,1)-np.roll(h,1,1))/2
    n=np.stack([-gx,-gy,np.full_like(gx,z)],-1); n/=np.linalg.norm(n,axis=-1,keepdims=True)
    return np.clip(n@lit,0,1)[...,None],np.clip(n@half,0,1)[...,None]
def row(y,pitch,R):
    """one straight row of leaning stitches across the panel, in step with the next panel"""
    n=round(W/pitch); pitch=W/n; L=pitch*0.64
    th=np.zeros((H,W),np.float32); m=th.copy(); tw=th.copy()
    y0,y1=int(y-2.4*R-6),int(y+2.4*R+6); s_=np.s_[y0:y1]
    a=0.11
    for i in range(-1,n+1):
        X,Y=xx[s_]-(i+.5)*pitch,yy[s_]-y; ux,uy=np.cos(a),-np.sin(a)
        s=X*ux+Y*uy; w=-X*uy+Y*ux; e=np.clip(s,-L/2+R,L/2-R); r=np.hypot(s-e,w)
        h=np.sqrt(np.clip(1-(r/R)**2,0,1))*(0.45+0.55*np.clip(np.cos(np.clip(s/(L/2),-1,1)*np.pi/2),0,1)**0.6)
        th[s_]=np.maximum(th[s_],h); m[s_]=np.maximum(m[s_],np.clip((R-r)*0.8+0.5,0,1)); tw[s_]=np.where(r<R,np.sin(s*0.62/S+w*0.5/S),tw[s_])
    return th,m,tw
def make(name,strap=None,rows=(),full=False):
    if full: leather=np.ones((H,W),np.float32); edge=None
    elif strap: a,b=strap; edge=np.minimum(yy-a,b-yy); leather=np.clip(edge/1.6+.5,0,1)
    else: leather=np.zeros((H,W),np.float32)
    th=np.zeros((H,W),np.float32); m=th.copy(); tw=th.copy(); groove=th.copy()
    for y,p,R in rows:
        t,k,w=row(y,p,R); th=np.maximum(th,t); m=np.maximum(m,k); tw+=w; groove=np.maximum(groove,np.exp(-((yy-y)/(11*S))**2))
    dome=22*S*np.sqrt(np.clip(1-(1-np.clip(edge/(16*S),0,1))**2,0,1)) if strap else 0
    hide=dome+g*2.0*S-8*S*groove*(leather>.5)+cloud*0.3
    cloth=linen*1.25*S+slub*0.45*S
    h=np.where(leather>.5,hide,cloth); h=h*(1-m)+(th*17*S+18*S*leather+tw*0.9*S*th)*m
    d,s=shade(h,2.4*S)
    cast=lambda q,dx,dy,k:np.roll(np.roll(blur(q,k*S,mode=['constant','wrap']),int(dy*S),0),int(dx*S),1)
    sh=1-(0.42*cast(leather*(not full),0,18,14)+0.26*cast(leather*(not full),0,44,46))[...,None]
    seam=1-0.45*(cast(m,4,6,5)*(1-m))[...,None]
    tan=np.array([0.500,0.178,0.066])*(1+cloud[...,None]*0.03)*(0.30+1.02*d)*(1-0.3*groove)[...,None]*seam+s**26*0.10
    stone=np.array([0.905,0.880,0.835])*(0.40+0.80*d)*sh*seam
    yarn=(np.array([0.95,0.89,0.77]) if full or strap else np.array([0.52,0.17,0.06]))*(0.38+0.86*d)+s**14*0.05
    l3,m3=leather[...,None],m[...,None]
    img=(stone*(1-l3)+tan*l3)*(1-m3)+yarn*m3
    img=np.clip(img*(1.05-0.07*(yy/H))[...,None],0,1)**(1/1.55)
    Image.fromarray((img*255+.5).astype(np.uint8)).save(f'{D}/{name}.png')
if __name__=='__main__':
    make('leather',full=True,rows=[(H-150*S,64*S,8.6*S)] if 0 else [])
    make('strap',strap=(1560*S,1900*S),rows=[(1598*S,60*S,8.2*S),(1862*S,60*S,8.2*S)])
    make('seam',rows=[(820*S,60*S,8.2*S)])
    make('linen')
