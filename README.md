# Pixel Office

Claude Code oturumlarını izleyen, Türkçe arayüzlü izometrik macOS uygulaması. Apple Silicon için paketlenmiştir.

![Pixel Office demo](docs/office.png)
## Kullanım

1. Pixel Office.app dosyasını aç. Demo ile örnek ajanları incele. Gerçek oturumlara dönmek için Canlı seçeneğine bas.
2. Claude Code açıldığında yerel kayıtlar izlenir. Ayarlardaki Hook’ları kur düğmesi izin isteklerini ve alt ajanları yakalamak için Claude Code yapılandırmasını günceller. Sonrasında yeni bir Claude Code oturumu aç. Claude Code bir yapılandırma onayı gösterirse incele.
3. Bir karaktere veya listedeki adına tıklayarak son isteği, aracı, süreyi ve token bilgisini gör. İzinleri terminalde yanıtla. Mini mod her zaman üstte kalır. Kırmızı pencere düğmesi ofisi gizler. Tamamen kapatmak için menü çubuğundaki simgeden Çık seçeneğini kullan.
4. Kaldırmadan önce ayarlardan Hook’ları kaldır. Mevcut settings.json değişiklikten önce aynı dizinde zaman damgalı .bak dosyasına yedeklenir.

## Veri ve sınırlar

Varsayılan kök ~/.claude dizinidir. Süreç ortamında CLAUDE_CONFIG_DIR tanımlanmışsa o dizin kullanılır. projects altındaki JSONL dosyaları ve sessions kayıtları yerel olarak okunur. Başlangıçta açık süreç kayıtları aranır. Bulunamazsa son 15 dakikada değişen kayıtlar yaklaşık bir gösterge olarak kullanılır. Bu durumda kapanmış bir oturum da görünebilir.

Hook komutu stdin verisini asenkron olarak bir saniye zaman aşımıyla yerel sunucuya gönderir. Rastgele port ve erişim anahtarı ~/.pixel-office/endpoint içinde yalnızca kullanıcı tarafından okunabilir. Oturum metinleri ve son istem uygulama belleğinde işlenir. macOS bildirimlerinde proje adı görünebilir. Sistem Ayarları üzerinden bildirim izni gerekebilir.

Giriş sayısına önbellek yazma ve okuma dahildir. Tahmini maliyet desteklenen modellerin standart API tarifesini kullanır. Abonelik, özel indirim veya hız seçeneklerini hesaba katmaz. Alt ajanların ayrı günlükleri çalışırken izlenir. Önceden bitmiş alt ajanlar geri yüklenmez. Kayıt gelmeden önce görünen sıfır tutarlar gerçek fatura sayılmaz.

## Mac sürümü 0.5

SwiftUI arayüzü ve SpriteKit sahnesi aynı süreç içinde Rust statik kitaplığıyla çalışır. Mac/Core.h köprü tanımlarını içerir. Core/src altında oturumlar, JSONL izleyici, hook kurulumu ve yerel sunucu bulunur. Uygulamanın çalışması için Node.js, Rust, Tauri veya web tarayıcısı kurulması gerekmez.

Ajanlar için CC0 lisanslı karakterler kullanılır. Harita assets/office.tmj içindedir. Her katta altı masa vardır. Hareketi Azalt açıkken karakterler doğrudan hedeflerine geçer.

## Derleme ve test

macOS 14 veya daha yeni bir Mac, Swift 6 içeren Xcode Command Line Tools ve kararlı Rust araçlarını kullan. Hazır paket Apple Silicon için yerel olarak imzalanmıştır. App Store dağıtımı veya Apple noter onayı içermez.

```sh
./build.sh
open "build/Pixel Office.app"
cargo test --locked --manifest-path Core/Cargo.toml
./test.sh
```

Son komut izole bir yapılandırma ile harita yollarını, yerel pencereyi, mini modu ve oturum köprüsünü sınar. Test sırasında pencereyi görünür tut. Önizlemeler build dizinine kaydedilir.

[Claude Code hook belgeleri](https://code.claude.com/docs/en/hooks) · [Model tarifeleri](https://platform.claude.com/docs/en/about-claude/pricing) · [Görsel kaynaklar](assets/LICENSES.md)

## Görünüm ve gezinme

- Canlı ve Demo arasında sağ üstten geç. Demo açıkken gerçek oturum izleme sürer.
- Yanıt gerektiren ajanlar solda en üstte görünür. Bir satırın üzerine gelerek karakterini ofiste bul. Tıklandığında o oturumun bilgileri açılır. Esc ile listeye dön.
- Sol üstteki panel düğmesi veya ⌃⌘S ajanları gizler. Yakınlaştırmak için +, uzaklaştırmak için − düğmesini kullan. Yakınlaştırdıktan sonra sahneyi sürükle. Yüzde düğmesi ölçeği sıfırlar, hedef düğmesi ölçeği koruyarak ortalar.
- ⌘, ile ayarları aç ve istersen koyu görünümü seç. ⇧⌘M pencereyi mini moda geçirir.

## Ofis sahnesi

Sahne Tools/loft.cjs ile üretilen mobilyaları kullanır. Boştaki oturumlar dinlenme alanlarına geçer. Araç çağrıları için kitaplık, sunucu ve masa hedefleri korunur.

Hazır PNG dosyaları derleme için yeterlidir. Sahneyi yeniden üretmek istersen Tools klasöründe npm install pngjs komutunu çalıştırıp node loft.cjs kullan.
