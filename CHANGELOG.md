# Changelog

Bu dosya GoodbyeDPI-TR sürüm değişikliklerini özetler.

## [Unreleased] (v1.2.0 aday değişiklikleri — VM sürüm kapısı bekleniyor)

### Added
- `guncelle` (menüde **14**): GitHub'daki son sürümün `goodbyedpi-tr-X.Y.Z-windows-x64.msi` paketini indirir, `SHA256SUMS.txt`'deki özetle ve MSI kimliğiyle (ad, yayımcı, sürüm, UpgradeCode) doğrular, doğrulamadan kuruluma kadar dosyayı yazmaya kapalı tutar ve `msiexec /passive` ile kurar. Hizmet kuruluysa yeni yöneticinin `kur`u ile yenilenir (kayıtlı ayar, bağlantı testi, geri alma). Yeni sürüm uyarısı artık `guncelle`yi önerir.
- **MSI paketi (Lantern):** her sürüm etiketi `goodbyedpi-tr-X.Y.Z-windows-x64.msi` ve `SHA256SUMS.txt` (sha256sum biçimi) da yayımlar. Paket yöneticiyi `Program Files\Bluetwinklez\GoodbyeDPI-TR` altına koyar, `goodbyedpi-tr.exe` başlatıcısı ve *GoodbyeDPI-TR Yöneticisi* kısayoluyla menüyü açar; resmi GoodbyeDPI zip'ini bayt bayt aynı (SHA-256 sabit) ve lisanslarıyla taşır, `kur` onu indirmek yerine hash'ini doğrulayıp kullanır. Kaldırma `kaldir`ı da çalıştırır, güncelleme çalıştırmaz. CI her değişiklikte paketi derler, kurar, yükseltir ve kaldırır. `MSI ekle` iş akışı yayımlanmış eski bir sürüme (v1.1.1) betiklerine dokunmadan MSI ekler.
- `yedekle [-Dosya yol.json]` ve `geri-yukle -Dosya yol.json [-Onizleme]`: profil, DNS seçimi, kapsam, test hedefleri, `kullanici.txt` ve kapalı kategoriler tek bir JSON dosyasına yedeklenir ve başka bir bilgisayarda ya da yeniden kurulumdan sonra geri yüklenir. Yedeğe İSS adı, AS numarası ve ölçümler girmez; `yedekle` yönetici gerektirmez ve var olan dosyanın üzerine yazmaz. Geri yüklemede hiçbir değer olduğu gibi alınmaz: profil ve DNS yalnızca yerleşik tablolardan seçilir, alan adları `Test-AlanAdi`'dan geçer, dosya 1 MB, hedefler 20, özel alan adları 5000 ile sınırlıdır. Listeler `Invoke-ListeIslemi`, profil/DNS `Update-HizmetKomutu` ile geri dönüşlü uygulanır; hizmet duraklatılmışsa hiçbir şeye dokunulmaz.
- `profil-paylas`: "İSS profil bildirimi" issue formunu kayıtlı İSS adı, AS numarası ve çalışan profille doldurulmuş olarak açan bir bağlantı yazar. IP adresi, DNS, hedefler ve ölçümler bağlantıya girmez. Hiçbir şey otomatik açılmaz veya gönderilmez.
- `neden -Hedef site.com`: sitenin neden açılmadığını teşhis eder. Sistem DNS'i ve şifreli DNS (DoH) ile birer HTTPS denemesi yapar, sonucu hizmet durumuyla birlikte yorumlar ve olası engeli adlandırır: DNS engeli, DPI (TLS kesintisi), IP engeli (VPN gerekir), araya girme (sertifika) veya alan adı yok. Her durum için sonraki adımı önerir. Yönetici yetkisi gerektirmez ve hiçbir ayarı değiştirmez.
- Başlat menüsüne üç ek kısayol eklendi: *GoodbyeDPI-TR - 1 saat duraklat* (`duraklat -Dakika 60`), *Devam* ve *Durum*. Kurulum başarısız olursa bu kısayollar kurulum öncesindeki hâline döner; `kaldir` hepsini siler.
- `gunluk [-Son N]`: bekçi günlüğünün son N satırını gösterir (varsayılan 50, en çok 1000). Yönetici yetkisi gerektirmez. Hizmeti durduran ve ayarı geri alan satırlar vurgulanır. `durum` komutu yalnızca son 5 satırı gösteriyordu.
- `alan-ekle` / `alan-sil` yapıştırılan adresleri (`https://www.ornek.com/yol?x=1`) ve Türkçe karakterli alan adlarını (punycode) kabul eder.
- Süreli duraklatma: `duraklat -Dakika N` (5–1440) veya menü **8**'de süre. Bitiş zamanı `veri/duraklatma.json` içinde tutulur; süre dolunca bekçi hizmeti `devam` ile açar ve değişikliği kaydeder. `durum` / `durum -Json` (`DuraklatmaBitisi`) bitişi gösterir. Süresiz `duraklat` ve başarılı `devam` kaydı siler; bozuk veya 24 saatten uzak kayıt yok sayılır ve duraklatma süresiz kalır.
- `geri-al` (menüde 13): profil, DNS veya kapsam her değiştiğinde önceki ayar `veri/ayar-gecmisi.json` içinde tutulur (son 5). `geri-al` bunu mevcut hedef ve listeleri koruyarak, hizmet geri yüklemeli `Update-HizmetKomutu` ile uygular; bekçinin veya `bul`'un değişikliğini geri almayı sağlar.
- Yeni sürüm denetimi sonucu kullanıcı klasöründe önbelleğe alınır (`surum-denetimi.json`; başarılı denetim 24 saat, başarısız 6 saat). İnternet yokken menü artık her açılışta 5 saniye beklemez; `kaldir -Temizle` bu dosyayı da siler.
- `test -Json`: hedef ve genel kontrol sitelerinin sonuçlarını yapılandırılmış döndürür.
- `kaldir -Temizle`: çalıştıran kullanıcının ölçüm geçmişini de siler; parametre olmadan geçmişin korunduğu yazılır.
- `durum -Json` kapalı kategorileri (`KapaliKategoriler`) gösterir; bekçi ve kategori okuma uyarıları JSON çıktısına karışmaz, `Uyarilar` alanına eklenir.
- **Liste kategorileri:** `turkiye.txt` içinde `# [sohbet]`, `# [oyun]`, `# [okuma]` başlıkları; `kategori-listele [-Json]`, `kategori-kapat -Kategori`, `kategori-ac -Kategori` (kayıtlı test hedefi kategorideyse kapatma reddedilir; eski sürümler başlıkları yorum olarak okur).
- `bul -Onizleme`: profil/DNS arar, kaydetmez ve mevcut ayarla farkı gösterir.
- `rapor -IssDahil`: isteğe bağlı olarak kayıtlı İSS adı ve AS numarasını ekler.
- Yeni sürüm bildirimi (`durum` ve menü; `GDPI_TR_GUNCELLEME_DENETIMI=0` ile kapatılır; etiket katı doğrulanır, hiçbir şey indirilmez).
- Bekçi, SCM kurtarma denemeleri tükenen çökmüş hizmeti (çıkış kodu 1066/1067) saatte en çok bir kez yeniden başlatır; son değişikliğini kaydeder ve `durum` / `durum -Json` gösterir.
- README "Gizlilik/Privacy" bölümü, araca özgü `SECURITY.md` tehdit modeli, Türkçe issue şablonları, depodaki listeleri doğrulayan Pester testi.
- CI `release` işi `docs/vm-kanit/<etiket>.md` VM kanıtı (`Karar: GEÇTİ`) olmadan yayımlamaz; VM kontrol listesine Bölüm 8 (oyun/anti-cheat) eklendi.
- **`hiz` ölçüm paketi:**
  - `hiz`: DNS, TCP, TLS, sunucu bekleme ve ilk bayt sürelerini ortanca/p90 olarak ölçer (yönetici gerekmez).
  - `hiz -Kaydet` / `hiz -Gecmis`: kullanıcı bazlı ölçüm geçmişi (`%LOCALAPPDATA%\GoodbyeDPI-TR\olcumler.json`, son 50 kayıt) ve 30 ms + %20 eşikli karşılaştırma.
  - `hiz -DnsSirala`: DNS adaylarını doğrudan UDP gecikmesine göre sıralar (salt okunur).
  - `hiz -Oneriler`: hızı sınırlayabilecek sistem ayarlarını salt okunur listeler.
  - `hiz -AB`: hizmet kapalı ve açıkken aynı hedefleri karşılaştırır (yönetici, ortak işlem kilidi ve `finally` geri yükleme ile).
  - `hiz -Indirme` / `-IndirmeUrl`: isteğe bağlı gerçek indirme verimi testi (deneme başına en çok 5 MB, 20 sn zaman aşımı, diske yazmaz).
