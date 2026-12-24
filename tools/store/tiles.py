#!/usr/bin/env python3
"""Makes the finished pictures of the bags as they come, for Assets.xcassets (Bag-<name>).

    python3 tools/store/tiles.py <folder of the branch ci-renders>

The app shows these instead of drawing them on the phone, so they are there at once and always lit.
Run the Renders workflow and this again whenever the bags, their first fabrics (Design.fresh) or the light change.
"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image

SRC, OUT = Path(sys.argv[1]), Path(__file__).resolve().parents[2] / 'Bagsmith/Assets.xcassets'
# Gallery.large stands a little further away (margin 1.2) than Gallery.render (1.12)
CROP = 1.12 / 1.2
LARGE = {'tote', 'crossbody'}   # shown large at home and in the offer


def scaled(im, side):
    """Smaller by averaging light, not dots with their transparency, so no dark rims appear."""
    a = np.asarray(im).astype(np.float64) / 255
    a[..., :3] *= a[..., 3:]
    ch = [np.asarray(Image.fromarray(a[..., i].astype(np.float32), 'F').resize((side, side), Image.LANCZOS)) for i in range(4)]
    al = np.clip(ch[3], 0, 1)
    rgb = np.stack([np.where(al > 0, ch[i] / np.maximum(al, 1e-6), 0) for i in range(3)], -1)
    return Image.fromarray((np.clip(np.dstack([rgb, al]), 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')


for f in sorted(SRC.glob('*-l.png')):
    name, im = f.stem[:-2], Image.open(f).convert('RGBA')
    w, half = im.width, im.width * CROP / 2
    part = im.crop((round(w / 2 - half), round(w / 2 - half), round(w / 2 + half), round(w / 2 + half)))
    for key, side in [('Bag-' + name, 900)] + ([('Bag-' + name + '-l', 1280)] if name in LARGE else []):
        d = OUT / (key + '.imageset')
        d.mkdir(exist_ok=True)
        out = scaled(part, side)
        assert max(out.getpixel(p)[3] for p in [(0, 0), (side - 1, 0)]) == 0, f'{key}: corners must be clear'
        out.save(d / 'b.png', optimize=True)
        (d / 'Contents.json').write_text(json.dumps({'images': [{'filename': 'b.png', 'idiom': 'universal'}], 'info': {'author': 'xcode', 'version': 1}}, separators=(',', ':')))
        print(key, side, (d / 'b.png').stat().st_size // 1024, 'KB', out.getchannel('A').getbbox())
