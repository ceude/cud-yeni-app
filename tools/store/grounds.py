"""Leather with a saddle-stitched edge on both sides, and linen: the two grounds of the store pictures. grounds.py <W> <H> <scale> <out folder>"""
import os, sys
W0, H0, K, D = int(sys.argv[1]), int(sys.argv[2]), float(sys.argv[3]), sys.argv[4]
sys.argv = ['x', str(W0), str(H0), D]
code = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../doors/ground.py')).read().split("if __name__")[0]
exec(code.replace("S=W/1320", f"S={K}"))
def column(x, pitch, R):
    n = round(H / pitch); pitch = H / n; L = pitch * 0.64
    th = np.zeros((H, W), np.float32); m = th.copy(); tw = th.copy(); a = 0.11
    s_ = np.s_[:, max(0, int(x - 2.4 * R - 6)):int(x + 2.4 * R + 6)]
    for i in range(n):
        y0, y1 = max(0, int((i - .2) * pitch)), min(H, int((i + 1.2) * pitch)); q = np.s_[y0:y1, s_[1]]
        X, Y = xx[q] - x, yy[q] - (i + .5) * pitch; ux, uy = np.sin(a), np.cos(a)
        s = X * ux + Y * uy; w = -X * uy + Y * ux; e = np.clip(s, -L / 2 + R, L / 2 - R); r = np.hypot(s - e, w)
        h = np.sqrt(np.clip(1 - (r / R) ** 2, 0, 1)) * (0.45 + 0.55 * np.clip(np.cos(np.clip(s / (L / 2), -1, 1) * np.pi / 2), 0, 1) ** 0.6)
        th[q] = np.maximum(th[q], h); m[q] = np.maximum(m[q], np.clip((R - r) * 0.8 + 0.5, 0, 1)); tw[q] = np.where(r < R, np.sin(s * 0.62 / S + w * 0.5 / S), tw[q])
    return th, m, tw
xs = [44 * S, W - 44 * S]; t = [column(x, 62 * S, 8.4 * S) for x in xs]
th, m, tw = np.maximum(t[0][0], t[1][0]), np.maximum(t[0][1], t[1][1]), t[0][2] + t[1][2]
groove = sum(np.exp(-((xx - x) / (11 * S)) ** 2) for x in xs); edge = np.minimum(xx, W - 1 - xx)
dome = 22 * S * np.sqrt(np.clip(1 - (1 - np.clip(edge / (16 * S), 0, 1)) ** 2, 0, 1))
h = (dome + g * 2.0 * S - 8 * S * groove + cloud * 0.08) * (1 - m) + (th * 17 * S + 18 * S + tw * 0.9 * S * th) * m
gy, gx = np.gradient(h); v = np.stack([-gx, -gy, np.full_like(gx, 2.4 * S)], -1); v /= np.linalg.norm(v, axis=-1, keepdims=True)
d, s = np.clip(v @ lit, 0, 1)[..., None], np.clip(v @ half, 0, 1)[..., None]
cast = np.roll(np.roll(blur(m, 5 * S), int(6 * S), 0), int(4 * S), 1); seam = 1 - 0.45 * (cast * (1 - m))[..., None]
tan = np.array([0.500, 0.178, 0.066]) * (1 + cloud[..., None] * 0.03) * (0.30 + 1.02 * d) * (1 - 0.3 * groove)[..., None] * seam + s ** 26 * 0.10
yarn = np.array([0.95, 0.89, 0.77]) * (0.38 + 0.86 * d) + s ** 14 * 0.05
img = np.clip((tan * (1 - m[..., None]) + yarn * m[..., None]) * (1.05 - 0.08 * (yy / H))[..., None], 0, 1) ** (1 / 1.55)
Image.fromarray((img * 255 + .5).astype(np.uint8)).save(f'{D}/leather.jpg', quality=95)
d, _ = shade(linen * 0.95 * S + slub * 0.32 * S, 2.4 * S)
img = np.clip(np.array([0.925, 0.900, 0.858]) * (0.40 + 0.80 * d) * (1.05 - 0.05 * (yy / H))[..., None], 0, 1) ** (1 / 1.55)
Image.fromarray((img * 255 + .5).astype(np.uint8)).save(f'{D}/linen.jpg', quality=95)
