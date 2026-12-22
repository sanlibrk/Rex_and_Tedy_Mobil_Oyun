# Rex & Teddy · Yayın ve içerik doğrulama dosyası

Bu belge, revizyonun gerçek yayımlanan ikili dosyayla tutarlı olmasını sağlar;
Apple'ın inceleme sonucu veya hukuki uygunluk garantisi değildir.

## Apple önceki incelemesi

Önceki iOS Build 1, App Review 5.6 (Developer Behavior) altında reddedildi.
İnceleme belirli bir ekranı veya işlevi kesin neden olarak göstermediğinden
tek bir teknik neden doğrulanmış sayılmaz. Kullanılmayan reklam ve ödül
bileşenleri, bağımlılıkları ve yolları kaldırıldı. Yeni revizyonda oynanış,
kontroller, hayat sistemi, kayıt, menüler, çevrimdışı koşu ve bütün hikâye
bölümleri mağaza için derlenen gerçek uygulamada erişilebilir olmalıdır.
Simulator çekimleri gerçek arayüzdür; örnek kayıtlar yalnız dış test
otomasyonunda scratch simulator veri dizinine eklenir. Ürün kodunda
incelemeye özel gizli bir menü veya yapay erişim yolu bulunmaz. İnceleme
notunda kullanıcıya sunulan tüm ana özellikler, kontrol noktaları, oyun
kumandası gereksinimi ve isteğe bağlı ses ayarları açıkça anlatılmalıdır.

## Gizlilik ve Türkiye

- Oyun ücretsiz, çevrimdışı ve reklamsız tasarlanmıştır. Hesap, sohbet,
  çevrimiçi sıralama, izleme, reklam tanımlayıcıları veya kişisel konum
  toplama eklenmez. İlerleme, kişisel rekor ve ses tercihleri cihazda tutulur.
- App Store gizlilik bildirimi yalnız derlenen paket, gerçek SDK bileşenleri
  ve veri davranışı denetlendikten sonra doldurulur. Uygulama paketi için
  `tools/verify-offline-app.py` bilinmeyen framework, reklam/ödül,
  izleme, veri toplama ve gizli test bileşeni işaretlerini kontrol eder.
  Bu denetim tek başına yasal uygunluk veya eksiksiz ağ analizi değildir.
- Türkiye 6698 sayılı KVKK, çocuklar dahil veri işleme kapsamı ve
  Apple gizlilik hükümleri değerlendirilir. Gerçek kullanıcı verisi
  veya imzalama bilgisi, herkese açık GitHub, mağaza görselleri veya
  akademik dosyalarda paylaşılmaz.
- Gizlilik metni ve uygulama içi açıklama gerçek sürümle tutarlı tutulur.

## Fikrî haklar

Rex ve Teddy'nin görselleri ve dünya dekorları mevcut özgün proje
varlıklarından gelir; platform ikonları bu varlıklardan türetildi.
Oynanış ve ses müziği proje içinde yazıldı; PCM sesleri programatik olarak
sentezleniyor. Üçüncü taraf oyunların görseli, müziği, kodu, marka adı,
bölüm tasarımı veya karakteri kopyalanmaz. Kullanılan bağımlılık ve
varlıkların lisansı yayımdan önce tek tek doğrulanmalıdır. Türkiye 5846
sayılı FSEK çerçevesindeki kullanım haklarıyla birlikte marka riski de
değerlendirilmelidir. Genel web araması tek başına marka tescili araştırması
veya dünya çapında marka kullanım hakkı garantisi değildir.

## Yaş derecelendirmesi

Genel aile/yetişkin kitlesine hitap etmesi, oyunun otomatik olarak 4+
olduğu anlamına gelmez. Apple App Store Connect yaş anketi son sürümün
gerçek içeriğine göre doldurulur: çizgi/fantastik şiddet, korku temasının
şiddeti/sıklığı, rekabet, satın alma, reklam, sohbet ve internet özellikleri.
Önceki mağaza kaydı 13+ olarak işaretlenmişti; yeni sürüm incelenmeden
bu değer düşürülmez. Üç kalp ve zamanlama zorluğu bir yaş kategorisi
seçmenin gerekçesi değildir. Reklam, kumar, grafik şiddet, kişisel veri
ve yanıltıcı satın alma mekanizmaları yoktur; nihai derecelendirme Apple
anketine ve bölgesel kurallara bağlıdır. Geniş kitle hedefi, yalnız
çocuklara ait mağaza kategorisine yanıltıcı giriş gerektirmez.

## Cihaz ve mağaza vitrini

iPhone/iPad dokunmatik, Apple Silicon Mac klavye/fare ve desteklenen
oyun kolu, Apple TV uyumlu oyun kolu (Siri Remote menüler için), Vision Pro
uyumlu iPad deneyiminde oyun kolu. Her platformun gerçek derlemesi ve
görsel/etkileşim doğrulaması ayrı kayıt edilir. Aynı ürünü desteklemek,
donanım veya kontrol doğrulaması yapılmadığında “çalışır” demek değildir.
Apple Watch bu uzun yatay platform oyunu için hedeflenmez.

Mağazada Türkçe, İngilizce, Almanca, Fransızca, Rusça, Arapça, İtalyanca
ve İspanyolca ürün metni ve özellik tanıtımı hedeflenir. Cihazlara özel
gerçek giriş, bölüm seçimi, ses ayarı, kontrol noktası, oyun, karakter,
zamanlama, ağırlık bulmacası, dünya muhafızı, sonsuz koşu ve uygun final
görselleri seçilir. Boş ve yinelenen görsel kullanılmaz; Apple'ın her
görüntü grubu için geçerli boyut/adet sınırı korunur.

## Kaynaklar (resmî)

- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Apple yaş dereceleri](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)
- [Apple App Store Connect görselleri](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/)
- [6698 sayılı Kişisel Verilerin Korunması Kanunu](https://www.mevzuat.gov.tr/MevzuatMetin/1.5.6698.htm)
- [5846 sayılı Fikir ve Sanat Eserleri Kanunu](https://www.mevzuat.gov.tr/anasayfa/MevzuatFihristDetayIframe?MevzuatNo=5846&MevzuatTertip=3&MevzuatTur=1)
- [TÜRKPATENT marka araştırması](https://www.turkpatent.gov.tr/arastirma-yap)

## Yayın kapısı

Yeni sürümün iPhone/iPad testleri, beş platformun gerçek kanıtları,
içerik/yaş ve telif kontrolü, iki telefona imzalı test paketi ve
Burak'ın gerçek cihaz kabulü ayrı aşamalardır. Burak ve Erva
oyunu denemeden App Review'a gönderilmez.
