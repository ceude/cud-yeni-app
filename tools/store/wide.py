"""Header (3840 x 1646) and search picture (3840 x 2560) of the App Store: the bags stand on the shelf of the atelier.
wide.py <folder with the renders> <folder with the cut files> <shelf.png> <shelf-search.png> <out folder> [en tr]
Without a language it draws the header."""
import json, math, os, re, subprocess, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cjk import asian, cjk
from PIL import Image
from scipy.ndimage import gaussian_filter as blur
bags, cuts, shelf, wall, out = sys.argv[1:6]; langs = sys.argv[6:]
FONT = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../Bagsmith/Fonts/BagsmithDisplay-Regular.ttf'))
facts = json.load(open(bags + '/facts.json'))
WORDS = {'en': 'Bag patterns<br>in any size', 'tr': 'Her ölçüde<br>çanta kalıbı', 'de': 'Schnittmuster<br>in jeder Größe', 'fr': 'Patrons de sacs<br>en toute taille', 'es': 'Patrones<br>de bolsos<br>a tu medida', 'ja': '好きなサイズの<br>バッグ型紙', 'ko': '원하는 크기의<br>가방 패턴'}

def bag(key, scale):
    """the bag at `scale` pixels per mm as (premultiplied colour, alpha, x of its middle, y of its lowest point)"""
    im = Image.open(f'{bags}/{key}.png').convert('RGBA'); n = im.width
    k = scale / (n / 2 / math.tan(math.radians(12)) / facts[key] * .01)
    a = np.asarray(im).astype(np.float32) / 255; a[..., :3] *= a[..., 3:]
    im = [Image.fromarray(a[..., c]).resize((round(n * k),) * 2, Image.LANCZOS) for c in range(4)]
    a = np.clip(np.stack([np.asarray(c) for c in im], -1), 0, 1); solid = a[..., 3] > .97
    xs, ys = np.where(solid.any(0))[0], np.where(solid.any(1))[0]
    return a[..., :3], a[..., 3], (xs[0] + xs[-1]) / 2, ys[-1]

def stand(img, key, scale, x, base, back, wallshade=.17):
    c, a, mid, low = bag(key, scale); h, w = a.shape; x0, y0 = round(x - mid), round(base - low)
    full, edge = img, round(150 * scale / 1.4); X0, Y0 = max(0, x0 - edge), max(0, y0 - edge)
    img = full[Y0:y0 + h + edge, X0:x0 + w + edge]; x0, y0, back = x0 - X0, y0 - Y0, max(0, back - Y0)      # only the part it touches
    H, W = img.shape[:2]
    def put(m, dx=0, dy=0):
        o = np.zeros((H, W) + m.shape[2:], np.float32); X, Y = x0 + dx, y0 + dy
        l, t, r, b = max(0, X), max(0, Y), min(W, X + w), min(H, Y + h)
        if l < r and t < b: o[t:b, l:r] = m[t - Y:b - Y, l - X:r - X]
        return o
    # its shadow on the wall behind, thrown by the window
    s = blur(put(np.where(a > .9, a, 0), round(70 * scale / 1.4), round(34 * scale / 1.4)), 24 * scale / 1.4); s[back:] = 0
    img *= 1 - wallshade * s[..., None] * np.array([.94, 1, 1.06])
    A = put(a)[..., None]; img[:] = img * (1 - A) + put(c)

# header
if not langs:
    img = np.asarray(Image.open(shelf).convert('RGB')).astype(np.float32) / 255
    ROW = [('tote-r', 470, 1140), ('bucket-r', 985, 1146), ('cosmetic-r', 1405, 1152), ('crossbody-l', 1920, 1150), ('boxy-l', 2440, 1152), ('drawstring-l', 2880, 1146), ('barrel-l', 3430, 1142)]
    for key, x, base in ROW: stand(img, key, 1.36, x, base, 1060)
    Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)).save(f'{out}/header.png'); sys.exit()