- **Teşhis ve durum:**
  - `durum -Json`: yönetici izni ve ağ testi olmadan yapılandırılmış JSON durum çıktısı.
  - `rapor`: özel bilgi (IP, kullanıcı adı, tam yol, ham günlük) içermeyen çevrimdışı JSON teşhis raporu.
  - `duraklat` / `devam`: yeniden başlatma sonrası da korunan kalıcı duraklatma.
- **VM sürüm kapısı ve CI:**
  - `docs/VM_TEST_CHECKLIST.md` ve salt okunur kanıt betiği `scripts/vm-verify.ps1` (ACL, hizmet SDDL, reparse/junction, rapor gizlilik, 24 saat bekçi günlüğü analizi).
  - `.PSScriptAnalyzerSettings.psd1` ile sabitlenmiş `PSScriptAnalyzer 1.23.0` (`Error` + `Warning`, boş `catch` dahil) ve release etiketi ↔ `$Script:Surum` tutarlılık kontrolü.
  - Doğrulanabilir SHA-256 release ZIP paketi (`scripts/package-release.ps1`).

### Changed
- DNS: Yandex yalnızca son çare adayıdır; başka aday çalışırken histerezisle korunmaz.
- `kaldir` artık `bin` dahil tüm kurulum klasörünü siler; bu kurulumun WinDivert sürücüsünün kapanmasını bekler, kullanımdaki dosyaları yeniden başlatmada silinmek üzere işaretler ve kilit dosyasını temizler. Başka araçların WinDivert kayıtlarına dokunulmaz.
- Eski `GoodbyeDPI` hizmeti hatası `kaldir -Eski` (menüde 7) seçeneğini gösterir.
- Profil seçimi ilk çalışan profilde durmak yerine güvenli adaylar arasında ölçülen hıza göre seçim yapar (`--set-ttl` profilleri yalnızca gerekirse denenir).
- DNS seçimi doğrudan UDP gecikme ölçümü ve histerezis (%20 + 15 ms) kullanır.
- Bekçi görevi DNS denetimini üç kez dener, profil/DNS değişmediyse hizmeti gereksiz yeniden başlatmaz ve başarısız liste güncellemesini 1 saat sonra yeniden dener.

