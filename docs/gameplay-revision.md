# Rex & Teddy — oynanış revizyonu

Hedef: sevimli dünyayı koruyan, ancak yetişkinlere de karar, keşif ve ustalık
sunan ücret ve reklam içermeyen 2B platform macerası. Bu dal geliştirme dalıdır;
mağazaya gönderilmiş bir sürüm değildir.

## Hikâye ve dünya ilerlemesi

Kayıp düğme yalnızca koleksiyon öğesi değil; oyuncağın iki kahramanı aynı
anıya bağlayan mekanizması. Gece odanın düzeni değişince Rex ve Teddy farklı
yollara ayrılır. Üç dünyada bu bağın parçalarını bulup son istasyonda kavuşurlar.
Ekip geçidi, ayrıyken birbirlerinin ay ışığı yankısını kullanabilmelerini
gösterir; gerçek kavuşma finalde kalır.

| Dünya | İlk 3 bölüm | Orta 4 bölüm | Son 3 bölüm |
|---|---|---|---|
| Oyuncak Odası | Hareket ve karaktere özel kumanda | Hareketli mekanizmalar, gizli yollar ve çevre bulmacaları | Kombine beceriler, takip ve oyuncak muhafızı |
| Yastık Ormanı | Dikey keşif, rüzgâr ve tutunma | Yol ayrımları, zamanlama, tepki veren çevre | Orman fırtınasında ekip bulmacaları ve final mücadelesi |
| Gece İstasyonu | Ray hareketi, sinyal ve ritim | Birden fazla çözüm, ardışık görevler | Artan risk, ay ışığı geçitleri, çok aşamalı kavuşma |

## Tasarım ölçütü

- Otuz ana bölüm tutulur fakat her biri yeniden tasarlanır. 315 oda sayısını
  artırmaya odaklanmak yerine tekrar eden veya yalnızca koş-zıpla geçilen
  odaların yapısı ve amaçları değiştirilir.
- Bir bölüm birden fazla anlamlı aşamadan oluşur. Temiz çözüm süresi otomatik
  oynanışla ölçülür; gerçek oyuncu süresi olduğu iddia edilmez. Bekleme,
  gereksiz geri yürüyüş ve kopya odalar yapay süre uzatma aracı sayılmaz.
- Rex ateş kullanır ve güçlü mekanizmaları açar. Teddy yüksek sıçrama ve
  kendine özgü kumandalar ile farklı çözümler sunar. Karakter değiştirme ilk
  aşamada yalnız ekip odalarında yere basarken mümkün; açıkça işaretlenmiş
  geçitler doğru kahramanı gerektirir.
- İleri aşamalar: hareketli çevre tehlikeleri ve düşman davranışları,
  alternatif rotalar ve gizli alanlar, kaynak/risk tercihleri, çok aşamalı
  bölüm sonu mücadeleleri. Bunlar aşağıdaki ilk değişiklikte tamamlanmış
  özellikler değildir.
- Zorluk adil olsun: görsel/işitsel uyarı, güvenli ilk karşılaşma,
  kontrol noktası, ücretsiz tekrar, erişilebilir dokunmatik/klavye girdisi.
  Yıldız hedefi isteğe bağlı ustalık önerir, ana hikâye ödeme ile kilitlenmez.

## İlk uygulama: ekip geçidi

Her ana bölümdeki ilk tekrarlı sinyal odası bir ekip geçidiyle değiştirilir.
Rex ve Teddy için ayrı ikonlu sıralı kumandalar bulunur; yanlış karakter
ilerletmez. Yalnız sağlam zeminde karakter değişebilir; Teddy daha yüksek
zıplar. Arayüzde mevcut karakter ve beklenen kahraman gösterilir. Ayrı
karakter dokuları ve sekiz dilde kısa yönlendirmeler kullanılır. Eski odalar,
bitirme ve puanlama modeli korunan karşılaştırma tabanıdır. Final kavuşma
odası bu ilk değişiklikle yerinden oynatılmaz.

## Doğrulama

Ayrı özellik dalında otomatik motor testleri, tüm mevcut oda rotalarının
regresyonu, karakter/yanlış kumanda/zemin koşulları, iPhone ve iPad
simülatörü. İleride gerçek cihaz kabulü ve mağaza imzası ayrı yapılır.
Swift/Xcode sonuçları tamamlanmadan yeni sürüm geçerli ilan edilmez.

## Üç kalp ve kontrol noktaları

