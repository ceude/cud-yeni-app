"""The shelf of the atelier for the App Store header: a plaster wall in window light, a travertine top and a leather front with one row of
saddle stitches. shelf.py <W> <H> <y of the back edge> <y of the front edge> <y where the stone ends> <out.png>"""
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as blur, zoom, map_coordinates
W, H, back, front, lip = map(int, sys.argv[1:6]); out = sys.argv[6]
here = os.path.dirname(os.path.abspath(__file__)); r = np.random.default_rng(5)
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

# wall: lime plaster, brighter where the window throws its light
def cloud(sy, sx, seed):
    a = blur(np.random.default_rng(seed).normal(size=(H // 8 + 8, W // 8 + 8)), (sy / 8, sx / 8)); a = zoom(a / a.std(), 8, order=1)[:H, :W]; return a.astype(np.float32)
wall = 0.835 + 0.007 * cloud(120, 130, 1) + 0.005 * cloud(34, 38, 2) + 0.004 * r.normal(size=(H, W)).astype(np.float32)
u = (xx - 0.36 * yy) / W; panes = np.zeros((H, W), np.float32)
for a, b in ((.17, .335), (.355, .52), (.54, .705)): panes += np.clip((u - a) * 90, 0, 1) * np.clip((b - u) * 90, 0, 1)
bars = 1 - 0.9 * np.clip(1 - np.abs((yy + .10 * xx) / H - .46) * 60, 0, 1)
light = blur(panes * bars, 17) * np.clip(1.18 - yy / H * .5, 0, 1)
wall = wall + 0.105 * light - 0.085 * (np.abs(xx / W - .5) * 2) ** 2.4 - 0.05 * np.clip(yy / back, 0, 1) ** 3
wall -= 0.10 * np.exp(-np.clip(back - yy, 0, None) / 46)                                          # where wall and shelf meet
warm = np.clip(1 - light, 0, 1)
img = np.stack([wall * (1.0 + .008 * warm), wall * (.968 - .004 * warm), wall * (.918 - .014 * warm)], -1)

# top: travertine, seen flat from above
stone = np.asarray(Image.open(os.path.join(here, '../../Bagsmith/Assets.xcassets/Stone.imageset/s.png')).convert('RGB')).astype(np.float32) / 255
def tile(X, Y): return np.stack([map_coordinates(stone[..., k], [Y % 1024, X % 1024], order=1, mode='grid-wrap') for k in range(3)], -1)
s = (yy >= back) & (yy < front); deep = (front - back) / .2
Y = (yy[s] - back) / (front - back)
img[s] = tile(xx[s] * .8 + 60 * np.sin(xx[s] / 900), Y * deep * .8 + 200) * (1.0 + .05 * blur(light, 40)[s] - .16 * np.exp(-Y * 5) - .05 * (np.abs(xx[s] / W - .5) * 2) ** 2)[:, None] * np.array([1.045, 1.04, 1.03])
# softly broken edge, then the face of the slab
e = (yy >= front) & (yy < lip); Y = (yy[e] - front) / (lip - front)
face = tile(xx[e] * .8 + 60 * np.sin(xx[e] / 900), (yy[e] - front) * .8 + 520)
turn = np.clip(1 - Y * 7, 0, 1) ** 2
img[e] = face * (.80 + .27 * turn - .10 * np.clip((Y - .86) * 7, 0, 1))[:, None]

# front: leather with a stitched seam under the slab
n = H - lip
W0 = W; W = W + 160                                                                                # the grain has an edge, it is cut off again
sys.argv = ['x', str(n), str(W), '.']
g_ = {}
code = open(os.path.join(here, '../doors/ground.py')).read().split('if __name__')[0].replace('S=W/1320', 'S=1.15')
exec(code, g_)
S = g_['S']; w = lambda k: g_[k]
sx = n - 74 * S                                                                                    # becomes the row under the stone after turning
YY, XX = np.mgrid[0:W, 0:n].astype(np.float32); m = np.zeros((W, n), np.float32); th = m.copy(); tw = m.copy()
pitch = W / round(W / (66 * S)); R = 9 * S; L = pitch * .64; a = .11
for i in range(int(W / pitch) + 1):
    y0, y1 = max(0, int((i - .2) * pitch)), min(W, int((i + 1.2) * pitch))
    if y1 <= y0: continue
    q = np.s_[y0:y1, int(sx - 3 * R):int(sx + 3 * R)]; X, Yq = XX[q] - sx, YY[q] - (i + .5) * pitch; ux, uy = np.sin(a), np.cos(a)
    t = X * ux + Yq * uy; v = -X * uy + Yq * ux; c = np.clip(t, -L / 2 + R, L / 2 - R); rr = np.hypot(t - c, v)
    h = np.sqrt(np.clip(1 - (rr / R) ** 2, 0, 1)) * (.45 + .55 * np.clip(np.cos(np.clip(t / (L / 2), -1, 1) * np.pi / 2), 0, 1) ** .6)
    th[q] = np.maximum(th[q], h); m[q] = np.maximum(m[q], np.clip((R - rr) * .8 + .5, 0, 1)); tw[q] = np.where(rr < R, np.sin(t * .62 / S + v * .5 / S), tw[q])
groove = np.exp(-((XX - sx) / (12 * S)) ** 2)
h = (w('g') * 2.0 * S - 8 * S * groove + w('cloud') * .08) * (1 - m) + (th * 17 * S + 18 * S + tw * .9 * S * th) * m
gy, gx = np.gradient(h); v = np.stack([-gx, -gy, np.full_like(gx, 2.4 * S)], -1); v /= np.linalg.norm(v, axis=-1, keepdims=True)
spin = lambda l: np.array([-l[1], l[0], l[2]])                                                      # the light still comes from the upper left once turned
d, sp = np.clip(v @ spin(w('lit')), 0, 1)[..., None], np.clip(v @ spin(w('half')), 0, 1)[..., None]
cast = np.roll(np.roll(blur(m, 5 * S), int(4 * S), 0), -int(6 * S), 1); seam = 1 - .45 * (cast * (1 - m))[..., None]
tan = np.array([.500, .178, .066]) * (1 + w('cloud')[..., None] * .03) * (.30 + 1.02 * d) * (1 - .3 * groove)[..., None] * seam + sp ** 26 * .10
yarn = np.array([.95, .89, .77]) * (.38 + .86 * d) + sp ** 14 * .05
lea = np.rot90(np.clip(tan * (1 - m[..., None]) + yarn * m[..., None], 0, 1) ** (1 / 1.55))
fall = np.linspace(0, 1, n)[:, None, None]
img[lip:] = lea[:, 80:80 + W0] * (1 - .50 * np.exp(-fall * n / (30 * S))) * (1.0 - .16 * fall)
Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)).save(out)