### Security & Reliability
- Kurulum, eski veri ve kısayol yolları `ProgramFiles`/`ProgramData` ortam değişkenlerinden değil Windows'un bilinen klasör kaydından okunur. Kullanıcı bu değişkenleri `HKCU\Environment` ile değiştirebiliyordu ve değer yükseltilmiş süreçte de geçerliydi: `kur` SYSTEM hizmetinin exe'sini kullanıcının yazabildiği bir klasöre kurabilirdi.
- Yükseltilmiş süreçte modül arama yolu yalnızca sistem klasörlerine indirilir; `Belgeler\WindowsPowerShell\Modules` altına konmuş `ScheduledTasks`/`NetAdapter` adlı bir modül artık yönetici olarak yüklenmez.
- Yönetici olarak çalışan `durum`/menü sürüm denetimi önbelleğini kullanıcı klasörüne değil `veri/surum-denetimi.json` içine yazar (bağlantı değiştirme yarışı kapanır). `kaldir -Temizle` kullanıcı klasöründeki önbelleği yine siler.
- 32 bit PowerShell denetimi `-Json` komutlarından önce yapılır; `hiz -Json -AB` artık yanlış kilit dosyasıyla bekçiyle yarışmaz.
- Bekçi, hizmetin interneti bozduğuna karar vermeden önce hizmet açıkken iki ardışık başarısız denetim ister. Önceden tek bir yavaş yanıt hizmeti durdurup saatlerce kapalı bırakabiliyordu.
- `%LOCALAPPDATA%\GoodbyeDPI-TR` klasörü ya da içindeki dosyalar bir bağlantıysa (junction veya symlink) ölçüm geçmişi ve sürüm önbelleği yazılmaz. `kaldir -Temizle` de o klasörde bir şey silmez. Böylece aynı kullanıcı, yönetici yetkisiyle yapılan yazma ve silme işlemlerini başka bir klasöre yönlendiremez.
- CI: checkout adımları GitHub token'ını `.git/config` içinde bırakmaz (`persist-credentials: false`). `release` işi, etiketlenen commit main dalında değilse yayımlamayı reddeder. İşlere 30 dakikalık zaman aşımı eklendi.
- Otomatik liste güncellemesi (bekçi) olağandışı değişikliği reddeder: mevcut alanların yarısından fazlasını silen veya listeyi üç katından fazla büyüten indirme uygulanmaz. `liste-guncelle` ile elle istenirse uyarıyla uygulanır. Liste main dalından imzasız geldiği için hatalı bir birleştirmenin tüm kullanıcılara ertesi gün yayılmasını sınırlar.
- Bekçi, yanıt vermeyen DNS yerine yenisini uygulayamazsa hizmeti artık eski (ölü) DNS ile çalışır bırakmaz; durdurur ve `dns` nedeniyle kaydeder. Önceden geri alma tüm bilgisayarın ad çözümlemesini 15 dakikada bir yeniden bozabiliyordu.
- İşlem kilidi (`GoodbyeDPI-TR.lock`) yalnızca SYSTEM ve Administrators izinleriyle oluşturulur; eski kurulumlardaki dosyanın izinleri ilk kullanımda düzeltilir. Standart kullanıcı dosyayı açık tutarak bekçiyi ve yönetici komutlarını engelleyemez.
- 32 bit PowerShell'de çalışma reddedilir; `GoodbyeDPI-TR.cmd` 32 bit bir programdan açılınca 64 bit PowerShell'i `Sysnative` ile başlatır. Önceden kurulum `Program Files (x86)` altına gidip bekçi tarafından görülmüyordu.
- Bekçi, duraklatma başka yoldan bittiyse eski süreli duraklatma kaydını siler; kullanıcının sonradan yaptığı devre dışı bırakma geri alınmaz.
- Menüde kaldırma (6) ve eski hizmetle birlikte kaldırma (7) açık onay ister; 7'nin GoodbyeDPI-TR'yi de kaldırdığı yazılır.
- `SECURITY.md`: kurulumun bağlantı (junction) denetimi yaptığı yanlış ifadesi düzeltildi; denetim kaldırmada yapılır.
- `GoodbyeDPI-TR.cmd` `powershell.exe` ve `net.exe`'yi tam yolla çağırır.
- `hiz -Indirme` yönlendirmeler dahil yalnızca HTTPS kullanır (`--proto =https --proto-redir =https`).

