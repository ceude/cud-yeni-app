"""Puts everything for App Store Connect into one folder: pictures, texts and the instructions for Claude in Chrome.
package.py <iphone pictures> <ipad pictures> <folder with header and search> <purchase screenshot> <out folder>"""
import pathlib, re, shutil, sys
from PIL import Image
here = pathlib.Path(__file__).parent; phone, pad, wide, pay, out = map(pathlib.Path, sys.argv[1:6])
KEYS = ['NAME', 'SUBTITLE', 'KEYWORDS', 'PROMOTIONAL TEXT', 'DESCRIPTION']; LIMIT = dict(zip(KEYS, (30, 30, 100, 170, 4000)))
def texts(code):
    p = re.split(rf"^({'|'.join(KEYS)})\n", (here / f'{code}.txt').read_text(), flags=re.M)[1:]; t = {k: v.strip() for k, v in zip(p[::2], p[1::2])}
    for k in KEYS: assert 0 < len(t[k]) <= LIMIT[k], (code, k, len(t[k]))
    return t
LANGS = [('en-US', 'English (U.S.)'), ('tr', 'Turkish'), ('de-DE', 'German'), ('fr-FR', 'French'), ('es-ES', 'Spanish (Spain)'), ('ja', 'Japanese'), ('ko', 'Korean')]
IAP = {'en-US': ('Full version', 'All patterns in any size, printing and steps'), 'tr': ('Tam sürüm', 'Tüm kalıplar her ölçüde, yazdırma, adımlar'),
       'de-DE': ('Vollversion', 'Alle Schnitte, jede Größe, Druck, Schritte'), 'fr-FR': ('Version complète', 'Tous les patrons, toutes tailles, étapes'),
       'es-ES': ('Versión completa', 'Todos los patrones, toda medida, con pasos'), 'ja': ('フルバージョン', '全型紙、好きなサイズ、印刷と手順つき'), 'ko': ('전체 버전', '모든 패턴, 모든 크기, 인쇄와 단계 포함')}
for a, b in IAP.values(): assert len(a) <= 30 and len(b) <= 45, (a, len(b))
PRICES = re.findall(r'^\| ([^|]+) \| ([^|]+) \|$', (here.parent / 'STORE.md').read_text(), re.M); PRICES = [(a.strip(), b.strip()) for a, b in PRICES if a.strip() not in ('Ülke', '---')]

if out.exists(): shutil.rmtree(out)
def put(src, to, size):
    im = Image.open(src); assert im.size == size and im.mode == 'RGB', (src, im.size, im.mode); to.parent.mkdir(parents=True, exist_ok=True)
    if to.suffix == '.jpg': im.save(to, quality=93, subsampling=0, optimize=True)                    # Apple takes both, this keeps the download small
    else: shutil.copy(src, to)
SHOTS = {}
for code, short in (('en-US', 'en'), ('tr', 'tr')):
    for folder, src, size in (('iphone-6.9', phone, (1320, 2868)), ('ipad-13', pad, (2064, 2752))):
        files = sorted((src / short).glob('*.png')); assert len(files) == 7, (src, len(files))
        for f in files: put(f, out / 'gorseller' / code / folder / (f.stem + '.jpg'), size)
    put(wide / f'search-{short}.png', out / 'gorseller' / code / 'search-results.jpg', (3840, 2560))
put(wide / 'header.png', out / 'gorseller' / 'header.png', (3840, 1646))
im = Image.open(pay).convert('RGB'); im.save(out / 'gorseller' / 'satin-alma-inceleme.png')
(out / 'metinler').mkdir()
for code, _ in LANGS: shutil.copy(here / f'{code}.txt', out / 'metinler' / f'{code}.txt')

