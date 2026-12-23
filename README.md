# offaice 1.1

Mac’te çalışan Claude Code oturumlarını tek yerden izlemek ve yanıtlamak, ayrıca kendi Claude ve Codex takımlarını kurmak için izometrik ofis. SwiftUI arayüzü ve SpriteKit sahnesi Rust çekirdeğiyle aynı süreçte çalışır.

![offaice demo](docs/office.png)

## Açık oturumları yönet

Terminalde, IDE’de veya Claude uygulamasında başlattığın Claude Code oturumları **Canlı** görünümünde kendiliğinden belirir. İzin isteklerini ofisten yanıtlamak için **Ayarlar → Bağlantı → Hook’ları kur** düğmesine bas ve yeni bir oturum aç. 1.0’dan geliyorsan aynı yerde **Hook’ları güncelle** görünür. Güncellemeden önce ofise yalnızca Bash istekleri gelir.

- **İzin, soru ve plan.** Komutlar, dosya farkları, MCP araçları, Claude’un soruları ve plan onayları ayrı bir pencerede açılır. Reddederken neden yazabilirsin. **Her zaman izin ver** ve **Bu oturumda hep izin ver** yalnızca Claude Code’un önerdiği izinleri ekler. Neyin ekleneceği düğmelerin üstünde yazar. **Terminalde yanıtla** isteği Claude Code’a geri bırakır.
- **Risk uyarısı.** `rm -rf`, `sudo`, zorla push, indirilen betiği çalıştırma, gizli dosyalar ve proje dışına yazma gibi işlemler işaretlenir. Bunlarda kalıcı izin düğmesi çıkmaz. Uyarılar bilinen kalıplara bakar. Uyarı olmaması komutun güvenli olduğunu göstermez.
- **Dosya çakışması.** İki ayrı oturum son 30 dakikada aynı dosyayı düzenlediyse ikisi de işaretlenir ve bildirim gelir. Bash ile yapılan değişiklikler ve farklı worktree’ler bu kontrole girmez.
- **Döngü ve sessizlik.** Aynı işlem son sekiz çağrıda dört kez tekrarlanırsa veya art arda dört hata olursa uyarı çıkar. Beş dakikadır hareketsiz çalışan oturumun yanında süre yazar.
- **Oturum ayrıntısı.** Model, efor, dal, bağlam doluluğu, adımlar, kaydedilmemiş değişiklikler ve son yanıt görünür. **Penceresine git** Terminal, iTerm ve Ghostty’de sekmeyi, diğer uygulamalarda uygulamayı öne getirir. macOS ilk kullanımda Otomasyon izni ister.
- **Ofis yerleşimi.** Çalışan ve yanıt bekleyen ajanlar kendi bilgisayarının başında oturur. Boştakiler dinlenme alanında oturup kahve içer, okur veya sohbet eder. Ara sıra kahve almaya, kitaplığa ya da pencereye gider, uzun süre boş kalınca uyuklar.
- **Kullanım raporu (⌘R).** Son 30 günün API karşılığını gün, proje ve modele göre gösterir. Bugünkü oturumları terminalde sürdürebilir ve özeti Markdown olarak kopyalayabilirsin. **Ayarlar → Genel** bölümündeki günlük bütçe %80 ve %100’de haber verir.
- **Bildirimler.** Yanıt bekleyen, 45 saniyeden uzun bir işi bitiren, çakışan veya döngüye giren oturumlar için ses, sessiz saat ve ntfy, Slack ya da Discord adresi seçebilirsin. İş bitti bildirimi, oturumun uygulaması zaten öndeyse gösterilmez. Adres boşken dışarıya hiçbir şey gönderilmez.

### Betiklerden kullan

**Ayarlar → Bağlantı → pixel-office komutu** `~/.local/bin/pixel-office` bağlantısını ekler. Uygulama açıkken çalışır.

```sh
pixel-office list
pixel-office wait atlas-web && ./deploy.sh
pixel-office wait atlas-web waiting 300
pixel-office report --json
```

