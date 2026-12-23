"""Pale travertine for the plinth, repeats without a seam. stone.py <out.png>"""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as blur
N=1024; r=np.random.default_rng(11)
def n(sy,sx):
    a=blur(r.normal(size=(N,N)),(sy,sx),mode='wrap'); return a/a.std()
warp=(n(60,60)*26).astype(int); yy,xx=np.mgrid[0:N,0:N]
bed=n(5,150)*.55+n(14,220)*.6+n(2.2,60)*.3; bed=bed[(yy+warp)%N,xx]                 # beds of stone, a little wavy
pores=np.clip(n(1.6,4.5)[(yy+warp)%N,xx]-2.15,0,1.4)*np.clip(.5+bed*.6,0,1.5)       # small pores along the beds
v=np.clip(.955+bed*.017+n(1,1)*.006-blur(pores,.7,mode='wrap')*.20,0,1)
c=np.stack([v,v**1.06,v**1.16],-1)*[232,222,208]
Image.fromarray(np.clip(c,0,255).astype(np.uint8)).save(sys.argv[1],optimize=True)
