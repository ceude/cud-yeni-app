"""The leather doors that open after the purchase: doors.py <out folder>. Uses the leather of ground.py."""
import sys; D=sys.argv[1]; sys.argv=['x','880','2200',D]
exec(open(__import__('os').path.dirname(__import__('os').path.abspath(__file__))+'/ground.py').read().split("if __name__")[0])
S=1.35
def column(x,pitch,R):
    n=round((H-0)/pitch); pitch=H/n; L=pitch*0.64
    th=np.zeros((H,W),np.float32); m=th.copy(); tw=th.copy(); a=0.11
    x0,x1=int(x-2.4*R-6),int(x+2.4*R+6); s_=np.s_[:,x0:x1]
    for i in range(n):
        X,Y=xx[s_]-x,yy[s_]-(i+.5)*pitch; ux,uy=np.sin(a),np.cos(a)
        s=X*ux+Y*uy; w=-X*uy+Y*ux; e=np.clip(s,-L/2+R,L/2-R); r=np.hypot(s-e,w)
        h=np.sqrt(np.clip(1-(r/R)**2,0,1))*(0.45+0.55*np.clip(np.cos(np.clip(s/(L/2),-1,1)*np.pi/2),0,1)**0.6)
        th[s_]=np.maximum(th[s_],h); m[s_]=np.maximum(m[s_],np.clip((R-r)*0.8+0.5,0,1)); tw[s_]=np.where(r<R,np.sin(s*0.62/S+w*0.5/S),tw[s_])
    return th,m,tw
def door(name,right):
    x=(W-46*S) if not right else 46*S
    d=(W-1-xx) if not right else xx
    th,m,tw=column(x,62*S,8.4*S)
    groove=np.exp(-((xx-x)/(11*S))**2)
    dome=22*S*np.sqrt(np.clip(1-(1-np.clip(d/(16*S),0,1))**2,0,1))
    h=(dome+g*2.0*S-8*S*groove+cloud*0.3)*(1-m)+(th*17*S+18*S+tw*0.9*S*th)*m
    gy,gx=np.gradient(h); n=np.stack([-gx,-gy,np.full_like(gx,2.4*S)],-1); n/=np.linalg.norm(n,axis=-1,keepdims=True)
    df,sp=np.clip(n@lit,0,1)[...,None],np.clip(n@half,0,1)[...,None]
    cast=np.roll(np.roll(blur(m,5*S),int(6*S),0),int(4*S),1)
    seam=1-0.45*(cast*(1-m))[...,None]
    tan=np.array([0.500,0.178,0.066])*(1+cloud[...,None]*0.03)*(0.30+1.02*df)*(1-0.3*groove)[...,None]*seam+sp**26*0.10
    yarn=np.array([0.95,0.89,0.77])*(0.38+0.86*df)+sp**14*0.05
    img=np.clip((tan*(1-m[...,None])+yarn*m[...,None])*(1.05-0.10*(yy/H))[...,None],0,1)**(1/1.55)
    Image.fromarray((img*255+.5).astype(np.uint8)).save(f'{D}/{name}.jpg',quality=84,optimize=True)
door('DoorLeft',False); door('DoorRight',True)
