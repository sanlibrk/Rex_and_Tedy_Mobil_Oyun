# Prototip mimarisi

- **Oyun kuralları — `Sources/RexGameCore`:** Bölüm, hareket ve görev durumları SpriteKit ve UIKit’ten bağımsız Swift kodunda tutulur. Sabit zaman adımı, ekran yenileme hızından bağımsız bir oyun akışı sağlar.
- **Sahne — `Apple/App/AdventureScene.swift`:** Oyun durumunu SpriteKit nesnelerine yansıtır. Karakter, kamera, raylar, platformlar ve arka plan burada çizilir.
- **Etkileşim ve metin — `AdventureViewController.swift`, `Apple/Resources`:** Dokunmatik ve klavye girişleri, erişilebilir düğme etiketleri ve sekiz dilin metinleri ayrı tutulur. Arapça metin sağdan sola okunur; fiziksel sol ve sağ kontroller yer değiştirmez.
- **İkinci şans — `SecondChance.swift`:** İsteğe bağlı bir sağlayıcı için arayüz ve ödülün ne zaman kullanılabileceğini belirleyen kural vardır. Canlı sağlayıcı, reklam veya izleme entegre edilmemiştir; ücretsiz tekrar deneme reklamdan bağımsızdır.

- **Hikâye kataloğu ve ilerleme — `StoryCampaign.swift`:** Üç dünyadaki otuz bölümü ve cihazda saklanan bölüm kilitlerini yönetir.
- **Sonsuz Koşu — `EndlessRun.swift` ve `EndlessScene.swift`:** Üretilebilir engel dizileri, hız sınırı, mesafe puanı ve yerel rekorları Hikâye Modu’ndan ayrı tutar.

## Doğrulama kapsamı

Çekirdek XCTest hedefinde düğmeyi bulup köprüyü onarma ve Teddy’ye ulaşma, başarısız denemeden ücretsiz dönüş, ödül koşulu ve geçersiz zaman adımları ele alınır. GitHub doğrulaması ayrıca imzasız iOS simülatör derlemesi ve açılış ekranı görüntüsü üretmek üzere yapılandırılmıştır. Simülatör sonucu ve kaynak incelemesi eski cihaz performansının yerini tutmaz.

Yayın öncesi fiziksel iPhone 8 ve eski iPad’de okunabilirlik, dokunmatik kontrol, uzun oturum, bölümün baştan sona tamamlanması ve Arapça arayüz ayrıca denenmelidir.
