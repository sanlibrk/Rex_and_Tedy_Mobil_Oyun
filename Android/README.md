# Rex and Teddy — Android Build 5 uyarlaması

Bu dal **iPhone/iPad Build 5** ürün kodu olan
[`a0b11cf9f74d9a11bb368df0e5af34bc9665835d`](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/commit/a0b11cf9f74d9a11bb368df0e5af34bc9665835d)
üzerinden ayrılmıştır. Apple kaynakları, Xcode projesi, oyun varlıkları ve Swift oyun motoru değiştirilmemiştir.

## Mimari

- `Sources/RexGameCore`: özgün bölüm haritaları, 30 bölüm / 96 oda, hareket, çarpışma, üç kalp, geçici ve kazanılan yetenekler, alev/sandık, sonsuz koşu ve rekor tarihinin **tek** yetkili Swift motoru.
- `Android/native/Bridge.swift`: JNI için durum/kontrol köprüsü ve Apple sunucu katmanındaki oyun oturumu, kontrol noktaları, oda nesneleri ve kayıt akışının Android karşılığı.
- `Android/app`: Java/Android Canvas, çoklu dokunmatik, fiziksel klavye ve oyun kumandası, yerel Android menü düğmeleri. SpriteKit/UIKit çizim katmanı platforma özgüdür; Android görsel sunumu Canvas ile uyarlanmıştır ve piksel düzeyinde Apple ile aynı olduğu iddia edilmez.
- `scripts/prepare_assets.py`: mevcut 8 dil, mevcut karakter kareleri, arka planlar ve uygulama ikonunu doğrudan Apple kaynaklarından alır.
- `scripts/extract_audio.py`: özgün oyundaki mevcut müzik/efekt uygulamasını değiştirmeden kullanır.

Hesap, internet, reklam, üçüncü taraf izleme veya depolama izni yoktur. Kayıtlar cihazın uygulamaya özel veri alanındadır.

## Windows üzerinde gerçek Android emülatörü

[Actions > Android Build 5 port](https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun/actions/workflows/android-build5.yml)
iş akışının **başarılı** çalışmasından `RexAndTeddy-Android-0.1.0-5` eserini indir ve ZIP'i aç.
Android Studio Device Manager ile Android sanal cihazını başlat. PowerShell:

```powershell
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb devices
& $adb install -r "$HOME\Downloads\app-debug.apk"
& $adb shell am start -n com.sanlibrk.rexandteddy/.MainActivity
```

APK indirilen konuma göre dosya yolunu düzelt. Debug imzalı APK yalnızca yerel deneme içindir. Google Play yüklemesi yapılmamıştır. Mevcut Apple mağaza sürümleri etkilenmez.

## Kaynaktan derleme

Linux/WSL üzerinde Swift 6.4.4, [eşleşen Android Swift SDK](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html), NDK r30, Java 17, Gradle 8.11.1, Android SDK36 ve Python3 gerekir:

```sh
git clone --depth 1 --branch android/build5-port https://github.com/sanlibrk/Rex_and_Tedy_Mobil_Oyun.git
cd Rex_and_Tedy_Mobil_Oyun
swift test
export ANDROID_NDK_HOME=/path/to/android-ndk-r30
Android/scripts/build_native.sh x86_64 arm64-v8a
cd Android
gradle :app:assembleDebug
```

Android APK'de Swift JNI kütüphanesi zorunludur; motorun çalışmadığı bir sahte/basit önizleme yolu yoktur.
İş akışı önce orijinal motor testlerini, ardından gerçek Android emülatöründe JNI giriş/oda/can/rekor kontrollerini ve ana ekran açılışını denetler.
Android cihaz onayı, bütün bölüm rotalarının manuel oynanması, ekran ölçüleri ve ses kontrolü ayrıca gereklidir.

## Google Play için sonraki adım (yayın yapılmadı)

- Yeni uygulama için [Android 16 / API 36 hedefi](https://support.google.com/googleplay/android-developer/answer/11926878) ve arm64-v8a derlemesi hazırlanır; x86_64 aynı APK içerisinde Windows emülatörüne yönelik tutulur.
- [16 KB sayfa boyutu](https://developer.android.com/guide/practices/page-sizes) uyumu için NDK r30, link aşamasında 16 KB hizalama ve her yerel kütüphane üzerinde ELF LOAD kontrolü, APK zipalign denetimi uygulanır.
- `gradle :app:bundleRelease` kimlik bilgisi içermeyen **imzasız** AAB hazırlık paketini üretir. Apple sürümünden bağımsızdır; Play Console hesabına gönderilmez.
- Gerçek ARM Android cihazında ve 16 KB çalışma ortamında davranış testleri, varsayılan sistem dili, aile/yaş değerlendirmesi, gizlilik ve veri güvenliği beyanı, yayın imzası ve mağaza incelemesi daha sonra ayrıca tamamlanır. Yalnız ELF hizalaması çalıştırma testi yerine geçmez.

## Akıcılık ve kaynak kullanımı

Doğrudan 60 Hz Swift simülasyonu; Android Canvas yalnızca çizim yapar. Bölüm haritası ve yıldız kuralı tek sefer hazırlanır, sürekli yeniden üretilmez; HUD yazıları yalnızca değiştiğinde Android görünümüne uygulanır. Çizim sırasında statik yazı tipi ve dikdörtgen nesnesi tekrar kullanılır. Test akışında gerçek Android `gfxinfo` kare zamanlaması kaydedilir. Emülatör sonuçları gerçek cihaz performansının garantisi değildir.

Performans düzenlemesi: 60 Hz sabit adım fiziği ayrı bir Android iş parçacığında çalışır; JNI her adımda JSON üretmez. Görüntüleme yetişebildiğinde durum alınır, aradaki olaylar ve gerçek ateş izi saklanır. Oyun sahnesi fiziksel ekrana oranı korunan en fazla 1280 piksel uzun kenarlı bağımsız SurfaceView tamponunda çizilir; Android kontrol ve menülerinin çözünürlüğü/sınırları değiştirilmez. Ölçümde JNI fizik adımı, anlık görüntü oluşturma/çözme ve gerçek dünya yüzeyine gönderilen karelerin süresi ayrı kaydedilir; `gfxinfo` yalnız Android ana pencere/overlay performansını gösterir. Gönderilen yüzey kareleri fiziksel cihazdaki gerçek ekran yenileme hızıyla aynı kabul edilmez.

Sonsuz koşu rekoru her gerçek artışta özgün motor tarafından güncellenir; skor ve tarih birlikte tutulur, eşit/düşük skor tarihi değiştirmez. İlk rekor, ölüm/sonuç, kontrol noktası ve uygulamanın arka plana geçmesi kalıcı atomik dosya yazımının tamamlanmasını bekler. Diğer canlı artışlar her fizik callback'inde birleştirilerek sıralı arka plan yazıcısına hemen verilir; yeni skor eski kayıt tarafından ezilemez. Ani güç kaybı veya işlem zorla sonlandırılması henüz tamamlanmamış **canlı** yazımı kesebilir; ölüm ekranı gösterilmeden önce yazım tamamlanır. Android testinde ölüm ekranından menüye dönmeden işlem zorla sonlandırılarak rekorun geri geldiği doğrulanır.