### Not done (decisions)
- Sistem genelinde DoH ayarı: araç sistem DNS ayarını değiştirmez; test edilmemiş sistem değişikliği eklenmedi.
- IPv6 AAAA engel denetimi: Türkiye'de bilinen IPv6 engel adresi kanıtı yok; yanlış pozitif riski nedeniyle eklenmedi.
- Build provenance attestation: eylem incelenmiş bir commit SHA'sına sabitlenmeden eklenmeyecek.
- Atomik JSON yazma + `.bak` yedekleme, bekçi durum şema doğrulaması ve ortak işlem kilidi (`Invoke-KilitliIslem`).
- Kurulum, yükseltme, görev/kısayol kaydı ve liste güncellemelerinde tam rollback.
- Yabancı GoodbyeDPI işlemlerini ve başka araçların WinDivert kayıtlarını değiştirmeme koruması.
- Boş `catch` blokları temizlendi ve `PSAvoidUsingEmptyCatchBlock` CI'da etkinleştirildi.

## [1.1.1] - 2026-10-21

### Fixed
- `neden`: TCP bağlantısı kurulduktan sonra TLS aşamasında oluşan zaman aşımı (SNI tabanlı DPI'nin ClientHello'yu yanıtsız bırakması) artık "IP engeli, VPN gerekir" değil DPI engeli olarak teşhis edilir; curl'den `time_connect` de okunur. Hizmet liste modunda çalışıyor ve site listede değilse `alan-ekle` önerilir.
- Bekçi: hizmet `devam`, süreli duraklatmanın bitişi veya services.msc ile açıldığında bekçinin eski "durduruldu" kaydı temizlenir. Önceden bu kayıt hedef denetimini kapatıyor ve her 6 saatte bir zorla profil aratıp hizmeti yeniden başlatıyordu.
- `alan-sil -Hedef www.ornek.com`, eski sürümlerden veya elle eklenmiş `www.` satırlarını da siler.
- Bekçi görevi bağlantı koparken hizmeti gereksiz yere durdurmuyor.

## [1.1.0] - 2026-10-21

### Added
- İlk genel sürüm: liste tabanlı GoodbyeDPI kurulumu, otomatik profil/DNS bulma, bekçi görevi, güvenli kaldırma ve SHA-256 ikili doğrulaması.
