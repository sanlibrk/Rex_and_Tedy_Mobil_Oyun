# iOS / iPadOS yayın notları

## 0.1.0 (1) · 12 Aralık 2026

- İlk sürüm Apple incelemesine gönderildi. Mağaza yayını Apple onayına bağlıdır.
- Sürüm ücretsiz ve reklamsızdır; iki oyun modu da internet ve hesap olmadan çalışır.
- iPhone ve iPad için hedeflenen alt işletim sistemi sürümü 15.0’dır. Eski fiziksel cihazlarda performans henüz doğrulanmadı.
- İmzalı paket doğrulandı; sekiz dilin mağaza bilgileri, iPhone ve iPad ekran görüntüleri ve uygulama simgesi incelemeye hazırlanan kayıtta yer alır.
- Kişisel veri toplanmaz ve takip yapılmaz. İlerleme, yüksek skorlar ve ses tercihi yerel olarak saklanır. [Gizlilik politikası](privacy-policy.md).

## Sonraki sürümler için doğrulama

- `swift test` ile oyun kurallarını, Xcode simülatöründe iki modun açılışını ve dokunmatik kontrolleri doğrula.
- Fiziksel iPhone ve iPad’de çevrimdışı açılışı, uzun oturumu, kayıttan devamı, ses ayarını ve bölüm bitirişlerini dene. Arapça arayüzün sağdan sola akışını kontrol et.
- Son imzalı paketin gizlilik bildirimini ve App Store veri etiketlerini birlikte kontrol et. Veri kullanımı değişirse gizlilik açıklamalarını yayımdan önce güncelle.
- İlk sürümde reklam SDK’sı yok. İleride reklam eklenirse yaşa uygunluk, gizlilik, çevrimdışı akış ve reklam yüklenemediğinde oyunun devam etmesi yeni sürümde ayrıca doğrulanır.

Apple kaynakları: [App Store İnceleme Kuralları](https://developer.apple.com/app-store/review/guidelines/) · [Gizlilik bilgileri](https://developer.apple.com/app-store/app-privacy-details/).
