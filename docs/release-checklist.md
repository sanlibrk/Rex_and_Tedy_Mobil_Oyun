# App Store yayın öncesi kontrol

## Çevrimdışı çalışma

- Temiz kurulumdan sonra uçak modunda her iki oyun modu açılmalı. Hesap, veri tabanı, uzaktan yapılandırma ve internet bağlantısı istenmemeli.
- Bölüm ilerlemesi ve en yüksek puanlar uygulamaya ait yerel depolamada kalmalı. Kapatıp açınca korunmalı. Uygulama dışına bir kayıt kopyası veya kullanıcı kimliği gönderilmemeli.
- Analitik, takip, hesap, gereksiz cihaz izinleri ve uygulama tarafından yönetilen bulut eşitlemesi bulunmamalı. Prototipte etkin reklam SDK’sı yok. Yayımlanacak uygulamada sağlayıcı eklenirse çevrimdışı akış, zaman aşımı, yaşa uygunluk ve gerçek ağ trafiği yeniden doğrulanmalı.

## Apple incelemesi

- Gönderilecek arşivde `PrivacyInfo.xcprivacy` dosyasını ve kullanılan API gerekçelerini doğrula. Yerel ayarlar için yalnız uygulamanın kendi UserDefaults alanı kullanılıyorsa gerekçe `CA92.1` olarak belgelenir.
- Uygulama içindeki erişilebilir gizlilik metni ile App Store Connect’teki herkese açık gizlilik bağlantısı arasında çelişki kalmamalı. App Store veri toplama yanıtlarını **yalnızca son imzalı paket** üzerinden ver.
- Çocuk kategorisi ve yaş derecelendirmesini gerçek içerikle uyumlu seç. Çocuklara yönelik gizlilik kuralları kontrol edilmeden canlı reklam veya üçüncü taraf veri toplama devreye alınmaz.
- iPhone 8 ve eski iPad’de gerçek cihaz testleri (çevrimdışı açılış, performans, ses, dokunmatik kontroller, devam, yüksek skor, sekiz dil) tamamlanmadan uyumluluk iddiasında bulunma.

Kaynaklar: [App Store İnceleme Kuralları](https://developer.apple.com/app-store/review/guidelines/), [App Store gizlilik bilgileri](https://developer.apple.com/app-store/app-privacy-details/), [gizlilik beyanı ve API gerekçeleri](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons).
