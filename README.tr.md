# GoodbyeDPI-TR

[![CI](https://github.com/Bluetwinklez/goodbyedpi-tr/actions/workflows/ci.yml/badge.svg)](https://github.com/Bluetwinklez/goodbyedpi-tr/actions/workflows/ci.yml)
[![Secret scanning](https://github.com/Bluetwinklez/goodbyedpi-tr/actions/workflows/secret-scan.yml/badge.svg)](https://github.com/Bluetwinklez/goodbyedpi-tr/actions/workflows/secret-scan.yml)
[![Lisans: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

> **[English Guide (README.md)](README.md)** · **[Değişiklik Günlüğü](CHANGELOG.md)** · **[Güvenlik Politikası](SECURITY.md)** · **[VM Doğrulama Listesi](docs/VM_TEST_CHECKLIST.md)**

Türkiye ağ koşulları için [GoodbyeDPI](https://github.com/ValdikSS/GoodbyeDPI) kurulum, teşhis ve hizmet yönetim aracı. [GoodbyeDPI-Turkey](https://github.com/cagritaskn/GoodbyeDPI-Turkey) fork'unun sık karşılaşılan sorunlarını gidermek için yeniden yazıldı.

> **VPN değildir:** Trafiğinizi şifrelemez, IP adresinizi gizlemez. Yalnızca alan adı (DNS) ve SNI tabanlı erişim engellerini aşar; IP tabanlı engellerde işe yaramaz.

---

## Neden GoodbyeDPI-TR?

| GoodbyeDPI-Turkey sorunu | GoodbyeDPI-TR çözümü |
|---|---|
| Hileler tüm trafiğe uygulanır; oyunlar, bankalar ve devlet siteleri bozulabilir | Varsayılan olarak yalnızca `listeler/` içindeki alan adlarına uygulanır |
| İSS'e göre farklı `.cmd` dosyalarını elle denemek gerekir | `bul` komutu güvenli profilleri ve DNS adaylarını ölçerek en iyisini seçer |
| DNS sorguları tek sunucuya gider; sunucu düşerse internet kesilir | Quad9 (`9953`), OpenDNS (`443`), Yandex (`1253`) doğrudan UDP gecikmesiyle ölçülür |
| Kurulum sonrası bağlantı bozulursa elle onarmak gerekir | Kurulum ve liste güncellemelerinde bağlantı testi ve otomatik geri alma (rollback) vardır |
| Ağ değişiminde veya DNS kopmasında hizmet bozulur | `SYSTEM` bekçi görevi DNS'i ve bağlantıyı izler, gereksiz yeniden başlatma yapmaz |
| Klasör taşınınca hizmet bozulur, kaldırmak zordur | `C:\Program Files\GoodbyeDPI-TR` altına kurulur; `kaldir` ile temizce silinir |
| ZIP içinde doğrulanmamış ikili dosyalar dağıtılır | Resmi ValdikSS paketi indirilir; ZIP ve her ikili dosya SHA-256 ile doğrulanır |

---

## Hızlı Başlangıç

1. [Releases](https://github.com/Bluetwinklez/goodbyedpi-tr/releases) sayfasından son sürüm ZIP dosyasını ve `SHA256SUMS.txt` dosyasını indirin.
2. İndirilen ZIP dosyasını PowerShell'de doğrulayın (özet, `SHA256SUMS.txt` içindeki ZIP satırıyla aynı olmalı):
   ```powershell
   Get-FileHash -Algorithm SHA256 .\GoodbyeDPI-TR-vX.Y.Z.zip
   Get-Content .\SHA256SUMS.txt
   ```
3. Klasöre çıkarıp **`GoodbyeDPI-TR.cmd`** dosyasına çift tıklayın (yönetici izni ister).
4. Menüden **1) Çalışan ayarı bul ve kur (önerilen)** seçeneğini seçin.

Kurulum sonrası araç `C:\Program Files\GoodbyeDPI-TR` altında kalır, Başlat menüsüne (menü ile tek tıkla kullanım için *1 saat duraklat*, *Devam* ve *Durum* kısayolları) ve Programlar ve Özellikler listesine eklenir; indirdiğiniz klasörü silebilirsiniz.

---

### Lantern ile (MSI)

GoodbyeDPI-TR, [Lantern](https://github.com/Bluetwinklez/lantern) kataloğunda da bulunur. Lantern her sürümün `goodbyedpi-tr-X.Y.Z-windows-x64.msi` paketini `SHA256SUMS.txt` ile doğrulayıp kurar. MSI yalnızca yöneticiyi `C:\Program Files\Bluetwinklez\GoodbyeDPI-TR` altına koyar ve Başlat menüsüne *GoodbyeDPI-TR Yöneticisi* kısayolunu ekler; hizmeti kurmaz. Menüyü açıp **1)** seçeneğiyle kurulumu her zamanki gibi yaparsınız. Paket resmi GoodbyeDPI zip'ini değiştirmeden taşır, bu yüzden kurulum onu indirmez (SHA-256 yine doğrulanır). Paketi kaldırmak `kaldir` komutunu da çalıştırır: hizmet, bekçi ve `C:\Program Files\GoodbyeDPI-TR` gider.

## Komutlar

### Kurulum ve Hizmet Yönetimi

| Komut | Yetki | Açıklama |
|---|---|---|
| `.\gdpi-tr.ps1 bul` | Yönetici | Çalışan en hızlı güvenli profili ve DNS sunucusunu bul |
| `.\gdpi-tr.ps1 bul -Onizleme` | Yönetici | Ara ama kaydetme; mevcut ayarla farkı göster |
| `.\gdpi-tr.ps1 kur` | Yönetici | Hizmet ve bekçi görevini kur veya yükselt |
| `.\gdpi-tr.ps1 durum` | Yönetici | Hizmet, bekçi (son değişikliğiyle), profil, canlı erişim durumu ve yeni sürüm bildirimi |
| `.\gdpi-tr.ps1 durum -Json` | Kullanıcı | Yönetici izni ve ağ testi olmadan yapılandırılmış JSON durum |
| `.\gdpi-tr.ps1 duraklat` | Yönetici | Hizmeti yeniden başlatma sonrası da kalıcı duraklat (`Disabled`) |
| `.\gdpi-tr.ps1 duraklat -Dakika 60` | Yönetici | Süreli duraklat (5–1440 dakika); süre dolunca bekçi ilk denetiminde (en geç 15 dakika sonra) hizmeti açar |
| `.\gdpi-tr.ps1 devam` | Yönetici | Duraklatılan hizmeti yeniden etkinleştir |
| `.\gdpi-tr.ps1 doktor` | Yönetici | Çakışan VPN, antivirüs ve diğer DPI yazılımlarını tara |
| `.\gdpi-tr.ps1 rapor` | Kullanıcı | Özel bilgi içermeyen çevrimdışı teşhis JSON raporu üret |
| `.\gdpi-tr.ps1 rapor -IssDahil` | Kullanıcı | Kayıtlı İSS adı ve AS numarasını da ekle (isteğe bağlı) |
| `.\gdpi-tr.ps1 kaldir` | Yönetici | Hizmeti, bekçi görevini ve uygulama dosyalarını güvenle kaldır |
| `.\gdpi-tr.ps1 kaldir -Eski` | Yönetici | Eski `GoodbyeDPI` hizmetini de kaldır |
| `.\gdpi-tr.ps1 kaldir -Temizle` | Yönetici | Bu kullanıcının ölçüm geçmişini de sil |
| `.\gdpi-tr.ps1 guncelle` | Yönetici | Son sürümün MSI'ını indir, `SHA256SUMS.txt` ve MSI kimliğiyle doğrula, kur; kurulu hizmeti ardından `kur` ile yenile (aynı ayar, bağlantı testi ve geri alma). Menüde **14** |
| `.\gdpi-tr.ps1 geri-al` | Yönetici | Önceki profil/DNS ayarına dön (bekçi veya `bul` değişikliğini geri alır; tekrar çalıştırınca bir öncekine gider) |
| `.\gdpi-tr.ps1 gunluk [-Son N]` | Kullanıcı | Bekçi günlüğünün son N satırını göster (varsayılan 50); durdurma ve geri almalar vurgulanır |
| `.\gdpi-tr.ps1 yedekle [-Dosya yol.json]` | Kullanıcı | Profil, DNS seçimi, kapsam, test hedefleri, özel alan adları ve kapalı kategorileri yeni bir dosyaya yedekler (varsayılan: Belgeler). İSS adı ve ölçümler yedeğe girmez; var olan dosyanın üzerine yazılmaz |
| `.\gdpi-tr.ps1 geri-yukle -Dosya yol.json [-Onizleme]` | Yönetici | Yedeği doğrulayıp uygular: profil ve DNS yalnızca yerleşik tablolardan, alan adları tek tek denetlenir, boyut sınırlıdır. `-Onizleme` yalnızca değişiklikleri gösterir; profil/DNS kısmı `geri-al` ile geri alınır |
| `.\gdpi-tr.ps1 profil-paylas` | Kullanıcı | İSS, AS numarası ve çalışan profille doldurulmuş "İSS profil bildirimi" formunun bağlantısını yazar (hiçbir şey otomatik gönderilmez) |
| `.\gdpi-tr.ps1 neden -Hedef ornek.com` | Kullanıcı | Site neden açılmıyor: sistem DNS'i ile şifreli DNS'i (DoH) karşılaştırır, olası engeli (DNS / DPI / IP, yani VPN gerekir / araya girme) ve sonraki adımı söyler |
| `.\gdpi-tr.ps1 test [-Json]` | Kullanıcı | Hedef siteleri test et; `-Json` yapılandırılmış sonuç verir |

### Hız ve Bağlantı Teşhisi (`hiz`)

Tüm `hiz` kipleri **`-Json`** çıktısını destekler (yalnızca `-AB` yönetici izni gerektirir):

| Komut | Yetki | Açıklama |
|---|---|---|
| `.\gdpi-tr.ps1 hiz [-Tekrar N]` | Kullanıcı | DNS, TCP, TLS, sunucu ve ilk bayt sürelerini ölç (ortanca & p90) |
| `.\gdpi-tr.ps1 hiz -Kaydet` | Kullanıcı | Sayısal özeti yerelde kaydet ve önceki kayıtla karşılaştır |
| `.\gdpi-tr.ps1 hiz -Gecmis` | Kullanıcı | Kayıtlı ölçümleri listele (son 50 kayıt) |
| `.\gdpi-tr.ps1 hiz -DnsSirala` | Kullanıcı | DNS adaylarını doğrudan UDP gecikmesine göre sırala (salt okunur) |
| `.\gdpi-tr.ps1 hiz -Oneriler` | Kullanıcı | Hızı sınırlayabilecek sistem ayarlarını tara (salt okunur) |
| `.\gdpi-tr.ps1 hiz -AB` | Yönetici | Hizmet kapalı ve açıkken aynı hedefleri karşılaştır (kilitli, eski duruma döner) |
| `.\gdpi-tr.ps1 hiz -Indirme` | Kullanıcı | İsteğe bağlı gerçek indirme testi (en çok 5 MB/deneme, `-IndirmeUrl` destekli) |

### Alan Adı Listeleri

| Komut | Yetki | Açıklama |
|---|---|---|
| `.\gdpi-tr.ps1 liste-guncelle` | Yönetici | `turkiye.txt` listesini indir, doğrula ve rollback korumalı uygula |
| `.\gdpi-tr.ps1 alan-listele [-Json]` | Kullanıcı | `listeler/kullanici.txt` içindeki özel alan adlarını listele |
| `.\gdpi-tr.ps1 alan-ekle -Hedef ornek.com` | Yönetici | Özel listeye alan adı ekle ve çalışan hizmeti güvenle yenile (yapıştırılan adres ve Türkçe karakter kabul edilir: `https://www.örnek.com/yol` punycode alan adına çevrilir) |
| `.\gdpi-tr.ps1 alan-sil -Hedef ornek.com` | Yönetici | Özel listeden alan adı kaldır ve çalışan hizmeti güvenle yenile |
| `.\gdpi-tr.ps1 kategori-listele [-Json]` | Kullanıcı | Liste kategorilerini (`sohbet`, `oyun`, `okuma`) ve açık/kapalı durumunu göster |
| `.\gdpi-tr.ps1 kategori-kapat -Kategori oyun` | Yönetici | Kategoriyi etkin listeden çıkar (kayıtlı test hedefi o kategorideyse reddedilir) |
| `.\gdpi-tr.ps1 kategori-ac -Kategori oyun` | Yönetici | Kapatılan kategoriyi geri aç |

> **Etkileşimli menü (`GoodbyeDPI-TR.cmd`):** **1–10** arası seçenekler kurulum, durum, doktor, liste güncelleme, kaldırma, duraklatma (**8**), devam (**9**) ve gizlilik raporunu (**10**) sunar. **11** numaralı seçenek **Hız ve Teşhis alt menüsünü**, **12** numaralı seçenek **Alan Adı Listeleri alt menüsünü** (özel liste ve kategoriler) açar, **13** önceki profil/DNS ayarına döner, **14** son sürümü indirip kurar.

`durum` ve menüdeki yeni sürüm denetimini kapatmak için `GDPI_TR_GUNCELLEME_DENETIMI=0` ayarlayın. Denetim yalnızca bildirir; hiçbir şey indirmez veya kurmaz.

---

## Nasıl Çalışır?

1. **Kapsamlı liste ve özel alan adları:** İşlem varsayılan olarak yalnızca `listeler/turkiye.txt` ve `listeler/kullanici.txt` içindeki alan adlarına uygulanır. Özel siteleri `alan-ekle` / `alan-sil` / `alan-listele` ile (veya menü **12**'den) yönetebilirsiniz. Yeniden kurulum `kullanici.txt` dosyanızı korur. `-Genel` seçeneği tüm trafiği etkilediği için önerilmez.
2. **Gecikme tabanlı DNS seçimi:** Standart dışı porttaki DNS adayları (Quad9 `9953`, OpenDNS `443`, Yandex `1253`) işletim sistemi önbelleği olmadan doğrudan UDP ile ölçülür; engel IP'si (`195.175.254.x`) döndürenler elenir ve en düşük ortanca gecikmeli sunucu seçilir. Kayıtlı sunucu en iyiden **%20 + 15 ms**'den fazla yavaş değilse değiştirilmez.
3. **Ölçüme dayalı güvenli profil seçimi:** İlk çalışan profilden sonra en fazla iki güvenli profil daha denenir (riskli `--set-ttl` profillerine gereksiz geçilmez). Başka bir profil en az **30 ms ve %20** daha hızlı değilse en güvenli çalışan profil korunur.
4. **Bekçi görevi (`GoodbyeDPI-TR Bekci`):** `SYSTEM` hesabıyla açılışta, 15 dakikada bir ve ağ değişiminde çalışır (`C:\Program Files\GoodbyeDPI-TR\veri\bekci.log`):
   - Ağ bağlantısı yoksa hiçbir şeye dokunmaz.
   - DNS sunucusunu yalnızca **3 ardışık** denemede yanıt alınamazsa değiştirir.
   - Düzenli profil taraması mevcut profil ve DNS ile aynı sonucu verirse hizmeti gereksiz yeniden başlatmaz.
   - Hizmet duraklatılmışsa (`duraklat` / menü **8**) yeniden başlatma sonrası da `Disabled` kalır ve bekçi denetimleri atlar. Tek istisna süreli duraklatmadır (`duraklat -Dakika N` veya menü **8**'de süre): süre dolunca bekçi hizmeti açar ve değişikliği kaydeder.
   - Liste güncellemeleri günde bir denenir; hata olursa 1 saat sonra yeniden denenir ve başarısızlıkta eski listeler geri yüklenir.

### Hız Ölçümü Notları
- `hiz` bir hat hızı testi değildir ve bant genişliğinizi artırmaz. Yalnızca **30 ms ve %20** üzerindeki farklar "daha hızlı" / "daha yavaş" olarak işaretlenir; daha küçük farklar ölçüm gürültüsü sayılır.
- `-Kaydet`, yalnızca sayısal özetleri (IP veya yol olmadan) `%LOCALAPPDATA%\GoodbyeDPI-TR\olcumler.json` dosyasına yazar; bekçi bu kullanıcı dosyasını okumaz. `durum -Json` son ölçümü `SonOlcum` alanında verir.
- `hiz -AB` ortak işlem kilidi (`Invoke-KilitliIslem`) içinde çalışır; kurulu olmayan veya duraklatılmış hizmette reddeder, hata/kesinti durumunda bile `finally` bloğunda hizmeti ilk haline döndürür.
- `hiz -Indirme` tamamen isteğe bağlıdır, deneme başına en çok **5 MB** / **20 sn** sınırla doğrudan `NUL`'a akar (diske yazmaz) ve `-IndirmeUrl` için yalnızca geçerli `https://` adreslerini kabul eder.

---

## Güvenlik ve Kurtarma

- **İkili doğrulama:** Resmi `ValdikSS/GoodbyeDPI` arşivi ve içindeki her dosya sabitlenmiş SHA-256 özetleriyle doğrulanır.
- **Kısıtlı kurulum klasörü:** Ayarlar ve günlük `C:\Program Files\GoodbyeDPI-TR\veri` altında tutulur (yalnızca yöneticiler yazabilir).
- **Atomik JSON ve `.bak` yedeği:** Her ayar yazımında son geçerli nesne `.bak` dosyasında saklanır; ana dosya bozulursa yedekten uyarıyla okunur.
- **Çakışma ve ortak sürücü koruması:** `bul` ve `kur`, başka `goodbyedpi.exe` süreçlerini veya eski `GoodbyeDPI` hizmetini izinsiz durdurmaz. `kaldir` kendi hizmetini, görevini ve dosyalarını (`bin` dahil) siler; kullanımdaki dosyalar bir sonraki yeniden başlatmada silinir. Başka araçların WinDivert kayıtlarına dokunulmaz.
- **Gizlilik korumalı teşhis (`rapor`):** Yalnızca sürüm, hizmet/bekçi durumu, profil, DNS sağlayıcı adı ve alan adı sayısını içerir; **IP adresi, kullanıcı adı, tam dosya yolu, hedef alan adı veya ham günlük içermez.**

Ayrıntılar için [SECURITY.md](SECURITY.md) ve [SECURITY_AUDIT.md](SECURITY_AUDIT.md) dosyalarına bakın.

---

## Gizlilik

GoodbyeDPI-TR telemetri göndermez, hesap gerektirmez. Bağlandığı adresler:

| Adres | Ne zaman | Karşı taraf ne öğrenir |
|---|---|---|
| `github.com`, `objects.githubusercontent.com` | `kur`: sabitlenmiş GoodbyeDPI arşivinin indirilmesi; `guncelle`: yeni sürümün indirilmesi | IP adresiniz |
| `raw.githubusercontent.com` | `liste-guncelle` ve bekçinin günlük liste güncellemesi | IP adresiniz |
| `api.github.com` | `durum` ve menü: yeni sürüm denetimi, günde en çok bir kez (`GDPI_TR_GUNCELLEME_DENETIMI=0` ile kapatılır); `guncelle`: her çalıştırmada | IP adresiniz |
| `ipinfo.io` | `bul`/`kur` (ve bekçinin yeniden taraması): bilinen profili önce denemek için İSS'in AS numarası | IP adresiniz ve İSS'iniz |
| Quad9 `9.9.9.10`, OpenDNS `208.67.222.222`, Yandex `77.88.8.8` | `bul`, `kur`, `hiz -DnsSirala` ve bekçi: DNS adaylarının ölçümü | Test alan adları |
| Seçilen DNS sunucusu | Hizmet çalıştığı sürece: listedeki alan adlarının DNS sorguları oraya yönlendirilir | Listedeki alan adları için her DNS sorgusu |
| `1.1.1.1`, `8.8.8.8`, `94.140.14.140` (DNS-over-HTTPS) | `bul`: DPI ölçerken DNS engelini devre dışı bırakmak | Test alan adları |
| Test hedefleri (ör. `discord.com`) | `test`, `bul`, `hiz` ve bekçinin bağlantı denetimi | Normal HTTPS bağlantısı |
| `speed.cloudflare.com` veya `-IndirmeUrl` | Yalnızca `hiz -Indirme` | Normal HTTPS indirmesi |

DNS seçimi: Quad9 (filtresiz) ve OpenDNS ölçülen gecikmeye göre tercih edilir. **Yandex yalnızca son çaredir**; diğerleri yanıt vermezse kullanılır, çünkü Rusya yargı yetkisi altında işletilir. Seçilen sağlayıcıyı `durum` gösterir.

`rapor` yalnızca yerel dosya yazar, hiçbir yere göndermez. Ölçüm geçmişi (`hiz -Kaydet`) `%LOCALAPPDATA%\GoodbyeDPI-TR` altında kalır.

---

## Sınırlar

- Windows 10 (1803+) veya Windows 11, x86/x64 gerekir (dahili `curl.exe`).
- **ARM64 desteklenmez** (WinDivert'in ARM64 sürücüsü yok).
- Discord sesli kanalları UDP kullanır; GoodbyeDPI UDP trafiğine hile uygulamaz.
- `-q` içeren profiller QUIC'i (HTTP/3) tüm sistemde engeller; tarayıcılar TCP'ye geçer.
- WinDivert bir çekirdek sürücüsüdür; bazı anti-cheat sistemleri sürücü yüklüyken oyunu açmayabilir. Oyun açılmazsa `duraklat` sonrası bilgisayarı yeniden başlatın.
- Otomatik testler hizmet ve sürücü çağrılarını mock'lar; gerçek Windows VM sürüm kapısı [docs/VM_TEST_CHECKLIST.md](docs/VM_TEST_CHECKLIST.md) ile izlenir.

---

## Geliştirme

```powershell
# Birim testlerini çalıştır
Invoke-Pester .\tests

# Depo ayarlarıyla PSScriptAnalyzer çalıştır
Invoke-ScriptAnalyzer -Path .\gdpi-tr.ps1 -Settings .\.PSScriptAnalyzerSettings.psd1

# VM doğrulama kanıt betiği (salt okunur)
.\scripts\vm-verify.ps1 -Asama sonrasi -CiktiDizini C:\vm-kanit
```

GitHub Actions her gönderimde Pester 4.10.1, PSScriptAnalyzer 1.23.0 (`Error` + `Warning`), release ZIP + SHA-256 smoke testi, Gitleaks taraması ve `v*` etiketinde `$Script:Surum` tutarlılık doğrulaması çalıştırır.

## Lisans

Bu depodaki betikler [MIT Lisansı](LICENSE) ile lisanslanmıştır. GoodbyeDPI (Apache-2.0) ve WinDivert (LGPL-3.0 / GPL-2.0) kendi lisanslarına tabidir.
