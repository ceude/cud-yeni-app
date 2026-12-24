"""The App Store pictures. make.py <iphone|ipad> <folder with the raw screens> <grounds folder> <out folder> [en tr]
Raw screens come from the workflow "Store pictures" (everything unlocked), grounds from grounds.py."""
import os, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cjk import asian, cjk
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
MORE = {
    'size': {'de': ('Dein Maß.<br>Deine Tasche.', 'Schnittmuster nach deinen Maßen'), 'fr': ('Vos mesures.<br>Votre sac.', 'Des patrons de sacs à la taille que vous voulez'), 'es': ('Tu medida.<br>Tu bolso.', 'Patrones de costura en el tamaño que quieras'), 'ja': ('好きなサイズで、<br>自分だけのバッグ', 'あなたの寸法で引く、バッグの型紙'), 'ko': ('내가 정한 크기,<br>나만의 가방', '원하는 치수로 그리는 가방 패턴')},
    'inside': {'de': ('Erst ansehen,<br>dann nähen', 'In 3D, von allen Seiten, sogar von innen'), 'fr': ('Voyez-le avant<br>de le coudre', 'En 3D, de tous les côtés, même dedans'), 'es': ('Míralo antes<br>de coserlo', 'En 3D, por todos lados, incluso por dentro'), 'ja': ('縫う前に、<br>見て確かめる', '3Dであらゆる角度から、中まで'), 'ko': ('만들기 전에<br>미리 보기', '3D로 모든 방향에서, 안쪽까지')},
    'print': {'de': ('In Originalgröße<br>drucken', 'Zu Hause oder im Copyshop'), 'fr': ('Imprimez<br>à taille réelle', 'Chez vous ou chez l’imprimeur'), 'es': ('Imprímelo<br>a tamaño real', 'En casa o en una copistería'), 'ja': ('型紙を<br>原寸で印刷', '家でも、コピーショップでも'), 'ko': ('실제 크기로<br>인쇄', '집에서도, 출력소에서도')},
    'film': {'de': ('Jeder Schritt<br>als 3D-Film', 'Mit deinen Maßen, in deinem Tempo'), 'fr': ('Chaque étape<br>en film 3D', 'Avec vos mesures, à votre rythme'), 'es': ('Cada paso,<br>una película 3D', 'Con tus medidas, a tu ritmo'), 'ja': ('すべての手順を<br>3D動画で', 'あなたの寸法で、あなたのペースで'), 'ko': ('모든 단계를<br>3D 영상으로', '내 치수로, 내 속도에 맞춰')},
    'fabric': {'de': ('Jeden Stoff<br>anprobieren', 'Muster, Farben oder ein Foto von deinem Stoff'), 'fr': ('Essayez-le dans<br>tous les tissus', 'Motifs, couleurs ou photo de votre tissu'), 'es': ('Pruébalo en<br>cualquier tela', 'Estampados, colores o una foto de la tuya'), 'ja': ('どんな布でも<br>試せる', '柄も、色も、手持ちの布の写真も'), 'ko': ('어떤 원단이든<br>입혀 보기', '무늬, 색상, 내 원단 사진까지')},
    'plan': {'de': ('Genau genug<br>Stoff kaufen', 'Jedes Teil hat schon seinen Platz'), 'fr': ('Achetez juste<br>assez de tissu', 'Chaque pièce est déjà placée'), 'es': ('Compra solo<br>la tela justa', 'Cada pieza ya tiene su sitio'), 'ja': ('必要な分だけ<br>布を買う', '裁ち合わせ図は自動でできあがり'), 'ko': ('원단은<br>필요한 만큼만', '모든 조각을 알아서 배치')},
    'home': {'de': ('Elf Taschen<br>für dich', 'Von der Einkaufstasche bis zur Zylindertasche'), 'fr': ('Onze sacs<br>rien qu’à vous', 'Du premier tote bag au sac polochon'), 'es': ('Once bolsos<br>para hacer tuyos', 'Del primer tote al bolso cilíndrico'), 'ja': ('作りたくなる<br>11のバッグ', 'はじめてのトートからボストンバッグまで'), 'ko': ('직접 만드는<br>11가지 가방', '첫 토트백부터 원통 가방까지')},
}
for scene, _, words in SHOTS: words.update(MORE[scene])
W, H = (1320, 2868) if kind == 'iphone' else (2064, 2752)
P = dict(head=118, sub=44, top=196, gap=30, dev=1072, dtop=640, bezel=22, rad=146) if kind == 'iphone' else dict(head=132, sub=50, top=150, gap=28, dev=1640, dtop=610, bezel=34, rad=44)
def page(scene, ground, words, lang):
    light = ground == 'leather'; r = P['rad'] + P['bezel']
    return f'''<!doctype html><html lang={lang}><meta charset=utf8>{cjk(lang)}<style>@font-face{{font-family:B;src:url("file://{FONT}")}}*{{margin:0;box-sizing:border-box}}
body{{width:{W}px;height:{H}px;overflow:hidden;position:relative;background:url("file://{os.path.abspath(grounds)}/{ground}.jpg");text-align:center;color:{'#FBF3E4' if light else '#1E1C1A'}}}
h1{{font:400 {P['head']}px/1.13 B;padding-top:{P['top']}px;letter-spacing:-.01em;{'text-shadow:0 -2px 2px rgba(60,20,4,.55),0 2px 1px rgba(255,190,140,.16)' if light else ''}}}
p{{font:500 {P['sub']}px/1.35 Inter,"Helvetica Neue",Arial,sans-serif;margin-top:{P['gap']}px;color:{'#F6E3CB' if light else '#5F5850'}}}
.d{{position:absolute;left:{(W - P['dev']) // 2}px;top:{P['dtop']}px;width:{P['dev']}px;padding:{P['bezel']}px;border-radius:{r}px;background:#0b0a09;
box-shadow:inset 0 0 0 3px #3b3732,0 0 0 5px #a59c90,0 0 0 7px #4a443d,0 26px 40px rgba(38,18,6,.34),0 90px 150px rgba(38,18,6,.42)}}
.d img{{display:block;width:100%;border-radius:{P['rad']}px}}
.b{{position:absolute;width:8px;border-radius:4px;background:linear-gradient(90deg,#7d756a,#b9b0a3)}}{asian(lang, P['head'])}</style>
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
        f = os.path.abspath(f'{out}/{lang}/{i + 1}-{scene}.html'); open(f, 'w').write(page(scene, ground, words[lang], lang)); files.append(f)
subprocess.run(['node', '-e', JS, str(W), str(H), *files], check=True)
from PIL import Image
for f in files:
    png = f[:-4] + 'png'; Image.open(png).convert('RGB').save(png, optimize=False); os.remove(f); assert Image.open(png).size == (W, H)
print(len(files), 'pictures')
