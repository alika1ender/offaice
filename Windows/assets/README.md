Buraya konan PNG, `../assets` içindeki aynı adlı görselin yerine geçer (örnek: `floor.png`).

`logo.png`: uygulama ikonu, 512×512. `tools/cut-icon.ps1` ile kesildi.

`room.png`, `room-night.png`: boş oda, gündüz ve gece. Orijinal `floor.png` ile üst üste gelir, 3 katı çözünürlükte. `tools/cut-room.ps1` ile kesildi.

Eşyalar (`desk-*`, `shelves*`, `rack`, `sofa`, `plant`, `chair*`): orijinalin 4 katı çözünürlükte, aynı genişlikte ve aynı alt kenarda durur,
üstte 24 orijinal piksellik boşluk vardır. `tools/cut-furniture.ps1` ile kesildi. Hangi eşyanın hangi dosyayı kullandığı `src/art.ts` içinde.

`agent0.png`–`agent11.png`: Windows sürümünün kendi karakterleri. Her dosyada yan yana on iki 320×320 kare var:
duruş, yürüme, ters adım, el kaldırma, arkadan yazma, koltukta oturma, arkadan duruş, arkadan yürüme, arkadan ters adım,
arkadan uzanma, oturarak el kaldırma, koltukta uyuma. Gemini ile üretildi, `tools/cut-characters.ps1` ile kesildi.
Karakterlerin tamamı bu ölçüde olmalı.

`bubbles.png`: yan yana dokuz 168×160 durum balonu: okuma, terminal, düzenleme, düşünme, bekleme, uyku, web, alt ajan, bitti.
`tools/cut-bubbles.ps1` ile kesildi.
