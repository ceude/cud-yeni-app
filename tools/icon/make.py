"""The app icon: a leather patch, saddle-stitched along its edge, with the initial stamped into it."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter as blur
from scipy.spatial import cKDTree

N = 1536
OUT = 1024
rng = np.random.default_rng(7)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)

# full-grain leather: cells with fine creases between them
def grain(cells, seed):
    r = np.random.default_rng(seed)
    p = r.uniform(-40, N + 40, (cells, 2))
    d, _ = cKDTree(p).query(np.stack([yy.ravel(), xx.ravel()], 1), k=2, workers=-1)
    return (d[:, 1] - d[:, 0]).reshape(N, N).astype(np.float32) * (cells ** 0.5) / N
g = np.clip(grain(26000, 1) * 2.2, 0, 1) * 1.0 + np.clip(grain(7000, 2) * 2.0, 0, 1) * 0.7
g = blur(g, 1.6)
cloud = blur(rng.normal(size=(N, N)).astype(np.float32), 90); cloud /= cloud.std()

# the letter, pressed in with a warm stamp
f = ImageFont.truetype(sys.argv[1], int(N * 0.72)); f.set_variation_by_axes([520])
m = Image.new("L", (N, N)); d = ImageDraw.Draw(m)
b = d.textbbox((0, 0), "B", font=f); d.text(((N - b[2] - b[0]) / 2, (N - b[3] - b[1]) / 2), "B", 255, font=f)
letter = np.asarray(m, np.float32) / 255
press = np.clip(blur(letter, 4.2) * 1.0, 0, 1)

# a squircle parallel to the edge of the icon
def ring(inset, count):
    h = N / 2 - inset; t = np.linspace(0, 2 * np.pi, 20000, endpoint=False); e = 2 / 5
    x = h * np.sign(np.cos(t)) * np.abs(np.cos(t)) ** e; y = h * np.sign(np.sin(t)) * np.abs(np.sin(t)) ** e
    p = np.stack([x, y], 1) + N / 2; q = np.vstack([p, p[:1]]); s = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]
    u = np.linspace(0, s[-1], count, endpoint=False) + s[-1] / count / 2
    at = lambda v: np.stack([np.interp(v % s[-1], s, q[:, 0]), np.interp(v % s[-1], s, q[:, 1])], 1)
    return at(u), (at(u + 2) - at(u - 2)) / 4, s[-1] / count, p
c, tan, pitch, line = ring(N * 0.088, 44)
tan /= np.linalg.norm(tan, axis=1, keepdims=True)
dl, _ = cKDTree(line).query(np.stack([xx.ravel(), yy.ravel()], 1), workers=-1)
groove = np.exp(-(dl.reshape(N, N) / 13.0) ** 2).astype(np.float32)
thread = np.zeros((N, N), np.float32); mask = np.zeros((N, N), np.float32); twist = np.zeros((N, N), np.float32)
R = 12.5; L = pitch * 0.64
for (cx, cy), (tx, ty) in zip(c, tan):
    a = 0.22; ux, uy = tx * np.cos(a) + ty * np.sin(a), ty * np.cos(a) - tx * np.sin(a)
    x0, x1, y0, y1 = int(cx - L), int(cx + L), int(cy - L), int(cy + L)
    X, Y = xx[y0:y1, x0:x1] - cx, yy[y0:y1, x0:x1] - cy
    s = X * ux + Y * uy; w = -X * uy + Y * ux; k = np.clip(s, -L / 2 + R, L / 2 - R); r = np.hypot(s - k, w)
    h = np.sqrt(np.clip(1 - (r / R) ** 2, 0, 1)) * (0.45 + 0.55 * np.cos(np.clip(s / (L / 2), -1, 1) * np.pi / 2) ** 0.6)
    thread[y0:y1, x0:x1] = np.maximum(thread[y0:y1, x0:x1], h); mask[y0:y1, x0:x1] = np.maximum(mask[y0:y1, x0:x1], np.clip((R - r) * 0.8 + 0.5, 0, 1))
    twist[y0:y1, x0:x1] = np.where(r < R, np.sin(s * 0.62 + w * 0.5), twist[y0:y1, x0:x1])
leather = g * 2.1 * (1 - 0.55 * press) - 15 * press - 9 * groove + cloud * 0.3
height = leather * (1 - mask) + (thread * 19 - 3 + twist * 0.9 * thread) * mask

gy, gx = np.gradient(height)
n = np.stack([-gx, -gy, np.full_like(gx, 2.4)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
lit = np.array([-0.42, -0.62, 0.66]); lit /= np.linalg.norm(lit)
half = lit + np.array([0, 0, 1]); half /= np.linalg.norm(half)
diff = np.clip(n @ lit, 0, 1); spec = np.clip(n @ half, 0, 1)
shade = np.clip(1 - 0.46 * np.clip(blur(press, 15) - 0.0, 0, 1) * press, 0, 1) * (1 - 0.30 * groove)
drop = np.roll(np.roll(blur(mask, 5), 6, 0), 4, 1) * (1 - mask)
base = np.array([0.500, 0.178, 0.066]) * (1 + cloud[..., None] * 0.025)
cream = np.array([0.93, 0.86, 0.73])
sweep = 1.10 - 0.26 * ((xx + 1.3 * yy) / (2.3 * N))
col = base * (0.30 + 1.02 * diff[..., None]) * shade[..., None] * (1 - 0.5 * drop[..., None]) + (spec ** 26)[..., None] * 0.13
yarn = cream * (0.36 + 0.86 * diff[..., None]) + (spec ** 14)[..., None] * 0.05
img = (col * (1 - mask[..., None]) + yarn * mask[..., None]) * sweep[..., None]
img = np.clip(img, 0, 1) ** (1 / 1.55)
Image.fromarray((img * 255 + 0.5).astype(np.uint8)).resize((OUT, OUT), Image.LANCZOS).save(sys.argv[2])
