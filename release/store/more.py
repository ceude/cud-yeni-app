"""The store pictures of the five other languages in one folder, with the instructions for Claude in Chrome.
more.py <iphone pictures> <ipad pictures> <folder with the search pictures> <out folder> [language codes, all without any]"""
import pathlib, shutil, sys
from PIL import Image
phone, pad, wide, out = map(pathlib.Path, sys.argv[1:5])
LANGS = [('de-DE', 'German'), ('fr-FR', 'French'), ('es-ES', 'Spanish (Spain)'), ('ja', 'Japanese'), ('ko', 'Korean')]
if sys.argv[5:]: LANGS = [l for l in LANGS if l[0] in sys.argv[5:]]
if out.exists(): shutil.rmtree(out)
def put(src, to, size):
    im = Image.open(src); assert im.size == size and im.mode == 'RGB', (src, im.size, im.mode)
    to.parent.mkdir(parents=True, exist_ok=True); im.save(to, quality=93, subsampling=0, optimize=True)
for code, _ in LANGS:
    short = code[:2]
    for folder, src, size in (('iphone-6.9', phone, (1320, 2868)), ('ipad-13', pad, (2064, 2752))):
        files = sorted((src / short).glob('*.png')); assert len(files) == 7, (src, short, len(files))
        for f in files: put(f, out / code / folder / (f.stem + '.jpg'), size)
    put(wide / f'search-{short}.png', out / code / 'search-results.jpg', (3840, 2560))
rows = '\n'.join(f'- {name}: iPhone 6.9" -> {code}/iphone-6.9 (7 dosya); iPad 13" -> {code}/ipad-13 (7 dosya); Search Results -> {code}/search-results.jpg' for code, name in LANGS)
(out / 'CHROME-KOMUTU.txt').write_text(f"""App Store Connect'te Bagsmith'in 5 dilinin görsellerini yükleyeceğiz.
Sayfa: https://appstoreconnect.apple.com/apps/6851044841

KURALLAR
- Yalnızca "Bagsmith: Bag Sewing Patterns" uygulamasında çalış (Apple ID 6851044841).
- English ve Turkish görsellerine, metinlere, fiyatlara ve TestFlight'a dokunma.
- "Add for Review" ve "Submit for Review" düğmelerine BASMA. Yalnızca Save.
- Bu dillerden biri listede yoksa ekleme, bana söyle.
- Ekranda beklemediğin bir şey varsa tahmin etme, bana sor.

GÖRSELLER
Bilgisayarımda Downloads > {out.name} klasöründe. Dosyayı alana kendin koyabiliyorsan koy. Koyamıyorsan doğru dili ve cihaz sekmesini aç, hangi klasörü nereye sürükleyeceğimi tek cümleyle söyle ve bekle.

ADIM 1: iOS sürüm sayfası, ekran görüntüleri. Dil, sayfanın üstündeki menüden seçilir.
{rows}
- Sıra dosya adındaki sayı: 1-size, 2-inside, 3-print, 4-film, 5-fabric, 6-plan, 7-home.
- İngilizce görüntüler o dilde kendiliğinden görünüyorsa, o dile özel görüntü eklemeyi seç. İngilizce olanları silme.
- Her dilden sonra sayıyı ve sırayı kontrol et, sonra Save.

ADIM 2: "Product Page Information" altındaki "Header and Search Results"
- Search Results: her dile kendi search-results.jpg dosyası. Dil seçilemiyorsa hiçbir şeyi değiştirme ve bana söyle.
- Header bütün dillerde aynı, ona dokunma.

BİTİNCE
Hangi dilin tamam, hangisinin eksik olduğunu kısa bir listeyle yaz.
""")
print(len(list(out.rglob('*.jpg'))), 'pictures', sum(f.stat().st_size for f in out.rglob('*')) // 1048576, 'MB')
