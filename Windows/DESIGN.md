# Pixel Office Windows: tasarım

**Amaç:** Ali'nin macOS uygulamasının (`../Mac`) görünümünü ve davranışını Windows'a birebir taşımak.

**Kural:** `Windows/` dışındaki hiçbir dosya değiştirilmez. `../assets` yalnızca okunur.

## İlk sürüm (demo)
- Ofis sahnesi: aynı harita, aynı görseller, aynı yol bulma, 6 masalı katlar.
- Read/Glob/Grep kitaplığa, Bash sunucuya, boştaki ajan koltuğa, diğerleri masaya gider. Bekleyenin üstünde "!" çıkar.
- Yan panel, ajan ayrıntısı, token kullanımı, olay günlüğü, koyu tema, yakınlaştırma, sürükleme ve mini mod.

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
