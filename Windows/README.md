# Pixel Office Windows

Claude Code oturumlarını izometrik bir ofiste gösteren uygulamanın Windows arayüzü. Şu an örnek ajanlarla çalışır, gerçek oturumlara henüz bağlı değildir.

## Çalıştırma

Node.js gerekir.

```sh
npm install
npm run dev
```

Sonra http://localhost:5178 adresini aç.

| Komut | Ne yapar |
| --- | --- |
| `npm test` | Harita, hareket ve demo testleri |
| `npm run build` | Tip kontrolü ve `dist` derlemesi |

## Kısayollar

| Kısayol | Ne yapar |
| --- | --- |
| Fare tekerleği, Ctrl + / - | Yakınlaştır, uzaklaştır |
| Ctrl+0 | Yakınlığı sıfırla |
| Ctrl+B | Listeyi aç, kapat |
| Ctrl+Shift+M | Mini mod |
| Ctrl+, | Ayarlar |
| Esc | Seçimi kaldır |

Tasarım kararları [DESIGN.md](DESIGN.md), görsellerin düzeni [assets/README.md](assets/README.md) içinde.
