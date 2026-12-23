# offaice regresyon planı

Her `./test.sh` çalıştırması yeni bir `build/fixture.XXXXXXXX` klasörü oluşturur. Test sürecinin HOME ve CLAUDE_CONFIG_DIR değişkenleri burayı gösterir. Normal koşu test verileri kullanır. Gerçek sağlayıcı gerektirmez.

```sh
cargo test --locked --manifest-path Core/Cargo.toml
./test.sh
OFFICE_PREVIEW=1 ./test.sh
```

**Canlı Codex denemeleri** oturum ve kullanım hakkı gerektirir. Her biri geçici bir proje kullanır. Canlı komut testi yalnızca beklenen örnek komutu kabul eder. Full Access eşlemesi ve sıfırlama kontrolleri için ayrıcalıklı işlem çalıştırılmaz.

```sh
CODEX_HOME="$HOME/.codex" OFFICE_APPROVAL_LIVE=1 ./test.sh
CODEX_HOME="$HOME/.codex" OFFICE_APPROVAL_LIVE=1 OFFICE_AUTO_LIVE=1 ./test.sh
CODEX_HOME="$HOME/.codex" OFFICE_TEAM_LIVE=1 ./test.sh
```

`OFFICE_TEAM_LIVE` ile lider plan kurar, ilk uzman kişisel skill’deki satırı yazar, QA satırı komutla okur ve lider dosyayı tekrar inceler. Önizleme ve arşivlerde yalnızca test verileri kullanılır.

