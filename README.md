<div align="center">
  <img src="assets/branding/app-icon.png" width="128" alt="Rex ve Teddy: Oyunun simgesi">
  <h1>Rex and Teddy 1: Kayıp Düğme</h1>
  <p><strong>Rayların izini sür. Düğmeleri topla. Teddy’yi eve getir.</strong></p>
  <p>iPhone ve iPad için iki modlu bir 2D platform oyunu</p>
  <p><strong>0.1.0 · Apple incelemesine gönderildi · 12 Aralık 2026</strong></p>
  <p><a href="#oynanış">Oynanış</a> · <a href="#geliştirme">Geliştirme</a> · <a href="#english">English</a></p>
</div>

## Android · Build 5

**Güncel Android test adayı:** [Android kaynak kodu ve Windows emülatör kurulum komutları](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/tree/android/build5-port/Android) · [Test APK’sı](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/actions/runs/51750269731/artifacts/17834993039) · [Doğrulama sonuçları](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/actions/runs/51750269731).

Android sürümü, iPhone/iPad'de denenmek üzere hazırlanan Build 5'in özgün Swift oyun motorunu JNI üzerinden kullanır: 30 bölüm / 96 oda, Rex ve Teddy yetenekleri, üç kalpli kontrol noktaları, hikâye ve Sonsuz Koşu modları, tarihli karakter rekorları, mevcut görseller, sesler ve sekiz dil. Android çizimi ve kontrolleri platforma uygun uyarlanmıştır; alttaki ilk sürüm bilgileri tarihsel kayıttır.

25 Aralık 2026: 85 Swift motor testi, Android API 36 emülatöründe 26 yerel motor kontrolü ve gerçek arayüz senaryoları geçti. ARM64/x86-64 APK ve imzasız AAB derlendi, 16 KB ikili hizalama denetimleri geçti. [AAB hazırlık paketi](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/actions/runs/51750269731/artifacts/17834704338) yayın imzalı değildir ve Google Play'e yüklenmemiştir. Fiziksel cihaz ve 16 KB çalışma ortamı doğrulaması, bütün bölüm rotalarının manuel kabulü ve Apple ile piksel düzeyinde görsel eşdeğerlik ayrı kontrollerdir. Ayrı oyun motoru iş parçacığı, yüzey çizimi ve kayıt optimizasyonuyla yazılımsal grafik işleyen emülatörde arayüz kare gecikmesi %98,37’den %23,40’a düştü; Sonsuz Koşu yerel işlem medyanı 4,45–5,08 ms’den 0,01–0,02 ms’ye indi. Dünya çiziminin emülatör aktarım hızı hikâyede yaklaşık 16–20 Hz, sonsuz modda 11,4 Hz; fiziksel cihaz FPS’si ölçülmedi. Bu, işlevsel ve optimize edilmiş test adayıdır, gerçek cihaz akıcılığı garanti değildir. Apple sürümüne dokunulmadı.

## Oynanış

Gece kontrolden çıkan bir oyuncak tren Teddy’yi tünele götürür. Rex, Teddy’nin bilerek bıraktığı düğmeleri takip eder. Kurtarma yolu oyuncak odasından yastık ormanına, oradan da gece istasyonuna uzanır.

| Mod | Nasıl oynanır? |
| --- | --- |
| **Hikâye** | Üç dünyada 30 bölüm ve 315 bağlantılı oda. Hareketli platformları geç, köprüleri onar, kurmalı bekçiden kaç ve sinyal kulübesinde Teddy’ye ulaş. |
| **Sonsuz Koşu** | Rex veya Teddy ile giderek hızlanan parkurda engelleri aş, bonusları topla ve cihazında kayıtlı en iyi skorunu geç. |

- **Düğmeler ve yıldızlar:** Topladığın düğmeler ve bitirme süren en fazla 3 yıldız kazandırır. Sonraki bölüm için en az 1 yıldız gerekir; en iyi sonucun bölüm seçiminde görünür.
- **Rex’in ateşi:** Fenerleri yakar, engelleri temizler ve kasaları kırar. Kasalardan kısa süreli kalkan ya da ek hava sıçraması çıkabilir.
- **Çevrimdışı:** İki mod da internet bağlantısı ve hesap olmadan oynanır. İlerleme, yıldızlar ve rekorlar cihazda saklanır.

## İlk sürüm

**0.1.0 (1)**, iPhone ve iPad için ücretsiz ve reklamsız olarak incelemeye gönderildi. Henüz App Store’da değil. Oyun yatay oynanır; paket iOS ve iPadOS **15.0** veya üstünü hedefler. Eski cihazlarda performans henüz fiziksel cihazla doğrulanmadı.

**Diller:** Türkçe, İngilizce, Almanca, Fransızca, İtalyanca, İspanyolca, Rusça ve Arapça.

## Geliştirme

Swift ile yazılan oyun kuralları, SpriteKit sahnelerinden ayrı tutulur. Çekirdek testleri hareketi, bölüm ilerlemesini, yıldız puanını ve Sonsuz Koşu kurallarını kapsar.

1. `RexAndTeddy.xcodeproj` dosyasını Xcode’da aç.
2. **RexAndTeddy** şemasını ve bir iPhone veya iPad simülatörünü seçip çalıştır.
3. Çekirdek testlerini depo kökünde `swift test` ile çalıştır.

[Oyun tasarımı](docs/game-design.md) · [Mimari](docs/architecture.md) · [Yayın ve test notları](docs/release-checklist.md) · [Gizlilik politikası](docs/privacy-policy.md) · [Destek](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/issues)

## English

**Rex and Teddy 1: The Lost Button** is a landscape 2D platformer for iPhone and iPad, developed by Burak Şanlı. Follow Teddy’s trail through a 30-level story campaign, then play as either character in Endless Run. Both modes work offline without an account. The free, ad-free first build was submitted to App Review on December 12, 2026.

## Teknik sunum · Build 5

[15 slaytlık PDF sunumu](docs/academic/Rex_Teddy_Teknik_Sunum.pdf) · [Kaynak ve test kanıtları](docs/academic/README.md)

Bu sunum 24 Aralık 2026 itibarıyla teslim edilen Build 5 test adayını belgeler. Ana daldaki ilk sürümün tarihsel bilgilerini değiştirmez. Fiziksel kullanıcı kabulü bekleniyor; aday Apple incelemesine gönderilmedi.
