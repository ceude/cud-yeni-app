# Bagsmith: GitHub → Xcode Cloud → TestFlight

Kod `main` dalında, şema paylaşımlı, paket bağımlılığı yok. Sıra şu:

## 1. App Store Connect'te uygulamayı aç
1. Uygulamalar → **+** → Yeni Uygulama
2. Ad: `Bagsmith: Bag Sewing Patterns`, dil: İngilizce (ABD), paket kimliği: `com.ceude.bagsmith`, SKU: `bagsmith`
   - Paket kimliği listede yoksa: developer.apple.com → Identifiers → **+** → App IDs → `com.ceude.bagsmith` (In-App Purchase zaten açık gelir).

## 2. Xcode Cloud
1. Xcode'da `Bagsmith.xcodeproj` dosyasını aç, Signing & Capabilities'te takımını seç.
2. Product → Xcode Cloud → Create Workflow → Bagsmith.
3. GitHub'da `ceude/cud-yeni-app` erişimine izin ver.
4. Workflow: Start Condition `main`, Action **Archive – iOS**, dağıtım **TestFlight (Internal Testing Only)** veya App Store.
5. Environment: Xcode **Latest Release**.
6. Start Build. Derleme numarasını Xcode Cloud kendisi verir.

## 3. Uygulama içi satın alma
App Store Connect → Bagsmith → In-App Purchases → **+**
- Tür: **Non-Consumable**, ürün kimliği: `com.ceude.bagsmith.full` (birebir aynı olmalı)
- Fiyat: 12,99 €, Family Sharing: açık
- Görünen ad / açıklama: `release/STORE.md` içinde
- Ücretli Uygulamalar Sözleşmesi, banka ve vergi bilgileri aktif olmalı; yoksa ürün uygulamada görünmez.

## 4. Yayından önce
- `release/privacy.html` dosyasını `https://cudlabs.com/bagsmith/privacy` adresine koy. Uygulama bu adresi açıyor.
- Gizlilik anketi: **Veri toplanmıyor**.
- Bir kalıbı gerçekten yazdır, test karesini cetvelle ölç, bir çantayı dik. Ekran testi bunun yerini tutmaz.
- Almanca, Fransızca, İspanyolca, Japonca ve Korece dikiş terimlerini mümkünse o dili konuşan bir dikişçiye okut.