| Öncelik | Uygulama adımları | Kabul ölçütü |
|---|---|---|
| P1 Demo | Canlı A seçiliyken demoya geç. A için Notification gönder. Demodan çık. Üç kez tekrarla. | Demoda yalnız örnekler görünür. Dönüşte tek A waiting durumundadır. Seçim boş, kat 0, zoom 100 ve demo zamanlayıcısı durmuştur. |
| P1 Canlı | Dış oturum A’ya, sonra uygulamanın kendi ajanı B’ye tıkla. Karakter üzerinde 20 puan sürükle. | A’nın ayrıntıları, B’nin sohbeti açılır. Sürükleme hiçbirini açmaz. |
| P1 Oturum | A için JSONL satırını iki parçada yaz. İlk yarıdan sonra tarat. Sonra satırı tamamla, bozuk bir satır ve geçerli B satırı ekle. | Yarım kayıt sayılmaz. A ve B birer kez işlenir. Bozuk satır izlemeyi durdurmaz. |
| P1 Oturum | Seçili A masasını 5’ten 6’ya taşıyan anlık görüntü gönder. Ardından yalnız masa 0’daki B kalsın. | Önce kat indeksi 1 ve seçim A olur. Sonra seçim temizlenir ve kat 0 olur. |
| P1 Alt ajan | A ve B başlat. A/x, A/y, B/x oluştur. A/x için Read ve SubagentStop gönder. Ardından A için SessionEnd gönder. | Read yalnız A/x üzerinde görünür. İlk kapanışta A ve A/y kalır. Son durumda yalnız B ve B/x kalır. |
| P1 Token | Sonnet 4 için giriş 100, çıkış 20, önbellek yazma 40 (10 tanesi bir saatlik), okuma 50 gönder. Aynı mesaj kimliğiyle tekrarla. | Core/src/pricing.rs formülüne göre giriş 190, çıkış 20, maliyet 0,0007875 USD (tolerans 1e-10). Tekrar toplamı değiştirmez. |
| P2 Token | Yeni oturumda bilinmeyen modelle 7 giriş ve 3 çıkış gönder. | Sayaçlar 7 ve 3, maliyet nil olur. Arayüz kesin bir ücret göstermez. |
| P1 Mini | Tam ekrandayken bir kez mini komutu ver. Geçiş sırasında tekrar ver. Sonra genişlet. | Tek geçişle 408 × 300 içerik ve floating seviye oluşur. Genişletince normal seviye ve önceki pencere boyutu geri gelir. |
| P2 Mini | Ayar sayfası açıkken mini komutu ver. Kapatıp ekran kenarında tekrar dene. | İlk komut boyutu değiştirmez. İkincisinde pencere görünür ekran sınırları içinde kalır. |
| P1 Profil | Kişisel skill oluştur. Bir Tasarım ajanına ekleyip şablonunu kaydet. Farklı bir ajana uygula, sonra şablonu sil. | Ayarlar taşınır. Ad, kimlik ve konuşma korunur. Şablonun silinmesi asıl profilleri etkilemez. |
| P1 Takım | İki uzman oluştur, birine yıldız ver, sırayı düzenle. İkinci bir takıma da üye ekle. | Her takım kendi liderini ve sırasını saklar. Ajanı tek takımdan çıkarmak diğer üyeliklerini etkilemez. |
| P1 Projeler | Aynı isimde iki ayrı klasöre farklı takım ata. İlkinde Oto mod, sonrasında Full Access seç. İkinci klasörü aç ve geri dön. | Klasörler kendi ekiplerine, mesajlarına ve taslaklarına döner. Full Access taşınmaz. İlk klasör Oto, ikincisi Manuel açılır. |
| P1 Arşiv | Sürüm 0.9 örneğini yükle ve yeniden kaydet. | Eski mesajlar korunur. İlk takım bir kez oluşturulur. Varsayılan izinler genişletilmez. |
| P1 İzin | Sentetik Bash, MCP ve soru isteklerini izin, ret, kalıcı izin ve “Terminalde yanıtla” ile yanıtla. Bir istek açıkken curl’ü kapat. | Yerel sunucu her isteğe bir defa karar döndürür. Bekleyen gösterge temizlenir. |
| P2 Görünüm | 800 × 470 ofisi ve 840 × 540 sohbeti açık ve koyu görünümde kontrol et. | Mod değiştirilir, gönderim alanı görünür kalır ve uzun listeler kaydırılır. |
| P2 Hareket | Örnek ekibi aktif et ve okuma, düzenleme, komut, izin bekleme durumlarını uygula. | Her hedef ulaşılabilir. Bekleme balonu ve doğru pozlar görünür. Hareketi Azalt açıkken yürüyüş atlanır. |
| P2 Oturma | Altı ajanı boşa al, bir süre bekle, sonra düşünme, okuma, komut ve izin bekleme durumlarına geçir. | Boştayken altısı da ayrı koltukta oturur ve molalarda aynı noktayı paylaşmaz. Çalışırken ve beklerken herkes kendi masasında oturur. |
| P1 Fark | `old_string` ve `new_string` içinde ortak satır olan bir Edit isteği gönder. | Eski ve yeni tüm satırlar sırayla görünür. Hiçbir satır kaybolmaz. |
| P1 Çakışma | İki oturumdan aynı mutlak yola Edit gönder. Sonra birini kapat. | İkisi de bir kez uyarı alır. Kapanınca işaret kalkar. Alt ajan kendi üst oturumuyla çakışmaz. |
| P1 Döngü | Aynı komutu dört farklı `tool_use_id` ile, ardından aynı kimlikle dört kez gönder. | Yalnız farklı çağrılar sayılır. Yeni istek uyarıyı temizler. |
| P1 Rapor | Aynı mesaj kimliğini iki JSONL dosyasına yaz. | Tutar bir kez sayılır. Bütçe uyarısı günde her eşik için bir kez gelir. |
| P1 Komut | `list`, `wait` ve `report` çalıştır. Anahtarsız istek gönder. | `wait` hedefte 0, yoksa 1, sürede 2 döndürür. Anahtarsız istek 403 alır. |
| P1 Hook | Bash eşleyicili eski kurulumun üstüne güncelle, sonra kaldır. | Eski kayıt yinelenmez. Kullanıcının kendi hook’ları kalır. |

## Gerçek CLI ile doğrulananlar

Claude Code 2.1.212, geçici `CLAUDE_CONFIG_DIR` ve yerel sahte API ile 22 Aralık 2026’da denendi. Sağlayıcı girişi gerekmez.

- Terminal sorusu ve ofis penceresi birlikte açılır. Ofisteki ret nedeniyle birlikte CLI’a döner ve komut çalışmaz.
- Ofisteki **İzin ver** CLI’a döner ve komut çalışır (23 Aralık 2026).
- Terminalde “No” seçilince ofis penceresi kapanır, oturum boşa döner.
- **Hook’ları güncelle** eski Bash eşleyicisini değiştirir, diğer ayarları korur ve yedek alır.
- Çakışma bildirimi yerel webhook alıcısına ulaşır.
- Uygulamadaki **Penceresine git** iki açık Terminal penceresi arasından oturumun penceresini seçer (23 Aralık 2026).

## Elle doğrulanması gerekenler

- iTerm ve Ghostty’de **Penceresine git**. İlk denemede Otomasyon izni istenir.
- Gerçek CLI isteğinde oturum boyu ve kalıcı izin yanıtı.
- ntfy, Slack ve Discord adreslerinde **Dene**.