# search: a paper pattern on the wall, and the bag that comes out of it
svg = open(cuts + '/crossbody.svg').read(); group = lambda g: re.search(rf'<g id="{g}">(.*?)</g>', svg, re.S).group(1)
def first(g): return re.search(r'd="([^"]+)"', group(g)).group(1)
cut, stitch = first('cut'), first('stitch')
q = [float(v) for v in re.findall(r'-?\d+\.?\d*', cut)]; bx, by, bw, bh = min(q[::2]), min(q[1::2]), max(q[::2]) - min(q[::2]), max(q[1::2]) - min(q[1::2])
def scene(words, lang):
    k = 3.2; w, h = bw * k, bh * k; px, py = 2010, 500; pw, ph = w + 210, h + 250
    return f'''<!doctype html><html lang={lang}><meta charset=utf8>{cjk(lang)}<style>@font-face{{font-family:B;src:url("file://{FONT}")}}*{{margin:0}}body{{width:3840px;height:2560px;position:relative;overflow:hidden;background:url("file://{os.path.abspath(wall)}")}}
h1{{position:absolute;left:862px;top:880px;font:400 208px/1.16 B;letter-spacing:-.012em;color:#1E1C1A;white-space:nowrap}}
.p{{position:absolute;left:{px}px;top:{py}px;width:{pw}px;height:{ph}px;background:linear-gradient(100deg,#FFFDF9,#F6F2EA);transform:rotate(-1.6deg);box-shadow:0 3px 5px rgba(60,40,20,.16),14px 26px 46px rgba(60,40,20,.22)}}
.t{{position:absolute;width:190px;height:58px;background:linear-gradient(180deg,rgba(186,92,48,.93),rgba(172,80,40,.93));box-shadow:0 3px 5px rgba(60,30,10,.2)}}svg{{position:absolute;inset:0}}{asian(lang, 208)}</style>
<div class=p><svg width={pw} height={ph} viewBox="0 0 {pw} {ph}"><g transform="translate(105 125) scale({k}) translate({-bx} {-by})" fill=none><path d="{cut}" stroke=#1E1C1A stroke-width=1.5 /><path d="{stitch}" stroke=#B4552D stroke-width=1 stroke-dasharray="4 2.6" stroke-linecap=butt /></g>
<g stroke=#1E1C1A fill=#1E1C1A stroke-width=4><path d="M{105 + w * .2} {125 + h * .2}V{125 + h * .74}"/><path d="M{105 + w * .2 - 11} {125 + h * .2 + 6}h22l-11 -30zM{105 + w * .2 - 11} {125 + h * .74 - 6}h22l-11 30z" stroke=none /></g></svg>
<i class=t style="left:-62px;top:-14px;transform:rotate(-38deg)"></i><i class=t style="right:-62px;top:-14px;transform:rotate(38deg)"></i></div><h1>{words}</h1>'''
JS = "const {chromium}=require('playwright');(async()=>{const b=await chromium.launch(),p=await b.newPage({viewport:{width:3840,height:2560}});for(const f of process.argv.slice(1)){await p.goto('file://'+f);await p.evaluate(()=>document.fonts.ready);await p.evaluate(()=>{const h=document.querySelector('h1');let s=parseFloat(getComputedStyle(h).fontSize);while(h.getBoundingClientRect().width>1085&&s>120)h.style.fontSize=--s+'px';h.style.top=1121.28-h.getBoundingClientRect().height/2+'px'});await p.evaluate(()=>document.fonts.ready);await p.screenshot({path:f.replace('.html','.png')})}await b.close()})()"
files = []
for lang, words in ((l, WORDS[l]) for l in langs):
    f = os.path.abspath(f'{out}/search-{lang}.html'); open(f, 'w').write(scene(words, lang)); files.append(f)
subprocess.run(['node', '-e', JS, *files], check=True)
for f in files:
    png = f.replace('.html', '.png'); img = np.asarray(Image.open(png).convert('RGB')).astype(np.float32) / 255
    stand(img, 'crossbody-l', 2.75, 2680, 1788, 1700, .15)
    Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)).save(png); os.remove(f)
print(len(files), 'search pictures')