def block(code, name):
    t = texts(code)
    return f"""=== {name} ({code}) ===
Name: {t['NAME']}
Subtitle: {t['SUBTITLE']}
Keywords: {t['KEYWORDS']}
Promotional Text: {t['PROMOTIONAL TEXT']}
Description:
{t['DESCRIPTION']}
"""
RULES = """KURALLAR
- Yalnızca App Store Connect'te "Bagsmith: Bag Sewing Patterns" uygulamasında çalış (Apple ID 6851044841). Başka uygulamaya, kullanıcı izinlerine, sözleşme, banka ve vergi sayfalarına dokunma.
- Metinleri aşağıdaki gibi, harfi harfine yapıştır. Çevirme, kısaltma, ekleme yapma.
- "Add for Review", "Submit for Review" ve "Publish" düğmelerine BASMA. Yalnızca Save. İncelemeye ben göndereceğim.
- TestFlight gruplarına ve test edenlere dokunma, bildirim gönderme.
- Bir alan burada yazmıyorsa ya da ekranda başka görünüyorsa tahmin etme, bana sor.
"""
one = f"""App Store Connect'te Bagsmith'in mağaza sayfasını dolduracağız. Sayfa: https://appstoreconnect.apple.com/apps/6851044841

{RULES}
GÖRSELLER
Dosyalar bilgisayarımda, Downloads > Bagsmith-App-Store > gorseller klasöründe. Dosyayı alana kendin koyabiliyorsan koy. Koyamıyorsan doğru dili ve cihaz sekmesini aç, bana hangi klasörü nereye sürükleyeceğimi tek cümleyle söyle ve bekle. Yüklenince sayısını ve sırasını kontrol et, sonra devam et.

ADIM 1: App Information
- English (U.S.) ve Turkish dillerinde Name ve Subtitle (aşağıda). Turkish yoksa ekle.
- Category: Primary "Lifestyle", Secondary "Graphics & Design".
- Content Rights: üçüncü taraf içeriği yok.
- Age Rating: bütün sorular "None" ya da "No". Sonuç 4+ olmalı.
- License Agreement: Apple'ın standart sözleşmesi kalsın.

ADIM 2: App Privacy
- Privacy Policy URL: https://cudlabs.com/bagsmith/privacy (bütün dillerde aynı). Önce yeni sekmede aç; sayfa açılmıyorsa bana söyle, yine de adresi yaz.
- Data Collection: "No, we do not collect data from this app".

ADIM 3: Pricing and Availability
- Uygulama ücretsiz (0). Bütün ülkelerde satışta.

ADIM 4: iOS App sürüm sayfası (1.0), önce English (U.S.), sonra Turkish
- Promotional Text, Description, Keywords: aşağıdan.
- Support URL: https://cudlabs.com
- Marketing URL: https://cudlabs.com
- Copyright: 2026 cud.labs
- Version: 1.0.0

ADIM 5: Ekran görüntüleri ("App Previews and Screenshots"), her dilde ayrı. Dil sağ üstteki menüden seçilir. Sıra dosya adındaki sayı: 1-size, 2-inside, 3-print, 4-film, 5-fabric, 6-plan, 7-home. 3. sırada mutlaka "print" olmalı.
- English (U.S.): iPhone 6.9" Display -> gorseller/en-US/iphone-6.9 (7 dosya); iPad 13" Display -> gorseller/en-US/ipad-13 (7 dosya)
- Turkish: iPhone 6.9" Display -> gorseller/tr/iphone-6.9 (7 dosya); iPad 13" Display -> gorseller/tr/ipad-13 (7 dosya)
- Eski görüntü varsa silmeden önce bana sor.

ADIM 6: "Product Page Information" altındaki "Header and Search Results" sekmesi
- Header -> gorseller/header.png (yazısız, bütün diller için aynı)
- Search Results -> dile göre gorseller/en-US/search-results.jpg ve gorseller/tr/search-results.jpg. Dil seçilemiyorsa yalnızca English olanı koy ve bana söyle.
- "Use header asset in search results" kutusunu işaretleme.
- Preview'a bas, iPhone ve iPad'de çantaların ve yazının kesilmediğini kontrol et, bana ekran görüntüsünü göster.

ADIM 7: Build ve satın alma
- Build: listede en yeni sürümü seç (12 ya da daha yenisi). Henüz yoksa atla ve söyle.
- "In-App Purchases and Subscriptions" bölümünde com.ceude.bagsmith.full ürününü bu sürüme ekle.
- Ürün hiç yoksa oluştur: In-App Purchases > +, tür Non-Consumable, Reference Name "Full version", Product ID com.ceude.bagsmith.full, Family Sharing KAPALI (açılırsa bir daha kapatılamaz). Product ID sonradan değişmez, harfi harfine yaz ve kaydetmeden önce bana göster.
- Ürünün görünen adı ve açıklaması:
{chr(10).join(f'    {name}: {IAP[code][0]} / {IAP[code][1]}' for code, name in LANGS)}
- Ürünün inceleme görüntüsü (Review Screenshot): gorseller/satin-alma-inceleme.png
- Fiyat: temel ülke Almanya, 12,99 €. Şunlar elle, kalan ülkeler Apple'ın otomatik fiyatında:
{chr(10).join(f'    {a}: {b}' for a, b in PRICES)}

ADIM 8: App Review Information
- Sign-in required: kapalı.
- Ad, telefon ve e-posta alanlarını boş bırak, onları ben yazacağım.
- Notes:
Bagsmith works offline and needs no account. The tote bag is free, printing included. All other patterns open with one non-consumable purchase (com.ceude.bagsmith.full). To see it: open any other bag, for example Crossbody bag, and tap the printer button at the bottom right. The camera is used only when the user photographs a fabric; the photo stays on the device.
- App Store Version Release: "Manually release this version".

BİTİNCE
Save'e bas. Sonra kısa bir liste ver: tamamlananlar, eksik kalanlar, Apple'ın kırmızı ya da sarı gösterdiği uyarılar. İncelemeye gönderme.

METİNLER

{block(*LANGS[0])}
{block(*LANGS[1])}"""
two = f"""App Store Connect'te Bagsmith'e 5 dil daha ekleyeceğiz. Sayfa: https://appstoreconnect.apple.com/apps/6851044841

{RULES}
Her dil için:
1. App Information: dili ekle, Name ve Subtitle'ı yaz. Privacy Policy URL: https://cudlabs.com/bagsmith/privacy
2. Sürüm sayfası (1.0): Promotional Text, Description, Keywords. Support URL ve Marketing URL: https://cudlabs.com
3. Ekran görüntüsü yükleme; bu dillerde İngilizce görseller kendiliğinden görünür.
4. Save.

Bitince hangi dillerin tamam olduğunu ve varsa Apple'ın uyarılarını yaz.

METİNLER

""" + '\n'.join(block(*l) for l in LANGS[2:])
(out / '1-CHROME-KOMUTU-ana-sayfa.txt').write_text(one); (out / '2-CHROME-KOMUTU-diger-diller.txt').write_text(two)
(out / 'OKU.txt').write_text("""Bagsmith: App Store paketi

1. Bu klasörü Downloads (İndirilenler) içine çıkar, adını değiştirme: Bagsmith-App-Store
2. App Store Connect'i Chrome'da aç ve giriş yap.
3. Claude'un yan panelini aç, 1-CHROME-KOMUTU-ana-sayfa.txt dosyasının tamamını yapıştır.
4. Claude senden bir klasördeki görselleri sürüklemeni isterse klasörü aç, hepsini seç ve gösterdiği alana bırak.
5. Bitince 2-CHROME-KOMUTU-diger-diller.txt dosyasını yapıştır (Almanca, Fransızca, İspanyolca, Japonca, Korece).

İncelemeye gönderme düğmesine Claude basmaz, onu sen yaparsın.
""")
print(sum(1 for f in out.rglob('*') if f.is_file()), 'files,', round(sum(f.stat().st_size for f in out.rglob('*')) / 1e6), 'MB; prompts', len(one), len(two))
