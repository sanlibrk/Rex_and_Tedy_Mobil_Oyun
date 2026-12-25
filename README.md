<div align="center">
  <img src="assets/branding/app-icon.png" width="128" alt="Rex ve Teddy: Oyunun simgesi">
  <h1>Rex and Teddy 1: Kayıp Düğme</h1>
  <p><strong>Rayların izini sür. Düğmeleri topla. Teddy’yi eve getir.</strong></p>
  <p>iPhone ve iPad için iki modlu bir 2D platform oyunu</p>
  <p><strong>0.1.0 (5) · Apple incelemesine gönderildi · 25 Aralık 2026</strong></p>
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
| **Hikâye** | Üç dünyada 30 bölüm ve 96 amaçlı oda. Hareketli platformları geç, köprüleri onar, karakterlerin farklı yeteneklerini kullan, kurmalı bekçilerden kaç ve Teddy ile kayıp oyuncakları kurtar. |
| **Sonsuz Koşu** | Rex veya Teddy ile değişken, giderek zorlaşan parkurlarda engelleri aş, kristalleri ve serileri değerlendir; tarihli kişisel rekorunu geliştir. |

- **Düğmeler ve yıldızlar:** Topladığın düğmeler ve bitirme süren en fazla 3 yıldız kazandırır. Sonraki bölüm için en az 1 yıldız gerekir; en iyi sonucun bölüm seçiminde görünür.
- **Rex’in ateşi:** Sınırlı alevle sinyalleri çalıştırır, engelleri temizler ve kasaları kırar. Yol üzerindeki alev hücreleri yeniden cephane sağlar.
- **Çevrimdışı:** İki mod da internet bağlantısı ve hesap olmadan oynanır. İlerleme, yıldızlar ve rekorlar cihazda saklanır.

## Apple App Store · Build 5

25 Aralık 2026 itibarıyla **iPhone/iPad 0.1.0 (5)** Apple incelemesine gönderildi; henüz mağazada yayımlanmadı. Sekiz dilde güncel açıklama, iki iPhone boyutu ve iPad için 30 ekran görüntüsü yerleşimi, reklamsız/hesapsız çevrimdışı işlevler ve önceki inceleme geri bildirimi için ayrıntılı inceleme notu sağlandı. 174 ülke/bölge, ücretsiz dağıtım ve onay sonrası otomatik yayın seçili. [Build 5 ürün kaynağı](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/tree/a0b11cf9f74d9a11bb368df0e5af34bc9665835d) · [96 oda revizyonu ve önceki tarihsel yapı](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/blob/a0b11cf9f74d9a11bb368df0e5af34bc9665835d/docs/quality-rework-build4.md). Apple Silicon ve Vision Pro uyumlu iPad dağıtım seçeneği ayrı platform doğrulaması değildir.

## İlk sürüm · tarihsel kayıt (Build 1)

**0.1.0 (1)**, iPhone ve iPad için ücretsiz ve reklamsız olarak incelemeye gönderildi. Henüz App Store’da değil. Oyun yatay oynanır; paket iOS ve iPadOS **15.0** veya üstünü hedefler. Eski cihazlarda performans henüz fiziksel cihazla doğrulanmadı.

**Diller:** Türkçe, İngilizce, Almanca, Fransızca, İtalyanca, İspanyolca, Rusça ve Arapça.

## Geliştirme

Swift ile yazılan oyun kuralları, SpriteKit sahnelerinden ayrı tutulur. Çekirdek testleri hareketi, bölüm ilerlemesini, yıldız puanını ve Sonsuz Koşu kurallarını kapsar.

1. `RexAndTeddy.xcodeproj` dosyasını Xcode’da aç.
2. **RexAndTeddy** şemasını ve bir iPhone veya iPad simülatörünü seçip çalıştır.
3. Çekirdek testlerini depo kökünde `swift test` ile çalıştır.

[Oyun tasarımı](docs/game-design.md) · [Mimari](docs/architecture.md) · [Yayın ve test notları](docs/release-checklist.md) · [Gizlilik politikası](docs/privacy-policy.md) · [Destek](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/issues)

## English

**Rex and Teddy 1: The Lost Button** is a landscape 2D platformer for iPhone and iPad, developed by Burak Şanlı. Follow Teddy’s trail through a 30-level story campaign, then play as either character in Endless Run. Both modes work offline without an account. The original build was submitted on December 12, 2026. The current Build 5, with 30 chapters and 96 purpose-built rooms, was submitted for App Review on December 25, 2026; approval is pending.

## Teknik sunum · Build 5

[15 slaytlık PDF sunumu](docs/academic/Rex_Teddy_Teknik_Sunum.pdf) · [Kaynak ve test kanıtları](docs/academic/README.md)

Bu sunum 24 Aralık 2026 itibarıyla teslim edilen Build 5 test adayını belgeler. Ana daldaki ilk sürümün tarihsel bilgilerini değiştirmez. 25 Aralık 2026 tarihinde ürün sahibinin gönderim onayıyla aynı Build 5 ürün kaynağından dağıtım paketi oluşturuldu ve Apple incelemesine gönderildi. Fiziksel tüm cihazlarda kabul testi yapıldığı iddiası yoktur. App Store Connect durumu **Waiting for Review**; onaydan sonra otomatik yayın seçili.
