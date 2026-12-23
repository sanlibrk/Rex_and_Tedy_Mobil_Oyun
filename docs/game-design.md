# Oyun tasarımı

Bu belge ücretsiz ve reklamsız 0.1.0 (4) geliştirme adayının tasarımını tarif eder. Release ve cihaz testlerinin durumu ayrı doğrulanır.

## Hikâye Modu

Ay Düğmesi kırılır ve karanlıkta oyuncak treni durur. İlk bölümde Rex Teddy ile kavuşur; birlikte ışık parçalarını bulur, ray ve geçitleri onarırlar. Ormanda ve son istasyon kapısında Teddy yeniden ayrılır; Rex onu ve mahsur yolcuları kurtarır. Oyun, her biri on bölümden oluşan üç dünyaya ayrılır.

1. **Oyuncak Odası:** Hareket, zıplama ve eşya kullanma. Raylar, sandıklar ve eksik köprü parçalarıyla oyuncuya temel kuralları öğretir.
2. **Yastık Ormanı:** Hareketli platformlar, farklı yükseklikler ve rota seçimi. Basit ana yolun yanında daha çevik oyunculara isteğe bağlı kestirmeler sunar.
3. **Gece İstasyonu:** Ray düzenekleri, zamanlama ve trenin peşinden koşu. Bölüm finalinde Rex ve Teddy’nin hikâyesi sonuca ulaşır.

96 odada, bölüm başına 3–4 farklı mekanik kullanılır. Oyuncunun köprüyü onarması arızalı servis trenini uyandırır; tren, oyuncunun köprüsünden ayrı, kesintisiz alt servis rayında ilerler ve gerçek tehlike sınırı görünür bir itme dalgasıyla işaretlenir. Başlangıç ve çıkış işaretleri gerçek motor konumuyla eşleşir. İlk iki can kaybında son oda kontrol noktasından devam edilir; üçüncü kayıpta ancak yeniden başlamayı seçince bölüm baştan üç canla başlar. Kayıp nedeni, kalan can ve dönülecek nokta açıklanır. Bölüm içi tamamlanan oda sonuçları geçiş animasyonundan önce, son başarı ise kutlamadan önce saklanır. Teddy'nin yüksek sıçraması, Rex'in ağırlık itişi ve alev sinyalleri, zamanlı koridorlar, hareketli geçişler, zıplama rotaları, kovalamacalar ve üç muhafız farklı kararlar gerektirir. Ölçülen otomatik rota süresi, gerçek oyuncu süresi olarak sunulmaz.

### Düğmeler, yıldızlar ve karakter yetenekleri

- Her bölümde toplanan düğmeler ve aktif oyun süresi ölçülür. Bitirişte yaklaşık üçte bir düğme bir yıldız verir. İki yıldız için yaklaşık üçte iki ve süre hedefi; üç yıldız için tüm düğmeler ve daha sıkı süre hedefi gerekir. Bir yıldız almadan sonraki bölüm açılmaz.
- Düğmeler bir oda içinde yalnız bir kez sayılır; üç farklı parça geçici yetenek kazandırır; kaçırılan odanın yeniden denemesi ücretsizdir. Duraklatma süreye eklenmez. En iyi yıldızlar cihazda kalır ve bölüm ekranında görülür.
- Rex en fazla dört köz taşır, odaya bir közle başlar; ateş, ıskalasa bile bir köz harcar. Yer hücreleri ve kimi kasalar köz kazandırır; zorunlu alev düzeneği boş mühimmatla ulaşılırsa işaretli levhada bekleyerek tek atış geri alınabilir. İki farklı kurmalı oyuncak türü ateşle veya üstlerine inerek etkisiz hâle getirilir; yandan çarpışma can kaybettirir, sıçrayarak etkisiz hâle getirme bir köz kazandırır. Rex ağır sandıkları eşleşen plakalara iter; Teddy yüksek mekanizmalara ulaşır. Üstten düşmek de kasayı kırar. Çıkan güç yakından alınır: ek hava sıçraması 8 saniye, kurmalı oyuncaktan gelen bir darbeyi engelleyen kalkan 11 saniye kullanılabilir. İkisi de tek kullanımlıdır. Kalkan uçurum düşüşünü engellemez.

### Ustalık ödülleri

| Özel yetenek | Kazanma koşulu | Etki |
| --- | --- | --- |
| Ay Sıçrayışı | Oyuncak Odası 3, en az 2 yıldız | Teddy'nin bölüm başına bir yedek hava sıçraması |
| Köz Kalkanı | Oyuncak Muhafızı, en az 2 yıldız | Rex'in bölüm başına bir darbeye karşı yedek koruması; uçurum düşüşünü engellemez |
| Ay Pusulası | Orman Muhafızı, 3 yıldız | İsteğe bağlı parçaların daha uzaktan alınması |

Bir yıldızla hikâyeye devam edilebilir; ustalık ödülü istenirse aynı bölüm tekrar oynanarak kazanılır. Kullanılmış yedek haklar kontrol noktası ve yeniden açılışlarda geri dolmaz. Yeni bölüm veya tam bölüm yeniden başlatıldığında yenilenir.

## Sonsuz Koşu

Hikâyeden bağımsız açılır. Oyuncu **Rex** veya **Teddy** ile koşar, engelleri aşar ve kendi rekorunu geçmeye çalışır. Rex yerde hızla atılır ve mavi kapıları aşar; Teddy havada süzülerek alternatif rota kullanır. Tohumlu 12 engel dizilimi ve 5 engel çeşidi, üç dünya boyunca kademeli zorluk sunar. Üç can vardır; sekiz kristal enerji eksik canı tamamlar veya kalkan kazandırır. Temiz geçişler seri ve çarpanı artırır; hasar seriyi kırar. Mesafe, kristal ve geçiş skorları birlikte kullanılır. Eski rekorlar korunur ama yeni puan ölçeğine karıştırılmaz.

İlk hedef cihazda kayıtlı kişisel rekorlar ve hızlı ücretsiz tekrar denemedir. Hesap veya çevrimiçi liderlik tablosu gerekmez.

## Ürün hedefleri

- Çocukların kolay okuyacağı sade arayüz, yetişkinler için isteğe bağlı zor rotalar.
- iPhone 8 ve eski iPad’lerde gerçek cihaz doğrulaması, sekiz dil ve Arapça sağdan sola metin.
- İlk sürüm ücretsiz ve reklamsızdır. İki mod da çevrimdışı oynanır ve ücretsiz tekrar denemeyi destekler.
