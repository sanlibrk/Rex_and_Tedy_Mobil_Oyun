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

## Canlı reklam ve gelir doğrulaması

- Tek ücretsiz mağaza sürümü kullan. Oyuncudan ücret, satın alma veya hesap isteme. Çevrimdışı oyun ve tüm kayıtlar çalışmalı; reklam yalnızca doğal bölüm/koşu sonlarında ve hazırsa gösterilmeli.
- Kidoz, çocuklara yönelik bağlamsal reklam için adaydır; entegrasyon henüz etkin değil. Sağlayıcının kesin yayıncı koşullarını, desteklenen dağıtım bölgelerini ve ücret gerektirmeyen kurulumu doğrula. Sözleşmedeki ödeme eşiği veya gelir kesintisi, kurulum ücretiyle aynı şey değildir.
- Apple 1.3 kapsamında reklamların yaşa uygunluk için insan incelemesinden geçtiğini, kişiselleştirme ve cihazlar arası takip olmadığını doğrula. Reklamdan uygulama dışına çıkışın ebeveyn kontrolü arkasında kaldığını, reklamın reklam olarak işaretlendiğini ve kapatma kontrolünün görünür olduğunu kontrol et.
- İmzalı paketin gerçek ağ trafiğini ve içerdiği SDK beyanlarını incele; yalnızca sağlayıcının beyanına dayanma. Kullanıcı veya cihazı tanımlayan bilgi gönderilirse canlı reklamı açma. Yayın gizlilik metni ve App Store veri etiketlerini son pakete göre doldur.
- Testleri sağlayıcının test reklamlarıyla yap. Uçak modu, reklam bulunamaması, uygulamanın arka plana geçmesi ve reklam kapatma senaryolarında oyunun takılmadığını doğrula. Test trafiğiyle gerçek reklam geliri üretmeye çalışma.

Ek kaynaklar: [Apple 1.3](https://developer.apple.com/app-store/review/guidelines/#kids-category), [Kidoz reklam politikası](https://www.kidoz.net/privacy-policies), [yayıncı sözleşmesi](https://www.kidoz.net/publisher-agreement).
