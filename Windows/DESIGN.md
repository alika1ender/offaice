# Pixel Office Windows: tasarım

**Amaç:** Ali'nin macOS uygulamasını (`../Mac`) Windows'a taşımak. Oda ve arayüz aynı, karakterler Windows sürümüne özel.

**Kural:** `Windows/` dışındaki hiçbir dosya değiştirilmez. `../assets` yalnızca okunur.

## İlk sürüm (demo)
- Ofis sahnesi: aynı harita, aynı görseller, aynı yol bulma, 6 masalı katlar.
- Read/Glob/Grep kitaplığa, Bash sunucuya, boştaki ajan koltuğa, diğerleri masaya gider. Bekleyen elini kaldırır ve üstünde "!" çıkar.
- Balonlar yapılan işi gösterir: kitap, terminal, kalem, dünya, alt ajan, düşünme, uyku. İşi biten çıkarken onay işareti taşır.
- Masadaki ajan oturup yazar, boştaki ajan koltukta oturur, bir dakika sonra uyur. Yukarı yürüyen, kitaplıkta veya sunucuda çalışan ajan arkadan görünür.
- Yan panel, ajan ayrıntısı, token kullanımı, olay günlüğü, koyu tema, yakınlaştırma, sürükleme ve mini mod.
- Koyu temada ofis gece ışığına geçer.
- Demo 12 ajanla iki katı doldurur. Kat düğmesindeki nokta, o katta yanıt bekleyen olduğunu gösterir.
- 640 pikselden dar pencerede liste ofisin üstüne açılır.

**Sonraya kalanlar:** gerçek oturumlar, hook kurulumu, bildirimler, mini modda küçülen ve üstte kalan pencere, sistem tepsisi, kurulum dosyası.

## Yaklaşımlar
- **2D izometrik sprite, PixiJS (seçilen):** mevcut görseller ve harita aynen kullanılır, hafiftir.
- **Gerçek 3D, Three.js:** kamera döner, ama model ve animasyon işi çok daha fazladır.

Kabuk olarak sonraki aşamada Tauri düşünülüyor. Rust çekirdeğinin bir kopyası burada uyarlanır, `../Core` değişmez.

## Parçalar
- `src/model.ts`: ajan tipi (çekirdeğin JSON alanlarıyla aynı) ve demo verisi
- `src/map.ts`: harita ve yol bulma
- `src/sim.ts`: karakter hareketi, ekrandan bağımsız
- `src/scene.ts`: PixiJS çizimi
- `src/App.tsx`: arayüz
