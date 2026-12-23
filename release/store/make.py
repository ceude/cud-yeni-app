"""Checks Apple's limits: name 30, subtitle 30, keywords 100, promotional text 170 characters. Writes one file per language."""
import pathlib, sys
here = pathlib.Path(__file__).parent
sys.path.insert(0, str(here.parent.parent / "tools/strings"))
from ui import UI
BAGS = "tote pouch cosmetic boxy drawstring basket sleeve crossbody bucket gym barrel".split()

def bags(i):
    names = [UI["pattern." + b][i] for b in BAGS]
    if i in (0, 2, 3, 4): names = [("i" if n[0] in "İ" else n[0].lower()) + n[1:] for n in names]
    return ("、" if i == 5 else ", ").join(names)
T = {
"en-US": ("Bagsmith: Bag Sewing Patterns", "Any size, true-scale PDF", "tote,pouch,zipper,quilt,sew,pdf,maker,template,purse,backpack,basket,laptop,sleeve,handmade,craft",
"Set the finished size. See the bag in your fabric. Print a pattern that fits.",
"""Bagsmith drafts bag patterns in the size you want.

Set width, height and depth on a measuring tape and watch the bag change in 3D. Look inside, too. Try prints and colours at true scale, or photograph your own fabric. Then print the pattern at home.

WHAT YOU GET
• 11 patterns: {bags}
• True-scale PDF for A4, Letter, A3 or a copy shop, with a test square
• Cutting list, fabric layout and shopping list for your size
• Every sewing step as a 3D film you can turn, pause and slow down, with your measurements filled in
• Tips for the places where people get stuck: zips, corners, curves, straps
• SVG for cutting machines and projectors
• Centimetres or inches

The tote bag is free, printing included. One payment unlocks everything else. No subscription, no account, works offline. You may sell the bags you sew."""),
"de-DE": ("Bagsmith: Taschen nähen", "Schnittmuster in jeder Größe", "nähen,tasche,schnitt,beutel,kosmetiktasche,laptophülle,pdf,nähanleitung,turnbeutel,stoff,rucksack",
"Stelle die fertige Größe ein. Sieh die Tasche in deinem Stoff. Drucke ein Schnittmuster, das passt.",
"""Bagsmith zeichnet Taschenschnitte in der Größe, die du willst.

Stelle Breite, Höhe und Tiefe am Maßband ein und sieh zu, wie sich die Tasche in 3D verändert. Du kannst auch hineinschauen. Probiere Muster und Farben im echten Maßstab oder fotografiere deinen eigenen Stoff. Dann druckst du den Schnitt zu Hause.

DAS IST DRIN
• 11 Schnitte: {bags}
• PDF in Originalgröße für A4, Letter, A3 oder den Copyshop, mit Testquadrat
• Zuschnittliste, Zuschneideplan und Einkaufsliste für deine Größe
• Jeder Nähschritt als 3D-Film zum Drehen, Anhalten und Verlangsamen, mit deinen Maßen
• Tipps für die Stellen, an denen es gern hakt: Reißverschlüsse, Ecken, Rundungen, Träger
• SVG für Schneideplotter und Beamer
• Zentimeter oder Zoll

Die Einkaufstasche ist gratis, Drucken inklusive. Eine Zahlung schaltet alles andere frei. Kein Abo, kein Konto, funktioniert offline. Genähte Taschen darfst du verkaufen."""),
"fr-FR": ("Bagsmith : patrons de sacs", "Toute taille, PDF à l’échelle", "couture,sac,patron,pochette,trousse,tote,coudre,tissu,pdf,fermeture,ordinateur,panier,diy,machine",
"Réglez la taille finie. Voyez le sac dans votre tissu. Imprimez un patron qui tombe juste.",
"""Bagsmith trace des patrons de sacs à la taille que vous voulez.

Réglez largeur, hauteur et profondeur sur un mètre ruban et regardez le sac changer en 3D, dedans comme dehors. Essayez motifs et couleurs à l’échelle réelle ou photographiez votre propre tissu. Puis imprimez le patron chez vous.

CE QUE VOUS AVEZ
• 11 patrons : {bags}
• PDF à l’échelle réelle pour A4, Letter, A3 ou l’imprimeur, avec carré de contrôle
• Liste de coupe, plan de coupe et liste d’achats pour votre taille
• Chaque étape en film 3D à tourner, mettre en pause ou ralentir, avec vos mesures
• Des conseils là où l’on bute : fermetures, coins, arrondis, anses
• SVG pour machines de découpe et projecteurs
• Centimètres ou pouces

Le tote bag est gratuit, impression comprise. Un seul paiement débloque tout le reste. Pas d’abonnement, pas de compte, fonctionne hors ligne. Vous pouvez vendre les sacs que vous cousez."""),
"es-ES": ("Bagsmith: patrones de bolsos", "A tu medida, PDF a escala", "coser,costura,bolso,patron,neceser,tote,estuche,tela,pdf,cremallera,mochila,cesta,portátil,molde",
"Elige la medida final. Mira el bolso en tu tela. Imprime un patrón que encaja.",
"""Bagsmith dibuja patrones de bolsos en la medida que quieras.

Ajusta ancho, alto y fondo en una cinta métrica y mira cómo cambia el bolso en 3D, también por dentro. Prueba estampados y colores a escala real o fotografía tu propia tela. Después imprime el patrón en casa.

QUÉ INCLUYE
• 11 patrones: {bags}
• PDF a escala real para A4, Letter, A3 o copistería, con cuadrado de prueba
• Lista de corte, plano de corte y lista de la compra para tu medida
• Cada paso como película 3D que puedes girar, pausar y ralentizar, con tus medidas
• Consejos para lo que más cuesta: cremalleras, esquinas, curvas, asas
• SVG para máquinas de corte y proyectores
• Centímetros o pulgadas

El tote es gratis, con impresión incluida. Un solo pago desbloquea lo demás. Sin suscripción, sin cuenta, funciona sin conexión. Puedes vender los bolsos que cosas."""),
"tr": ("Bagsmith: Çanta Dikiş Kalıbı", "Her ölçüde, gerçek boyut PDF", "dikiş,kalıp,çanta,bez çanta,kumaş,pdf,terzi,makyaj çantası,fermuar,hobi,el işi,laptop kılıfı",
"Bitmiş ölçüyü ayarla. Çantayı kendi kumaşında gör. Tam oturan kalıbı yazdır.",
"""Bagsmith, çanta kalıbını istediğin ölçüde çizer.

Genişliği, yüksekliği ve derinliği mezuradan ayarla, çantanın 3D olarak değiştiğini izle; içine de bak. Desenleri ve renkleri gerçek boyutta dene ya da kendi kumaşını fotoğrafla. Sonra kalıbı evde yazdır.

NELER VAR
• 11 kalıp: {bags}
• A4, Letter, A3 ya da kopyacı için gerçek boyutta PDF, kontrol karesiyle
• Senin ölçüne göre kesim listesi, kumaş yerleşimi ve alışveriş listesi
• Her dikiş adımı 3D film: çevir, durdur, yavaşlat; ölçülerin içinde yazılı
• Herkesin takıldığı yerler için püf noktaları: fermuar, köşe, kıvrım, sap
• Kesim makineleri ve projeksiyon için SVG
• Santimetre ya da inç

Bez çanta ücretsiz, yazdırma dahil. Tek ödeme geri kalan her şeyi açar. Abonelik yok, hesap yok, internetsiz çalışır. Diktiğin çantaları satabilirsin."""),
"ja": ("Bagsmith：バッグの型紙", "好きなサイズで原寸PDF", "バッグ,型紙,裁縫,ハンドメイド,ポーチ,トート,巾着,ミシン,布,洋裁,手芸,ファスナー,PDF,手作り,製図",
"仕上がりサイズを決めて、自分の布で確かめて、ぴったりの型紙を印刷。",
"""Bagsmithは、好きなサイズでバッグの型紙を引くアプリです。

メジャーで幅・高さ・マチを決めると、3Dのバッグがその場で変わります。中ものぞけます。柄や色は実寸で試せて、手持ちの布を撮影して使うこともできます。あとは家で型紙を印刷するだけです。

できること
• 11種類の型紙：{bags}
• A4・レター・A3・コピーショップ用の原寸PDF（確認用の四角つき）
• サイズに合わせた裁断リスト、裁ち合わせ図、買い物リスト
• すべての縫い方を3D動画で。回す、止める、ゆっくり再生。寸法も入ります
• ファスナー、角、カーブ、持ち手など、つまずきやすい所のコツ
• カッティングマシンとプロジェクター用のSVG
• センチとインチに対応

トートバッグは印刷まで無料。一度の購入でほかのすべてが使えます。サブスクなし、登録なし、オフラインで動きます。縫ったバッグは販売できます。"""),
"ko": ("Bagsmith: 가방 재봉 패턴", "원하는 크기, 실물 크기 PDF", "가방,패턴,재봉,미싱,에코백,파우치,바느질,원단,지퍼,핸드메이드,옷본,도안,토트백,공방,DIY,PDF",
"완성 크기를 정하고, 내 원단으로 확인하고, 꼭 맞는 패턴을 인쇄하세요.",
"""Bagsmith는 원하는 크기로 가방 패턴을 그려 줍니다.

줄자로 폭, 높이, 깊이를 정하면 3D 가방이 바로 바뀝니다. 안쪽도 들여다볼 수 있습니다. 무늬와 색을 실제 크기로 입혀 보거나 가지고 있는 원단을 촬영하세요. 그리고 집에서 패턴을 인쇄하세요.

들어 있는 것
• 패턴 11가지: {bags}
• A4, 레터, A3, 출력소용 실물 크기 PDF와 확인용 사각형
• 내 크기에 맞춘 재단 목록, 원단 배치도, 장보기 목록
• 모든 바느질 단계를 3D 영상으로: 돌려 보고, 멈추고, 느리게. 내 치수가 들어갑니다
• 지퍼, 모서리, 곡선, 끈처럼 자주 막히는 곳의 요령
• 커팅기와 프로젝터용 SVG
• 센티미터 또는 인치

토트백은 인쇄까지 무료입니다. 한 번 결제로 나머지가 모두 열립니다. 구독 없음, 계정 없음, 오프라인에서 작동합니다. 만든 가방은 판매해도 됩니다."""),
}
for i, (lang, (name, sub, keys, promo, text)) in enumerate(T.items()):
    assert "{bags}" in text, lang
    text = text.replace("{bags}", bags(i))
    for what, s, most in (("name", name, 30), ("subtitle", sub, 30), ("keywords", keys, 100), ("promo", promo, 170), ("text", text, 4000)):
        if len(s) > most: print(f"TOO LONG {lang} {what}: {len(s)} > {most}: {s[:60]}")
    (here / f"{lang}.txt").write_text(f"NAME\n{name}\n\nSUBTITLE\n{sub}\n\nKEYWORDS\n{keys}\n\nPROMOTIONAL TEXT\n{promo}\n\nDESCRIPTION\n{text}\n")
    print(lang, len(name), len(sub), len(keys), len(promo), len(text))