`wait` oturum kimliğinin başını veya proje adını alır. Aynı projede birden çok oturum varsa hepsini bekler.

## İlk takımını kur

1. **offaice.app** dosyasını aç. Kendi ajanların için **Canlı** görünümünü kullan. **Demo** yalnızca örnek karakterleri gösterir.
2. **⌘J** ile Sohbetler’e gir. **Hazır takım → Ürün stüdyosu → Codex** ile bir lider, tasarımcı, frontend, backend ve QA ajanı oluşturabilirsin. Aynı menüde Claude, Apple atölyesi, Platform ve Yazılım ekibi de var. Hazır takım seçimi yeni ajanlar oluşturur.
3. **⌘N** ile kendi ajanını oluştur. Adını gir, karaktere tıklayarak görünümünü seç, motoru ve eforu ayarla. **Tasarım** rolünde Frontend, Apple Design, Taste ve Emil seçili gelir. Ajanları daha sonra listede sağ tıklayıp **Düzenle** ile değiştirebilirsin.
4. **⇧⌘N** ile bir takım kur. Var olan ajanları seç veya bu ekrandan yenilerini ekle. Claude ve Codex aynı takımda çalışabilir. Yıldız lideri, oklar uzman sırasını belirler. Takıma isim ver ve istersen bir proje seç.
5. **Proje seç → Klasör seç…** ile çalışma klasörünü aç. Kaynak klasörü uygulamanın yanındaysa **offaice · kaynak kodu** seçeneği de var. Klasörün yanındaki takım menüsü atamayı değiştirir. **⌘↩** görevi gönderir. **Yalnızca sohbet** ile proje modundan çıkabilirsin.

Örnek bir ilk görev olarak “Ayarlar ekranının dar pencerede kullanımını incele. Tasarımcı sorunları belirlesin, geliştirici düzenlesin, QA sonucu kontrol etsin.” yazabilirsin.

## Ajanlar, şablonlar ve skill’ler

- Orkestratör, Tasarım, Frontend, Backend, Full-stack, iOS / macOS, Mimar, QA, Kod inceleme, DevOps, Güvenlik, Veritabanı, Rust, Ürün ve Teknik yazar hazır rollerini özelleştirebilirsin. **Özel rol** ile ad ve talimatları sıfırdan belirle. Orkestratörün doğrudan sohbetinden alt ajan ekleyebilirsin.
- **Şablonlarım → Ayarları şablon olarak kaydet…** ile motor, efor, rol, talimatlar, karakter ve skill seçimini sakla. Şablon uygulamak ajanın kimliğini ve adını korur. Orkestratörün üst yöneticisi olamaz. Şablonu silmek ajanları etkilemez.
- **Skill oluştur** bölümüne talimat yazabilir veya **Dosyadan al…** ile Markdown içeriğini kopyalayabilirsin. Kişisel skill’e yapılan değişiklikler sonraki görevlerde tüm kullanıcılarına yansır. Silmek için kalem simgesine tıkla. Silme işlemi o skill’i ajan ve şablonlardan da kaldırır.
- Yerel kitaplık `~/.agents/skills`, `~/.codex/skills` ve `~/.claude/skills` altındaki `<ad>/SKILL.md` dosyalarını tarar. Yenile düğmesiyle listeyi güncelle. Bilgi simgesi dosyayı gösterir. Uygulama yerel sürümü bulursa eşlenmiş hazır tanımın yerine onu kullanır. **Ofis** etiketli içerikler uygulamanın kısa, yerleşik talimatlarıdır.
- Gönderim sırasında yalnızca seçili skill’lerin metinleri okunur ve ilgili ajanın sağlayıcısına iletilir. Bir dosya UTF-8 ve en çok 256 KiB olabilir. Toplam sınır ajan başına 384 KiB’dir. İçe aktarılan dosyanın komşu kaynakları veya betikleri otomatik yüklenmez. Güvendiğin ve paylaşabileceğin talimatları seç.
- Eforu ajan düzenleyicisinden, doğrudan sohbetin üstünden veya ofiste sağ tıklayarak değiştirebilirsin. Claude Code ve Codex için varsayılan, düşük, orta, yüksek ve çok yüksek seçenekleri vardır. Claude’da ayrıca maksimum bulunur. Destek seçili CLI ve modele bağlıdır. Varsayılan seçildiğinde uygulama ayrıca efor belirtmez.

