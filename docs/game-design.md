# Oyun tasarımı

Bu belge ilk ticari sürümün kapsamını tarif eder. Her iki modun ilk geliştirme sürümü depodadır. Bölüm derinliği, cihaz testleri, reklam entegrasyonu ve mağaza yayını ayrı iş kalemleridir.

## Hikâye Modu

Kurmalı istasyon bekçisi kontrolden çıkıp oyuncak treni çalıştırır. Teddy trenden kurtulur ama istasyonun sinyal kulübesinde mahsur kalır. Teddy geride bilerek bıraktığı düğmeyle Rex’e yol gösterir, içeriden bir geçidi açar. Rex son sinyal düzeneklerini çalıştırıp Teddy’yi kurtarır. Oyun, her biri on bölümden oluşan üç dünyaya ayrılır.

1. **Oyuncak Odası:** Hareket, zıplama ve eşya kullanma. Raylar, sandıklar ve eksik köprü parçalarıyla oyuncuya temel kuralları öğretir.
2. **Yastık Ormanı:** Hareketli platformlar, farklı yükseklikler ve rota seçimi. Basit ana yolun yanında daha çevik oyunculara isteğe bağlı kestirmeler sunar.
3. **Gece İstasyonu:** Ray düzenekleri, zamanlama ve trenin peşinden koşu. Bölüm finalinde Rex ve Teddy’nin hikâyesi sonuca ulaşır.

315 odada ilerleme, bölüm içi kontrol noktalarıyla kesilmeden devam eder. Eklenen rotalar daha uzun sıçrama dizileri, ileri ve geri platform kullanımı, birkaç hareketli geçiş, sıralı kollar ve yakınlaşan kurmalı oyuncak kovalamacaları içerir. Ölçülen otomatik rota süresi, gerçek oyuncu süresi olarak sunulmaz.

### Düğmeler, yıldızlar ve Rex’in yetenekleri

- Her bölümde toplanan düğmeler ve aktif oyun süresi ölçülür. Bitirişte yaklaşık üçte bir düğme bir yıldız verir. İki yıldız için yaklaşık üçte iki ve süre hedefi; üç yıldız için tüm düğmeler ve daha sıkı süre hedefi gerekir. Bir yıldız almadan sonraki bölüm açılmaz.
- Düğmeler bir oda içinde yalnız bir kez sayılır; kaçırılan odanın yeniden denemesi ücretsizdir. Duraklatma süreye eklenmez. En iyi yıldızlar cihazda kalır ve bölüm ekranında görülür.
- Rex ateşiyle fener yakabilir ve kasaları kırabilir. Üstten düşmek de kasayı kırar. Çıkan güç yakından alınır: ek hava sıçraması 8 saniye, kurmalı oyuncaktan gelen bir darbeyi engelleyen kalkan 11 saniye kullanılabilir. İkisi de tek kullanımlıdır. Kalkan uçurum düşüşünü engellemez.

## Sonsuz Koşu

Hikâyeden bağımsız açılır. Oyuncu **Rex** veya **Teddy** ile koşar, engelleri aşar ve kendi rekorunu geçmeye çalışır. İlk sürümde iki karakterin hareket ve çarpışma kuralları aynıdır. Her rotada geçilebilir engel aralıkları korunur, tempo kademeli artar ve bir üst sınırda kalır. Puanın ana kaynağı ileri mesafedir; güvenli risk alan bonuslar ayrıca eklenebilir.

İlk hedef cihazda kayıtlı kişisel rekorlar ve hızlı ücretsiz tekrar denemedir. Hesap veya çevrimiçi liderlik tablosu gerekmez.

## Ürün hedefleri

- Çocukların kolay okuyacağı sade arayüz, yetişkinler için isteğe bağlı zor rotalar.
- iPhone 8 ve eski iPad’lerde gerçek cihaz doğrulaması, sekiz dil ve Arapça sağdan sola metin.
- Ücretsiz App Store yayını. Tek ücretsiz uygulama. Uygun reklam varsa yalnız doğal aralarda gösterilir; ağ yoksa veya reklam yüklenmemişse oyun kesintisiz devam eder. Prototip canlı reklam içermez.
