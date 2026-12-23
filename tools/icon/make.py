"""The app icon: a leather bag, saddle-stitched along its edge, the initial stamped into it. make.py <font> <out.png>
With a third word, plain or stamped, only the bag on nothing, for the opening."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter as blur, distance_transform_edt as edt
from scipy.spatial import cKDTree

N, OUT = 1536, 1024
rng = np.random.default_rng(7)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)

def arc(x, y, rx, ry, a, b):
    t = np.radians(np.linspace(a, b, 40)); return np.stack([x + rx * np.cos(t), y + ry * np.sin(t)], 1)
# the emblem of the app (Theme.swift, BagStitches), in a square of 100
body = np.vstack([[[50, 39]], arc(80, 44, 5, 5, 270, 360), arc(83, 87, 9, 9, 0, 90), arc(17, 87, 9, 9, 90, 180), arc(20, 44, 5, 5, 180, 270)])
handle = np.vstack([[[27, 46]], arc(50, 25, 23, 22, 180, 360), [[73, 46]]])
K = N * 0.0074
put = lambda p: (p - [50, 50.5]) * K + N / 2

def signed(p):
    m = Image.new("L", (N, N)); ImageDraw.Draw(m).polygon([tuple(q) for q in put(p)], 255); a = np.asarray(m) > 127
    return (edt(a) - edt(~a)).astype(np.float32)
def along(p):
    q = put(p); d = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]; u = np.linspace(0, d[-1], 6000)
    return np.stack([np.interp(u, d, q[:, 0]), np.interp(u, d, q[:, 1])], 1), d[-1]
def far(p): return cKDTree(p).query(np.stack([xx.ravel(), yy.ravel()], 1), workers=-1)[0].reshape(N, N).astype(np.float32)

edge = signed(body) + 4.6 * K            # inside is positive; the leather goes on beyond the seam
strap = 3.9 * K - far(along(handle)[0])
step = lambda d, w: np.clip(d / w + 0.5, 0, 1)
inb, ins = step(edge, 1.6), step(strap, 1.6) * (1 - step(edge, 1.6))
leather = np.maximum(inb, ins)

def grain(cells, seed):
    r = np.random.default_rng(seed); p = r.uniform(-40, N + 40, (cells, 2))
    d, _ = cKDTree(p).query(np.stack([yy.ravel(), xx.ravel()], 1), k=2, workers=-1)
    return (d[:, 1] - d[:, 0]).reshape(N, N).astype(np.float32) * (cells ** 0.5) / N
g = blur(np.clip(grain(24000, 1) * 2.2, 0, 1) + np.clip(grain(6500, 2) * 2.0, 0, 1) * 0.7, 1.6)
cloud = blur(rng.normal(size=(N, N)).astype(np.float32), 90); cloud /= cloud.std()
# linen under it
c = 9.0; u, v = xx / c, yy / c; over = (np.floor(u) + np.floor(v)) % 2 == 0
fu, fv = u - np.floor(u) - .5, v - np.floor(v) - .5
linen = np.where(over, (1 - 4 * fv ** 2) * (.7 + .3 * np.cos(fu * np.pi)), (1 - 4 * fu ** 2) * (.7 + .3 * np.cos(fv * np.pi))).astype(np.float32)
slub = blur(rng.normal(size=(N, N)).astype(np.float32), (1.2, 40)) + blur(rng.normal(size=(N, N)).astype(np.float32), (40, 1.2)); slub /= slub.std()

f = ImageFont.truetype(sys.argv[1], int(K * 42)); f.set_variation_by_axes([520])
m = Image.new("L", (N, N)); d = ImageDraw.Draw(m); b = d.textbbox((0, 0), "B", font=f); mid = put(np.array([50, 67.5]))
d.text((mid[0] - (b[2] + b[0]) / 2, mid[1] - (b[3] + b[1]) / 2), "B", 255, font=f)
ONLY = sys.argv[3] if len(sys.argv) > 3 else None
press = blur(np.asarray(m, np.float32) / 255, 3.4) * (ONLY != 'plain')

thread = np.zeros((N, N), np.float32); mask = thread.copy(); twist = thread.copy(); groove = thread.copy()
R = 12.5
def sew(line, count, keep):
    global groove
    q, long = along(line); pitch = long / count; L = pitch * 0.64
    groove = np.maximum(groove, np.exp(-(far(q) / 12) ** 2) * keep)
    for i in range(count):
        k = int((i + .5) / count * len(q)); cx, cy = q[k]; t = q[min(k + 8, len(q) - 1)] - q[max(k - 8, 0)]; t /= np.hypot(*t)
        a = 0.11; ux, uy = t[0] * np.cos(a) + t[1] * np.sin(a), t[1] * np.cos(a) - t[0] * np.sin(a)
        x0, x1, y0, y1 = int(cx - L), int(cx + L), int(cy - L), int(cy + L); s_ = np.s_[y0:y1, x0:x1]
        X, Y = xx[s_] - cx, yy[s_] - cy; s = X * ux + Y * uy; w = -X * uy + Y * ux; e = np.clip(s, -L / 2 + R, L / 2 - R); r = np.hypot(s - e, w)
        h = np.sqrt(np.clip(1 - (r / R) ** 2, 0, 1)) * (0.45 + 0.55 * np.clip(np.cos(np.clip(s / (L / 2), -1, 1) * np.pi / 2), 0, 1) ** 0.6)
        thread[s_] = np.maximum(thread[s_], h); mask[s_] = np.maximum(mask[s_], np.clip((R - r) * 0.8 + 0.5, 0, 1)); twist[s_] = np.where(r < R, np.sin(s * 0.62 + w * 0.5), twist[s_])
sew(np.vstack([body, body[:1]]), 26, inb)
upper = np.vstack([[[27, 35]], arc(50, 25, 23, 22, 180, 360), [[73, 35]]])
R = 10.5; sew(upper, 11, ins)

# rounded, burnished edges
dome = lambda d, w, h: h * np.sqrt(np.clip(1 - (1 - np.clip(d / w, 0, 1)) ** 2, 0, 1))
hide = np.where(inb > 0.5, dome(edge, 16, 22), dome(strap, 3.9 * K, 22)) + (g * 2.0 * (1 - 0.55 * press) - 13 * press - 8 * groove + cloud * 0.3)
cloth = linen * 1.5 + slub * 0.5
height = np.where(leather > 0.5, hide, cloth)
height = height * (1 - mask) + (thread * 17 + 18 + twist * 0.9 * thread) * mask

def shade(h, z):
    gy, gx = np.gradient(h); n = np.stack([-gx, -gy, np.full_like(gx, z)], -1); return n / np.linalg.norm(n, axis=-1, keepdims=True)
n = shade(height, 2.4)
lit = np.array([-0.42, -0.62, 0.66]); lit /= np.linalg.norm(lit); half = lit + [0, 0, 1]; half /= np.linalg.norm(half)
diff, spec = np.clip(n @ lit, 0, 1)[..., None], np.clip(n @ half, 0, 1)[..., None]
def cast(m, dx, dy, s): return np.roll(np.roll(blur(m, s), dy, 0), dx, 1)
shadow = 1 - (0.50 * cast(leather, 12, 20, 16) + 0.30 * cast(leather, 26, 46, 52))[..., None]
strapshade = (1 - 0.45 * cast(inb, 0, -10, 12) * ins)[..., None]
tan = np.array([0.500, 0.178, 0.066]) * (1 + cloud[..., None] * 0.025) * (0.30 + 1.02 * diff) * (1 - 0.46 * np.clip(blur(press, 12), 0, 1) * press)[..., None] * (1 - 0.3 * groove)[..., None] * strapshade
tan = tan * (1 - 0.5 * (cast(mask, 4, 6, 5) * (1 - mask)))[..., None] + spec ** 26 * 0.12
stone = np.array([0.885, 0.845, 0.775]) * (0.40 + 0.80 * diff) * shadow
yarn = np.array([0.95, 0.89, 0.77]) * (0.38 + 0.86 * diff) + spec ** 14 * 0.05
l3, m3 = leather[..., None], mask[..., None]
img = (stone * (1 - l3) + tan * l3) * (1 - m3) + yarn * m3
if ONLY:
    # leather over its own soft shadow
    full = np.maximum(l3, m3); dark = np.clip(1 - shadow, 0, 1) * 0.62 * (1 - full); a = full + dark
    img = (tan * (1 - m3) + yarn * m3) * full / np.maximum(a, 1e-4) + np.array([0.16, 0.10, 0.06]) * dark / np.maximum(a, 1e-4)
img = np.clip(img * (1.07 - 0.16 * ((xx + 1.3 * yy) / (2.3 * N)))[..., None], 0, 1) ** (1 / 1.55)
if ONLY: img = np.dstack([img, a[..., 0]]); OUT = 720
Image.fromarray((img * 255 + 0.5).astype(np.uint8)).resize((OUT, OUT), Image.LANCZOS).save(sys.argv[2], optimize=True)
