"""The App Store pictures. make.py <iphone|ipad> <folder with the raw screens> <grounds folder> <out folder> [en tr]
Raw screens come from the workflow "Store pictures" (everything unlocked), grounds from grounds.py."""
import os, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__)); kind, raw, grounds, out, *langs = sys.argv[1:]; langs = langs or ['en', 'tr']
FONT = os.path.normpath(os.path.join(here, '../../Bagsmith/Fonts/BagsmithDisplay-Regular.ttf'))
# scene, ground, words. The first three tell the whole story, because search results show only those.
SHOTS = [
    ('size', 'leather', {'en': ('Your size.<br>Your bag.', 'Sewing patterns made to your measurements'), 'tr': ('Senin ölçün.<br>Senin çantan.', 'Ölçülerine göre çizilen çanta kalıpları')}),
    ('inside', 'linen', {'en': ('See it before<br>you sew it', 'In 3D, from every side, even inside'), 'tr': ('Dikmeden<br>önce gör', '3D, her yönden, içi bile')}),
    ('print', 'leather', {'en': ('Print it at<br>true size', 'At home or at a copy shop'), 'tr': ('Gerçek boyutta<br>yazdır', 'Evde ya da kopyacıda')}),
    ('film', 'linen', {'en': ('Every step<br>as a 3D film', 'With your measurements, at your pace'), 'tr': ('Her adım<br>3D film', 'Senin ölçülerinle, senin hızında')}),
    ('fabric', 'leather', {'en': ('Try it on in<br>any fabric', 'Prints, colours or a photo of your own'), 'tr': ('Her kumaşı<br>üstünde dene', 'Desenler, renkler ya da kendi kumaşın')}),
    ('plan', 'linen', {'en': ('Buy just<br>enough fabric', 'Every piece laid out for you'), 'tr': ('Tam gerektiği<br>kadar kumaş al', 'Her parçanın yeri hazır')}),
    ('home', 'leather', {'en': ('Eleven bags<br>to make yours', 'From a first tote to a barrel bag'), 'tr': ('Senin olacak<br>on bir çanta', 'İlk bez çantadan silindir çantaya')}),
]
W, H = (1320, 2868) if kind == 'iphone' else (2064, 2752)
P = dict(head=118, sub=44, top=196, gap=30, dev=1072, dtop=640, bezel=22, rad=146) if kind == 'iphone' else dict(head=132, sub=50, top=150, gap=28, dev=1640, dtop=610, bezel=34, rad=44)
def page(scene, ground, words):
    light = ground == 'leather'; r = P['rad'] + P['bezel']
    return f'''<!doctype html><meta charset=utf8><style>@font-face{{font-family:B;src:url("file://{FONT}")}}*{{margin:0;box-sizing:border-box}}
body{{width:{W}px;height:{H}px;overflow:hidden;position:relative;background:url("file://{os.path.abspath(grounds)}/{ground}.jpg");text-align:center;color:{'#FBF3E4' if light else '#1E1C1A'}}}
h1{{font:400 {P['head']}px/1.13 B;padding-top:{P['top']}px;letter-spacing:-.01em;{'text-shadow:0 -2px 2px rgba(60,20,4,.55),0 2px 1px rgba(255,190,140,.16)' if light else ''}}}
p{{font:500 {P['sub']}px/1.35 Inter,"Helvetica Neue",Arial,sans-serif;margin-top:{P['gap']}px;color:{'#F6E3CB' if light else '#5F5850'}}}
.d{{position:absolute;left:{(W - P['dev']) // 2}px;top:{P['dtop']}px;width:{P['dev']}px;padding:{P['bezel']}px;border-radius:{r}px;background:#0b0a09;
box-shadow:inset 0 0 0 3px #3b3732,0 0 0 5px #a59c90,0 0 0 7px #4a443d,0 26px 40px rgba(38,18,6,.34),0 90px 150px rgba(38,18,6,.42)}}
.d img{{display:block;width:100%;border-radius:{P['rad']}px}}
.b{{position:absolute;width:8px;border-radius:4px;background:linear-gradient(90deg,#7d756a,#b9b0a3)}}</style>
<h1>{words[0]}</h1><p>{words[1]}</p><div class=d>{'<i class=b style="left:-14px;top:430px;height:120px"></i><i class=b style="left:-14px;top:590px;height:120px"></i><i class=b style="right:-14px;top:520px;height:190px"></i>' if kind == 'iphone' else ''}<img src="file://{raw}"></div>'''
JS = '''const {chromium}=require('playwright');(async()=>{const [w,h,...f]=process.argv.slice(1);const b=await chromium.launch();
for(const x of f){const p=await b.newPage({viewport:{width:+w,height:+h},deviceScaleFactor:1});await p.goto('file://'+x);await p.evaluate(()=>document.fonts.ready);
const wide=await p.evaluate(()=>{const r=document.createRange();return Math.max(...[...document.querySelectorAll('h1,p')].map(e=>{r.selectNodeContents(e);return r.getBoundingClientRect().width}))});if(wide>w*0.9)console.log('TOO WIDE',x,wide);
await p.waitForTimeout(150);await p.screenshot({path:x.replace(/html$/,'png')});await p.close()}await b.close()})()'''
folder = os.path.abspath(raw); files = []
for lang in langs:
    os.makedirs(f'{out}/{lang}', exist_ok=True)
    for i, (scene, ground, words) in enumerate(SHOTS):
        raw = f'{folder}/{lang}-{scene}.png'
        if not os.path.exists(raw): print('missing', raw); continue
        f = os.path.abspath(f'{out}/{lang}/{i + 1}-{scene}.html'); open(f, 'w').write(page(scene, ground, words[lang])); files.append(f)
subprocess.run(['node', '-e', JS, str(W), str(H), *files], check=True)
from PIL import Image
for f in files:
    png = f[:-4] + 'png'; Image.open(png).convert('RGB').save(png, optimize=False); os.remove(f); assert Image.open(png).size == (W, H)
print(len(files), 'pictures')
