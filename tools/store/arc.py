"""iPadOS draws a handle for resizing the window into the lower right corner. It is not part of the app, so the store pictures go without it. arc.py <folder with the raw iPad screens> <out folder>"""
import glob, sys
from PIL import Image
import numpy as np
src, dst = sys.argv[1:]; import os; os.makedirs(dst, exist_ok=True)
for f in sorted(glob.glob(src + '/*.png')):
    a = np.array(Image.open(f).convert('RGB')); h, w, _ = a.shape
    x, y = w - 60, h - 60
    box = a[y:, x:].copy(); edge = a[y:, x - 3:x - 2].copy()
    grey = (np.abs(box.astype(int) - edge.astype(int)).max(2) > 3)
    ys, xs = np.nonzero(grey)
    a[y:, x:] = edge
    Image.fromarray(a).save(dst + '/' + os.path.basename(f))
    print(os.path.basename(f), 'changed', int(grey.sum()), 'from', (int(xs.min()), int(ys.min())) if len(xs) else None, 'edge', edge[0, 0].tolist(), edge[-1, 0].tolist())