## Proje ve yetki sınırları

İlgili komut satırı aracında oturum açmak gerekir. Codex için `codex login`, Claude Code için `claude auth login` kullan. Ayarlar’daki Ajan oturumları bölümünden oturum durumunu yenileyebilirsin. Erişim menüsü proje seçildiğinde ofiste ve sohbet penceresinde görünür.

| Mod | İşleyiş |
| --- | --- |
| Manuel | Gönderirken projeyi ve ajanları onaylarsın. Ek izin isteyen işlemler için uygulama bir pencere açar. |
| Oto mod | Bu klasör için kaydedilir. Görev doğrudan başlar. Codex çalışma alanına yazabilir. Claude Code korumalı Bash komutlarını otomatik onaylayabilir. Ek erişim istenebilir veya işlem engellenebilir. |
| Full Access | Uyarıyı onayladığında seçili projedeki tüm çalışma ajanlarına uygulanır. Codex için sandbox kapatılır ve onay politikası `never` olur. Claude için `bypassPermissions` kullanılır. Uygulama bu tercihi diske yazmaz. |

**Full Access açıkken ajanlar macOS hesabının erişebildiği proje dışı dosyaları okuyabilir, değiştirebilir, silebilir ve ağa veri gönderebilir.** Projeyi değiştirince, kapatınca veya uygulamadan çıkınca kapanır. Önceki Manuel veya Oto mod tercihi korunur. İşletim sistemi izinleri, sağlayıcı politikaları ve oturum açma koşulları geçerlidir. İzin seçimi dışarıdan başlatılan CLI oturumlarını değiştirmez. Claude’un Manuel modda onayladığın kabuk komutları da klasörün dışına erişebilir.

- Proje seçimi sohbetlerin tamamında geçerlidir. Bir klasörü yeniden açtığında atanmış takım seçilir. Klasör menüsünden bağlantıyı kaldırabilirsin. Aynı takımı birden fazla klasöre atayabilirsin. Proje sohbetleri ve taslaklar tam klasör yolu ve ilgili takım veya ajanla ayrılır. Uygulama başlangıçta hiçbir proje açmaz.
- Tek ajana görev verdiğinde o ajan çalışır. Takımda lider önce projeyi salt okunur inceler, sonra her uzmana bir görev verir. Uzmanlar önceki raporları görerek sırayla aynı klasörde dosya düzenler ve komut çalıştırır. Sonunda lider dosyaları tekrar salt okunur denetler. Tur sayısı uzman adımlarını tekrarlar. Her çağrı seçilmiş sağlayıcıda kullanım tüketebilir.
- **İzni incele**, bekleyen karakter veya açık izin penceresi üzerinden **İzin ver** ya da **Reddet** seç. Yanıt mevcut oturuma iletilir. Ek Codex erişimi istenirse gösterilen izin en fazla o tur için geçerlidir. **Durdur** işlemi tamamlanmış dosya değişikliklerini geri almaz.
- **Yalnızca sohbet** modunda proje düzenlenmez. Codex salt okunur çalışır, Claude araçları kapatılır. Mesaj ve ekip raporları katılımcılar arasında paylaşılır. Claude Code geçmişine verilen yanıtlar ayrı bir çağrıyla üretilir. Başka bir Codex uygulamasında açılmış oturumlar içe aktarılmaz.

## Ofis ve yerel veriler

Kendi ajanına tıklamak sohbetini, dışarıda çalışan bir oturuma tıklamak ayrıntılarını açar. İzin bekliyorsa önce izin isteği görünür. Üzerine gelerek listedeki ajanı sahnede bulabilirsin. Takım menüsünde **Tüm ofis** herkesi gösterir. Her kat altı koltukludur. Alt çubukta olay günlüğü, ad etiketleri, gece görünümü ve yakınlaştırma araçları var. Yakınlaştırdıktan sonra sürükleyerek gez. Hareketi Azalt açıkken ajanlar doğrudan hedefe geçer.

