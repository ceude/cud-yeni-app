# Bagsmith: GitHub → TestFlight

Kod `main` dalında, şema paylaşımlı, paket bağımlılığı yok. Sıra şu:

## 1. App Store Connect'te uygulamayı aç
1. Uygulamalar → **+** → Yeni Uygulama
2. Ad: `Bagsmith: Bag Sewing Patterns`, dil: İngilizce (ABD), paket kimliği: `com.ceude.bagsmith`, SKU: `bagsmith`
   - Paket kimliği listede yoksa: developer.apple.com → Identifiers → **+** → App IDs → `com.ceude.bagsmith` (In-App Purchase zaten açık gelir).

## 2. Yükleme: GitHub Actions (Mac gerekmez)
1. App Store Connect → Users and Access → Integrations → App Store Connect API → Team Keys → **+**. Rol: **Admin** (dağıtım imzası için gerekli). `.p8` dosyası bir kez indirilebilir.
2. GitHub → repo → Settings → Secrets and variables → Actions → New repository secret:
   - `ASC_KEY_ID`: Key ID
   - `ASC_ISSUER_ID`: Issuer ID
   - `ASC_KEY_P8`: `.p8` dosyasının tüm içeriği
3. Actions → **TestFlight** → Run workflow. Derleme numarası kendiliğinden artar.

Mac varsa Xcode Cloud da kullanılabilir: Xcode → Product → Xcode Cloud → Create Workflow. İlk kurulum yalnızca Xcode'dan açılıyor.

## 3. Uygulama içi satın alma
App Store Connect → Bagsmith → In-App Purchases → **+**
- Tür: **Non-Consumable**, ürün kimliği: `com.ceude.bagsmith.full` (birebir aynı olmalı)
- Fiyat: 12,99 €, Family Sharing: kapalı (açılırsa bir daha kapatılamaz)
- Görünen ad / açıklama: `release/STORE.md` içinde
- Ücretli Uygulamalar Sözleşmesi, banka ve vergi bilgileri aktif olmalı; yoksa ürün uygulamada görünmez.

## 4. Yayından önce
- `release/privacy.html` dosyasını `https://cudlabs.com/bagsmith/privacy` adresine koy. Uygulama bu adresi açıyor.
- Gizlilik anketi: **Veri toplanmıyor**.
- Bir kalıbı gerçekten yazdır, test karesini cetvelle ölç, bir çantayı dik. Ekran testi bunun yerini tutmaz.
- Almanca, Fransızca, İspanyolca, Japonca ve Korece dikiş terimlerini mümkünse o dili konuşan bir dikişçiye okut.
