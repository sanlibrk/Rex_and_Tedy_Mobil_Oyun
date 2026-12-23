<div align="center">
  <img src="assets/branding/app-icon.png" width="128" alt="Rex ve Teddy: Oyunun simgesi">
  <h1>Rex and Teddy 1: Kayıp Düğme</h1>
  <p><strong>Ay Düğmesi’nin parçalarını bul. İki kahramanı kullan. Oyuncakları eve ulaştır.</strong></p>
  <p>iPhone, iPad ve diğer uyumlu Apple platformları hedefli iki modlu 2D platform oyunu</p>
  <p><strong>0.1.0 (4) · Geliştirme adayı · Henüz yayımlanmadı</strong></p>
  <p><a href="#oynanış">Oynanış</a> · <a href="#geliştirme">Geliştirme</a> · <a href="#english">English</a></p>
</div>

## Oynanış

Ay Düğmesi kırıldığında gece treni karanlığa gömülür. Rex ilk bölümde Teddy’yi bulur; birlikte ışık parçalarını toplayarak mahsur kalan oyuncakları eve ulaştırmak için üç dünyayı geçerler. Teddy'nin ayrıldığı orman kovalamacası ve son istasyon görevinde Rex onu yeniden kurtarır.

| Mod | Nasıl oynanır? |
| --- | --- |
| **Hikâye** | Üç dünyada 30 bölüm ve 96 bağlantılı oda. Teddy’nin yüksek sıçraması, Rex’in ateşi ve ağırlık itmesi; zamanlı geçitler, hareketli platformlar, kovalamacalar ve muhafız finalleri. |
| **Sonsuz Koşu** | Rex ile atıl, Teddy ile havada süzül. Değişken engel dizileri, üç can, kristal enerjisi, seri çarpanı ve değişen üç dünya ile kişisel skorunu geliştir. |

- **Düğmeler ve yıldızlar:** Topladığın düğmeler ve bitirme süren en fazla 3 yıldız kazandırır. Sonraki bölüm için en az 1 yıldız gerekir; en iyi sonucun bölüm seçiminde görünür.
- **İki kahraman:** Teddy yüksek mekanizmalara ulaşır; Rex sınırlı ateş topları atar, alev işaretlerini yakar ve ağır sandıkları iter. Kurmalı oyuncakları ateşle veya ikisi de üstlerinden zıplayarak etkisiz bırakabilir. Her odada üç farklı parça geçici güç sağlar.
- **Ustalık ödülleri:** Özel bölüm sınavlarında 2–3 yıldız kazanarak Ay Sıçrayışı, Köz Kalkanı ve Ay Pusulası açılır.
- **Can ve kontrol noktası:** İlk iki kayıpta son kontrol noktasına dön, üçüncüde bölümü üç canla yeniden başlat. Kaybın nedeni ve ilerleme açıkça gösterilir; gerçek varışta kayıt kutlamadan önce saklanır.
- **Çevrimdışı:** İki mod da internet bağlantısı ve hesap olmadan oynanır. İlerleme, yıldızlar ve rekorlar cihazda saklanır.

## İlk sürüm

**0.1.0 (1)**, 12 Aralık’ta incelemeye gönderildi ve reddedildi. Build 3 test geri bildiriminden sonra Build 4 geliştirme adayı hazırlandı; yeni fiziksel cihaz onayı ve mağaza gönderimi bekleniyor. Oyun yatay oynanır; paket iOS ve iPadOS **15.0** veya üstünü hedefler. Eski cihazlarda performans henüz fiziksel cihazla doğrulanmadı.

**Diller:** Türkçe, İngilizce, Almanca, Fransızca, İtalyanca, İspanyolca, Rusça ve Arapça.

## Geliştirme

Swift ile yazılan oyun kuralları, SpriteKit sahnelerinden ayrı tutulur. Çekirdek testleri hareketi, bölüm ilerlemesini, yıldız puanını ve Sonsuz Koşu kurallarını kapsar.

1. `RexAndTeddy.xcodeproj` dosyasını Xcode’da aç.
2. **RexAndTeddy** şemasını ve bir iPhone veya iPad simülatörünü seçip çalıştır.
3. Çekirdek testlerini depo kökünde `swift test` ile çalıştır.

[Build 4 revizyonu ve doğrulama planı](docs/quality-rework-build4.md) · [Oyun tasarımı](docs/game-design.md) · [Mimari](docs/architecture.md) · [Yayın ve test notları](docs/release-checklist.md) · [Gizlilik politikası](docs/privacy-policy.md) · [Destek](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/issues)

## English

**Rex and Teddy 1: The Lost Button** is a landscape 2D platformer for iPhone and iPad, developed by Burak Şanlı. Find Teddy, then restore the Moon Button together through a 30-chapter story campaign with complementary character abilities. Play as either character in Endless Run. Both modes work offline without an account. The free, ad-free first build was submitted on December 12, 2026 and rejected. Build 4 is a development candidate; native checks and two-phone acceptance are pending.