Hikâye bölümü üç canla başlar. Kalp sayısı odalar arasında korunur.
Birinci ve ikinci başarısızlıkta son güvenli oda başına ücretsiz dönülür;
üçüncüde bölüm baştan, üç canla yeniden başlar. Ölüm başına yalnız bir
kalp düşer. Önceki odalardan kazanılan düğmeler korunur; başarısız oda
tekrarından alınan düğmeler yeniden biriktirilemez. Başarısız denemede
harcanan süre skor hesabına dahildir. Farklı bölüm başlatma veya isteğe
bağlı yeniden başlatma ayrı akıştır.

Cihazda kayıt, bölüm kimliğini, güvenli oda indeksini, tamamlanmış oda
düğmelerini, süreyi ve kalan canı tek sürümlü veri kaydında saklar.
Kapatıp açmak güvenli oda başından devam ettirir; anlık konum/fizik
durumu kaydedildiği iddia edilmez. Ana menüdeki devam seçeneği son
oynanan kayıtlı ve açık bölümü getirir. Sıfır canla çıkılmışsa bölüm
baştan açılır. Kayıt doğrulaması geçersiz oda, can, süre ve puan
değerleriyle ilerleme verilmesini engeller. Bu değişiklik cihazda
yerel çalışır; ağ, hesap, reklam veya ödeme eklemez.

## Zamanlama, ağırlık ve dünya muhafızları

30 saatli koridor, 12 fiziksel kutu/baskı levhası atölyesi ve üç dünya
muhafızı mevcut tekrarlı odaların yerini alır. Ok, ünlem ve çarpı
göstergeleri ile birlikte renk kullanılan ışıklı koridorlar oyuncuya
riskin yaklaştığını önceden anlatır; bazı koridorlarda yüksek rota
alternatifi mevcuttur. Ağırlık atölyelerinde kutu yürüyerek itilir;
bazı levhalar ters taraftadır, bu yüzden kutuyu aşarak diğer yandan
itmek gerekir. Eşleşen numaralı kutu levhaya yerleşir ve geçit açılır.
Her dünyanın son muhafızı üç karaktere özel kontrol ve zamanlama
gerektirir; oyuncu muhafıza fiziksel zarar vermez. Gece İstasyonu'nda
kavuşma sahnesi sona kalır. Otuz bölümün ayrı başlıkları ve kısa
hikâye motivasyonları sekiz dilde yazıldı. Bu kaynak değişiklikleri
yerel hazırlanmıştır; otomatik fizik/rota ve platform testleri
sonuçlanmadan tamamlanmış mağaza özelliği olarak beyan edilmez.

İlk Linux Swift koşusunda 250 ek odanın tamamı gerçek sabit adım girdileriyle
geçildi; 47 testten yalnız bir süre eşiği başarısız oldu (en kısa ek bölüm
98,1 saniye, en uzun 260,1 saniye). Minimum 100 saniyelik mevcut doğrulama
eşiğini düşürmek yerine zamanlama koridorlarına farklı ritimli ek geçişler
eklendi. Yeni sonuç ayrı koşuda doğrulanacaktır. Bu süreler otomatik temiz
rota ölçümüdür, oyuncu süresine garanti verilmez.


## Sonsuz Koşu: karar ve karakter ustalığı

Sonsuz koşu, tek düğmeli ve benzer boşluk dizilerinden oluşan eski akış yerine
seed ile üretilen boşluklar, güvenli geçiş alanları, kısa engeller, alçak
kirişler ve mavi kapıları içerir. Zıplama, kayma ve Rex'in hücum yeteneği
ayrı kararlar oluşturur; Teddy daha yüksek sıçrar ve kapıları üstten aşar.
Aynı anda etkin hareket için süre ve yeniden kullanım bekleme eşiği vardır;
bu bekleme yalnızca oyun içi yetenek soğumasıdır, ücret/reklam veya yeniden
oynama kısıtı değildir. Düğmeler isteğe bağlı risk/puan seçimidir. Engeller
önceden görünür ve işaretlidir. Güvenli geçiş sektörü, azami hızda birbirine
uymayan hareketlerin zorunlu olarak çakışmasını önler. Fizik, skor ve kişisel
rekorlar çevrimdışı; dokunma, klavye ve oyun kumandası aynı motoru kullanır.
Gerçek Swift ve cihaz etkileşim testi tamamlanmadan yayıma hazır sayılmaz.