| Kısayol | İşlem |
| --- | --- |
| ⌘0 / ⌘J | Ofis / Sohbetler |
| ⌘N / ⇧⌘N | Ajan oluştur / Takım kur |
| ⌘↩ | Mesaj veya görev gönder |
| ⌃⌘S / ⇧⌘M | Yan panel / Mini mod |
| ⌘R | Kullanım raporu |
| ⌃⌥⌘O | Her uygulamadan bekleyen isteğe git |
| ⌘, / ⌘Q | Ayarlar / Çık |

Kırmızı pencere düğmesi ofisi gizler. Ana menüden veya menü çubuğundaki simgeden tekrar açabilirsin. Ajanlar, takımlar, özel skill’ler, şablonlar, son proje yolları, Oto mod tercihleri ve uygulama içi mesajlar `~/.pixel-office/chat-v1.json` dosyasında yerel düz metin olarak, 0600 izniyle saklanır. Eski ajan ayarları korunur. Uygun eski kadrolar **İlk takım** olarak görünür. Önceki konuşmaları **Arşiv** altında bulabilirsin. Eski bir ajana hazır skill’leri eklemek için düzenleyicide **Önerilenler**’e tıkla.

**Claude Code hook’ları** Ayarlar’dan kurulup kaldırılabilir. Değişiklik öncesi mevcut `settings.json` yedeklenir. Kurulum sonrası yeni bir Claude Code oturumu aç. Ayarlar kökü `CLAUDE_CONFIG_DIR` veya `~/.claude` dizinidir. Rust çekirdeği yerel oturum ve JSONL kayıtlarını izler. Süreç kaydı yoksa yakın zamanda değişen kayıtlar kısa süre daha açık görünebilir. Hook bağlantısı yerel makinede rastgele port ve `~/.pixel-office/endpoint` içinde saklanan anahtarı kullanır. İzin isteği yaklaşık beş dakika içinde yanıtlanmazsa CLI kendi akışına döner. Kaldırmadan önce hook’ları kapat.

Uygulama ajanlarının token sayacı bu açık oturumda sağlayıcının bildirdiği kullanımı gösterir. Dış Claude Code oturumlarının tahmini maliyetleri model ve önbellek kayıtlarından, `Core/src/pricing.rs` içindeki Aralık 2026 fiyatlarıyla hesaplanır. Hızlı mod ve bilinmeyen modeller toplama girmez. Faturalama tutarları sağlayıcıya ve plana göre değişebilir.

## Geliştirme ve test

macOS 14+, Swift 6 araçları ve kararlı Rust gerekir. Cargo kurulu değilse betik `Core/target/toolchain` içindeki kopyayı kullanır. Hazır uygulama Apple Silicon için yerel imzalıdır. Apple noter onayı içermez. Çalıştırmak için derleme araçları gerekmez.

```sh
./build.sh
open "build/offaice.app"
cargo test --locked --manifest-path Core/Cargo.toml
./test.sh
OFFICE_PREVIEW=1 ./test.sh
```

Testler her çalıştırmada ayrı bir geçici ev dizini, örnek JSONL ve yerel hook yapılandırması kullanır. `build/` içine pencere görüntüleri yazılır. Son komut aynı SpriteKit sahnesinden hareketli bir örnek de üretir. Canlı sağlayıcı çağrıları ayrıca etkinleştirilir. [Doğrulama ayrıntılarına](Tests/QA.md) bak.

Karakterler, mobilyalar ve harita hazır olarak gelir. Görsel kaynakları yeniden üretmek için Node.js ve `pngjs` kullanabilirsin.

```sh
node Tools/people.cjs build/people.png
node Tools/loft.cjs
node Tools/loft.cjs --night
```

[Kaynak ve kullanım notları](assets/LICENSES.md) görsellerin kaynağını listeler.
