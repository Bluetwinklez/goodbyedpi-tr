<#
  GoodbyeDPI-TR — Türkiye için GoodbyeDPI kurulum ve yönetim aracı.

  Orijinal GoodbyeDPI-Turkey fork'unun sorunlarını giderir:
    - Hileler tüm trafiğe değil, yalnızca listedeki alan adlarına uygulanır
      (oyunlar, bankalar, devlet siteleri bozulmaz).
    - İSS'ine göre çalışan profili ve DNS sunucusunu kendisi bulur.
    - Kurulumdan sonra interneti test eder; bozulursa geri alır.
    - Bekçi görevi DNS'i ve bağlantıyı düzenli denetler, bozulunca onarır.
    - Sabit bir klasöre kurulur, tam olarak kaldırılır.
    - GoodbyeDPI ikili dosyalarını resmi kaynaktan indirip SHA256 ile doğrular.

  Kullanım (yönetici PowerShell):
    .\gdpi-tr.ps1                 menü
    .\gdpi-tr.ps1 bul             çalışan profili ve DNS'i bul
    .\gdpi-tr.ps1 bul -Onizleme   çalışan profili bul ama kaydetme; mevcut ayarla farkı göster
    .\gdpi-tr.ps1 kur             bulunan ayarla hizmet olarak kur
    .\gdpi-tr.ps1 kaldir [-Eski]  tamamen kaldır (-Eski: eski GoodbyeDPI hizmetini de)
    .\gdpi-tr.ps1 kaldir -Temizle kaldır ve bu kullanıcının ölçüm geçmişini de sil
    .\gdpi-tr.ps1 geri-al         önceki profil/DNS ayarına dön (bekçi veya bul değişikliğini geri alır)
    .\gdpi-tr.ps1 yedekle         ayarları ve özel listeyi bir dosyaya yedekle (-Dosya ile yol verilebilir)
    .\gdpi-tr.ps1 geri-yukle -Dosya yedek.json   yedeği doğrulayıp uygula (-Onizleme: yalnızca göster)
    .\gdpi-tr.ps1 durum           hizmet, bekçi ve erişim durumu
    .\gdpi-tr.ps1 duraklat        hizmeti durdur; yeniden açılışta başlatma
    .\gdpi-tr.ps1 duraklat -Dakika 60   süreli duraklat; süre dolunca bekçi hizmeti açar
    .\gdpi-tr.ps1 devam           duraklatılan hizmeti tekrar etkinleştir
    .\gdpi-tr.ps1 doktor          çakışan yazılım ve sorun taraması
    .\gdpi-tr.ps1 rapor           özel bilgileri içermeyen yerel teşhis JSON'u üret
    .\gdpi-tr.ps1 rapor -IssDahil raporuna İSS adı ve AS numarasını da ekle (isteğe bağlı)
    .\gdpi-tr.ps1 test [-Json]    hedef siteleri test et (-Json: yapılandırılmış çıktı)
    .\gdpi-tr.ps1 hiz [-Tekrar N] bağlantı aşamalarının sürelerini ölç (yönetici gerekmez)
    .\gdpi-tr.ps1 hiz -Kaydet     ölçümü kullanıcı klasörüne kaydet ve öncekiyle karşılaştır
    .\gdpi-tr.ps1 hiz -Gecmis     kayıtlı ölçümleri listele
    .\gdpi-tr.ps1 hiz -DnsSirala  DNS sunucu adaylarını gecikmeye göre sırala (hiçbir şeyi değiştirmez)
    .\gdpi-tr.ps1 hiz -Oneriler   hızı sınırlayabilecek sistem ayarlarını listele (salt okunur)
    .\gdpi-tr.ps1 hiz -AB         hizmet kapalı ve açıkken aynı hedefleri ölçüp farkı göster (yönetici gerekir)
    .\gdpi-tr.ps1 hiz -Indirme    isteğe bağlı gerçek indirme verimi testi (örnek başına en çok 5 MB, diske yazmaz)
    .\gdpi-tr.ps1 alan-listele    kullanici.txt içindeki özel alan adlarını listele (yönetici gerekmez)
    .\gdpi-tr.ps1 alan-ekle -Hedef ornek.com   özel listeye alan adı ekle ve etkinleştir
    .\gdpi-tr.ps1 alan-sil -Hedef ornek.com    özel listeden alan adı kaldır ve etkinleştir
    .\gdpi-tr.ps1 kategori-listele              liste kategorilerini ve açık/kapalı durumunu göster
    .\gdpi-tr.ps1 kategori-kapat -Kategori oyun  bir kategoriyi listeden çıkar ve etkinleştir
    .\gdpi-tr.ps1 kategori-ac -Kategori oyun     kapatılan kategoriyi geri aç
    .\gdpi-tr.ps1 liste-guncelle  engelli alan adı listesini GitHub'dan güncelle
    .\gdpi-tr.ps1 guncelle        GitHub'daki yeni sürümün MSI'ını SHA256SUMS.txt ile doğrulayıp kurar
    .\gdpi-tr.ps1 bekci           bekçi görevinin çalıştırdığı denetim (elle gerekmez)
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('menu', 'bul', 'kur', 'kaldir', 'durum', 'duraklat', 'devam', 'doktor', 'test', 'liste-guncelle', 'bekci', 'rapor', 'hiz', 'alan-ekle', 'alan-sil', 'alan-listele', 'kategori-listele', 'kategori-ac', 'kategori-kapat', 'geri-al', 'gunluk', 'neden', 'profil-paylas', 'yedekle', 'geri-yukle', 'guncelle')]
    [string]$Komut = 'menu',
    [switch]$Eski,
    [switch]$Genel,
    [string[]]$Hedef,
    [switch]$Json,
    [ValidateRange(1, 20)]
    [int]$Tekrar = 5,
    [switch]$Kaydet,
    [switch]$Gecmis,
    [switch]$DnsSirala,
    [switch]$Oneriler,
    [switch]$AB,
    [switch]$Indirme,
    [string[]]$IndirmeUrl,
    [string]$Kategori,
    [switch]$IssDahil,
    [switch]$Onizleme,
    [switch]$Temizle,
    [ValidateRange(5, 1440)]
    [int]$Dakika,
    [ValidateRange(1, 1000)]
    [int]$Son = 50,
    [string]$Dosya
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # PS 5.1'de ilerleme çubuğu indirmeyi çok yavaşlatıyor

# --- Sabitler -------------------------------------------------------------

$Script:Surum = '1.2.0'
$Script:HizmetAdi = 'GoodbyeDPI-TR'
$Script:GorevAdi = 'GoodbyeDPI-TR Bekci'
$Script:SistemDizini = [Environment]::SystemDirectory
$Script:ScExe = Join-Path $Script:SistemDizini 'sc.exe'
# ProgramFiles/ProgramData ortam değişkenlerini kullanıcı HKCU\Environment ile değiştirebilir ve
# bu değer yükseltilmiş süreçte de geçerlidir: kurulum (SYSTEM hizmetinin exe'si) kullanıcının
# yazabildiği bir klasöre gidebilirdi. Windows'ta yollar bilinen klasör kaydından okunur.
$Script:WindowsMu = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
$Script:ProgramFilesDizini = if ($Script:WindowsMu) { [Environment]::GetFolderPath('ProgramFiles') } else { $env:ProgramFiles }
$Script:ProgramDataDizini = if ($Script:WindowsMu) { [Environment]::GetFolderPath('CommonApplicationData') } else { $env:ProgramData }
$Script:KurulumDizini = Join-Path $Script:ProgramFilesDizini 'GoodbyeDPI-TR'
# Veriler Program Files altında: yalnızca yöneticiler yazabilir. ProgramData'da normal
# kullanıcılar klasör oluşturabildiği için oradaki dosyalara güvenilemez.
$Script:VeriDizini = Join-Path $Script:KurulumDizini 'veri'
$Script:EskiVeriDizini = Join-Path $Script:ProgramDataDizini 'GoodbyeDPI-TR'   # 1.0.0
$Script:AyarDosyasi = Join-Path $Script:VeriDizini 'ayarlar.json'
$Script:BekciDosyasi = Join-Path $Script:VeriDizini 'bekci.json'
$Script:DuraklatmaDosyasi = Join-Path $Script:VeriDizini 'duraklatma.json'
$Script:EnUzunDuraklatma = New-TimeSpan -Minutes 1440
$Script:KategoriDosyasi = Join-Path $Script:VeriDizini 'kategoriler.json'
# Uygulanan ayarlar değiştikçe önceki ayar burada tutulur (geri-al için, en yenisi başta).
$Script:AyarGecmisiDosyasi = Join-Path $Script:VeriDizini 'ayar-gecmisi.json'
$Script:AyarGecmisiSiniri = 5
# yedekle/geri-yukle dosya biçimi. Yedek kullanıcının seçtiği bir dosyadır; geri yüklenirken
# her değer sabit tablolara ve sınırlara göre yeniden doğrulanır.
$Script:YedekBicimi = 'goodbyedpi-tr-yedek'
$Script:YedekBoyutSiniri = 1MB
$Script:YedekHedefSiniri = 20
$Script:YedekAlanSiniri = 5000
$Script:YedekKategoriSiniri = 64
$Script:KategoriBasligi = '^\s*#\s*\[([A-Za-z0-9-]{1,32})\]\s*$'
$Script:GunlukDosyasi = Join-Path $Script:VeriDizini 'bekci.log'
$Script:KaynakDizini = $PSScriptRoot
$Script:KaldirmaAnahtari = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\GoodbyeDPI-TR'
$Script:Kisayol = Join-Path $Script:ProgramDataDizini 'Microsoft\Windows\Start Menu\Programs\GoodbyeDPI-TR.lnk'
# Sık kullanılan işlemler için ek Başlat menüsü kısayolları (ana kısayolun yanında).
$Script:EkKisayollar = @(
    @{ Ad = 'GoodbyeDPI-TR - 1 saat duraklat'; Arguman = 'duraklat -Dakika 60'; Aciklama = 'Hizmeti 1 saat duraklatır; süre dolunca bekçi açar' }
    @{ Ad = 'GoodbyeDPI-TR - Devam'; Arguman = 'devam'; Aciklama = 'Duraklatılmış hizmeti yeniden açar' }
    @{ Ad = 'GoodbyeDPI-TR - Durum'; Arguman = 'durum'; Aciklama = 'Hizmet, bekçi ve bağlantı durumunu gösterir' }
)
$Script:ListeUrl = 'https://raw.githubusercontent.com/Bluetwinklez/goodbyedpi-tr/main/listeler/turkiye.txt'
$Script:ProjeUrl = 'https://github.com/Bluetwinklez/goodbyedpi-tr'
# Yeni sürüm denetimi (durum ve menü). GDPI_TR_GUNCELLEME_DENETIMI=0 ile kapatılır.
$Script:SurumApiUrl = 'https://api.github.com/repos/Bluetwinklez/goodbyedpi-tr/releases/latest'
$Script:SurumDenetlendi = $false
# MSI paketinin değişmez kimliği (packaging/msi/GoodbyeDPI-TR.wxs). guncelle yalnızca bunu kurar.
$Script:MsiUpgradeCode = '{4E1B7C52-6A0D-4F3B-9C8E-2D5A71B3E9F4}'

# Resmi ValdikSS/GoodbyeDPI sürümü. Zip ve içindeki her dosyanın hash'i elle doğrulandı.
$Script:Paket = @{
    Url    = 'https://github.com/ValdikSS/GoodbyeDPI/releases/download/0.2.3rc3/goodbyedpi-0.2.3rc3-2.zip'
    Sha256 = '37F96B32D050DADCC930A639EBA68E1CCD57ED5C04A5F77DFCA908F01905A4C5'
    Klasor = 'goodbyedpi-0.2.3rc3-2'
    Dosyalar = @{
        'x86_64' = @{
            'goodbyedpi.exe'  = '8D412B094BB9C137FF25BA9A794D1122ECC84BB776DEBFF6C249723A13CC31CD'
            'WinDivert.dll'   = '6110BFA44667405179C3E15E12AF1B62037E447ED59B054B19042032995E6C7E'
            'WinDivert64.sys' = 'E69B5BA3F0CD6CFB2983E442636E7F0B342B61B15264B0328317D4559C82CF50'
        }
        'x86' = @{
            'goodbyedpi.exe'  = '66E202C9FCE9E769E2BC791B7FD6F56F21EAB59F607F4ED0724E0C68C430DD1F'
            'WinDivert.dll'   = '625FFDD95BFABFF32D0E8A95BEABCD303C01C8BBA73B90402D4E84D6E15DD8E5'
            'WinDivert32.sys' = '29CA5CEB59C9C6993A349E82B1FD46078E6F8A302764153AB84FA22E382FCDCA'
            'WinDivert64.sys' = 'E69B5BA3F0CD6CFB2983E442636E7F0B342B61B15264B0328317D4559C82CF50'
        }
    }
}

# Engelli olduğu bilinen test hedefleri ve engelsiz kontrol siteleri.
$Script:VarsayilanHedefler = @('discord.com', 'www.roblox.com')
$Script:KontrolSiteleri = @('www.google.com', 'www.turkiye.gov.tr')
# curl -w biçimi: kod|DNS|TCP|TLS|ilk bayt|toplam|indirme hızı|bayt (süreler başlangıçtan itibaren, saniye).
$Script:HizBicimi = '%{http_code}|%{time_namelookup}|%{time_connect}|%{time_appconnect}|%{time_starttransfer}|%{time_total}|%{speed_download}|%{size_download}'
# Verim yalnızca yeterince büyük örnekte anlamlıdır; küçük sayfalarda bağlantı kurulumu baskın olur.
$Script:HizVerimMinBayt = 65536
# İsteğe bağlı gerçek indirme testi (yalnızca -Indirme verildiğinde kullanılır; diske yazmaz, NUL'a akar).
$Script:IndirmeHedefleri = @('https://speed.cloudflare.com/__down?bytes=5242880')
$Script:IndirmeEnFazlaBayt = 5242880
$Script:IndirmeSureSn = 20
# Ölçüm geçmişi kullanıcıya özeldir (hiz yönetici gerektirmez). Bekçi bu dosyayı okumaz: SYSTEM hesabı
# kullanıcı tarafından yazılabilen veriye güvenmemeli.
$Script:OlcumDosyasi = $null
if ($env:LOCALAPPDATA) { $Script:OlcumDosyasi = Join-Path $env:LOCALAPPDATA 'GoodbyeDPI-TR\olcumler.json' }
$Script:OlcumSemaSurumu = 1
$Script:OlcumEnFazlaKayit = 50
# Karşılaştırmada değişim hem bu kadar ms hem bu kadar yüzde aşılmadıkça "belirgin" sayılmaz.
$Script:OlcumBelirginMs = 30
$Script:OlcumBelirginYuzde = 20

# Güvenliden riskliye sıralı. --set-ttl içerenler siteleri bozabildiği için sonda.
$Script:Profiller = @(
    @{ Ad = 'modern-9';        Arg = '-9' }
    @{ Ad = 'modern-7';        Arg = '-7' }
    @{ Ad = 'modern-6';        Arg = '-6' }
    @{ Ad = 'modern-8';        Arg = '-8' }
    @{ Ad = 'modern-5';        Arg = '-5' }
    @{ Ad = 'sni-bolme';       Arg = '-e 2 --frag-by-sni --reverse-frag --wrong-chksum --max-payload -q' }
    @{ Ad = 'ttl-3';           Arg = '--set-ttl 3' }
    @{ Ad = 'superonline-3';   Arg = '-3 --set-ttl 4' }
    @{ Ad = 'fork-varsayilan'; Arg = '-5 --set-ttl 5' }
)

# İSS'e göre önce denenecek profil (ASN numarası). Yalnızca kanıtı olanlar.
$Script:IssProfilleri = @{
    '9121'  = 'modern-5'        # Türk Telekom: 2026-10-21'de bu araçla doğrulandı
    '34984' = 'superonline-3'   # Superonline: GoodbyeDPI-Turkey #142'de kullanıcı bildirimi
}

# Standart dışı portta dinleyen genel DNS sunucuları (İSS'ler 53'ü yakalıyor).
$Script:DnsAdaylari = @(
    # Türk Telekom hattında 2026-10 itibarıyla doğrulandı; AdGuard 5353 ve OpenDNS 5353 yanıt vermiyor.
    @{ Ad = 'Quad9 (filtresiz)'; V4 = '9.9.9.10';       V6 = '2620:fe::10';        Port = 9953 }
    @{ Ad = 'OpenDNS';           V4 = '208.67.222.222'; V6 = '2620:119:35::35';    Port = 443 }
    # Last resort only: chosen when no other candidate works, even if it is faster (privacy).
    @{ Ad = 'Yandex';            V4 = '77.88.8.8';      V6 = '2a02:6b8::feed:0ff'; Port = 1253; SonCare = $true }
)
# Mevcut DNS sunucusu, en hızlının ortancasının bu çarpan + ms sınırı içindeyse değiştirilmez.
$Script:DnsHisterezisCarpan = 1.2
$Script:DnsHisterezisMs = 15

# DPI ölçümünde DNS engelini devre dışı bırakmak için DoH sunucuları (IP ile, sertifikada IP var).
$Script:DohAdaylari = @('https://1.1.1.1/dns-query', 'https://8.8.8.8/dns-query', 'https://94.140.14.140/dns-query')
$Script:Doh = $null

# Türkiye'deki erişim engeli sayfasının adres bloğu.
$Script:EngelBloklari = @('195.175.254.')

# Bekçinin kendiliğinden yeniden profil araması için bekleme süresi.
$Script:YenidenBulAraligi = New-TimeSpan -Hours 6

# --- Yardımcılar ----------------------------------------------------------

$Script:Sessiz = $false   # bekçi modunda ekrana yazmaz, günlüğe yazar
$Script:JsonModu = $false # -Json modunda etkileşimli metinleri bastırır

function Yaz([string]$Metin, [string]$Renk = 'Gray') {
    if ($Script:JsonModu) { return }
    if ($Script:Sessiz) { Write-Gunluk $Metin.Trim() } else { Write-Host $Metin -ForegroundColor $Renk }
}
function Basari([string]$Metin) { Yaz "  [+] $Metin" 'Green' }
function Uyari([string]$Metin) { Yaz "  [!] $Metin" 'Yellow' }
function Get-GunlukSatirlari([int]$Son = 50) {
    # Bekçi günlüğünün son satırları; dosya yoksa boş dizi.
    if (-not (Test-Path -LiteralPath $Script:GunlukDosyasi)) { return @() }
    return @(Get-Content -LiteralPath $Script:GunlukDosyasi -Tail $Son -Encoding UTF8)
}

function Invoke-Gunluk([int]$Son = 50) {
    Baslik "Bekçi günlüğü (son $Son satır)"
    $satirlar = @(Get-GunlukSatirlari $Son)
    if ($satirlar.Count -eq 0) {
        Yaz '  Günlük henüz yok. Bekçi kurulduktan sonra her denetimde buraya yazar.'
        return
    }
    foreach ($satir in $satirlar) {
        $renk = if ($satir -match 'durdur|başarısız|hata|bozuk|geri alındı') { 'Yellow' } else { 'Gray' }
        Yaz "  $satir" $renk
    }
    Yaz "  Dosya: $Script:GunlukDosyasi" 'DarkGray'
}

function Hata([string]$Metin) { Yaz "  [x] $Metin" 'Red' }
function Baslik([string]$Metin) { Yaz ''; Yaz "== $Metin ==" 'Cyan' }

function Write-Gunluk([string]$Metin) {
    if (-not $Metin) { return }
    try {
        if (-not (Test-Path $Script:VeriDizini)) { return }
        $satir = '{0} {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Metin
        Add-Content -Path $Script:GunlukDosyasi -Value $satir -Encoding UTF8
        # Günlük 1 MB'ı geçerse son 500 satırı tut.
        if ((Get-Item $Script:GunlukDosyasi).Length -gt 1MB) {
            $son = Get-Content $Script:GunlukDosyasi -Tail 500 -Encoding UTF8
            Set-Content $Script:GunlukDosyasi $son -Encoding UTF8
        }
    } catch {
        # Günlük yazma hatası ana işlemi kesmemeli.
        $null = $_
    }
}

function Test-Yonetici {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-YonetimSureci {
    # Windows dışında (test ortamı) WindowsIdentity yoktur; yönetici değil sayılır.
    try { return [bool](Test-Yonetici) } catch { return $false }
}

function Reset-ModulYolu {
    # Yükseltilmiş PowerShell önce Belgeler\WindowsPowerShell\Modules ve kullanıcının PSModulePath
    # değişkenindeki klasörlere bakar; oraya konmuş ScheduledTasks veya NetAdapter adlı bir modül
    # yönetici olarak otomatik yüklenirdi. Yalnızca yöneticilerin yazabildiği klasörler kalır.
    if (-not $Script:WindowsMu) { return }
    $yollar = @(Join-Path $PSHOME 'Modules')
    if ($PSVersionTable.PSEdition -eq 'Core') {
        $yollar += Join-Path $Script:ProgramFilesDizini 'PowerShell\Modules'
        $yollar += Join-Path $Script:SistemDizini 'WindowsPowerShell\v1.0\Modules'
    } else {
        $yollar += Join-Path $Script:ProgramFilesDizini 'WindowsPowerShell\Modules'
    }
    $env:PSModulePath = $yollar -join ';'
}

function Get-Mimari {
    $m = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $m = $env:PROCESSOR_ARCHITEW6432 }
    switch ($m) {
        'AMD64' { return 'x86_64' }
        'x86'   { return 'x86' }
        default { return $null }   # ARM64: WinDivert'in ARM sürücüsü yok
    }
}

function Get-Curl {
    # Git'in değil Windows'un curl'ü: Schannel kullanır, sistem sertifikalarına güvenir.
    $yol = Join-Path $Script:SistemDizini 'curl.exe'
    if (Test-Path $yol) { return $yol }
    return $null
}

function Get-YeniSurum {
    # Yalnızca bildirir; hiçbir şey indirmez veya kurmaz. Her hata sessizce $null döner.
    # Sonuç kullanıcı klasöründe önbelleğe alınır: başarılı denetim 24 saat, başarısız 6 saat
    # geçerlidir. Böylece internet yokken menü her açılışta beklemez.
    if ($env:GDPI_TR_GUNCELLEME_DENETIMI -eq '0') { return $null }
    $onbellek = Read-SurumOnbellegi
    if ($onbellek) { return Get-YeniSurumSonucu $onbellek.etiket $Script:Surum }
    $etiket = Get-SonSurumEtiketi
    Save-SurumOnbellegi $etiket ($null -ne $etiket)
    return Get-YeniSurumSonucu $etiket $Script:Surum
}

function Get-SonSurumEtiketi([int]$Sure = 5) {
    # GitHub'daki son sürümün etiketi (katı doğrulanmış) ya da $null. Önbelleğe bakmaz.
    $curl = Get-Curl
    if (-not $curl) { return $null }
    $cikti = & $curl --disable -s --proto '=https' --max-redirs 0 --connect-timeout 3 -m $Sure `
        -A "GoodbyeDPI-TR/$Script:Surum" -H 'Accept: application/vnd.github+json' $Script:SurumApiUrl 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $cikti) { return $null }
    return Get-SurumEtiketi ($cikti | Out-String)
}

function Test-KullaniciYoluYonlendirmeli([string[]]$Yollar) {
    # Kullanıcı klasörü yönetici yetkisiyle yazılırken bağlantı (junction/symlink) izlenmesin:
    # aynı kullanıcı GoodbyeDPI-TR klasörünü başka bir yere yönlendirip yükseltilmiş yazımı oraya çekebilir.
    # FileSystemInfo.Attributes bağlantının kendisine bakar; kırık bağlantı da yakalanır.
    if (-not $Script:OlcumDosyasi) { return $false }
    foreach ($y in @((Split-Path $Script:OlcumDosyasi)) + @($Yollar)) {
        if (-not $y) { continue }
        $oz = ([IO.FileInfo]$y).Attributes
        if ([int]$oz -ne -1 -and ($oz -band [IO.FileAttributes]::ReparsePoint)) { return $true }
    }
    return $false
}

function Assert-KullaniciYolu([string[]]$Yollar) {
    if (Test-KullaniciYoluYonlendirmeli $Yollar) {
        throw "Kullanıcı veri klasörü bir bağlantı (junction/symlink) içeriyor; güvenlik için yazılmadı: $(Split-Path $Script:OlcumDosyasi)"
    }
}

function Get-KullaniciSurumOnbellekYolu {
    if (-not $Script:OlcumDosyasi) { return $null }
    return Join-Path (Split-Path $Script:OlcumDosyasi) 'surum-denetimi.json'
}

function Get-SurumOnbellekYolu {
    # Yükseltilmiş süreç kullanıcı klasörüne yazmaz: aynı kullanıcının orta bütünlükteki bir
    # süreci klasörü denetimle yazım arasında bir bağlantıyla değiştirip yönetici yazımını başka
    # bir yere çekebilir. Yönetici önbelleği yalnızca yöneticilerin yazabildiği veri klasöründedir.
    if (Test-YonetimSureci) {
        if (-not (Test-Path -LiteralPath $Script:VeriDizini -PathType Container)) { return $null }
        return Join-Path $Script:VeriDizini 'surum-denetimi.json'
    }
    return Get-KullaniciSurumOnbellekYolu
}

function Read-SurumOnbellegi {
    $yol = Get-SurumOnbellekYolu
    if (-not $yol -or -not (Test-Path -LiteralPath $yol -PathType Leaf)) { return $null }
    try {
        $k = ConvertFrom-JsonNesnesi ([IO.File]::ReadAllText($yol, [Text.Encoding]::UTF8))
    } catch {
        Write-Verbose "Sürüm önbelleği okunamadı: $($_.Exception.Message)"
        return $null
    }
    $zaman = ConvertTo-BekciZamani $k.denetim
    if ($null -eq $zaman) { return $null }
    $gecerlilik = if ($k.basarili -eq $true) { New-TimeSpan -Hours 24 } else { New-TimeSpan -Hours 6 }
    $gecen = (Get-Date) - $zaman
    # Gelecek tarihli veya süresi dolmuş kayıt kullanılmaz.
    if ($gecen -lt [TimeSpan]::Zero -or $gecen -gt $gecerlilik) { return $null }
    $etiket = $null
    if ($k.etiket -is [string] -and $k.etiket -match '^v\d{1,4}\.\d{1,4}\.\d{1,4}$') { $etiket = $k.etiket }
    return [pscustomobject]@{ etiket = $etiket }
}

function Save-SurumOnbellegi([string]$Etiket, [bool]$Basarili) {
    $yol = Get-SurumOnbellekYolu
    if (-not $yol) { return }
    try {
        if (-not (Test-YonetimSureci)) { Assert-KullaniciYolu @($yol) }
        New-Item -ItemType Directory -Force -Path (Split-Path $yol) | Out-Null
        $json = [pscustomobject]@{ denetim = (Get-Date).ToString('s'); etiket = $(if ($Etiket) { $Etiket } else { $null }); basarili = $Basarili } |
            ConvertTo-Json
        [IO.File]::WriteAllText($yol, $json, [Text.UTF8Encoding]::new($false))
    } catch {
        Write-Verbose "Sürüm önbelleği yazılamadı: $($_.Exception.Message)"
    }
}

function Get-SurumEtiketi([string]$Json) {
    try {
        $yanit = ConvertFrom-Json -InputObject $Json -ErrorAction Stop
    } catch {
        Write-Verbose "Sürüm yanıtı çözülemedi: $($_.Exception.Message)"
        return $null
    }
    # Etiket katı biçimde doğrulanır; adres yanıttan değil etiketten kurulur.
    $etiket = [string]$yanit.tag_name
    if ($etiket -notmatch '^v\d{1,4}\.\d{1,4}\.\d{1,4}$') { return $null }
    return $etiket
}

function Get-YeniSurumSonucu([string]$Etiket, [string]$Mevcut) {
    if ($Etiket -notmatch '^v(\d{1,4})\.(\d{1,4})\.(\d{1,4})$') { return $null }
    $yeni = [version]('{0}.{1}.{2}' -f $Matches[1], $Matches[2], $Matches[3])
    if ($yeni -le [version]$Mevcut) { return $null }
    return [pscustomobject]@{ Surum = $Etiket; Adres = "$Script:ProjeUrl/releases/tag/$Etiket" }
}

function Show-YeniSurum {
    if ($Script:SurumDenetlendi) { return }
    $Script:SurumDenetlendi = $true
    $yeni = Get-YeniSurum
    if ($yeni) { Uyari "Yeni sürüm var: $($yeni.Surum) - $($yeni.Adres) ('guncelle' ile kurulur)" }
}

# --- Güncelleme (MSI) -----------------------------------------------------

function Get-GuncellemePaketi([string]$Etiket) {
    if ($Etiket -notmatch '^v(\d{1,4}\.\d{1,4}\.\d{1,4})$') { throw "Geçersiz sürüm etiketi: $Etiket" }
    $surum = $Matches[1]
    $msi = "goodbyedpi-tr-$surum-windows-x64.msi"
    $kok = "$Script:ProjeUrl/releases/download/$Etiket"
    return [pscustomobject]@{ Surum = $surum; Msi = $msi; MsiUrl = "$kok/$msi"; OzetUrl = "$kok/SHA256SUMS.txt" }
}

function Get-OzetDegeri([string]$Metin, [string]$Ad) {
    # sha256sum biçimi: "<64 hex>  <ad>" (ikili kipte "*<ad>"). Ad tam bir kez geçmeli.
    $bulunan = @(foreach ($satir in ($Metin -split "`r?`n")) {
        if ($satir -match ('^([0-9a-fA-F]{64}) [ *]' + [regex]::Escape($Ad) + '$')) { $Matches[1].ToLowerInvariant() }
    })
    if ($bulunan.Count -ne 1) { return $null }
    return $bulunan[0]
}

function Invoke-GuncellemeIndirmesi([string]$Url, [string]$Hedef, [int64]$EnFazlaBayt) {
    # GitHub indirmeleri objects.githubusercontent.com'a yönlenir; yalnızca https izlenir.
    $curl = Get-Curl
    if (-not $curl) { throw 'Windows curl.exe bulunamadı; güncelleme indirilemedi.' }
    & $curl --disable -sSfL --proto '=https' --proto-redir '=https' --max-redirs 5 --connect-timeout 10 -m 300 `
        --max-filesize $EnFazlaBayt -A "GoodbyeDPI-TR/$Script:Surum" -o $Hedef $Url 2>$null
    if ($LASTEXITCODE -ne 0) { throw "İndirilemedi ($LASTEXITCODE): $Url" }
}

function Get-MsiOzelligi($Veritabani, [string]$Ad) {
    $gorunum = $Veritabani.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $Veritabani, @([string]"SELECT Value FROM Property WHERE Property='$Ad'"))
    try {
        $null = $gorunum.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $gorunum, $null)
        $satir = $gorunum.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $gorunum, $null)
        if (-not $satir) { return $null }
        return [string]$satir.GetType().InvokeMember('StringData', 'GetProperty', $null, $satir, @([int]1))
    } finally {
        $null = $gorunum.GetType().InvokeMember('Close', 'InvokeMethod', $null, $gorunum, $null)
    }
}

function Test-MsiKimligi([string]$Yol, [string]$Surum) {
    # Hash'i tutan paket yine de bu programın beklenen sürümü olmalı.
    $kurucu = New-Object -ComObject WindowsInstaller.Installer
    $vt = $kurucu.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $kurucu, @([string]$Yol, [int]0))
    try {
        $beklenen = [ordered]@{ ProductName = 'GoodbyeDPI-TR'; Manufacturer = 'Bluetwinklez'; ProductVersion = $Surum; UpgradeCode = $Script:MsiUpgradeCode }
        foreach ($ad in $beklenen.Keys) {
            if ((Get-MsiOzelligi $vt $ad) -ne $beklenen[$ad]) { return $false }
        }
        return $true
    } finally {
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($vt)
    }
}

function Invoke-Msiexec([string]$Msi) {
    $p = Start-Process -FilePath (Join-Path $Script:SistemDizini 'msiexec.exe') -ArgumentList @('/i', "`"$Msi`"", '/passive', '/norestart') -Wait -PassThru
    return $p.ExitCode
}

function Invoke-Guncelle {
    Baslik 'Güncelleme'
    $etiket = Get-SonSurumEtiketi -Sure 15
    if (-not $etiket) { throw 'Son sürüm bilgisi alınamadı (internet veya GitHub erişimi yok).' }
    if (-not (Get-YeniSurumSonucu $etiket $Script:Surum)) {
        Basari "Zaten güncel ($Script:Surum; GitHub'daki son sürüm $etiket)."
        return $false
    }
    $paket = Get-GuncellemePaketi $etiket
    Yaz "  $etiket indiriliyor..."
    $dizin = Join-Path ([IO.Path]::GetTempPath()) ('gdpi-guncelle-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dizin | Out-Null
    try {
        $ozetYolu = Join-Path $dizin 'SHA256SUMS.txt'
        Invoke-GuncellemeIndirmesi $paket.OzetUrl $ozetYolu 65536
        $beklenen = Get-OzetDegeri ([IO.File]::ReadAllText($ozetYolu)) $paket.Msi
        if (-not $beklenen) { throw "SHA256SUMS.txt, $($paket.Msi) için tek bir özet içermiyor." }
        $msi = Join-Path $dizin $paket.Msi
        Invoke-GuncellemeIndirmesi $paket.MsiUrl $msi 64MB
        # Dosya doğrulamadan kuruluma kadar açık tutulur: başkası yazamaz, silemez, değiştiremez.
        $kilit = [IO.File]::Open($msi, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        try {
            $sha = [Security.Cryptography.SHA256]::Create()
            try {
                $gercek = ([BitConverter]::ToString($sha.ComputeHash($kilit))).Replace('-', '').ToLowerInvariant()
            } finally {
                $sha.Dispose()
            }
            if ($gercek -ne $beklenen) { throw "İndirilen paketin SHA-256'sı tutmuyor ($gercek). Kurulmadı." }
            if (-not (Test-MsiKimligi $msi $paket.Surum)) { throw 'Paketin kimliği (ad, yayımcı, sürüm, UpgradeCode) beklenen gibi değil. Kurulmadı.' }
            Yaz '  Paket doğrulandı; Windows Installer çalışıyor...'
            $kod = Invoke-Msiexec $msi
        } finally {
            $kilit.Dispose()
        }
        if ($kod -eq 1602) { throw 'Güncelleme iptal edildi.' }
        if ($kod -notin 0, 3010) { throw "Windows Installer başarısız oldu (çıkış kodu $kod)." }
        Basari "GoodbyeDPI-TR $etiket kuruldu."
        if ($kod -eq 3010) { Uyari 'Güncellemeyi tamamlamak için bilgisayarı yeniden başlatın.' }
        return $true
    } finally {
        Remove-Item -LiteralPath $dizin -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Update-HizmetKopyasi {
    # MSI yalnızca yöneticiyi günceller; kurulu hizmetin kopyası yeni yöneticinin "kur"uyla yenilenir
    # (aynı kayıtlı ayar, internet denetimi ve geri alma ile).
    if (-not (Get-Hizmet $Script:HizmetAdi)) { return }
    $yeni = Join-Path $Script:ProgramFilesDizini 'Bluetwinklez\GoodbyeDPI-TR\gdpi-tr.ps1'
    if (-not (Test-Path -LiteralPath $yeni -PathType Leaf)) {
        Uyari "Yeni yönetici bulunamadı: $yeni. Hizmeti menüden 1 ile yenileyin."
        return
    }
    Yaz '  Kurulu hizmet yeni sürümle yenileniyor...'
    & (Join-Path $Script:SistemDizini 'WindowsPowerShell\v1.0\powershell.exe') -NoProfile -ExecutionPolicy Bypass -File $yeni kur
    if ($LASTEXITCODE -ne 0) { throw "Hizmet yenilenemedi ($LASTEXITCODE). Önceki kurulum geri yüklendi; menüden 1 ile yeniden deneyin." }
}

function ConvertFrom-JsonNesnesi([string]$Metin) {
    $nesne = ConvertFrom-Json -InputObject $Metin -ErrorAction Stop
    if ($null -eq $nesne -or $nesne.GetType() -ne [System.Management.Automation.PSCustomObject]) {
        throw 'JSON dosyası bir ayar nesnesi içermeli.'
    }
    return $nesne
}

function Read-Json([string]$Yol, [System.Collections.Generic.List[string]]$Uyarilar) {
    if (-not [IO.File]::Exists($Yol) -and -not [IO.File]::Exists("$Yol.bak")) { return $null }
    if ([IO.File]::Exists($Yol)) {
        $metin = [IO.File]::ReadAllText($Yol, [Text.Encoding]::UTF8)
        try {
            return ConvertFrom-JsonNesnesi $metin
        } catch {
            if (-not [IO.File]::Exists("$Yol.bak")) { throw "Ayar dosyası geçersiz: $Yol" }
        }
    }
    $yedekMetin = [IO.File]::ReadAllText("$Yol.bak", [Text.Encoding]::UTF8)
    try {
        $yedek = ConvertFrom-JsonNesnesi $yedekMetin
    } catch {
        throw "Ayar dosyası ve yedeği kullanılamıyor: $Yol"
    }
    $mesaj = "Son geçerli ayar yedeği kullanılıyor: $Yol.bak"
    if ($null -ne $Uyarilar) { $Uyarilar.Add($mesaj) } else { Uyari $mesaj }
    return $yedek
}

function Save-Json($Nesne, [string]$Yol) {
    # Önce aynı diskte geçici dosyayı tamamla; yarım yazım mevcut ayarı bozmasın.
    $json = $Nesne | ConvertTo-Json -Depth 5
    ConvertFrom-JsonNesnesi $json | Out-Null
    $tamYol = [IO.Path]::GetFullPath($Yol)
    New-Item -ItemType Directory -Force -Path (Split-Path $tamYol) | Out-Null
    $gecici = $tamYol + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($gecici, $json, (New-Object Text.UTF8Encoding($false)))
        if ([IO.File]::Exists($tamYol)) {
            $gecerli = $false
            $onceki = [IO.File]::ReadAllText($tamYol, [Text.Encoding]::UTF8)
            try {
                ConvertFrom-JsonNesnesi $onceki | Out-Null
                $gecerli = $true
            } catch {
                $gecerli = $false
            }
            if ($gecerli) {
                [IO.File]::Replace($gecici, $tamYol, "$tamYol.bak")
            } else {
                # Bozuk ana dosya son geçerli yedeğin üzerine yazılmasın.
                [IO.File]::Replace($gecici, $tamYol, [NullString]::Value)
            }
        } else {
            [IO.File]::Move($gecici, $tamYol)
        }
    } finally {
        if ([IO.File]::Exists($gecici)) { [IO.File]::Delete($gecici) }
    }
}

function Read-Ayarlar([System.Collections.Generic.List[string]]$Uyarilar) {
    return Read-Json $Script:AyarDosyasi $Uyarilar
}
function Save-Ayarlar($Ayarlar) {
    # Profil, DNS veya kapsam değişiyorsa önceki ayar geçmişe eklenir. Geçmiş yazılamazsa
    # ayar yine kaydedilir; geçmiş yalnızca geri-al kolaylığıdır.
    $mevcut = $null
    try { $mevcut = Read-Ayarlar } catch { Write-Verbose "Önceki ayar okunamadı: $($_.Exception.Message)" }
    if ($mevcut -and -not (Test-AyniAyar $mevcut $Ayarlar)) { Add-AyarGecmisi $mevcut }
    Save-Json $Ayarlar $Script:AyarDosyasi
}

function Read-AyarGecmisi {
    try {
        $g = Read-Json $Script:AyarGecmisiDosyasi
    } catch {
        Uyari "Ayar geçmişi okunamadı: $($_.Exception.Message)"
        return @()
    }
    if (-not $g -or -not ($g.PSObject.Properties.Name -contains 'kayitlar')) { return @() }
    return @(@($g.kayitlar) | Where-Object {
        # PowerShell 7 ISO tarihleri DateTime'a çevirir; 5.1 metin bırakır.
        $_ -and $_.ayar -and ($_.tarih -is [string] -or $_.tarih -is [datetime]) -and $_.ayar.profil -is [string]
    } | Select-Object -First $Script:AyarGecmisiSiniri)
}

function Add-AyarGecmisi($Ayar) {
    $yeni = [pscustomobject]@{ tarih = (Get-Date).ToString('s'); ayar = $Ayar }
    $kayitlar = @(@($yeni) + @(Read-AyarGecmisi) | Select-Object -First $Script:AyarGecmisiSiniri)
    try {
        Save-Json ([pscustomobject]@{ kayitlar = $kayitlar }) $Script:AyarGecmisiDosyasi
    } catch {
        Uyari "Ayar geçmişi yazılamadı: $($_.Exception.Message)"
    }
}

# --- Liste ----------------------------------------------------------------

function Test-AlanAdi([string]$Alan) {
    return $Alan -match '^(?=.{2,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9-]{2,63}$'
}

function ConvertTo-AlanAdi([string]$Girdi) {
    # Kullanıcının yapıştırdığı adresi alan adına çevirir: "https://www.Örnek.com.tr/yol?x=1"
    # -> "xn--rnek-zoa.com.tr". GoodbyeDPI kara listesi alt alan adlarını da kapsadığı için
    # baştaki "www." atılır. Sonuç yine Test-AlanAdi ile doğrulanmalıdır.
    $a = ([string]$Girdi).Trim().ToLowerInvariant()
    $a = $a -replace '^[a-z][a-z0-9+.-]*://', ''
    $a = $a -replace '^[^/?#]*@', ''
    $a = $a -replace '[/?#].*$', ''
    $a = $a -replace ':\d{1,5}$', ''
    $a = $a.TrimEnd('.')
    if ($a.StartsWith('www.')) { $a = $a.Substring(4) }
    if ($a -match '[^\x00-\x7F]') {
        try { $a = (New-Object Globalization.IdnMapping).GetAscii($a) } catch { return $a }
    }
    return $a
}

function Read-AlanAdlari([string[]]$Dosyalar, [string[]]$KapaliKategoriler = @()) {
    # "# [kategori]" satırı, sonraki alan adlarını bir sonraki başlığa kadar o kategoriye bağlar.
    # Eski sürümler bu satırı yorum olarak okur; liste biçimi geriye uyumludur.
    $sonuc = New-Object System.Collections.Generic.List[string]
    foreach ($d in $Dosyalar) {
        if (-not (Test-Path $d)) { continue }
        $kategori = $null
        foreach ($satir in Get-Content $d -Encoding UTF8) {
            if ($satir -match $Script:KategoriBasligi) { $kategori = $Matches[1].ToLowerInvariant(); continue }
            if ($kategori -and $KapaliKategoriler -contains $kategori) { continue }
            $s = ($satir -replace '#.*$', '').Trim().ToLowerInvariant()
            if ($s -and -not $sonuc.Contains($s)) { $sonuc.Add($s) }
        }
    }
    return $sonuc.ToArray()
}

function Get-ListeKategorileri([string[]]$Dosyalar) {
    # Kategori adı -> alan adları. Başlıksız alan adları kategorisizdir ve her zaman açıktır.
    $sonuc = [ordered]@{}
    foreach ($d in $Dosyalar) {
        if (-not (Test-Path $d)) { continue }
        $kategori = $null
        foreach ($satir in Get-Content $d -Encoding UTF8) {
            if ($satir -match $Script:KategoriBasligi) {
                $kategori = $Matches[1].ToLowerInvariant()
                if (-not $sonuc.Contains($kategori)) { $sonuc[$kategori] = New-Object System.Collections.Generic.List[string] }
                continue
            }
            $s = ($satir -replace '#.*$', '').Trim().ToLowerInvariant()
            if ($kategori -and $s -and -not $sonuc[$kategori].Contains($s)) { $sonuc[$kategori].Add($s) }
        }
    }
    return $sonuc
}

function Get-KapaliKategoriler([System.Collections.Generic.List[string]]$Uyarilar) {
    # Bozuk veya eksik dosya hiçbir kategoriyi kapatmaz (güvenli varsayılan: tüm liste açık).
    try {
        $k = Read-Json $Script:KategoriDosyasi $Uyarilar
    } catch {
        $mesaj = "Kategori ayarı okunamadı; tüm kategoriler açık kabul edildi: $($_.Exception.Message)"
        if ($null -ne $Uyarilar) { $Uyarilar.Add($mesaj) } else { Uyari $mesaj }
        return @()
    }
    if (-not $k -or -not ($k.PSObject.Properties.Name -contains 'kapali')) { return @() }
    return @(@($k.kapali) | Where-Object { $_ -is [string] -and $_ -match '^[a-z0-9-]{1,32}$' } | Select-Object -Unique)
}

function Get-ListeDosyalari([string]$Kok) {
    $dizin = Join-Path $Kok 'listeler'
    if (-not (Test-Path $dizin)) { return @() }
    return @(Get-ChildItem $dizin -Filter *.txt | Sort-Object Name | ForEach-Object FullName)
}

function Get-KurulumListeKopyalari([string]$Kaynak, [string]$Hedef) {
    foreach ($dosya in Get-ListeDosyalari $Kaynak) {
        $ad = [IO.Path]::GetFileName($dosya)
        $hedefDosya = Join-Path $Hedef $ad
        if ($ad -eq 'kullanici.txt' -and (Test-Path -LiteralPath $hedefDosya)) { continue }
        [pscustomobject]@{ Kaynak = $dosya; Hedef = $hedefDosya }
    }
}

function Write-Liste([string[]]$Kaynaklar, [string[]]$Ekler, [string]$Cikti, [string[]]$KapaliKategoriler) {
    # GoodbyeDPI'ın liste okuyucusu yorum satırı ve BOM tanımaz; temiz ASCII dosya üret.
    # Kayıtlı hedefler (Ekler) kategori kapalı olsa da her zaman listeye girer.
    if ($null -eq $KapaliKategoriler) { $KapaliKategoriler = @(Get-KapaliKategoriler) }
    $alanlar = @(Read-AlanAdlari $Kaynaklar $KapaliKategoriler) + @($Ekler | ForEach-Object { $_.ToLowerInvariant() })
    $alanlar = @($alanlar | Where-Object { $_ -and $_.Length -ge 2 } | Select-Object -Unique)
    $gecersiz = @($alanlar | Where-Object { -not (Test-AlanAdi $_) })
    foreach ($g in $gecersiz) { Uyari "Geçersiz alan adı atlandı: $g" }
    $alanlar = @($alanlar | Where-Object { Test-AlanAdi $_ })
    if (-not $alanlar) { throw 'Alan adı listesi boş.' }
    New-Item -ItemType Directory -Force -Path (Split-Path $Cikti) | Out-Null
    [IO.File]::WriteAllLines($Cikti, [string[]]$alanlar, (New-Object Text.ASCIIEncoding))
    return $Cikti
}

# --- Argümanlar -----------------------------------------------------------

function Get-GdpiArgumanlari {
    param(
        [Parameter(Mandatory)][string]$Profil,
        $Dns,
        [string[]]$ListeDosyalari,
        [switch]$Genel
    )
    $parca = New-Object System.Collections.Generic.List[string]
    $parca.Add($Profil)
    # Büyük veri aktarımlarını (indirme, oyun) atla: CPU ve uyumluluk için.
    if ($Profil -notmatch '--max-payload' -and $Profil -notmatch '-[5-9]\b') { $parca.Add('--max-payload') }
    if (-not $Genel) {
        foreach ($l in $ListeDosyalari) { $parca.Add("--blacklist `"$l`"") }
    }
    if ($Dns) {
        $parca.Add("--dns-addr $($Dns.V4) --dns-port $($Dns.Port)")
        # IPv6 yalnızca test edilip çalıştığı doğrulandıysa yönlendirilir.
        if ($Dns.V6 -and $Dns.V6Etkin) { $parca.Add("--dnsv6-addr $($Dns.V6) --dnsv6-port $($Dns.Port)") }
    }
    return ($parca -join ' ')
}

function Get-SiraliProfiller([string]$Asn) {
    # İSS için bilinen profil varsa başa alınır, diğerlerinin sırası korunur.
    $oncelik = $null
    if ($Asn -and $Script:IssProfilleri.ContainsKey($Asn)) { $oncelik = $Script:IssProfilleri[$Asn] }
    if (-not $oncelik) { return $Script:Profiller }
    return @($Script:Profiller | Where-Object { $_.Ad -eq $oncelik }) + @($Script:Profiller | Where-Object { $_.Ad -ne $oncelik })
}

function Get-Iss {
    # İSS'in ASN'sini öğrenir (yalnızca profil sırası için). Ulaşılamazsa $null.
    $curl = Get-Curl
    if (-not $curl) { return $null }
    $org = & $curl --disable -s --connect-timeout 3 -m 5 https://ipinfo.io/org 2>$null
    if ($LASTEXITCODE -eq 0 -and $org -match '^AS(\d+)\s*(.*)$') { return @{ Asn = $Matches[1]; Ad = $Matches[2].Trim() } }
    return $null
}

# --- DNS ------------------------------------------------------------------

function New-DnsSorgusu([string]$Alan, [uint16]$Kimlik = 0x1234) {
    $b = New-Object System.Collections.Generic.List[byte]
    $b.AddRange([byte[]]@((($Kimlik -shr 8) -band 0xFF), ($Kimlik -band 0xFF), 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0))
    foreach ($etiket in $Alan.TrimEnd('.').Split('.')) {
        $e = [Text.Encoding]::ASCII.GetBytes($etiket)
        $b.Add([byte]$e.Length); $b.AddRange($e)
    }
    $b.AddRange([byte[]]@(0, 0, 1, 0, 1))   # kök, QTYPE=A, QCLASS=IN
    return , $b.ToArray()
}

function Read-DnsCevabi([byte[]]$Veri, [int]$Kimlik = -1, [byte[]]$Sorgu) {
    # A kayıtlarının IPv4 adreslerini döndürür. Kimlik verilirse eşleşmeyen cevap reddedilir.
    # [int] dönüşümleri şart: PowerShell'de byte -shl 8 sonucu byte olarak taşar.
    if ($Veri.Length -lt 12) { return @() }
    if ($Kimlik -ge 0 -and ((([int]$Veri[0] -shl 8) -bor $Veri[1]) -ne $Kimlik)) { return @() }
    # QR=1, standart sorgu, kesilmemiş paket ve NOERROR.
    if (($Veri[2] -band 0xFA) -ne 0x80 -or ($Veri[3] -band 0x0F) -ne 0) { return @() }
    $soru = ([int]$Veri[4] -shl 8) -bor $Veri[5]
    $cevap = ([int]$Veri[6] -shl 8) -bor $Veri[7]
    if ($soru -ne 1) { return @() }
    if ($Sorgu) {
        if ($Sorgu.Length -lt 17 -or $Veri.Length -lt $Sorgu.Length) { return @() }
        # Gönderdiğimiz soru tek ve sıkıştırmasızdır. DNS adında harf büyüklüğü önemsizdir.
        $uzunluk = $Sorgu.Length - 12
        $beklenen = [Text.Encoding]::ASCII.GetString($Sorgu, 12, $uzunluk)
        $gelen = [Text.Encoding]::ASCII.GetString($Veri, 12, $uzunluk)
        if (-not [string]::Equals($beklenen, $gelen, [StringComparison]::OrdinalIgnoreCase)) { return @() }
    }
    $i = 12
    $atla = {
        param($p)
        while ($p -lt $Veri.Length) {
            $u = $Veri[$p]
            if ($u -eq 0) { return $p + 1 }
            if (($u -band 0xC0) -eq 0xC0) {
                if ($p + 1 -ge $Veri.Length) { return -1 }
                $isaret = (([int]$u -band 0x3F) -shl 8) -bor $Veri[$p + 1]
                if ($isaret -lt 12 -or $isaret -ge $p) { return -1 }
                return $p + 2
            }
            if ($u -gt 63) { return -1 }
            $p += $u + 1
        }
        return -1
    }
    $i = & $atla $i
    if ($i -lt 0 -or $i + 4 -gt $Veri.Length) { return @() }
    $i += 4
    $ipler = @()
    for ($a = 0; $a -lt $cevap; $a++) {
        $i = & $atla $i
        if ($i -lt 0 -or $i + 10 -gt $Veri.Length) { return @() }
        $tip = ([int]$Veri[$i] -shl 8) -bor $Veri[$i + 1]
        $sinif = ([int]$Veri[$i + 2] -shl 8) -bor $Veri[$i + 3]
        $uzunluk = ([int]$Veri[$i + 8] -shl 8) -bor $Veri[$i + 9]
        $i += 10
        if ($i + $uzunluk -gt $Veri.Length) { return @() }
        if ($tip -eq 1 -and $sinif -eq 1 -and $uzunluk -eq 4) {
            $ipler += '{0}.{1}.{2}.{3}' -f $Veri[$i], $Veri[$i + 1], $Veri[$i + 2], $Veri[$i + 3]
        }
        $i += $uzunluk
    }
    return $ipler
}

function Test-EngelAdresi([string[]]$Ipler) {
    foreach ($ip in $Ipler) {
        if ($ip -eq '0.0.0.0' -or $ip.StartsWith('127.')) { return $true }
        foreach ($blok in $Script:EngelBloklari) { if ($ip.StartsWith($blok)) { return $true } }
    }
    return $false
}

function Resolve-UdpDns([string]$Sunucu, [int]$Port, [string]$Alan, [int]$ZamanAsimiMs = 2500) {
    $adres = [System.Net.IPAddress]::Parse($Sunucu)
    $istemci = New-Object System.Net.Sockets.UdpClient($adres.AddressFamily)
    try {
        $istemci.Client.ReceiveTimeout = $ZamanAsimiMs
        $rastgele = [Security.Cryptography.RandomNumberGenerator]::Create()
        try {
            $bayt = New-Object byte[] 2
            $rastgele.GetBytes($bayt)
            $kimlik = [BitConverter]::ToUInt16($bayt, 0)
        } finally {
            $rastgele.Dispose()
        }
        $sorgu = New-DnsSorgusu $Alan ([uint16]$kimlik)
        # Bağlı UDP soketi yalnızca seçilen IP ve porttan gelen paketleri kabul eder.
        $istemci.Connect($adres, $Port)
        [void]$istemci.Send($sorgu, $sorgu.Length)
        $uc = New-Object System.Net.IPEndPoint($adres, 0)
        return Read-DnsCevabi ($istemci.Receive([ref]$uc)) $kimlik $sorgu
    } catch {
        return @()
    } finally {
        $istemci.Close()
    }
}

function Test-GenelIPv6 {
    # Makinenin internete çıkan bir IPv6 adresi var mı (tünel bağdaştırıcıları hariç)?
    $adresler = Get-NetIPAddress -AddressFamily IPv6 -ErrorAction SilentlyContinue | Where-Object {
        $_.IPAddress -match '^[23]' -and $_.AddressState -eq 'Preferred' -and
        $_.InterfaceAlias -notmatch 'Teredo|isatap|6to4|Tailscale|WireGuard|Loopback'
    }
    return [bool]$adresler
}

function Test-DnsSunucusu($Aday, [string[]]$Alanlar, [int]$Deneme = 1) {
    # Her hedef için en çok $Deneme kez sorulur; yanıtsız kalan sorgu tekrarlanır (tek bir kayıp UDP
    # paketi sunucuyu "ölü" göstermesin). Engelli adres döndüren sunucu ise hemen elenir.
    foreach ($h in $Alanlar) {
        $tamam = $false
        for ($i = 0; $i -lt [Math]::Max(1, $Deneme) -and -not $tamam; $i++) {
            $ipler = Resolve-UdpDns $Aday.V4 $Aday.Port $h
            if ($ipler) {
                if (Test-EngelAdresi $ipler) { return $false }
                $tamam = $true
            }
        }
        if (-not $tamam) { return $false }
    }
    return $true
}

function Test-AyniAyar($Eski, $Yeni) {
    # Profil araması mevcut ayarla aynı sonucu verdiyse hizmeti yeniden başlatmaya gerek yoktur.
    if ($null -eq $Eski -or $null -eq $Yeni) { return $false }
    if ($Eski.profil -cne $Yeni.profil -or $Eski.arg -cne $Yeni.arg) { return $false }
    if ([bool]$Eski.genel -ne [bool]$Yeni.genel) { return $false }
    $d1 = $Eski.dns
    $d2 = $Yeni.dns
    if ($null -eq $d1 -and $null -eq $d2) { return $true }
    if ($null -eq $d1 -or $null -eq $d2) { return $false }
    return ($d1.V4 -eq $d2.V4) -and ([int]$d1.Port -eq [int]$d2.Port) -and ([bool]$d1.V6Etkin -eq [bool]$d2.V6Etkin)
}

function Measure-DnsAdayi($Aday, [string[]]$Alanlar, [int]$Tekrar = 3) {
    # Sunucuya UDP ile doğrudan sorar; işletim sistemi DNS önbelleği araya girmez.
    # Bir hedefin ilk sorgusu yanıtsız kalırsa aday kullanılamaz sayılır ve ölçüm orada biter
    # (ölü sunucu için zaman aşımı beklemeyi çoğaltmamak için).
    $sureler = New-Object 'System.Collections.Generic.List[double]'
    $denenen = 0
    $basarisiz = 0
    $engelli = $false
    $ilkYanitsiz = $false
    :alanlar foreach ($h in $Alanlar) {
        for ($i = 0; $i -lt $Tekrar; $i++) {
            $denenen++
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $ipler = Resolve-UdpDns $Aday.V4 $Aday.Port $h
            $sw.Stop()
            if (-not $ipler) {
                $basarisiz++
                if ($i -eq 0) { $ilkYanitsiz = $true; break alanlar }
                continue
            }
            if (Test-EngelAdresi $ipler) { $engelli = $true; break alanlar }
            $sureler.Add($sw.Elapsed.TotalMilliseconds)
        }
    }
    $ist = $null
    if ($sureler.Count -gt 0) { $ist = Get-Istatistik $sureler.ToArray() }
    # Sorguların en az yarısı yanıtlanmalı; aralıklı paket kaybı olan sunucu tek başına elenmez.
    $kullanilabilir = (-not $engelli) -and (-not $ilkYanitsiz) -and $null -ne $ist -and ($basarisiz * 2 -le $denenen)
    return [pscustomobject]@{
        Aday = $Aday
        Denenen = $denenen
        Basarisiz = $basarisiz
        Engelli = $engelli
        Kullanilabilir = $kullanilabilir
        Ortanca = $(if ($ist) { $ist.Ortanca } else { $null })
        P90 = $(if ($ist) { $ist.P90 } else { $null })
        Sira = 0
    }
}

function Get-DnsSiralamasi([string[]]$Hedefler, [int]$Tekrar = 3) {
    # Kullanılabilir adaylar ortanca gecikmeye göre sıralanır; eşitlikte aday listesindeki sıra korunur.
    # SonCare adayları (gizlilik gerekçesiyle) her zaman diğerlerinin arkasına konur.
    $sira = 0
    $olcumler = @(foreach ($a in $Script:DnsAdaylari) {
        $o = Measure-DnsAdayi $a $Hedefler $Tekrar
        $o.Sira = $sira++
        $o
    })
    return [pscustomobject]@{
        Kullanilabilir = @($olcumler | Where-Object { $_.Kullanilabilir } |
            Sort-Object @{ Expression = { [bool]$_.Aday.SonCare } }, Ortanca, Sira)
        Kullanilamaz = @($olcumler | Where-Object { -not $_.Kullanilabilir })
    }
}

function Invoke-DnsSiralamasi {
    param([string[]]$Hedefler)
    Baslik 'DNS sunucusu gecikmesi'
    Yaz '  Adaylara UDP ile doğrudan sorulur; sistem DNS önbelleği devrede değildir. Hiçbir ayar değişmez.' 'DarkGray'
    $sira = Get-DnsSiralamasi $Hedefler
    $n = 0
    foreach ($o in $sira.Kullanilabilir) {
        $n++
        $kayip = if ($o.Basarisiz) { " | $($o.Basarisiz)/$($o.Denenen) sorgu yanıtsız" } else { '' }
        $satir = '{0}. {1} ({2}:{3}): ortanca {4:N0} ms, p90 {5:N0} ms{6}' -f $n, $o.Aday.Ad, $o.Aday.V4, $o.Aday.Port, $o.Ortanca, $o.P90, $kayip
        if ($n -eq 1) { Basari $satir } else { Yaz "  $satir" }
    }
    foreach ($o in $sira.Kullanilamaz) {
        $neden = if ($o.Engelli) { 'engelli adres döndürdü' } else { 'yanıt vermedi' }
        Uyari "$($o.Aday.Ad) ($($o.Aday.V4):$($o.Aday.Port)): $neden"
    }
    if (@($sira.Kullanilabilir).Count -eq 0) { Hata 'Kullanılabilir DNS sunucusu bulunamadı.' }
    return $sira
}

function Select-DnsAdayi($Siralama, $Mevcut) {
    # Histerezis: mevcut sunucu hâlâ kullanılabilir ve en iyiden yeterince yavaş değilse değiştirilmez.
    # Böylece küçük ölçüm farkları yüzünden sürekli sunucu değişmez.
    $iyi = @($Siralama.Kullanilabilir)
    if ($iyi.Count -eq 0) { return $null }
    $en = $iyi[0]
    if ($Mevcut) {
        $m = $iyi | Where-Object { $_.Aday.V4 -eq $Mevcut.V4 -and [int]$_.Aday.Port -eq [int]$Mevcut.Port } | Select-Object -First 1
        # Son çare adayı, başka bir aday kullanılabilir olduğunda histerezisle korunmaz.
        $sonCareKorunmaz = $m -and $m.Aday.SonCare -and -not $en.Aday.SonCare
        if ($m -and -not $sonCareKorunmaz -and
            $m.Ortanca -le ($en.Ortanca * $Script:DnsHisterezisCarpan + $Script:DnsHisterezisMs)) { return $m }
    }
    return $en
}

function Find-DnsSunucusu([string[]]$Hedefler, $Mevcut = $null) {
    $ipv6 = Test-GenelIPv6
    $sira = Get-DnsSiralamasi $Hedefler
    foreach ($k in $sira.Kullanilamaz) {
        $neden = if ($k.Engelli) { 'engelli adres döndürdü' } else { 'kullanılamıyor' }
        Uyari "$($k.Aday.Ad) ($($k.Aday.V4):$($k.Aday.Port)) $neden"
    }
    $secilen = Select-DnsAdayi $sira $Mevcut
    if (-not $secilen) { return $null }
    if (@($sira.Kullanilabilir).Count -gt 1) {
        $ozet = @($sira.Kullanilabilir | ForEach-Object { '{0} {1:N0} ms' -f $_.Aday.Ad, $_.Ortanca }) -join ', '
        Yaz "  DNS gecikmesi (ortanca): $ozet" 'DarkGray'
    }
    $aday = $secilen.Aday
    $sonuc = @{ Ad = $aday.Ad; V4 = $aday.V4; V6 = $aday.V6; Port = $aday.Port; V6Etkin = $false }
    if ($ipv6) {
        $ip6 = Resolve-UdpDns $aday.V6 $aday.Port $Hedefler[0]
        $sonuc.V6Etkin = [bool]($ip6 -and -not (Test-EngelAdresi $ip6))
        if (-not $sonuc.V6Etkin) { Uyari "IPv6 DNS ($($aday.V6)) yanıt vermedi; IPv6 DNS yönlendirilmeyecek." }
    }
    return $sonuc
}

# --- Bağlantı testi -------------------------------------------------------

function Get-HttpsSonucu([string]$Alan, [string]$HttpKodu, [int]$CikisKodu, [string]$BaglantiSuresi) {
    $http = 0
    if ($HttpKodu -match '^[1-5]\d\d$') { $http = [int]$HttpKodu }
    $erisim = $CikisKodu -eq 0 -and $http -ge 100
    $durum = 'aktarim'
    $aciklama = "Aktarım tamamlanamadı (curl kodu $CikisKodu)."
    switch ($CikisKodu) {
        0 {
            if ($http -ge 500) {
                $durum = 'sunucu'; $aciklama = "HTTPS yanıtı alındı; sunucu hatası var (HTTP $http)."
            } elseif ($http -ge 400) {
                $durum = 'http'; $aciklama = "HTTPS yanıtı alındı; istek reddedildi (HTTP $http)."
            } elseif ($http -ge 100) {
                $durum = 'erisim'; $aciklama = "HTTPS yanıtı alındı (HTTP $http)."
            } else {
                $durum = 'yanit'; $aciklama = 'Geçerli HTTP yanıtı alınamadı.'
            }
        }
        5 { $durum = 'proxy-dns'; $aciklama = 'Proxy sunucusunun adı çözülemedi.' }
        6 { $durum = 'dns'; $aciklama = 'Hedefin DNS adı çözülemedi.' }
        7 { $durum = 'baglanti'; $aciklama = 'Sunucuya bağlantı kurulamadı.' }
        28 {
            # TCP bağlantısı kurulduysa zaman aşımı TLS aşamasındadır: SNI tabanlı DPI çoğunlukla
            # ClientHello'yu yanıtsız bırakır. Bu, IP engelinden (bağlantı hiç kurulmaz) ayrıdır.
            $baglanti = ConvertTo-Milisaniye $BaglantiSuresi
            if ($null -ne $baglanti -and $baglanti -gt 0) {
                $durum = 'tls'; $aciklama = 'Sunucuya bağlanıldı ama TLS yanıtı gelmedi (paketler sessizce düşürülüyor olabilir).'
            } else {
                $durum = 'zaman-asimi'; $aciklama = 'İstek zaman aşımına uğradı.'
            }
        }
        35 { $durum = 'tls'; $aciklama = 'TLS bağlantısı kurulamadı.' }
        60 { $durum = 'sertifika'; $aciklama = 'Sunucu sertifikası doğrulanamadı.' }
    }
    return [pscustomobject]@{
        Alan = $Alan
        Erisim = $erisim
        HttpKodu = $http
        CikisKodu = $CikisKodu
        Durum = $durum
        Aciklama = $aciklama
    }
}

function Get-TestSunucusu([string]$Alan) {
    # Hedef yalnızca alan adı veya IP olabilir; URL, yol ve curl seçenekleri reddedilir.
    $ip = $null
    if ([Net.IPAddress]::TryParse($Alan, [ref]$ip)) {
        if ($ip.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetworkV6) { return "[$($ip.ToString())]" }
        return $ip.ToString()
    }
    if (-not (Test-AlanAdi $Alan)) { throw 'Test hedefi geçerli bir alan adı veya IP adresi olmalı.' }
    return $Alan
}

function Invoke-HttpsOlcum([string]$Alan, [string]$DohUrl, [int]$Sure = 8) {
    # Hedefe HTTPS bağlantısı kurulabiliyor mu? DohUrl verilirse DNS engeli devre dışı kalır,
    # yalnızca DPI ölçülür.
    $sunucu = Get-TestSunucusu $Alan
    $curl = Get-Curl
    if (-not $curl) { throw 'Windows curl.exe bulunamadı (Windows 10 1803+ gerekir).' }
    $arg = @('-s', '-o', 'NUL', '-w', '%{http_code}|%{time_connect}', '--connect-timeout', '5', '-m', "$Sure", "https://$sunucu/")
    if ($DohUrl) { $arg = @('--doh-url', $DohUrl) + $arg }
    # --disable ilk argüman olmalı; kullanıcı curlrc ayarları ölçümü değiştirmesin.
    $arg = @('--disable') + $arg
    $cikti = & $curl @arg 2>$null
    $cikisKodu = $LASTEXITCODE
    $parcalar = @(([string]$cikti).Trim() -split '\|')
    $baglanti = if ($parcalar.Count -ge 2) { $parcalar[1] } else { $null }
    return Get-HttpsSonucu $Alan $parcalar[0] $cikisKodu $baglanti
}

function Test-Https([string]$Alan, [string]$DohUrl, [int]$Sure = 8) {
    return (Invoke-HttpsOlcum $Alan $DohUrl $Sure).Erisim
}

# --- Hız ölçümü -----------------------------------------------------------
# Bu bölüm hat hızını değil, hedefe bağlantı aşamalarının sürelerini ölçer. Hiçbir ayarı değiştirmez.

function ConvertTo-Milisaniye($Saniye) {
    # curl süreleri ondalık noktalı saniyedir; kültürden bağımsız çözülür. Geçersizse $null.
    $deger = 0.0
    if ($Saniye -isnot [string] -or
        -not [double]::TryParse($Saniye, [Globalization.NumberStyles]::Float,
            [Globalization.CultureInfo]::InvariantCulture, [ref]$deger) -or
        [double]::IsNaN($deger) -or [double]::IsInfinity($deger) -or $deger -lt 0) { return $null }
    return [Math]::Round($deger * 1000, 1)
}

function Get-HizOlcumuSonucu([string]$Alan, [string]$Cikti, [int]$CikisKodu) {
    $sonuc = [ordered]@{ DnsMs = $null; TcpMs = $null; TlsMs = $null; SunucuMs = $null; IlkBaytMs = $null
        ToplamMs = $null; VerimBps = $null; Bayt = $null }
    $parcalar = @($Cikti.Trim() -split '\|')
    $temel = Get-HttpsSonucu $Alan $parcalar[0] $CikisKodu $(if ($parcalar.Count -ge 3) { $parcalar[2] } else { $null })
    if ($temel.Erisim -and $parcalar.Count -eq 8) {
        $dns = ConvertTo-Milisaniye $parcalar[1]
        $tcp = ConvertTo-Milisaniye $parcalar[2]
        $tls = ConvertTo-Milisaniye $parcalar[3]
        $ilk = ConvertTo-Milisaniye $parcalar[4]
        $top = ConvertTo-Milisaniye $parcalar[5]
        $hiz = 0.0; $bayt = 0.0
        $hizTamam = [double]::TryParse($parcalar[6], [Globalization.NumberStyles]::Float,
            [Globalization.CultureInfo]::InvariantCulture, [ref]$hiz) -and $hiz -ge 0
        $baytTamam = [double]::TryParse($parcalar[7], [Globalization.NumberStyles]::Float,
            [Globalization.CultureInfo]::InvariantCulture, [ref]$bayt) -and $bayt -ge 0
        # Süreler başlangıçtan itibaren birikimlidir; aşama süresi iki ölçümün farkıdır.
        # IP hedefinde DNS ve TLS yoksa curl 0 verir. Sayı olmayan değerler veya imkânsız sıralar
        # (ilk bayt bağlantıdan önce, toplam ilk bayttan önce) bütün süreleri geçersiz kılar.
        $tlsVar = $null -ne $tls -and $tls -gt 0
        $gecerli = $null -ne $dns -and $null -ne $tcp -and $null -ne $tls -and $null -ne $ilk -and $null -ne $top -and
            $ilk -ge $tcp -and $top -ge $ilk -and $dns -le $ilk -and (-not $tlsVar -or ($tls -ge $tcp -and $tls -le $ilk))
        if ($gecerli) {
            $sonuc.DnsMs = $dns
            # Windows curl'de çözümleyici bağlantı başladıktan sonra yanıt verebilir (connect < namelookup).
            # O zaman TCP aşaması ayrı hesaplanamaz; diğer süreler geçerli kalır.
            if ($tcp -ge $dns) { $sonuc.TcpMs = [Math]::Round($tcp - $dns, 1) }
            $onceki = $tcp
            if ($tlsVar) {
                $sonuc.TlsMs = [Math]::Round($tls - $tcp, 1)
                $onceki = $tls
            }
            $sonuc.SunucuMs = [Math]::Round($ilk - $onceki, 1)
            $sonuc.IlkBaytMs = $ilk
            $sonuc.ToplamMs = $top
        }
        if ($hizTamam) { $sonuc.VerimBps = [Math]::Round($hiz, 0) }
        if ($baytTamam) { $sonuc.Bayt = [Math]::Round($bayt, 0) }
    }
    $sonuc.Insert(0, 'Alan', $Alan)
    $sonuc.Insert(1, 'Erisim', $temel.Erisim)
    $sonuc.Insert(2, 'Durum', $temel.Durum)
    $sonuc.Insert(3, 'HttpKodu', $temel.HttpKodu)
    $sonuc.Insert(4, 'Aciklama', $temel.Aciklama)
    return [pscustomobject]$sonuc
}

function Invoke-HizOlcumu([string]$Alan, [int]$Sure = 10, [string]$DohUrl) {
    # DohUrl verilirse (profil seçiminde olduğu gibi) DNS engeli devre dışı kalır; yalnızca bağlantı ölçülür.
    $sunucu = Get-TestSunucusu $Alan
    $curl = Get-Curl
    if (-not $curl) { throw 'Windows curl.exe bulunamadı (Windows 10 1803+ gerekir).' }
    # --range en çok 512 KB ister; sunucu yok sayarsa -m süreyi sınırlar.
    $arg = @('-s', '-o', 'NUL', '-w', $Script:HizBicimi, '--connect-timeout', '5', '-m', "$Sure",
        '--range', '0-524287', "https://$sunucu/")
    if ($DohUrl) { $arg = @('--doh-url', $DohUrl) + $arg }
    # --disable ilk argüman olmalı; kullanıcı curlrc ayarları ölçümü değiştirmesin.
    $arg = @('--disable') + $arg
    $cikti = & $curl @arg 2>$null
    return Get-HizOlcumuSonucu $Alan ([string]$cikti) $LASTEXITCODE
}

function Get-Istatistik([double[]]$Degerler) {
    # Ortanca ve p90 (en yakın sıra). Veri yoksa $null.
    $v = @($Degerler | Sort-Object)
    if ($v.Count -eq 0) { return $null }
    $orta = if ($v.Count % 2 -eq 1) { $v[($v.Count - 1) / 2] } else { ($v[$v.Count / 2 - 1] + $v[$v.Count / 2]) / 2 }
    # Sıra = ceil(0.9 * n); kayan nokta hatası olmasın diye tam sayı aritmetiğiyle.
    $p90 = $v[[Math]::Max(0, [int][Math]::Ceiling((9 * $v.Count) / 10.0) - 1)]
    return [pscustomobject]@{
        Say = $v.Count
        Ortanca = [Math]::Round($orta, 1)
        P90 = [Math]::Round($p90, 1)
        En = $v[0]
        Enfazla = $v[$v.Count - 1]
    }
}

function Get-HizOzeti([string]$Alan, $Olcumler) {
    $olcumler = @($Olcumler)
    $basarili = @($olcumler | Where-Object { $_.Erisim })
    $deger = { param($ad) @($basarili | Where-Object { $null -ne $_.$ad } | ForEach-Object { [double]$_.$ad }) }
    $hatalar = @($olcumler | Where-Object { -not $_.Erisim } | Group-Object Durum |
        ForEach-Object { [pscustomobject]@{ Durum = $_.Name; Say = $_.Count } })
    return [pscustomobject]@{
        Alan = $Alan
        Deneme = $olcumler.Count
        Basarili = $basarili.Count
        Hatalar = $hatalar
        Dns = Get-Istatistik (& $deger 'DnsMs')
        Tcp = Get-Istatistik (& $deger 'TcpMs')
        Tls = Get-Istatistik (& $deger 'TlsMs')
        Sunucu = Get-Istatistik (& $deger 'SunucuMs')
        IlkBayt = Get-Istatistik (& $deger 'IlkBaytMs')
        Verim = Get-Istatistik (& $deger 'VerimBps')
        Bayt = Get-Istatistik (& $deger 'Bayt')
    }
}

function Format-HizOzeti($Ozet) {
    $parca = New-Object 'System.Collections.Generic.List[string]'
    foreach ($a in @(@('DNS', 'Dns'), @('TCP', 'Tcp'), @('TLS', 'Tls'), @('sunucu', 'Sunucu'))) {
        $s = $Ozet.($a[1])
        if ($s) { $parca.Add(('{0} {1:N0} ms' -f $a[0], $s.Ortanca)) }
    }
    if ($Ozet.IlkBayt) { $parca.Add(('ilk bayt {0:N0} ms (p90 {1:N0})' -f $Ozet.IlkBayt.Ortanca, $Ozet.IlkBayt.P90)) }
    if ($Ozet.Verim -and $Ozet.Bayt -and $Ozet.Bayt.Ortanca -ge $Script:HizVerimMinBayt) {
        $parca.Add(('örnek verimi {0:N2} MB/s' -f ($Ozet.Verim.Ortanca / 1MB)))
    }
    # Hedef açılıyor ama hiç süre çıkarılamadıysa bunu sessizce atlama; kullanıcı bilsin.
    if ($Ozet.Basarili -gt 0 -and -not $Ozet.IlkBayt) { $parca.Add('süre okunamadı') }
    return ('{0}: {1}/{2} başarılı' -f $Ozet.Alan, $Ozet.Basarili, $Ozet.Deneme) +
        $(if ($parca.Count) { ' | ' + ($parca -join ' | ') } else { '' })
}

function Invoke-Hiz {
    param([string[]]$Hedefler, [int]$Tekrar = 5)
    Baslik 'Bağlantı süresi ölçümü'
    $liste = @($Hedefler + $Script:KontrolSiteleri | Where-Object { $_ } | Select-Object -Unique)
    Yaz "  Her hedef $Tekrar kez ölçülür; ortanca ve p90 gösterilir. Hedefler: $($liste -join ', ')" 'DarkGray'
    Yaz '  Bu bir hat hızı testi değildir: bağlantı aşamalarının sürelerini ölçer. Kontrol siteleri karşılaştırma içindir.' 'DarkGray'
    $ozetler = @()
    foreach ($h in $liste) {
        $olcumler = @()
        for ($i = 0; $i -lt $Tekrar; $i++) {
            if ($i -gt 0) { Start-Sleep -Milliseconds 200 }
            $olcumler += Invoke-HizOlcumu $h
        }
        $ozet = Get-HizOzeti $h $olcumler
        $ozetler += $ozet
        $satir = Format-HizOzeti $ozet
        if ($ozet.Basarili -eq $ozet.Deneme) { Basari $satir }
        elseif ($ozet.Basarili -gt 0) { Uyari $satir } else { Hata $satir }
        foreach ($hata in $ozet.Hatalar) { Yaz "      $($hata.Say) başarısız: $($hata.Durum)" 'DarkGray' }
    }
    return $ozetler
}

function Compare-HizAb($KapaliOzetler, $AcikOzetler) {
    # Aynı hedefler için hizmet kapalı (A) ve hizmet açık (B) ölçümlerini karşılaştırır.
    foreach ($a in @($AcikOzetler)) {
        $k = @($KapaliOzetler | Where-Object { $_.Alan -eq $a.Alan }) | Select-Object -First 1
        if (-not $k) { continue }
        $kMs = Get-OrtancaDegeri $k.IlkBayt
        $aMs = Get-OrtancaDegeri $a.IlkBayt
        $fark = $null
        $yuzde = $null
        $sonuc = 'karsilastirilamadi'
        if ($k.Basarili -eq 0 -and $a.Basarili -gt 0) {
            $sonuc = 'erisim-acildi'
        } elseif ($k.Basarili -gt 0 -and $a.Basarili -eq 0) {
            $sonuc = 'erisim-kayboldu'
        } elseif ($k.Basarili -eq 0 -and $a.Basarili -eq 0) {
            $sonuc = 'ikisi-de-basarisiz'
        } elseif ($null -ne $kMs -and $null -ne $aMs -and [double]$kMs -gt 0) {
            $fark = [Math]::Round([double]$aMs - [double]$kMs, 1)
            $yuzde = [Math]::Round($fark / [double]$kMs * 100, 0)
            if ([Math]::Abs($fark) -ge $Script:OlcumBelirginMs -and [Math]::Abs($yuzde) -ge $Script:OlcumBelirginYuzde) {
                $sonuc = if ($fark -lt 0) { 'daha-hizli' } else { 'daha-yavas' }
            } else {
                $sonuc = 'belirgin-degil'
            }
        }
        [pscustomobject]@{
            Alan         = $a.Alan
            KapaliMs     = $kMs
            AcikMs       = $aMs
            FarkMs       = $fark
            Yuzde        = $yuzde
            Sonuc        = $sonuc
            KapaliBasari = "$($k.Basarili)/$($k.Deneme)"
            AcikBasari   = "$($a.Basarili)/$($a.Deneme)"
        }
    }
}

function Format-HizAbFarki($Fark) {
    $basari = ''
    if ($Fark.KapaliBasari -ne $Fark.AcikBasari) { $basari = " | başarı $($Fark.KapaliBasari) -> $($Fark.AcikBasari)" }
    switch ($Fark.Sonuc) {
        'erisim-acildi' {
            $sure = if ($null -ne $Fark.AcikMs) { (', ilk bayt {0:N0} ms' -f $Fark.AcikMs) } else { '' }
            return "$($Fark.Alan): erişim açıldı (kapalı $($Fark.KapaliBasari) -> açık $($Fark.AcikBasari)$sure)"
        }
        'erisim-kayboldu' {
            return "$($Fark.Alan): erişim kayboldu (kapalı $($Fark.KapaliBasari) -> açık $($Fark.AcikBasari))"
        }
        'ikisi-de-basarisiz' {
            return "$($Fark.Alan): her iki durumda da erişilemedi (kapalı $($Fark.KapaliBasari), açık $($Fark.AcikBasari))"
        }
        'karsilastirilamadi' {
            return "$($Fark.Alan): karşılaştırılamadı (süre eksik)$basari"
        }
        default {
            $metin = '{0}: ilk bayt {1:N0} -> {2:N0} ms ({3:+0;-0;0}%' -f $Fark.Alan, $Fark.KapaliMs, $Fark.AcikMs, $Fark.Yuzde
            switch ($Fark.Sonuc) {
                'daha-hizli' { $metin += ', daha hızlı)' }
                'daha-yavas' { $metin += ', daha yavaş)' }
                default { $metin += ', fark küçük; ölçüm gürültüsü olabilir)' }
            }
            return $metin + $basari
        }
    }
}

function Invoke-HizAb {
    param([string[]]$Hedefler, [int]$Tekrar = 5)
    $hizmet = Get-Hizmet $Script:HizmetAdi
    if (-not $hizmet) { throw 'GoodbyeDPI-TR hizmeti kurulu değil; A/B ölçümü için önce kurun.' }
    $bilgi = Get-GdpiHizmetBilgisi
    if ($bilgi -and $bilgi.StartMode -eq 'Disabled') {
        throw 'Hizmet duraklatılmış; A/B ölçümü için önce devam komutuyla etkinleştirin.'
    }
    $baslangicAcik = ($hizmet.Status -eq 'Running')
    $kapaliOzetler = @()
    $acikOzetler = @()

    Baslik 'A/B bağlantı ölçümü (hizmet kapalı ve açık)'
    Yaz '  Aynı hedefler hizmet kapalıyken ve açıkken ölçülür; işlem sonunda hizmet eski durumuna döndürülür.' 'DarkGray'

    try {
        if ($baslangicAcik) {
            Yaz '  [1/2] Hizmet açıkken ölçülüyor...' 'Cyan'
            $acikOzetler = @(Invoke-Hiz -Hedefler $Hedefler -Tekrar $Tekrar)
            Yaz '  [2/2] Hizmet geçici olarak durdurulup kapalı durumda ölçülüyor...' 'Cyan'
            Stop-Hizmet $Script:HizmetAdi
            Start-Sleep -Seconds 2
            $kapaliOzetler = @(Invoke-Hiz -Hedefler $Hedefler -Tekrar $Tekrar)
        } else {
            Yaz '  [1/2] Hizmet kapalıyken ölçülüyor...' 'Cyan'
            $kapaliOzetler = @(Invoke-Hiz -Hedefler $Hedefler -Tekrar $Tekrar)
            Yaz '  [2/2] Hizmet geçici olarak başlatılıp açık durumda ölçülüyor...' 'Cyan'
            Start-Service $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet A/B ölçümü için başlatılamadı.' }
            Start-Sleep -Seconds 2
            $acikOzetler = @(Invoke-Hiz -Hedefler $Hedefler -Tekrar $Tekrar)
        }
    } finally {
        $son = Get-Hizmet $Script:HizmetAdi
        if ($baslangicAcik -and $son -and $son.Status -ne 'Running') {
            Start-Service $Script:HizmetAdi -ErrorAction SilentlyContinue
            Wait-HizmetDurumu $Script:HizmetAdi 'Running' | Out-Null
        } elseif (-not $baslangicAcik -and $son -and $son.Status -eq 'Running') {
            Stop-Hizmet $Script:HizmetAdi
        }
    }

    $farklar = @(Compare-HizAb $kapaliOzetler $acikOzetler)
    Baslik 'A/B karşılaştırma özeti (kapalı -> açık)'
    foreach ($f in $farklar) {
        $satir = Format-HizAbFarki $f
        if ($f.Sonuc -in @('erisim-acildi', 'daha-hizli')) { Basari $satir }
        elseif ($f.Sonuc -in @('erisim-kayboldu', 'daha-yavas', 'ikisi-de-basarisiz')) { Uyari $satir }
        else { Yaz "  $satir" }
    }
    return [pscustomobject]@{
        BaslangicDurumu = if ($baslangicAcik) { 'Running' } else { 'Stopped' }
        Kapali          = $kapaliOzetler
        Acik            = $acikOzetler
        Farklar         = $farklar
    }
}

function Test-IndirmeUrl([string]$Url) {
    if (-not $Url -or $Url.Length -gt 512) { return $false }
    if ($Url.StartsWith('-') -or $Url -match '[\s\p{C}]') { return $false }
    $uri = $null
    if (-not [Uri]::TryCreate($Url, [UriKind]::Absolute, [ref]$uri)) { return $false }
    if ($uri.Scheme -ne 'https') { return $false }
    if (-not (Test-AlanAdi $uri.Host)) { return $false }
    return $true
}

function Get-IndirmeOlcumuSonucu([string]$Url, [string]$Cikti, [int]$CikisKodu) {
    $parcalar = @(([string]$Cikti).Trim() -split '\|')
    $http = if ($parcalar.Count -ge 1) { $parcalar[0] } else { '000' }
    $sureMs = if ($parcalar.Count -eq 8) { ConvertTo-Milisaniye $parcalar[5] } else { $null }
    $hiz = 0.0; $bayt = 0.0
    $hizTamam = $parcalar.Count -eq 8 -and [double]::TryParse($parcalar[6], [Globalization.NumberStyles]::Float,
        [Globalization.CultureInfo]::InvariantCulture, [ref]$hiz) -and $hiz -gt 0
    $baytTamam = $parcalar.Count -eq 8 -and [double]::TryParse($parcalar[7], [Globalization.NumberStyles]::Float,
        [Globalization.CultureInfo]::InvariantCulture, [ref]$bayt) -and $bayt -ge 0

    $basarili = $false
    $aciklama = 'İndirme başarısız'
    if ($CikisKodu -ne 0) {
        $aciklama = "curl hatası (çıkış $CikisKodu)"
    } elseif ($http -notin @('200', '206')) {
        $aciklama = "Beklenmeyen HTTP kodu: $http"
    } elseif (-not $baytTamam -or $bayt -lt $Script:HizVerimMinBayt) {
        $aciklama = 'İndirilen örnek verim ölçümü için çok küçük'
    } elseif (-not $hizTamam) {
        $aciklama = 'İndirme hızı okunamadı'
    } else {
        $basarili = $true
        $aciklama = 'Tamam'
    }

    return [pscustomobject]@{
        Url       = $Url
        Basarili  = $basarili
        HttpKodu  = $http
        CikisKodu = $CikisKodu
        Bayt      = if ($baytTamam) { [Math]::Round($bayt, 0) } else { $null }
        SureMs    = $sureMs
        VerimBps   = if ($basarili) { [Math]::Round($hiz, 0) } else { $null }
        Mbps       = if ($basarili) { [Math]::Round(($hiz * 8.0) / 1000000.0, 2) } else { $null }
        MegabaytSn = if ($basarili) { [Math]::Round($hiz / 1MB, 2) } else { $null }
        Aciklama   = $aciklama
    }
}

function Invoke-IndirmeOlcumu([string]$Url, [int]$Sure = $Script:IndirmeSureSn, [int]$EnFazlaBayt = $Script:IndirmeEnFazlaBayt) {
    if (-not (Test-IndirmeUrl $Url)) {
        throw "Geçersiz indirme adresi (yalnızca geçerli https:// URL kabul edilir): $Url"
    }
    $curl = Get-Curl
    if (-not $curl) { throw 'Windows curl.exe bulunamadı (Windows 10 1803+ gerekir).' }
    $sonBayt = [Math]::Max(0, $EnFazlaBayt - 1)
    # --proto/--proto-redir: yönlendirmeler dahil yalnızca HTTPS izinli (file://, http:// vb. reddedilir).
    $arg = @('--disable', '-s', '-L', '--proto', '=https', '--proto-redir', '=https', '--max-redirs', '5',
        '-o', 'NUL', '-w', $Script:HizBicimi,
        '--connect-timeout', '5', '-m', "$Sure", '--range', "0-$sonBayt", $Url)
    $cikti = & $curl @arg 2>$null
    return Get-IndirmeOlcumuSonucu $Url ([string]$cikti) $LASTEXITCODE
}

function Get-IndirmeOzeti([string]$Url, $Olcumler) {
    $olcumler = @($Olcumler)
    $basarili = @($olcumler | Where-Object { $_.Basarili })
    $deger = { param($ad) @($basarili | Where-Object { $null -ne $_.$ad } | ForEach-Object { [double]$_.$ad }) }
    return [pscustomobject]@{
        Url      = $Url
        Deneme   = $olcumler.Count
        Basarili = $basarili.Count
        Mbps       = Get-Istatistik (& $deger 'Mbps')
        MegabaytSn = Get-Istatistik (& $deger 'MegabaytSn')
        Bayt       = Get-Istatistik (& $deger 'Bayt')
        Hatalar  = @($olcumler | Where-Object { -not $_.Basarili } | Select-Object -ExpandProperty Aciklama -Unique)
    }
}

function Format-IndirmeOzeti($Ozet) {
    $parca = New-Object 'System.Collections.Generic.List[string]'
    if ($Ozet.Mbps -and $Ozet.MegabaytSn) {
        $parca.Add(('ortanca {0:N2} Mbps ({1:N2} MB/s, p90 {2:N2} Mbps)' -f $Ozet.Mbps.Ortanca, $Ozet.MegabaytSn.Ortanca, $Ozet.Mbps.P90))
    }
    if ($Ozet.Bayt) {
        $parca.Add(('{0:N2} MB' -f ($Ozet.Bayt.Ortanca / 1MB)))
    }
    return ('{0}: {1}/{2} başarılı' -f $Ozet.Url, $Ozet.Basarili, $Ozet.Deneme) +
        $(if ($parca.Count) { ' | ' + ($parca -join ' | ') } else { '' })
}

function Invoke-IndirmeHiz {
    param([string[]]$Adresler, [int]$Tekrar = 3)
    $liste = @($Adresler | Where-Object { $_ } | Select-Object -Unique)
    if ($liste.Count -eq 0) { $liste = @($Script:IndirmeHedefleri) }
    foreach ($u in $liste) {
        if (-not (Test-IndirmeUrl $u)) {
            throw "Geçersiz indirme adresi (yalnızca geçerli https:// URL kabul edilir): $u"
        }
    }
    Baslik 'İsteğe bağlı indirme verimi testi'
    $mbSinir = [Math]::Round($Script:IndirmeEnFazlaBayt / 1MB, 1)
    Yaz "  Her adres $Tekrar kez ölçülür (deneme başına en çok $mbSinir MB, diske yazılmaz, hiçbir ayar değişmez)." 'DarkGray'
    Yaz "  Hedef adresler: $($liste -join ', ')" 'DarkGray'
    $ozetler = @()
    foreach ($u in $liste) {
        $olcumler = @()
        for ($i = 0; $i -lt $Tekrar; $i++) {
            if ($i -gt 0) { Start-Sleep -Milliseconds 300 }
            $olcumler += Invoke-IndirmeOlcumu $u
        }
        $ozet = Get-IndirmeOzeti $u $olcumler
        $ozetler += $ozet
        $satir = Format-IndirmeOzeti $ozet
        if ($ozet.Basarili -eq $ozet.Deneme) { Basari $satir }
        elseif ($ozet.Basarili -gt 0) { Uyari $satir } else { Hata $satir }
        foreach ($hata in $ozet.Hatalar) { Yaz "      $hata" 'DarkGray' }
    }
    return $ozetler
}

# --- Ölçüm geçmişi --------------------------------------------------------

function Get-OrtancaDegeri($Istatistik) {
    if ($Istatistik) { return $Istatistik.Ortanca }
    return $null
}

function ConvertTo-OlcumKaydi($Ozetler, [int]$Tekrar) {
    # Yalnızca sayısal özetler ve bağlam saklanır: ham curl çıktısı, IP veya yol yok.
    $hizmet = 'Unknown'
    try {
        $bilgi = Get-GdpiHizmetBilgisi
        $hizmet = if ($bilgi) { [string]$bilgi.State } else { 'NotInstalled' }
    } catch {
        $hizmet = 'Unknown'
    }
    $profil = $null
    try {
        $ayar = Read-Ayarlar
        if ($ayar -and $ayar.profil -is [string]) { $profil = $ayar.profil }
    } catch {
        $profil = $null
    }
    $hedefler = @(foreach ($o in @($Ozetler)) {
        $verim = $null
        if ($o.Verim -and $o.Bayt -and $o.Bayt.Ortanca -ge $Script:HizVerimMinBayt) { $verim = $o.Verim.Ortanca }
        [pscustomobject]@{
            Alan = $o.Alan
            Deneme = $o.Deneme
            Basarili = $o.Basarili
            DnsMs = Get-OrtancaDegeri $o.Dns
            TcpMs = Get-OrtancaDegeri $o.Tcp
            TlsMs = Get-OrtancaDegeri $o.Tls
            SunucuMs = Get-OrtancaDegeri $o.Sunucu
            IlkBaytMs = Get-OrtancaDegeri $o.IlkBayt
            IlkBaytP90Ms = $(if ($o.IlkBayt) { $o.IlkBayt.P90 } else { $null })
            VerimBps = $verim
        }
    })
    return [pscustomobject]@{
        Zaman = (Get-Date).ToUniversalTime().ToString('o')
        Tekrar = $Tekrar
        Hizmet = $hizmet
        Profil = $profil
        Hedefler = $hedefler
    }
}

function Test-OlcumKaydi($Kayit) {
    if ($null -eq $Kayit -or $Kayit -is [string] -or $null -eq (ConvertTo-BekciZamani $Kayit.Zaman)) { return $false }
    if ($null -eq $Kayit.Hedefler) { return $false }
    foreach ($h in @($Kayit.Hedefler)) {
        if ($null -eq $h -or $h.Alan -isnot [string] -or $h.Alan.Length -gt 253) { return $false }
        if ($h.Deneme -isnot [int] -and $h.Deneme -isnot [long]) { return $false }
        if ($h.Basarili -isnot [int] -and $h.Basarili -isnot [long]) { return $false }
    }
    return $true
}

function Read-OlcumGecmisi([System.Collections.Generic.List[string]]$Uyarilar) {
    if (-not $Script:OlcumDosyasi) { throw 'Kullanıcı veri klasörü (LOCALAPPDATA) bulunamadı.' }
    try {
        $dosya = Read-Json $Script:OlcumDosyasi $Uyarilar
    } catch {
        throw "Ölçüm geçmişi okunamadı ($Script:OlcumDosyasi). Dosyayı kontrol edin veya silip yeniden ölçün. Ayrıntı: $($_.Exception.Message)"
    }
    if ($null -eq $dosya) { return @() }
    if ($dosya.SemaSurumu -ne $Script:OlcumSemaSurumu) {
        throw "Ölçüm geçmişi şema sürümü desteklenmiyor: $($dosya.SemaSurumu)"
    }
    $kayitlar = @()
    if ($null -ne $dosya.Kayitlar) { $kayitlar = @($dosya.Kayitlar) }
    $gecerli = @($kayitlar | Where-Object { Test-OlcumKaydi $_ })
    if ($gecerli.Count -lt $kayitlar.Count) {
        $mesaj = "Geçersiz $($kayitlar.Count - $gecerli.Count) ölçüm kaydı atlandı."
        if ($null -ne $Uyarilar) { $Uyarilar.Add($mesaj) } else { Uyari $mesaj }
    }
    return @($gecerli | Sort-Object { ConvertTo-BekciZamani $_.Zaman })
}

function Add-OlcumKaydi($Kayit) {
    $yeni = @(@(Read-OlcumGecmisi) + $Kayit)
    if ($yeni.Count -gt $Script:OlcumEnFazlaKayit) {
        $yeni = @($yeni[($yeni.Count - $Script:OlcumEnFazlaKayit)..($yeni.Count - 1)])
    }
    Assert-KullaniciYolu @($Script:OlcumDosyasi, "$Script:OlcumDosyasi.bak")
    Save-Json ([pscustomobject]@{ SemaSurumu = $Script:OlcumSemaSurumu; Kayitlar = $yeni }) $Script:OlcumDosyasi
}

function Compare-OlcumKayitlari($Onceki, $Simdi) {
    # Aynı hedefin önceki ve şimdiki ortanca ilk bayt süresini karşılaştırır. Küçük farklar gürültü sayılır.
    foreach ($h in @($Simdi.Hedefler)) {
        $e = @($Onceki.Hedefler | Where-Object { $_.Alan -eq $h.Alan }) | Select-Object -First 1
        if (-not $e) { continue }
        $sonuc = 'karsilastirilamadi'
        $fark = $null
        $yuzde = $null
        if ($null -ne $e.IlkBaytMs -and $null -ne $h.IlkBaytMs -and [double]$e.IlkBaytMs -gt 0) {
            $fark = [Math]::Round([double]$h.IlkBaytMs - [double]$e.IlkBaytMs, 1)
            $yuzde = [Math]::Round($fark / [double]$e.IlkBaytMs * 100, 0)
            if ([Math]::Abs($fark) -ge $Script:OlcumBelirginMs -and [Math]::Abs($yuzde) -ge $Script:OlcumBelirginYuzde) {
                $sonuc = if ($fark -lt 0) { 'daha-hizli' } else { 'daha-yavas' }
            } else {
                $sonuc = 'belirgin-degil'
            }
        }
        [pscustomobject]@{
            Alan = $h.Alan
            OncekiMs = $e.IlkBaytMs
            SimdiMs = $h.IlkBaytMs
            FarkMs = $fark
            Yuzde = $yuzde
            Sonuc = $sonuc
            OncekiBasari = "$($e.Basarili)/$($e.Deneme)"
            SimdiBasari = "$($h.Basarili)/$($h.Deneme)"
        }
    }
}

function Format-OlcumFarki($Fark) {
    $basari = ''
    if ($Fark.OncekiBasari -ne $Fark.SimdiBasari) { $basari = " | başarı $($Fark.OncekiBasari) -> $($Fark.SimdiBasari)" }
    switch ($Fark.Sonuc) {
        'karsilastirilamadi' { return "$($Fark.Alan): karşılaştırılamadı (süre eksik)$basari" }
        default {
            $metin = '{0}: ilk bayt {1:N0} -> {2:N0} ms ({3:+0;-0;0}%' -f $Fark.Alan, $Fark.OncekiMs, $Fark.SimdiMs, $Fark.Yuzde
            switch ($Fark.Sonuc) {
                'daha-hizli' { $metin += ', daha hızlı)' }
                'daha-yavas' { $metin += ', daha yavaş)' }
                default { $metin += ', fark küçük; ölçüm gürültüsü olabilir)' }
            }
            return $metin + $basari
        }
    }
}

function Save-HizOlcumu($Ozetler, [int]$Tekrar) {
    $kayit = ConvertTo-OlcumKaydi $Ozetler $Tekrar
    if (@($kayit.Hedefler | Where-Object { $_.Basarili -gt 0 }).Count -eq 0) {
        Uyari 'Hiçbir hedef ölçülemedi; kayıt eklenmedi.'
        return $false
    }
    $onceki = @(Read-OlcumGecmisi) | Select-Object -Last 1
    if ($onceki) {
        $zaman = (ConvertTo-BekciZamani $onceki.Zaman).ToLocalTime().ToString('yyyy-MM-dd HH:mm')
        Baslik "Önceki ölçümle karşılaştırma ($zaman)"
        if ($onceki.Hizmet -ne $kayit.Hizmet -or $onceki.Profil -ne $kayit.Profil) {
            Yaz "  Bağlam değişti: hizmet $($onceki.Hizmet) -> $($kayit.Hizmet), profil $($onceki.Profil) -> $($kayit.Profil)" 'Cyan'
        }
        foreach ($f in @(Compare-OlcumKayitlari $onceki $kayit)) {
            $satir = Format-OlcumFarki $f
            if ($f.Sonuc -eq 'daha-hizli') { Basari $satir } elseif ($f.Sonuc -eq 'daha-yavas') { Uyari $satir } else { Yaz "  $satir" }
        }
    }
    Add-OlcumKaydi $kayit
    Basari "Ölçüm kaydedildi: $Script:OlcumDosyasi"
    return $true
}

function Invoke-OlcumGecmisi {
    Baslik 'Ölçüm geçmişi'
    $kayitlar = @(Read-OlcumGecmisi)
    if ($kayitlar.Count -eq 0) { Yaz '  Kayıtlı ölçüm yok. "hiz -Kaydet" ile ekleyebilirsiniz.'; return }
    foreach ($k in @($kayitlar | Select-Object -Last 10)) {
        $zaman = (ConvertTo-BekciZamani $k.Zaman).ToLocalTime().ToString('yyyy-MM-dd HH:mm')
        Yaz ("  {0} | hizmet {1} | profil {2} | tekrar {3}" -f $zaman, $k.Hizmet, $(if ($k.Profil) { $k.Profil } else { '-' }), $k.Tekrar) 'Cyan'
        foreach ($h in @($k.Hedefler)) {
            $ms = if ($null -ne $h.IlkBaytMs) { '{0:N0} ms' -f $h.IlkBaytMs } else { '-' }
            Yaz "      $($h.Alan): ilk bayt $ms ($($h.Basarili)/$($h.Deneme) başarılı)"
        }
    }
}

function Test-Internet {
    foreach ($k in $Script:KontrolSiteleri) { if (Test-Https $k) { return $true } }
    return $false
}

function Test-AgVar {
    # DNS'ten bağımsız temel bağlantı: IP adresiyle HTTPS. Modem bağlantısı koparken yapılan
    # DNS denetimi bütün sunucuları "ölü" gösterip hizmeti boşuna durduruyordu.
    foreach ($ip in @('1.1.1.1', '8.8.8.8')) { if (Test-Https $ip -Sure 5) { return $true } }
    return $false
}

function Find-Doh {
    foreach ($u in $Script:DohAdaylari) {
        if (Test-Https $Script:KontrolSiteleri[0] -DohUrl $u) { return $u }
    }
    return $null
}

function Test-Hedefler([string[]]$Hedefler, [string]$DohUrl) {
    $sonuc = [ordered]@{}
    foreach ($h in $Hedefler) { $sonuc[$h] = Test-Https $h -DohUrl $DohUrl }
    return $sonuc
}

# --- İkili dosyalar -------------------------------------------------------

function Test-IkiliHashleri([string]$Dizin, [string]$Mimari) {
    foreach ($ad in $Script:Paket.Dosyalar[$Mimari].Keys) {
        $yol = Join-Path $Dizin $ad
        if (-not (Test-Path $yol)) { return $false }
        if ((Get-FileHash $yol -Algorithm SHA256).Hash -ne $Script:Paket.Dosyalar[$Mimari][$ad]) { return $false }
    }
    return $true
}

function Get-PaketZipi {
    # Kaynak klasördeki paket\<resmi ad>.zip (MSI kurulumu), yalnızca hash'i sabitle aynıysa.
    $yol = Join-Path $Script:KaynakDizini ('paket\' + $Script:Paket.Klasor + '.zip')
    if (-not (Test-Path -LiteralPath $yol -PathType Leaf)) { return $null }
    if ((Get-FileHash -LiteralPath $yol -Algorithm SHA256).Hash -ne $Script:Paket.Sha256) {
        Uyari "Paketteki GoodbyeDPI zip'inin hash'i tutmuyor, kullanılmadı: $yol"
        return $null
    }
    return $yol
}

function Get-Ikililer {
    # Resmi zip'i indirir, zip'in ve içindeki dosyaların hash'ini doğrular, mimariye uygun klasörü döndürür.
    $mimari = Get-Mimari
    if (-not $mimari) { throw 'Bu işlemci mimarisi desteklenmiyor. WinDivert sürücüsünün ARM64 sürümü yok.' }
    $onbellek = Join-Path $Script:VeriDizini 'onbellek'
    $zip = Join-Path $onbellek 'goodbyedpi.zip'
    $acik = Join-Path $onbellek $Script:Paket.Klasor
    $bin = Join-Path $acik $mimari
    New-Item -ItemType Directory -Force -Path $onbellek | Out-Null

    if (Test-IkiliHashleri $bin $mimari) { return $bin }

    $gecerli = (Test-Path $zip) -and ((Get-FileHash $zip -Algorithm SHA256).Hash -eq $Script:Paket.Sha256)
    if (-not $gecerli) {
        # MSI kurulumu resmi zip'i değiştirmeden yanında taşır; hash'i tutuyorsa indirmeye gerek yok.
        $paketteki = Get-PaketZipi
        if ($paketteki) {
            Copy-Item -LiteralPath $paketteki -Destination $zip -Force
            $gecerli = $true
        }
    }
    if (-not $gecerli) {
        Yaz '  GoodbyeDPI resmi sürümü indiriliyor...'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $Script:Paket.Url -OutFile $zip -UseBasicParsing
        $hash = (Get-FileHash $zip -Algorithm SHA256).Hash
        if ($hash -ne $Script:Paket.Sha256) {
            Remove-Item $zip -Force
            throw "İndirilen dosyanın hash'i tutmuyor ($hash). Dosya değiştirilmiş olabilir, işlem durduruldu."
        }
    }
    if (Test-Path $acik) { Remove-Item $acik -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $onbellek)
    if (-not (Test-IkiliHashleri $bin $mimari)) { throw "Açılan dosyaların hash'i tutmuyor: $bin" }
    return $bin
}

# --- Süreç ve hizmet ------------------------------------------------------

function Start-GdpiGecici([string]$Exe, [string]$Argumanlar) {
    $p = Start-Process -FilePath $Exe -ArgumentList $Argumanlar -WindowStyle Hidden -PassThru
    Start-Sleep -Milliseconds 1500
    if ($p.HasExited) { throw "goodbyedpi.exe hemen kapandı (çıkış kodu $($p.ExitCode)). Argümanlar: $Argumanlar" }
    return $p
}

function Stop-GdpiGecici($Surec) {
    if ($Surec -and -not $Surec.HasExited) {
        Stop-Process -Id $Surec.Id -Force -ErrorAction SilentlyContinue
        $Surec.WaitForExit(5000) | Out-Null
    }
}

function Get-Hizmet([string]$Ad) {
    return Get-Service -Name $Ad -ErrorAction SilentlyContinue
}

function Get-GdpiHizmetBilgisi {
    return Get-CimInstance Win32_Service -Filter "Name='$Script:HizmetAdi'"
}

function Read-DuraklatmaBitisi {
    # Süreli duraklatmanın bitiş zamanı; yoksa, bozuksa veya izin verilen en uzun süreden
    # daha uzaktaysa (sistem saati geri alınmış olabilir) $null döner ve duraklatma süresiz kalır.
    try { $d = Read-Json $Script:DuraklatmaDosyasi } catch { return $null }
    if (-not $d -or -not ($d.PSObject.Properties.Name -contains 'bitis')) { return $null }
    $bitis = ConvertTo-BekciZamani $d.bitis
    if ($null -eq $bitis) { return $null }
    if ($bitis -gt (Get-Date).Add($Script:EnUzunDuraklatma).AddMinutes(1)) { return $null }
    return $bitis
}

function Set-DuraklatmaBitisi($Bitis) {
    if ($null -eq $Bitis) {
        foreach ($yol in $Script:DuraklatmaDosyasi, "$Script:DuraklatmaDosyasi.bak") {
            if ([IO.File]::Exists($yol)) { Remove-Item -LiteralPath $yol -Force }
        }
        return
    }
    Save-Json ([pscustomobject]@{ bitis = $Bitis.ToString('s') }) $Script:DuraklatmaDosyasi
}

function Invoke-Duraklat([int]$Dakika = 0) {
    if (-not (Get-Hizmet $Script:HizmetAdi)) { throw 'GoodbyeDPI-TR kurulu değil.' }
    if ($Dakika -ne 0 -and ($Dakika -lt 5 -or $Dakika -gt $Script:EnUzunDuraklatma.TotalMinutes)) {
        throw "Duraklatma süresi 5 ile $($Script:EnUzunDuraklatma.TotalMinutes) dakika arasında olmalı."
    }
    # Önceki süreli duraklatma, yeni süresiz duraklatmayı kendiliğinden bitirmesin.
    Set-DuraklatmaBitisi $null
    Set-Service -Name $Script:HizmetAdi -StartupType Disabled
    Stop-Hizmet $Script:HizmetAdi
    if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) {
        throw 'Otomatik başlatma kapatıldı ancak hizmet durdurulamadı. Durumu denetleyin.'
    }
    if ($Dakika -gt 0) {
        $bitis = (Get-Date).AddMinutes($Dakika)
        Set-DuraklatmaBitisi $bitis
        Basari "Hizmet $Dakika dakika duraklatıldı. Bekçi $($bitis.ToString('HH:mm')) sonrasındaki ilk denetimde (en geç 15 dakika içinde) yeniden açar."
        return
    }
    Basari 'Hizmet duraklatıldı. Yeniden açmak için devam komutunu kullanın.'
}

function Invoke-Devam {
    $hizmet = Get-GdpiHizmetBilgisi
    if (-not $hizmet) { throw 'GoodbyeDPI-TR kurulu değil.' }
    $duraklatilmis = $hizmet.StartMode -eq 'Disabled'
    if ($duraklatilmis) { Set-Service -Name $Script:HizmetAdi -StartupType Automatic }
    try {
        if ($hizmet.State -ne 'Running') {
            Start-Service $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet başlatılamadı.' }
        }
    } catch {
        $baslatmaHatasi = $_
        if ($duraklatilmis) {
            try {
                Set-Service -Name $Script:HizmetAdi -StartupType Disabled
                Stop-Hizmet $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) { throw 'Hizmet durdurulamadı.' }
            } catch {
                throw "Başlatma başarısız: $($baslatmaHatasi.Exception.Message) Duraklatma geri yüklenemedi: $($_.Exception.Message)"
            }
        }
        throw $baslatmaHatasi
    }
    Set-DuraklatmaBitisi $null
    Basari 'Hizmet çalışıyor.'
}

function Wait-HizmetDurumu([string]$Ad, [string]$Durum, [int]$Saniye = 15) {
    for ($i = 0; $i -lt $Saniye * 2; $i++) {
        $h = Get-Hizmet $Ad
        if ($Durum -eq 'Yok') { if (-not $h) { return $true } }
        elseif ($h -and $h.Status -eq $Durum) { return $true }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

function Stop-Hizmet([string]$Ad) {
    $h = Get-Hizmet $Ad
    if (-not $h -or $h.Status -eq 'Stopped') { return }
    & $Script:ScExe stop $Ad | Out-Null
    $kod = $LASTEXITCODE
    if (-not (Wait-HizmetDurumu $Ad 'Stopped')) {
        throw "$Ad hizmeti durdurulamadı (Windows kodu: $kod)."
    }
}

function Remove-Hizmet([string]$Ad) {
    if (-not (Get-Hizmet $Ad)) { return $false }
    Stop-Hizmet $Ad
    & $Script:ScExe delete $Ad | Out-Null
    $kod = $LASTEXITCODE
    if ($kod -notin 0, 1072) { throw "$Ad hizmeti silinemedi (Windows kodu: $kod)." }
    if (-not (Wait-HizmetDurumu $Ad 'Yok')) {
        throw "$Ad hizmetinin silinmesi bekleniyor. Hizmetler penceresini kapatıp tekrar deneyin veya Windows'u yeniden başlatın."
    }
    return $true
}

function Get-YabanciGdpiSurecleri {
    # Bizim hizmetimize ait olmayan goodbyedpi.exe süreçleri (eski fork'un .cmd pencereleri vb.).
    $bizim = (Get-CimInstance Win32_Service -Filter "Name='$Script:HizmetAdi'" -ErrorAction SilentlyContinue).ProcessId
    return @(Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $bizim })
}

function Test-WinDivertKaydi {
    return [bool](Get-CimInstance Win32_SystemDriver -Filter "Name LIKE 'WinDivert%'")
}

function Get-KurulumSurucusu {
    # Only WinDivert registrations whose driver file lives in this tool's bin folder.
    # Registrations from other tools point to their own .sys files and are never touched.
    $bin = $Script:KurulumDizini.TrimEnd('\') + '\bin\'
    return @(Get-CimInstance Win32_SystemDriver -Filter "Name LIKE 'WinDivert%'" | Where-Object {
        $yol = ([string]$_.PathName).Trim('"') -replace '^\\\?\?\\', '' -replace '^\\\\\?\\', ''
        $yol.StartsWith($bin, [StringComparison]::OrdinalIgnoreCase)
    })
}

function Wait-KurulumSurucusuKalkar([int]$Saniye = 15) {
    # WinDivert marks its own service for deletion and unloads when the last handle closes.
    $bitis = (Get-Date).AddSeconds($Saniye)
    while ($true) {
        if (@(Get-KurulumSurucusu).Count -eq 0) { return $true }
        if ((Get-Date) -ge $bitis) { return $false }
        Start-Sleep -Milliseconds 500
    }
}

function Register-YenidenBaslatmadaSil([string]$Yol) {
    # MoveFileEx(path, NULL, MOVEFILE_DELAY_UNTIL_REBOOT) deletes in-use files at the next boot.
    if (-not ('GdpiTr.DosyaSil' -as [type])) {
        Add-Type -Namespace GdpiTr -Name DosyaSil -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern bool MoveFileEx(string existing, string replacement, int flags);
'@
    }
    $ogeler = @(Get-ChildItem -LiteralPath $Yol -Recurse -Force | Sort-Object { $_.FullName.Length } -Descending)
    foreach ($oge in $ogeler + @(Get-Item -LiteralPath $Yol -Force)) {
        if (-not [GdpiTr.DosyaSil]::MoveFileEx($oge.FullName, $null, 4)) {
            throw "Yeniden başlatmada silme planlanamadı: $($oge.FullName)"
        }
    }
}

function Get-HizmetDnsAyari($Dns) {
    if ($null -eq $Dns) { return }
    $port = 0
    if (($Dns.Port -isnot [int] -and $Dns.Port -isnot [long]) -or
        -not [int]::TryParse([string]$Dns.Port, [ref]$port) -or $port -lt 1 -or $port -gt 65535) {
        throw 'Hizmet ayarındaki DNS portu geçersiz.'
    }
    $v4 = $null
    if ($Dns.V4 -isnot [string] -or -not [Net.IPAddress]::TryParse($Dns.V4, [ref]$v4) -or
        $v4.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) {
        throw 'Hizmet ayarındaki IPv4 DNS adresi geçersiz.'
    }
    if ($null -ne $Dns.V6Etkin -and $Dns.V6Etkin -isnot [bool]) {
        throw 'Hizmet ayarındaki IPv6 seçeneği geçersiz.'
    }
    $sonuc = @{ V4 = $v4.ToString(); Port = $port; V6Etkin = $false }
    if ($Dns.V6Etkin) {
        $v6 = $null
        if ($Dns.V6 -isnot [string] -or -not [Net.IPAddress]::TryParse($Dns.V6, [ref]$v6) -or
            $v6.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetworkV6) {
            throw 'Hizmet ayarındaki IPv6 DNS adresi geçersiz.'
        }
        $sonuc.V6 = $v6.ToString()
        $sonuc.V6Etkin = $true
    }
    return $sonuc
}
# WinDivert paylaşılan bir sistem sürücüsüdür; sahibini doğrulamadan silinmez.
# GoodbyeDPI-TR kaldırması yalnız kendi hizmetini ve dosyalarını temizler.

function Get-HizmetKomutu($Ayar) {
    $profil = $null
    if ($Ayar.profil -is [string]) {
        $profil = $Script:Profiller | Where-Object { $_.Ad -ceq $Ayar.profil } | Select-Object -First 1
    } elseif ($null -eq $Ayar.profil -and $Ayar.arg -is [string]) {
        # Profil adı olmadan kaydedilen ayarlarda yalnızca bilinen argüman dizisini kabul et.
        $profil = $Script:Profiller | Where-Object { $_.Arg -ceq $Ayar.arg } | Select-Object -First 1
    }
    if (-not $profil -or ($null -ne $Ayar.arg -and ($Ayar.arg -isnot [string] -or $Ayar.arg -cne $profil.Arg))) {
        throw 'Hizmet ayarındaki profil geçersiz. Ayarı yeniden oluşturun.'
    }
    if ($null -ne $Ayar.genel -and $Ayar.genel -isnot [bool]) {
        throw 'Hizmet ayarındaki kapsam seçeneği geçersiz.'
    }
    $exe = Join-Path $Script:KurulumDizini 'bin\goodbyedpi.exe'
    $liste = Join-Path $Script:KurulumDizini 'liste.txt'
    $dns = Get-HizmetDnsAyari $Ayar.dns
    $arg = Get-GdpiArgumanlari -Profil $profil.Arg -Dns $dns -ListeDosyalari $liste -Genel:([bool]$Ayar.genel)
    return "`"$exe`" $arg"
}

function Set-HizmetYolu($Hizmet, [string]$Yol) {
    $sonuc = Invoke-CimMethod -InputObject $Hizmet -MethodName Change -Arguments @{ PathName = $Yol }
    if ($null -eq $sonuc.ReturnValue -or $sonuc.ReturnValue -ne 0) {
        throw "Hizmet komutu uygulanamadı (Windows kodu: $($sonuc.ReturnValue))."
    }
}

function Update-HizmetKomutu($Ayar) {
    $komut = Get-HizmetKomutu $Ayar
    $hizmet = Get-GdpiHizmetBilgisi
    if (-not $hizmet -or $hizmet.StartMode -eq 'Disabled' -or $hizmet.State -notin 'Running', 'Stopped') {
        throw 'Hizmet yeni ayarı almaya hazır değil.'
    }
    $calisiyordu = $hizmet.State -eq 'Running'
    $eskiYol = $hizmet.PathName
    $yolDegisikligiDenendi = $false
    try {
        if ($calisiyordu) { Stop-Hizmet $Script:HizmetAdi }
        $yolDegisikligiDenendi = $true
        Set-HizmetYolu $hizmet $komut
        Start-Service $Script:HizmetAdi
        if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet yeni ayarla başlatılamadı.' }
        Start-Sleep -Seconds 3
        if (-not (Test-Internet)) { throw 'Yeni ayarla bağlantı denetimi başarısız.' }
        Save-Ayarlar $Ayar
    } catch {
        $ilkHata = $_
        try {
            if ($yolDegisikligiDenendi) {
                Stop-Hizmet $Script:HizmetAdi
                Set-HizmetYolu $hizmet $eskiYol
            }
            if ($calisiyordu -and (Get-Hizmet $Script:HizmetAdi).Status -ne 'Running') {
                Start-Service $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet önceki ayarla başlatılamadı.' }
            }
        } catch {
            throw "Ayar uygulanamadı: $($ilkHata.Exception.Message) Geri alma başarısız: $($_.Exception.Message)"
        }
        throw $ilkHata
    }
}

# --- Bekçi durumu ---------------------------------------------------------

function Read-BekciDurumu {
    $d = Read-Json $Script:BekciDosyasi
    if (-not $d) { $d = [pscustomobject]@{} }
    # Eski sürümün dosyasında olmayan alanlar da eklenir (PSCustomObject'e olmayan alan atanamaz).
    foreach ($alan in 'ardisikHata', 'sonYenidenBul', 'durduruldu', 'durdurmaNedeni', 'sonListe', 'sonListeDeneme',
        'sonCokusKurtarma', 'sonDegisiklik', 'sonDegisiklikNotu') {
        if (-not ($d.PSObject.Properties.Name -contains $alan)) {
            $d | Add-Member -NotePropertyName $alan -NotePropertyValue $(if ($alan -eq 'ardisikHata') { 0 } else { $null })
        }
    }
    $sayi = 0
    if (($d.ardisikHata -isnot [int] -and $d.ardisikHata -isnot [long]) -or
        -not [int]::TryParse([string]$d.ardisikHata, [ref]$sayi) -or $sayi -lt 0) {
        Uyari 'Bekçi hata sayacı geçersiz; sıfırlandı.'
        $sayi = 0
    }
    $d.ardisikHata = [Math]::Min($sayi, 1000)
    foreach ($alan in 'sonYenidenBul', 'durduruldu', 'sonListe', 'sonCokusKurtarma', 'sonDegisiklik') {
        if ($null -eq $d.$alan) { continue }
        if ($null -eq (ConvertTo-BekciZamani $d.$alan)) {
            Uyari "Bekçi tarih alanı geçersiz; sıfırlandı: $alan"
            $d.$alan = $null
        }
    }
    if ($null -ne $d.durdurmaNedeni -and $d.durdurmaNedeni -notin 'dns', 'internet') {
        Uyari 'Bekçi durdurma nedeni geçersiz; otomatik başlatma kaydı sıfırlandı.'
        $d.durduruldu = $null
        $d.durdurmaNedeni = $null
    }
    if (-not $d.durduruldu) { $d.durdurmaNedeni = $null }
    if ($null -ne $d.sonDegisiklikNotu -and
        ($d.sonDegisiklikNotu -isnot [string] -or $d.sonDegisiklikNotu.Length -gt 200)) {
        $d.sonDegisiklikNotu = $null
    }
    if (-not $d.sonDegisiklik) { $d.sonDegisiklikNotu = $null }
    return $d
}

function Set-BekciDegisikligi($Durum, [string]$Not) {
    # Bekçinin yaptığı son kalıcı değişiklik; durum komutu gösterir.
    # Add-Member -Force: eski veya eksik durum nesnelerinde de alan oluşturulur.
    $Durum | Add-Member -NotePropertyName 'sonDegisiklik' -NotePropertyValue (Get-Date).ToString('s') -Force
    $Durum | Add-Member -NotePropertyName 'sonDegisiklikNotu' -NotePropertyValue $Not -Force
}

function Test-HizmetCokmus($Bilgi) {
    # SCM, beklenmedik çıkışta 1067, hizmete özgü hata ile çıkışta 1066 kaydeder.
    # Kullanıcının veya bekçinin düzgün durdurması 0 bırakır; hiç başlamamış hizmet 1077 bırakır.
    return [bool]($Bilgi -and $Bilgi.StartMode -eq 'Auto' -and $Bilgi.State -ne 'Running' -and
        [int]$Bilgi.ExitCode -in 1066, 1067)
}

function ConvertTo-BekciZamani($Zaman) {
    if ($Zaman -is [datetime]) { return $Zaman }
    if ($Zaman -isnot [string]) { return $null }
    $tarih = [datetime]::MinValue
    if ([datetime]::TryParseExact($Zaman, [string[]]@('s', 'o'),
        [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$tarih)) {
        return $tarih
    }
    return $null
}

function Test-SureGecti($Zaman, [TimeSpan]$Aralik) {
    $tarih = ConvertTo-BekciZamani $Zaman
    if ($null -eq $tarih) { return $true }
    $simdi = Get-Date
    # Sistem saati geri alındığında gelecekte kalan kayıt sonsuz beklemeye yol açmasın.
    if ($tarih -gt $simdi) { return $true }
    return ($simdi - $tarih) -ge $Aralik
}

# --- Komutlar -------------------------------------------------------------

# --- Sistem önerileri (salt okunur) ---------------------------------------
# Hiçbir sistem ayarı değiştirilmez; yalnızca hızı sınırlayabilecek olası nedenler listelenir.
# Bir şey bulunmaması her şeyin yolunda olduğu anlamına gelmez.

$Script:GucTasarrufuPlani = 'a1841308-3541-4fab-bc81-f71556f20b4a'
$Script:TunelBagdastiriciDeseni = 'TAP-Windows|WireGuard|Wintun|OpenVPN|NordLynx|Tailscale|AnyConnect|ZeroTier|Hamachi|WARP|Fortinet|GlobalProtect'

function Get-SistemDurumu {
    # Toplanamayan her bilgi $null kalır; öneri üretilirken atlanır.
    $d = [ordered]@{ FizikselAgBagdastiricilari = $null; TumAgBagdastiricilari = $null; GucPlaniGuid = $null; ProxyAcik = $null }
    try { $d.FizikselAgBagdastiricilari = @(Get-NetAdapter -Physical -ErrorAction Stop) } catch { $d.FizikselAgBagdastiricilari = $null }
    try { $d.TumAgBagdastiricilari = @(Get-NetAdapter -ErrorAction Stop) } catch { $d.TumAgBagdastiricilari = $null }
    try {
        $cikti = [string](& (Join-Path $Script:SistemDizini 'powercfg.exe') /getactivescheme 2>$null)
        $m = [regex]::Match($cikti, '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}')
        if ($m.Success) { $d.GucPlaniGuid = $m.Value.ToLowerInvariant() }
    } catch {
        $d.GucPlaniGuid = $null
    }
    try {
        $ayar = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop
        $d.ProxyAcik = [bool]($ayar.ProxyEnable -eq 1)
    } catch {
        $d.ProxyAcik = $null
    }
    return [pscustomobject]$d
}

function Get-SistemOnerileri($Durum) {
    $oneriler = New-Object 'System.Collections.Generic.List[object]'
    $ekle = { param($Seviye, $Baslik, $Aciklama) $oneriler.Add([pscustomobject]@{ Seviye = $Seviye; Baslik = $Baslik; Aciklama = $Aciklama }) }
    $acik = @($Durum.FizikselAgBagdastiricilari | Where-Object { $_ -and $_.Status -eq 'Up' })
    foreach ($a in $acik) {
        $mbps = $null
        if ($a.Speed -is [ValueType] -and [double]$a.Speed -gt 0) { $mbps = [Math]::Round([double]$a.Speed / 1e6, 0) }
        $kablolu = $a.MediaType -eq '802.3'
        $kablosuz = $a.MediaType -match '802\.11'
        if ($kablolu -and $null -ne $mbps -and $mbps -le 100) {
            & $ekle 'oneri' "Ethernet $mbps Mbps'te bağlı ($($a.Name))" 'Hat hızınız bunun üzerindeyse bu bağlantı sınırlar. Kablo, priz, modem portu veya anahtar gigabit desteklemiyor ya da arızalı olabilir; başka kablo/port deneyin.'
        }
        if ($kablolu -and $a.FullDuplex -eq $false) {
            & $ekle 'oneri' "Ethernet yarım dupleks çalışıyor ($($a.Name))" 'Genellikle kablo veya karşı cihazla otomatik uyumlama (auto-negotiation) sorunu göstergesidir.'
        }
        if ($kablosuz -and $null -ne $mbps -and $mbps -lt 100) {
            & $ekle 'oneri' "Wi-Fi bağlantı hızı düşük: $mbps Mbps ($($a.Name))" 'Modeme yaklaşmak veya 5 GHz bandına geçmek, ayrıca kablo kullanmak bağlantı hızını artırabilir.'
        }
    }
    if ($acik.Count -gt 1) {
        $adlar = ($acik | ForEach-Object { $_.Name }) -join ', '
        & $ekle 'bilgi' "Birden fazla fiziksel ağ bağdaştırıcısı açık: $adlar" 'Windows trafiği metriğe göre birine yönlendirir. Hız karşılaştırırken hangisinin kullanıldığını bilin.'
    }
    foreach ($t in @($Durum.TumAgBagdastiricilari | Where-Object { $_ -and $_.Status -eq 'Up' -and ($_.InterfaceDescription -match $Script:TunelBagdastiriciDeseni) })) {
        & $ekle 'bilgi' "VPN/tünel bağdaştırıcısı etkin: $($t.InterfaceDescription)" 'Trafik başka bir yoldan geçiyorsa hız ve gecikme değişir; ölçümler bu yolu yansıtır.'
    }
    if ($Durum.GucPlaniGuid -eq $Script:GucTasarrufuPlani) {
        & $ekle 'oneri' 'Güç planı "Güç tasarrufu"' 'Ağ bağdaştırıcısı ve işlemci performansını kısıtlayabilir; Dengeli veya Yüksek performans planı denenebilir.'
    }
    if ($Durum.ProxyAcik -eq $true) {
        & $ekle 'bilgi' 'Sistem proxy ayarı açık' 'Tarayıcı ve birçok uygulama trafiği proxy üzerinden geçirir; curl tabanlı ölçümler proxy kullanmaz.'
    }
    # PowerShell 5.1'de @() ile List[object] dönüştürmek "Bağımsız değişken türleri eşleşmiyor" hatası verir.
    return $oneriler.ToArray()
}

function Invoke-Oneriler {
    Baslik 'Sistem önerileri (salt okunur)'
    Yaz '  Hiçbir ayar değişmez. Bu liste olası nedenleri gösterir; kesin tanı değildir.' 'DarkGray'
    $durum = Get-SistemDurumu
    $oneriler = @(Get-SistemOnerileri $durum)
    if ($null -eq $durum.FizikselAgBagdastiricilari) { Uyari 'Ağ bağdaştırıcıları okunamadı; bu kontroller atlandı.' }
    foreach ($o in $oneriler) {
        $satir = "$($o.Baslik): $($o.Aciklama)"
        if ($o.Seviye -eq 'oneri') { Uyari $satir } else { Yaz "  [i] $satir" }
    }
    if ($oneriler.Count -eq 0) { Basari 'Hızı sınırlayabilecek belirgin bir sistem ayarı bulunamadı (bu her şeyin yolunda olduğunu garanti etmez).' }
    return $oneriler
}

# --- Profil seçimi (ölçüme dayalı) ----------------------------------------

# İlk çalışan profil bulunduktan sonra en çok bu kadar ek profil karşılaştırılır (süreyi sınırlamak için).
$Script:ProfilKarsilastirmaSayisi = 2

function Test-BelirginFark([double]$Eski, [double]$Yeni) {
    # $Yeni, $Eski'den hem OlcumBelirginMs hem OlcumBelirginYuzde kadar daha hızlı mı?
    if ($Eski -le 0) { return $false }
    $fark = $Eski - $Yeni
    return ($fark -ge $Script:OlcumBelirginMs) -and (($fark / $Eski * 100) -ge $Script:OlcumBelirginYuzde)
}

function Measure-ProfilHizi([string[]]$Hedefler, [string]$DohUrl, [int]$Tekrar = 3) {
    # Çalışan geçici GoodbyeDPI altında, DNS hariç bağlantı kurulumundan ilk bayta kadar geçen süreyi ölçer.
    # Örneklerin yarısından azı okunabildiyse sonuç güvenilmez sayılır ($null).
    $sureler = New-Object 'System.Collections.Generic.List[double]'
    $denenen = 0
    foreach ($h in $Hedefler) {
        for ($i = 0; $i -lt $Tekrar; $i++) {
            $denenen++
            try { $o = Invoke-HizOlcumu $h 8 $DohUrl } catch { continue }
            if ($o.Erisim -and $null -ne $o.IlkBaytMs -and $null -ne $o.DnsMs) {
                $sureler.Add([double]$o.IlkBaytMs - [double]$o.DnsMs)
            }
        }
    }
    $ortanca = $null
    if ($sureler.Count -gt 0 -and $sureler.Count * 2 -ge $denenen) { $ortanca = (Get-Istatistik $sureler.ToArray()).Ortanca }
    return [pscustomobject]@{ Ortanca = $ortanca; Denenen = $denenen; Olculen = $sureler.Count }
}

function Select-ProfilAdayi($Calisanlar, [string]$MevcutAd) {
    # $Calisanlar güvenliden riskliye sıralı çalışan profillerdir (Profil, Ortanca). Güvenli olan, ancak
    # başka biri belirgin hızlıysa bırakılır. Kayıtlı profil de belirgin yavaş değilse korunur (kararlılık).
    $c = @($Calisanlar)
    if ($c.Count -eq 0) { return $null }
    $secilen = $c[0]
    if ($null -ne $secilen.Ortanca) {
        $en = $null
        foreach ($a in $c) { if ($null -ne $a.Ortanca -and ($null -eq $en -or $a.Ortanca -lt $en.Ortanca)) { $en = $a } }
        if ($en -and (Test-BelirginFark $secilen.Ortanca $en.Ortanca)) { $secilen = $en }
    }
    if ($MevcutAd) {
        $m = $c | Where-Object { $_.Profil.Ad -eq $MevcutAd } | Select-Object -First 1
        if ($m -and ($null -eq $m.Ortanca -or $null -eq $secilen.Ortanca -or -not (Test-BelirginFark $m.Ortanca $secilen.Ortanca))) {
            $secilen = $m
        }
    }
    return $secilen
}

function Invoke-Bul {
    param([string[]]$Hedefler, [switch]$Genel, [switch]$Kaydetme)
    Baslik 'Çalışan ayar aranıyor'
    if ((Get-GdpiHizmetBilgisi).StartMode -eq 'Disabled') {
        throw 'Hizmet duraklatıldı. Profil aramadan önce devam komutunu çalıştırın.'
    }

    $eski = Get-Hizmet 'GoodbyeDPI'
    if ($eski -and $eski.Status -ne 'Stopped') {
        throw ("Eski 'GoodbyeDPI' hizmeti çalışıyor. Ölçümden önce kaldırın: menüde 7 veya " +
            "'.\gdpi-tr.ps1 kaldir -Eski'.")
    }
    if (Get-YabanciGdpiSurecleri) {
        throw 'Başka bir GoodbyeDPI çalışıyor. Ölçümden önce o kurulumun kendi aracından durdurun.'
    }
    # Çalışan bir GoodbyeDPI ölçümü bozar: hizmet açıkken engel "yok" görünür.
    $hizmetCalisiyordu = $false
    $h = Get-Hizmet $Script:HizmetAdi

    try {
        if ($h -and $h.Status -eq 'Running') {
            $hizmetCalisiyordu = $true
            Yaz '  Ölçüm için GoodbyeDPI-TR hizmeti geçici olarak durduruluyor...'
            Stop-Hizmet $Script:HizmetAdi
        }
        if (-not (Test-Internet)) { throw 'İnternet bağlantısı yok (kontrol sitelerine ulaşılamadı). Önce bağlantınızı kontrol edin.' }

        $doh = Find-Doh
        if (-not $doh) { throw 'Hiçbir DoH sunucusuna ulaşılamadı; DPI ölçümü yapılamıyor.' }

        $bin = Get-Ikililer
        $exe = Join-Path $bin 'goodbyedpi.exe'
        $liste = Write-Liste (Get-ListeDosyalari $Script:KaynakDizini) $Hedefler (Join-Path $Script:VeriDizini 'deneme-liste.txt')

        $iss = Get-Iss
        if ($iss) { Yaz "  İSS: $($iss.Ad) (AS$($iss.Asn))" }

        # 1) DNS: İSS DNS'i engelli adresi mi veriyor?
        Yaz '  DNS sunucusu seçiliyor...'
        # Kayıtlı DNS varsa histerezis için mevcut olarak geç: küçük farklar yüzünden sunucu değişmesin.
        $mevcutDns = $null
        $mevcutProfil = $null
        try {
            $kayitli = Read-Ayarlar
            if ($kayitli -and $kayitli.dns) { $mevcutDns = $kayitli.dns }
            if ($kayitli -and $kayitli.profil -is [string]) { $mevcutProfil = $kayitli.profil }
        } catch {
            $mevcutDns = $null
            $mevcutProfil = $null
        }
        $dns = Find-DnsSunucusu $Hedefler $mevcutDns
        if ($dns) { Basari "DNS: $($dns.Ad) ($($dns.V4):$($dns.Port))" }
        else { Uyari 'Standart dışı porttaki DNS sunucularına ulaşılamadı, DNS yönlendirmesi kapalı kalacak.' }

        # 2) DPI: DoH ile DNS'ten bağımsız ölç.
        $once = Test-Hedefler $Hedefler $doh
        $engelli = @($once.Keys | Where-Object { -not $once[$_] })
        if (-not $engelli) {
            Basari 'Hedefler GoodbyeDPI olmadan da açılıyor. DPI engeli yok, yalnızca DNS yönlendirmesi kullanılacak.'
            $secilen = $Script:Profiller[0]
        } else {
            Yaz "  DPI engeli olan hedefler: $($engelli -join ', ')"
            $secilen = $null
            $asn = $null; if ($iss) { $asn = $iss.Asn }
            # Güvenliden riskliye sıralı profiller denenir. İlk çalışan bulunduktan sonra yalnızca birkaç güvenli
            # aday daha karşılaştırılır; --set-ttl içeren riskli profiller hız için denenmez.
            $calisanlar = @()
            $ekDenenen = 0
            foreach ($p in Get-SiraliProfiller $asn) {
                if ($calisanlar.Count -gt 0) {
                    if ($ekDenenen -ge $Script:ProfilKarsilastirmaSayisi -or $p.Arg -match 'set-ttl') { break }
                    $ekDenenen++
                }
                $arg = Get-GdpiArgumanlari -Profil $p.Arg -ListeDosyalari $liste -Genel:$Genel
                Yaz "  Deneniyor: $($p.Ad)  ($($p.Arg))" 'DarkGray'
                $surec = $null
                $hiz = $null
                try {
                    $surec = Start-GdpiGecici $exe $arg
                    $sonuc = Test-Hedefler $engelli $doh
                    $tumu = -not ($sonuc.Values -contains $false)
                    $kontrol = Test-Https $Script:KontrolSiteleri[0]
                    # Hız, geçici süreç hâlâ çalışırken ölçülür.
                    if ($tumu -and $kontrol) { $hiz = Measure-ProfilHizi $engelli $doh }
                } catch {
                    Uyari $_.Exception.Message
                    $tumu = $false; $kontrol = $false
                } finally {
                    Stop-GdpiGecici $surec
                }
                if ($tumu -and $kontrol) {
                    $calisanlar += [pscustomobject]@{ Profil = $p; Ortanca = $(if ($hiz) { $hiz.Ortanca } else { $null }) }
                }
            }
            if ($calisanlar.Count -eq 0) {
                Hata 'Hiçbir profil engeli aşamadı. İSS IP tabanlı engel uyguluyor olabilir; bu durumda VPN gerekir.'
                return $null
            }
            if ($calisanlar.Count -gt 1) {
                $ozet = @($calisanlar | ForEach-Object { '{0} {1}' -f $_.Profil.Ad, $(if ($null -ne $_.Ortanca) { '{0:N0} ms' -f $_.Ortanca } else { 'ölçülemedi' }) }) -join ', '
                Yaz "  Çalışan profiller (bağlantı sonrası ilk bayt, ortanca): $ozet" 'DarkGray'
            }
            $secilen = (Select-ProfilAdayi $calisanlar $mevcutProfil).Profil
            Basari "Çalışan profil: $($secilen.Ad)"
        }

        $issAd = $null; $issAsn = $null
        if ($iss) { $issAd = $iss.Ad; $issAsn = $iss.Asn }
        $ayar = [pscustomobject][ordered]@{
            surum    = $Script:Surum
            profil   = $secilen.Ad
            arg      = $secilen.Arg
            dns      = $dns
            genel    = [bool]$Genel
            hedefler = $Hedefler
            iss      = $issAd
            asn      = $issAsn
            tarih    = (Get-Date).ToString('s')
        }
        if (-not $Kaydetme) {
            Save-Ayarlar $ayar
            Basari "Ayarlar kaydedildi: $Script:AyarDosyasi"
        }
        return $ayar
    } finally {
        if ($hizmetCalisiyordu -and (Get-Hizmet $Script:HizmetAdi)) { Start-Service $Script:HizmetAdi -ErrorAction SilentlyContinue }
    }
}

function Invoke-BulOnizleme([string[]]$Hedefler, [switch]$Genel) {
    # Profil ve DNS aranır ama hiçbir ayar kaydedilmez, hizmet komutu değişmez.
    $mevcut = Read-Ayarlar
    $yeni = Invoke-Bul -Hedefler $Hedefler -Genel:$Genel -Kaydetme
    if (-not $yeni) { return $null }
    Baslik 'Önizleme (hiçbir ayar değişmedi)'
    $dnsAdi = { param($a) if ($a -and $a.dns) { "$($a.dns.Ad) $($a.dns.V4):$($a.dns.Port)" } else { 'yönlendirme yok' } }
    if ($mevcut) {
        Yaz "  Profil: $($mevcut.profil) -> $($yeni.profil)"
        Yaz "  DNS:    $(& $dnsAdi $mevcut) -> $(& $dnsAdi $yeni)"
        if (Test-AyniAyar $mevcut $yeni) { Basari 'Önerilen ayar mevcut ayarla aynı.' } else { Uyari "Uygulamak için: .\gdpi-tr.ps1 kur -Hedef $($Hedefler -join ',')" }
    } else {
        Yaz "  Profil: $($yeni.profil)"
        Yaz "  DNS:    $(& $dnsAdi $yeni)"
        Uyari 'Kurmak için: .\gdpi-tr.ps1 kur'
    }
    return $yeni
}

function Invoke-GeriAl {
    # Yalnızca profil, DNS ve kapsam geri alınır; hedefler ve listeler mevcut haliyle kalır.
    # Uygulama Update-HizmetKomutu ile yapılır: başarısız olursa eski komut geri yüklenir.
    Baslik 'Önceki ayara dönüş'
    $mevcut = Read-Ayarlar
    if (-not $mevcut) { throw 'Kayıtlı ayar yok; önce kurulum yapın.' }
    $kayit = @(Read-AyarGecmisi) | Where-Object { -not (Test-AyniAyar $mevcut $_.ayar) } | Select-Object -First 1
    if (-not $kayit) {
        Uyari 'Dönülecek farklı bir önceki ayar yok.'
        return $false
    }
    $hedef = $mevcut | ConvertTo-Json -Depth 5 | ConvertFrom-Json
    foreach ($alan in 'profil', 'arg', 'dns', 'genel') {
        $deger = $null
        if ($kayit.ayar.PSObject.Properties.Name -contains $alan) { $deger = $kayit.ayar.$alan }
        $hedef | Add-Member -NotePropertyName $alan -NotePropertyValue $deger -Force
    }
    $hedef | Add-Member -NotePropertyName 'tarih' -NotePropertyValue (Get-Date).ToString('s') -Force
    Get-HizmetKomutu $hedef | Out-Null
    $dnsAdi = { param($a) if ($a.dns) { [string]$a.dns.Ad } else { 'yönlendirme yok' } }
    Yaz "  Profil: $($mevcut.profil) -> $($hedef.profil)"
    Yaz "  DNS:    $(& $dnsAdi $mevcut) -> $(& $dnsAdi $hedef)"
    Yaz "  Kayıt tarihi: $($kayit.tarih)" 'DarkGray'
    Update-HizmetKomutu $hedef
    Basari 'Önceki ayar uygulandı. Tekrar geri-al çalıştırırsanız bir önceki ayara dönülür.'
    return $true
}

# --- Yedekleme ------------------------------------------------------------

function Get-YedekVerisi {
    # Yalnızca kullanıcı tercihleri yedeklenir: profil, DNS seçimi, kapsam, test hedefleri,
    # özel alan adları ve kapalı kategoriler. İSS, AS numarası ve ölçümler yedeğe girmez.
    $ayar = Read-Ayarlar
    if (-not $ayar) { throw 'Kayıtlı ayar yok; önce kurulum yapın.' }
    $profil = $Script:Profiller | Where-Object {
        $_.Ad -ceq $ayar.profil -or ($null -eq $ayar.profil -and $_.Arg -ceq $ayar.arg)
    } | Select-Object -First 1
    if (-not $profil) { throw 'Kayıtlı profil geçersiz; yedeklenmedi. Önce kur çalıştırın.' }
    $dns = $null
    if ($ayar.dns -and $ayar.dns.V4 -is [string]) {
        $dns = [pscustomobject][ordered]@{ V4 = $ayar.dns.V4; V6Etkin = ($ayar.dns.V6Etkin -eq $true) }
    }
    return [pscustomobject][ordered]@{
        bicim     = $Script:YedekBicimi
        surum     = 1
        uygulama  = $Script:Surum
        tarih     = (Get-Date).ToString('s')
        ayar      = [pscustomobject][ordered]@{
            profil   = $profil.Ad
            dns      = $dns
            genel    = ($ayar.genel -eq $true)
            hedefler = [string[]]@(@($ayar.hedefler) | Where-Object { $_ -is [string] -and $_ })
        }
        kullanici = [string[]]@((Get-KullaniciAlanlari).Alanlar)
        kapali    = [string[]]@(Get-KapaliKategoriler)
    }
}

function Get-VarsayilanYedekYolu([datetime]$Tarih = (Get-Date)) {
    $klasor = [Environment]::GetFolderPath('MyDocuments')
    if (-not $klasor) { $klasor = (Get-Location).ProviderPath }
    return Join-Path $klasor ('GoodbyeDPI-TR-yedek-{0:yyyyMMdd-HHmmss}.json' -f $Tarih)
}

function Get-TamYol([string]$Yol) {
    # [IO.Path]::GetFullPath işlemin klasörünü kullanır; PowerShell konumuna göre çöz.
    return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Yol)
}

function Invoke-Yedekle([string]$Dosya) {
    Baslik 'Ayar yedeği'
    $veri = Get-YedekVerisi
    $yol = if ($Dosya) { Get-TamYol $Dosya } else { Get-VarsayilanYedekYolu }
    if (Test-Path -LiteralPath $yol) { throw "Dosya zaten var; üzerine yazılmaz: $yol" }
    $bayt = (New-Object Text.UTF8Encoding($false)).GetBytes(($veri | ConvertTo-Json -Depth 5))
    # CreateNew: arada oluşturulan bir dosyanın veya bağlantının üzerine yazılmaz.
    $akis = New-Object IO.FileStream($yol, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try { $akis.Write($bayt, 0, $bayt.Length) } finally { $akis.Dispose() }
    Basari "Yedek yazıldı: $yol"
    Yaz "  Profil: $($veri.ayar.profil), özel alan adı: $(@($veri.kullanici).Count), kapalı kategori: $(@($veri.kapali).Count)" 'DarkGray'
    Yaz "  Geri yüklemek için: .\gdpi-tr.ps1 geri-yukle -Dosya `"$yol`"" 'DarkGray'
    return $yol
}

function Select-YedekAlanlari($Degerler, [int]$Sinir, [string]$Ad, [System.Collections.Generic.List[string]]$Uyarilar) {
    $sonuc = New-Object System.Collections.Generic.List[string]
    $atlanan = 0
    foreach ($d in @($Degerler)) {
        if ($null -eq $d) { continue }
        $alan = if ($d -is [string]) { $d.Trim().ToLowerInvariant() } else { '' }
        if (-not (Test-AlanAdi $alan)) { $atlanan++; continue }
        if (-not $sonuc.Contains($alan)) { $sonuc.Add($alan) }
    }
    if ($sonuc.Count -gt $Sinir) { throw "Yedekte çok fazla $Ad var (en çok $Sinir)." }
    if ($atlanan -gt 0) { $Uyarilar.Add("Geçersiz $atlanan $Ad atlandı.") }
    return $sonuc.ToArray()
}

function ConvertTo-GecerliYedek($Yedek) {
    # Yedek, yönetici olmayan birinin de yazabileceği bir dosyadır ve değerleri SYSTEM olarak
    # çalışan hizmetin komut satırına girer. Hiçbir değer olduğu gibi alınmaz: profil ve DNS
    # sabit tablolardan seçilir, alan adları Test-AlanAdi'dan geçer, sayılar sınırlıdır.
    if (-not $Yedek -or $Yedek.bicim -isnot [string] -or $Yedek.bicim -cne $Script:YedekBicimi) {
        throw 'Bu dosya bir GoodbyeDPI-TR yedeği değil.'
    }
    if (($Yedek.surum -isnot [int] -and $Yedek.surum -isnot [long]) -or $Yedek.surum -ne 1) {
        throw 'Bu yedek biçimi sürümü desteklenmiyor; GoodbyeDPI-TR''yi güncelleyin.'
    }
    $a = $Yedek.ayar
    if (-not $a -or $a.profil -isnot [string]) { throw 'Yedekte profil yok.' }
    $profil = $Script:Profiller | Where-Object { $_.Ad -ceq $a.profil } | Select-Object -First 1
    if (-not $profil) {
        $ad = if ($a.profil -match '^[a-z0-9-]{1,40}$') { $a.profil } else { '(geçersiz ad)' }
        throw "Yedekteki profil bu sürümde tanımlı değil: $ad"
    }
    if ($null -ne $a.genel -and $a.genel -isnot [bool]) { throw 'Yedekteki kapsam seçeneği geçersiz.' }

    $uyarilar = New-Object System.Collections.Generic.List[string]
    $dns = $null
    $dnsKoru = $false
    if ($null -ne $a.dns) {
        $v4 = $a.dns.V4
        $aday = $Script:DnsAdaylari | Where-Object { $v4 -is [string] -and $_.V4 -ceq $v4 } | Select-Object -First 1
        if ($aday) {
            $dns = [pscustomobject]@{ Ad = $aday.Ad; V4 = $aday.V4; V6 = $aday.V6; Port = $aday.Port; V6Etkin = ($a.dns.V6Etkin -eq $true) }
        } else {
            $dnsKoru = $true
            $uyarilar.Add('Yedekteki DNS sunucusu bu sürümde tanımlı değil; mevcut DNS ayarı korunacak.')
        }
    }

    $kapali = New-Object System.Collections.Generic.List[string]
    foreach ($k in @($Yedek.kapali)) {
        if ($k -is [string] -and $k -match '^[a-z0-9-]{1,32}$' -and -not $kapali.Contains($k)) { $kapali.Add($k) }
    }
    if ($kapali.Count -gt $Script:YedekKategoriSiniri) { throw "Yedekte çok fazla kapalı kategori var (en çok $Script:YedekKategoriSiniri)." }

    $tarih = 'bilinmiyor'
    if ($Yedek.tarih -is [datetime]) { $tarih = $Yedek.tarih.ToString('s') }
    elseif ($Yedek.tarih -is [string] -and $Yedek.tarih -match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$') { $tarih = $Yedek.tarih }
    $uygulama = if ($Yedek.uygulama -is [string] -and $Yedek.uygulama -match '^\d{1,3}(\.\d{1,3}){1,3}$') { $Yedek.uygulama } else { 'bilinmiyor' }

    return [pscustomobject]@{
        Tarih     = $tarih
        Uygulama  = $uygulama
        Profil    = $profil.Ad
        Arg       = $profil.Arg
        Dns       = $dns
        DnsKoru   = $dnsKoru
        Genel     = ($a.genel -eq $true)
        Hedefler  = @(Select-YedekAlanlari $a.hedefler $Script:YedekHedefSiniri 'test hedefi' $uyarilar)
        Kullanici = @(Select-YedekAlanlari $Yedek.kullanici $Script:YedekAlanSiniri 'özel alan adı' $uyarilar)
        Kapali    = $kapali.ToArray()
        Uyarilar  = $uyarilar.ToArray()
    }
}

function Read-YedekDosyasi([string]$Dosya) {
    if (-not $Dosya) { throw 'Yedek dosyasını -Dosya ile belirtin (ör. geri-yukle -Dosya yedek.json).' }
    $yol = Get-TamYol $Dosya
    if (-not (Test-Path -LiteralPath $yol -PathType Leaf)) { throw "Yedek dosyası bulunamadı: $yol" }
    if ((Get-Item -LiteralPath $yol -Force).Length -gt $Script:YedekBoyutSiniri) { throw "Yedek dosyası çok büyük (en çok 1 MB): $yol" }
    try {
        $nesne = ConvertFrom-JsonNesnesi ([IO.File]::ReadAllText($yol, [Text.Encoding]::UTF8))
    } catch {
        throw "Yedek dosyası okunamadı veya geçerli JSON değil: $yol"
    }
    return ConvertTo-GecerliYedek $nesne
}

function Invoke-GeriYukle([string]$Dosya, [switch]$Onizleme) {
    # Önce her şey doğrulanır, sonra listeler (kullanici.txt, kategoriler.json, liste.txt)
    # Invoke-ListeIslemi ile birlikte, ardından profil/DNS Update-HizmetKomutu ile uygulanır.
    # İkisi de başarısızlıkta kendi değişikliğini geri alır.
    Baslik 'Yedekten geri yükleme'
    $listeDizini = Join-Path $Script:KurulumDizini 'listeler'
    if (-not (Test-Path -LiteralPath $listeDizini)) { throw 'GoodbyeDPI-TR kurulu değil.' }
    $mevcut = Read-Ayarlar
    if (-not $mevcut) { throw 'Kayıtlı ayar yok; önce kurulum yapın.' }
    $y = Read-YedekDosyasi $Dosya
    foreach ($u in $y.Uyarilar) { Uyari $u }

    $hedefler = if ($y.Hedefler.Count -gt 0) { [string[]]$y.Hedefler } else { [string[]]@(@($mevcut.hedefler) | Where-Object { $_ -is [string] -and $_ }) }
    $kategoriler = Get-ListeKategorileri (Get-ListeDosyalari $Script:KurulumDizini)
    $kapali = New-Object System.Collections.Generic.List[string]
    foreach ($k in $y.Kapali) {
        if (-not $kategoriler.Contains($k)) { Uyari "Bu listede olmayan kategori atlandı: $k"; continue }
        # Set-KategoriDurumu ile aynı kural: kayıtlı test hedefinin kategorisi kapatılmaz.
        $cakisan = @($hedefler | Where-Object { $h = $_; @($kategoriler[$k] | Where-Object { $h -eq $_ -or $h.EndsWith(".$_") }).Count -gt 0 })
        if ($cakisan.Count -gt 0) { Uyari "Test hedefi içerdiği için kategori açık bırakıldı: $k"; continue }
        $kapali.Add($k)
    }

    $yeni = $mevcut | ConvertTo-Json -Depth 5 | ConvertFrom-Json
    $degerler = [ordered]@{ profil = $y.Profil; arg = $y.Arg; genel = $y.Genel; hedefler = $hedefler; tarih = (Get-Date).ToString('s') }
    if (-not $y.DnsKoru) { $degerler.dns = $y.Dns }
    foreach ($ad in $degerler.Keys) { $yeni | Add-Member -NotePropertyName $ad -NotePropertyValue $degerler[$ad] -Force }
    Get-HizmetKomutu $yeni | Out-Null

    $mevcutKullanici = @((Get-KullaniciAlanlari).Alanlar | Sort-Object -Unique)
    $yeniKullanici = @($y.Kullanici | Sort-Object -Unique)
    $mevcutKapali = @(Get-KapaliKategoriler | Sort-Object -Unique)
    $yeniKapali = @($kapali | Sort-Object -Unique)
    $hedefDegisti = (@($mevcut.hedefler) -join ',') -ne ($hedefler -join ',')
    $listeDegisti = $hedefDegisti -or (($mevcutKullanici -join "`n") -ne ($yeniKullanici -join "`n")) -or
        (($mevcutKapali -join ',') -ne ($yeniKapali -join ','))
    $ayarDegisti = -not (Test-AyniAyar $mevcut $yeni)

    $dnsAdi = { param($a) if ($a.dns) { [string]$a.dns.Ad } else { 'yönlendirme yok' } }
    $kapsam = { param($g) if ($g) { 'tüm HTTPS' } else { 'liste' } }
    $kapaliAdi = { param($k) if ($k.Count) { $k -join ', ' } else { 'yok' } }
    Yaz "  Yedek: $($y.Tarih) (sürüm $($y.Uygulama))" 'DarkGray'
    Yaz "  Profil:   $($mevcut.profil) -> $($yeni.profil)"
    Yaz "  DNS:      $(& $dnsAdi $mevcut) -> $(& $dnsAdi $yeni)"
    Yaz "  Kapsam:   $(& $kapsam ($mevcut.genel -eq $true)) -> $(& $kapsam $yeni.genel)"
    Yaz "  Hedefler: $(@($mevcut.hedefler) -join ', ') -> $($hedefler -join ', ')"
    Yaz "  Özel alan adı sayısı: $($mevcutKullanici.Count) -> $($yeniKullanici.Count)"
    Yaz "  Kapalı kategoriler: $(& $kapaliAdi $mevcutKapali) -> $(& $kapaliAdi $yeniKapali)"
    if (-not $ayarDegisti -and -not $listeDegisti) {
        Basari 'Yedek mevcut ayarlarla aynı; hiçbir şey değişmedi.'
        return $false
    }
    if ($Onizleme) {
        Uyari 'Önizleme: hiçbir şey değişmedi. Uygulamak için -Onizleme olmadan çalıştırın.'
        return $false
    }
    if ($ayarDegisti) {
        # Listeler değiştikten sonra hizmet komutu uygulanamazsa yarım geri yükleme kalmasın.
        $h = Get-GdpiHizmetBilgisi
        if (-not $h -or $h.StartMode -eq 'Disabled' -or $h.State -notin 'Running', 'Stopped') {
            throw 'Hizmet duraklatılmış veya hazır değil; önce devam çalıştırın. Hiçbir şey değişmedi.'
        }
    }

    if ($listeDegisti) {
        $hedef = Join-Path $listeDizini 'kullanici.txt'
        $birlesik = Join-Path $Script:KurulumDizini 'liste.txt'
        $kategoriDosyasi = $Script:KategoriDosyasi
        New-Item -ItemType Directory -Force -Path (Split-Path $kategoriDosyasi) | Out-Null
        # Betik bloğu çağıranın değişkenlerini ($hedef, $yeniKullanici, $yeniKapali, $hedefler) dinamik kapsamla okur.
        Invoke-ListeIslemi @($hedef, $kategoriDosyasi, $birlesik) 'Yedekteki listeler uygulanamadı' {
            param($Dosyalar)
            $icerik = @('# Kullanıcı özel alan adı listesi (GoodbyeDPI-TR)') + $yeniKullanici
            [IO.File]::WriteAllText($Dosyalar[0].Gecici, ($icerik -join "`r`n") + "`r`n", [Text.UTF8Encoding]::new($false))
            $json = [pscustomobject]@{ kapali = [string[]]@($yeniKapali) } | ConvertTo-Json -Depth 3
            [IO.File]::WriteAllText($Dosyalar[1].Gecici, $json, [Text.UTF8Encoding]::new($false))
            $kaynaklar = @(Get-ListeDosyalari $Script:KurulumDizini | Where-Object { $_ -ne $hedef })
            $kaynaklar += $Dosyalar[0].Gecici
            Write-Liste $kaynaklar $hedefler $Dosyalar[2].Gecici ([string[]]@($yeniKapali)) | Out-Null
        } | Out-Null
        Basari 'Özel liste ve kategoriler geri yüklendi.'
    }
    if ($ayarDegisti) {
        try {
            Update-HizmetKomutu $yeni
        } catch {
            if ($listeDegisti) { Uyari 'Listeler geri yüklendi ama profil/DNS uygulanamadı; önceki profil/DNS korunuyor.' }
            throw
        }
        Basari 'Profil/DNS geri yüklendi. Önceki ayara dönmek için: geri-al'
    } elseif ($hedefDegisti) {
        Save-Ayarlar $yeni
    }
    return $true
}

function Get-KaldirmaDegerleri {
    $cmd = Join-Path $Script:KurulumDizini 'GoodbyeDPI-TR.cmd'
    return @{
        DisplayName     = 'GoodbyeDPI-TR'
        DisplayVersion  = $Script:Surum
        Publisher       = 'GoodbyeDPI-TR'
        InstallLocation = $Script:KurulumDizini
        URLInfoAbout    = $Script:ProjeUrl
        UninstallString = "`"$cmd`" kaldir"
        NoModify        = 1
        NoRepair        = 1
    }
}

function Get-EkKisayolYollari {
    $klasor = Split-Path $Script:Kisayol
    foreach ($e in $Script:EkKisayollar) { Join-Path $klasor ($e.Ad + '.lnk') }
}

function Install-Kisayollar {
    $cmd = Join-Path $Script:KurulumDizini 'GoodbyeDPI-TR.cmd'
    $kabuk = New-Object -ComObject WScript.Shell
    $k = $kabuk.CreateShortcut($Script:Kisayol)
    $k.TargetPath = $cmd
    $k.WorkingDirectory = $Script:KurulumDizini
    $k.Description = 'GoodbyeDPI-TR menüsü'
    $k.Save()
    $klasor = Split-Path $Script:Kisayol
    foreach ($e in $Script:EkKisayollar) {
        # Argümanlar sabit tablodan gelir; başlatıcı yükseltme isteyip pencereyi açık tutar.
        $k = $kabuk.CreateShortcut((Join-Path $klasor ($e.Ad + '.lnk')))
        $k.TargetPath = $cmd
        $k.Arguments = $e.Arguman
        $k.WorkingDirectory = $Script:KurulumDizini
        $k.Description = $e.Aciklama
        $k.Save()
    }

    if (-not (Test-Path -LiteralPath $Script:KaldirmaAnahtari)) {
        New-Item -Path $Script:KaldirmaAnahtari | Out-Null
    }
    $degerler = Get-KaldirmaDegerleri
    foreach ($ad in $degerler.Keys) {
        $tur = if ($degerler[$ad] -is [int]) { 'DWord' } else { 'String' }
        New-ItemProperty -LiteralPath $Script:KaldirmaAnahtari -Name $ad -Value $degerler[$ad] -PropertyType $tur -Force | Out-Null
    }
}

function Get-BekciGorevi {
    Get-ScheduledTask | Where-Object { $_.TaskName -eq $Script:GorevAdi -and $_.TaskPath -eq '\' }
}

function Get-KurulumKayitYedegi {
    $yedek = @{ GorevXml = $null; Kisayol = $null; EkKisayollar = @{}; AnahtarVardi = $false; Degerler = @{} }
    if (Get-BekciGorevi) {
        $yedek.GorevXml = Export-ScheduledTask -TaskName $Script:GorevAdi -TaskPath '\'
        if (-not $yedek.GorevXml) { throw 'Mevcut bekçi görevi yedeklenemedi.' }
    }
    if ([IO.File]::Exists($Script:Kisayol)) { $yedek.Kisayol = [IO.File]::ReadAllBytes($Script:Kisayol) }
    foreach ($yol in @(Get-EkKisayolYollari)) {
        $yedek.EkKisayollar[$yol] = if ([IO.File]::Exists($yol)) { [IO.File]::ReadAllBytes($yol) } else { $null }
    }
    if (Test-Path -LiteralPath $Script:KaldirmaAnahtari) {
        $yedek.AnahtarVardi = $true
        $anahtar = Get-Item -LiteralPath $Script:KaldirmaAnahtari
        try {
            foreach ($ad in (Get-KaldirmaDegerleri).Keys) {
                if ($ad -in $anahtar.GetValueNames()) {
                    $yedek.Degerler[$ad] = @{
                        Deger = $anahtar.GetValue($ad, $null, 'DoNotExpandEnvironmentNames')
                        Tur = $anahtar.GetValueKind($ad)
                    }
                }
            }
        } finally {
            $anahtar.Dispose()
        }
    }
    return $yedek
}

function Restore-KurulumKayitlari($Yedek, [bool]$KisayolaDokunuldu) {
    $hatalar = @()
    try {
        if ($Yedek.GorevXml) {
            Register-ScheduledTask -TaskName $Script:GorevAdi -TaskPath '\' -Xml $Yedek.GorevXml -Force | Out-Null
        } elseif (Get-BekciGorevi) {
            Unregister-ScheduledTask -TaskName $Script:GorevAdi -TaskPath '\' -Confirm:$false
        }
    } catch { $hatalar += "Bekçi: $($_.Exception.Message)" }

    if ($KisayolaDokunuldu) {
        try {
            if ($null -ne $Yedek.Kisayol) {
                [IO.File]::WriteAllBytes($Script:Kisayol, $Yedek.Kisayol)
            } elseif ([IO.File]::Exists($Script:Kisayol)) {
                [IO.File]::Delete($Script:Kisayol)
            }
            if ($null -ne $Yedek.EkKisayollar) {
                foreach ($yol in @(Get-EkKisayolYollari)) {
                    $onceki = $Yedek.EkKisayollar[$yol]
                    if ($null -ne $onceki) {
                        [IO.File]::WriteAllBytes($yol, $onceki)
                    } elseif ([IO.File]::Exists($yol)) {
                        [IO.File]::Delete($yol)
                    }
                }
            }
        } catch { $hatalar += "Kısayol: $($_.Exception.Message)" }
        try {
            if ($Yedek.AnahtarVardi) {
                $altYol = $Script:KaldirmaAnahtari.Substring('HKLM:\'.Length)
                $anahtar = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($altYol, $true)
                if (-not $anahtar) { throw 'Önceki kaldırma kaydı açılamadı.' }
                try {
                    foreach ($ad in (Get-KaldirmaDegerleri).Keys) {
                        if ($Yedek.Degerler.ContainsKey($ad)) {
                            $onceki = $Yedek.Degerler[$ad]
                            $anahtar.SetValue($ad, $onceki.Deger, $onceki.Tur)
                        } else {
                            $anahtar.DeleteValue($ad, $false)
                        }
                    }
                } finally {
                    $anahtar.Dispose()
                }
            } elseif (Test-Path -LiteralPath $Script:KaldirmaAnahtari) {
                if (Get-ChildItem -LiteralPath $Script:KaldirmaAnahtari) {
                    throw 'Kaldırma kaydında beklenmeyen alt anahtar var.'
                }
                Remove-Item -LiteralPath $Script:KaldirmaAnahtari -Confirm:$false
            }
        } catch { $hatalar += "Kaldırma kaydı: $($_.Exception.Message)" }
    }
    if ($hatalar) { throw ($hatalar -join ' | ') }
}

function Install-BekciGorevi {
    $ps1 = Join-Path $Script:KurulumDizini 'gdpi-tr.ps1'
    $powershell = Join-Path $Script:SistemDizini 'WindowsPowerShell\v1.0\powershell.exe'
    $eylem = New-ScheduledTaskAction -Execute $powershell `
        -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ps1`" bekci"

    $acilis = New-ScheduledTaskTrigger -AtStartup
    $acilis.Delay = 'PT1M'
    $periyodik = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(15) -RepetitionInterval (New-TimeSpan -Minutes 15)
    # Ağ değişince (Wi-Fi/mobil veri/başka modem) hemen denetle.
    $sinif = Get-CimClass -ClassName MSFT_TaskEventTrigger -Namespace Root/Microsoft/Windows/TaskScheduler
    $ag = New-CimInstance -CimClass $sinif -ClientOnly
    $ag.Enabled = $true
    $ag.Delay = 'PT30S'
    $ag.Subscription = '<QueryList><Query Id="0" Path="Microsoft-Windows-NetworkProfile/Operational"><Select Path="Microsoft-Windows-NetworkProfile/Operational">*[System[(EventID=10000)]]</Select></Query></QueryList>'

    $ayar = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
    $kim = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName $Script:GorevAdi -Action $eylem -Trigger @($acilis, $periyodik, $ag) `
        -Settings $ayar -Principal $kim -Description 'GoodbyeDPI-TR: DNS ve bağlantı denetimi' -Force | Out-Null
}

function Invoke-Kur {
    param([switch]$Genel, [string[]]$Hedefler, [switch]$YenidenBul)
    if (Get-Hizmet 'GoodbyeDPI') {
        throw ("Eski 'GoodbyeDPI' hizmeti bulundu. Önce kaldırın: menüde 7 veya " +
            "'.\gdpi-tr.ps1 kaldir -Eski'. Ardından kurulumu yeniden başlatın.")
    }
    if (Get-YabanciGdpiSurecleri) {
        throw 'Başka bir GoodbyeDPI kurulumu çalışıyor. Devam etmeden önce onu kendi aracından durdurun veya kaldırın.'
    }
    $ayar = Read-Ayarlar
    if (-not $ayar -or $YenidenBul) {
        $ayar = Invoke-Bul -Hedefler $Hedefler -Genel:$Genel -Kaydetme
        if (-not $ayar) { return }
    }
    Baslik 'Kurulum'

    $komut = Get-HizmetKomutu $ayar
    $bin = Get-Ikililer
    $hedefBin = Join-Path $Script:KurulumDizini 'bin'
    $hedefListe = Join-Path $Script:KurulumDizini 'listeler'
    $mimari = Get-Mimari
    $dosyalar = [ordered]@{}
    foreach ($ad in $Script:Paket.Dosyalar[$mimari].Keys) {
        $dosyalar[(Join-Path $hedefBin $ad)] = Join-Path $bin $ad
    }
    if ($Script:KaynakDizini -ne $Script:KurulumDizini) {
        foreach ($dosya in Get-KurulumListeKopyalari $Script:KaynakDizini $hedefListe) {
            $dosyalar[$dosya.Hedef] = $dosya.Kaynak
        }
        $dosyalar[(Join-Path $Script:KurulumDizini 'gdpi-tr.ps1')] = $PSCommandPath
        $cmd = Join-Path $Script:KaynakDizini 'GoodbyeDPI-TR.cmd'
        if (Test-Path -LiteralPath $cmd) {
            $dosyalar[(Join-Path $Script:KurulumDizini 'GoodbyeDPI-TR.cmd')] = $cmd
        }
    }
    $liste = Join-Path $Script:KurulumDizini 'liste.txt'
    $hizmet = Get-GdpiHizmetBilgisi
    if ($hizmet -and $hizmet.State -notin 'Running', 'Stopped') {
        throw "Kurulum başlamadı. Hizmet kararlı durumda değil ($($hizmet.State))."
    }
    $eskiYol = $hizmet.PathName
    $calisiyordu = $hizmet.State -eq 'Running'
    $duraklatilmis = $hizmet.StartMode -eq 'Disabled'
    $kayitYedegi = Get-KurulumKayitYedegi
    $yedek = @{}
    foreach ($yol in @($dosyalar.Keys) + $liste) {
        $yedek[$yol] = if ([IO.File]::Exists($yol)) { ,([IO.File]::ReadAllBytes($yol)) } else { $null }
    }
    $yeniHizmet = $false
    $dosyalarDegisti = $false
    $goreveDokunuldu = $false
    $kisayolaDokunuldu = $false
    try {
        if ($calisiyordu) {
            Stop-Hizmet $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) { throw 'Hizmet durdurulamadı.' }
        }
        $dosyalarDegisti = $true
        New-Item -ItemType Directory -Force -Path $hedefBin, $hedefListe | Out-Null
        foreach ($yol in $dosyalar.Keys) {
            Copy-Item -LiteralPath $dosyalar[$yol] -Destination $yol -Force
        }
        if (-not (Test-IkiliHashleri $hedefBin $mimari)) { throw 'Kopyalanan dosyaların hash doğrulaması başarısız.' }
        Write-Liste (Get-ListeDosyalari $Script:KurulumDizini) @($ayar.hedefler) $liste | Out-Null
        if ($hizmet) {
            Set-HizmetYolu $hizmet $komut
        } else {
            New-Service -Name $Script:HizmetAdi -BinaryPathName $komut -DisplayName 'GoodbyeDPI-TR' `
                -StartupType Automatic -Description 'GoodbyeDPI-TR bağlantı hizmeti.' | Out-Null
            $yeniHizmet = $true
            & $Script:ScExe failure $Script:HizmetAdi reset= 86400 actions= restart/5000/restart/30000// | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Hizmet kurtarma ayarı uygulanamadı ($LASTEXITCODE)." }
        }
        if (-not $duraklatilmis) {
            Start-Service $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet başlatılamadı.' }
            Start-Sleep -Seconds 3
            if (-not (Test-Internet)) { throw 'Kurulumdan sonra internet denetimi başarısız.' }
        }
        $goreveDokunuldu = $true
        Install-BekciGorevi
        $kisayolaDokunuldu = $true
        Install-Kisayollar
        Save-Ayarlar $ayar
    } catch {
        $ilkHata = $_
        $geriAlmaHatalari = @()
        try {
            if ($yeniHizmet) {
                Remove-Hizmet $Script:HizmetAdi | Out-Null
                if (Get-Hizmet $Script:HizmetAdi) { throw 'Yeni hizmet kaldırılamadı.' }
            } elseif ($hizmet -and $dosyalarDegisti) {
                Stop-Hizmet $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) { throw 'Hizmet durdurulamadı.' }
                Set-HizmetYolu $hizmet $eskiYol
            }
            if ($dosyalarDegisti) {
                foreach ($yol in $yedek.Keys) {
                    if ($null -eq $yedek[$yol]) {
                        if ([IO.File]::Exists($yol)) { [IO.File]::Delete($yol) }
                    } else {
                        [IO.File]::WriteAllBytes($yol, $yedek[$yol])
                    }
                }
            }
            if ($calisiyordu -and (Get-Hizmet $Script:HizmetAdi).Status -ne 'Running') {
                Start-Service $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Önceki hizmet başlatılamadı.' }
            }
        } catch {
            $geriAlmaHatalari += $_.Exception.Message
        }
        if ($goreveDokunuldu) {
            try {
                Restore-KurulumKayitlari $kayitYedegi $kisayolaDokunuldu
            } catch {
                $geriAlmaHatalari += $_.Exception.Message
            }
        }
        if ($geriAlmaHatalari) {
            throw "Kurulum başarısız: $($ilkHata.Exception.Message) Geri alma da başarısız: $($geriAlmaHatalari -join ' | ')"
        }
        throw $ilkHata
    }

    if ($duraklatilmis) {
        Basari 'Kurulum güncellendi. Hizmet duraklatılmış durumda.'
        return
    }
    Basari "Hizmet kuruldu ve çalışıyor ($($ayar.profil)). Bekçi görevi her 15 dakikada ve ağ değişiminde denetleyecek."
    $sonuc = Invoke-Test -Hedefler @($ayar.hedefler)
    if ($sonuc -contains $false) {
        Uyari 'Bazı hedefler açılmıyor. Menüden "Çalışan ayarı bul ve kur" seçeneğini tekrar deneyin.'
    }
}

function Assert-KurulumSilmeYolu {
    $programlar = [Environment]::GetFolderPath('ProgramFiles')
    if (-not $programlar) { throw 'Windows Program Files dizini bulunamadı.' }
    $beklenen = Join-Path $programlar 'GoodbyeDPI-TR'
    if ([IO.Path]::GetFullPath($Script:KurulumDizini) -ine $beklenen) {
        throw 'Kurulum dizini doğrulanamadı; dosyalar silinmedi.'
    }
    if (-not (Test-Path -LiteralPath $beklenen)) { return }
    $kok = Get-Item -LiteralPath $beklenen -Force
    $ust = Get-Item -LiteralPath $programlar -Force
    if (-not $kok.PSIsContainer -or
        ($kok.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($ust.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Kurulum yolu bir bağlantı veya beklenmeyen bir dosya içeriyor.'
    }
    $dizinler = New-Object 'System.Collections.Generic.Stack[string]'
    $dizinler.Push($kok.FullName)
    while ($dizinler.Count -gt 0) {
        foreach ($oge in Get-ChildItem -LiteralPath ($dizinler.Pop()) -Force) {
            if ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Kurulum dizininde bağlantı bulundu: $($oge.FullName)"
            }
            if ($oge.PSIsContainer) { $dizinler.Push($oge.FullName) }
        }
    }
}

function Remove-KurulumDizini {
    try {
        Remove-Item -LiteralPath $Script:KurulumDizini -Recurse -Force
        return $true
    } catch {
        Write-Verbose "Kurulum dizini tamamen silinemedi: $($_.Exception.Message)"
        return $false
    }
}

function Invoke-Kaldir {
    param([switch]$Eski, [switch]$Temizle)
    Baslik 'Kaldırma'
    Assert-KurulumSilmeYolu
    if (Remove-Hizmet $Script:HizmetAdi) { Basari "$Script:HizmetAdi hizmeti kaldırıldı" } else { Yaz '  GoodbyeDPI-TR hizmeti yok.' }
    if (Get-BekciGorevi) {
        Unregister-ScheduledTask -TaskName $Script:GorevAdi -TaskPath '\' -Confirm:$false
        Basari 'Bekçi görevi kaldırıldı'
    }
    if ($Eski) {
        if (Remove-Hizmet 'GoodbyeDPI') { Basari 'Eski GoodbyeDPI hizmeti kaldırıldı' }
    }
    foreach ($y in @(@($Script:Kisayol) + @(Get-EkKisayolYollari) + @($Script:KaldirmaAnahtari))) {
        if (-not (Test-Path -LiteralPath $y)) { continue }
        if ($y -eq $Script:KaldirmaAnahtari -and (Get-ChildItem -LiteralPath $y)) {
            throw 'Kaldırma kaydında beklenmeyen alt anahtar var.'
        }
        Remove-Item -LiteralPath $y -Force -Confirm:$false
    }
    if (Test-Path -LiteralPath $Script:KurulumDizini) {
        Assert-KurulumSilmeYolu
        if (@(Get-KurulumSurucusu).Count -gt 0) {
            Yaz '  WinDivert sürücüsünün kapanması bekleniyor...' 'DarkGray'
            if (-not (Wait-KurulumSurucusuKalkar)) {
                Uyari 'Bu kurulumun WinDivert sürücüsü hâlâ yüklü (başka bir program kullanıyor olabilir).'
            }
        }
        if ((Remove-KurulumDizini) -or -not (Test-Path -LiteralPath $Script:KurulumDizini)) {
            Basari "Silindi: $Script:KurulumDizini"
        } else {
            Register-YenidenBaslatmadaSil $Script:KurulumDizini
            Uyari "Kullanımdaki dosyalar bilgisayar yeniden başlatıldığında silinecek: $Script:KurulumDizini"
        }
    }
    if (Test-Path -LiteralPath $Script:EskiVeriDizini) {
        Uyari "Eski sürümün veri klasörü korundu: $Script:EskiVeriDizini"
    }
    # Ölçüm geçmişi kullanıcı klasöründedir; yalnızca -Temizle ile ve bu kullanıcı için silinir.
    $onbellek = Get-KullaniciSurumOnbellekYolu
    if ($Temizle -and (Test-KullaniciYoluYonlendirmeli @($onbellek, $Script:OlcumDosyasi, "$Script:OlcumDosyasi.bak"))) {
        Uyari "Ölçüm klasörü bir bağlantı (junction/symlink) içeriyor; güvenlik için silinmedi: $(Split-Path $Script:OlcumDosyasi)"
        $Temizle = $false
    }
    if ($Temizle -and $onbellek -and (Test-Path -LiteralPath $onbellek)) { Remove-Item -LiteralPath $onbellek -Force }
    if ($Script:OlcumDosyasi -and (Test-Path -LiteralPath $Script:OlcumDosyasi)) {
        if ($Temizle) {
            foreach ($y in @($Script:OlcumDosyasi, "$Script:OlcumDosyasi.bak")) {
                if (Test-Path -LiteralPath $y) { Remove-Item -LiteralPath $y -Force }
            }
            $dizin = Split-Path $Script:OlcumDosyasi
            if (-not (Get-ChildItem -LiteralPath $dizin -Force)) { Remove-Item -LiteralPath $dizin -Force }
            Basari 'Bu kullanıcının ölçüm geçmişi silindi.'
        } else {
            Yaz "  Ölçüm geçmişi korundu: $Script:OlcumDosyasi (silmek için: kaldir -Temizle)" 'DarkGray'
        }
    }
    Yaz '  DNS ayarlarınıza dokunulmadı; bu araç sistem DNS ayarını değiştirmez.'
}

function Get-TestSonuclari([string[]]$Hedefler) {
    # Yalnızca ölçüm; ekrana yazmaz. Tur: hedef (istenen site) veya kontrol (genel internet).
    $sonuc = foreach ($h in @($Hedefler | Select-Object -Unique)) {
        $o = Invoke-HttpsOlcum $h
        [pscustomobject]@{ Alan = $o.Alan; Tur = 'hedef'; Erisim = [bool]$o.Erisim; HttpKodu = $o.HttpKodu; Durum = $o.Durum; Aciklama = $o.Aciklama }
    }
    $kontrol = foreach ($k in $Script:KontrolSiteleri) {
        $o = Invoke-HttpsOlcum $k
        [pscustomobject]@{ Alan = $o.Alan; Tur = 'kontrol'; Erisim = [bool]$o.Erisim; HttpKodu = $o.HttpKodu; Durum = $o.Durum; Aciklama = $o.Aciklama }
    }
    return @(@($sonuc) + @($kontrol))
}

function Invoke-Test {
    param([string[]]$Hedefler)
    Baslik 'Erişim testi (sistem DNS ile)'
    $sonuc = [ordered]@{}
    foreach ($h in @($Hedefler | Select-Object -Unique)) {
        $olcum = Invoke-HttpsOlcum $h
        $sonuc[$h] = $olcum.Erisim
        Write-HttpsSonucu $olcum
    }
    foreach ($k in $Script:KontrolSiteleri) {
        Write-HttpsSonucu (Invoke-HttpsOlcum $k)
    }
    return @($sonuc.Values)
}

function Get-ProfilPaylasimUrl($Ayar, [datetime]$Tarih = (Get-Date)) {
    # İSS-profil issue formunu doldurulmuş açan bağlantı. Yalnızca İSS adı, AS numarası ve
    # profil adı girer; IP adresi, DNS, hedefler ve ölçümler girmez.
    if (-not $Ayar -or -not $Ayar.profil) { throw 'Kayıtlı profil yok. Önce `bul` ve `kur` çalıştırın.' }
    $profil = [string]$Ayar.profil
    if ($profil -notmatch '^[a-z0-9-]{1,40}$') { throw 'Kayıtlı profil adı geçersiz.' }
    $iss = 'Bilinmiyor'
    if ($Ayar.iss -is [string] -and $Ayar.iss.Trim()) {
        $iss = ($Ayar.iss -replace '[\x00-\x1f]', ' ').Trim()
        if ($iss.Length -gt 80) { $iss = $iss.Substring(0, 80) }
        if ("$($Ayar.asn)" -match '^\d{1,10}$') { $iss = "$iss (AS$($Ayar.asn))" }
    }
    $alanlar = [ordered]@{
        template = 'iss-profil.yml'
        title = "[profil] $profil"
        iss = $iss
        profil = $profil
        tarih = $Tarih.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    }
    $sorgu = ($alanlar.Keys | ForEach-Object { $_ + '=' + [Uri]::EscapeDataString([string]$alanlar[$_]) }) -join '&'
    return "$Script:ProjeUrl/issues/new?$sorgu"
}

function Invoke-ProfilPaylas {
    Baslik 'Çalışan profili paylaş'
    $url = Get-ProfilPaylasimUrl (Read-Ayarlar)
    Yaz '  Aşağıdaki bağlantı GitHub''da doldurulmuş bir "İSS profil bildirimi" formu açar.'
    Uyari 'Bağlantı İSS adınızı, AS numaranızı ve profil adınızı içerir. Hiçbir şey otomatik gönderilmez.'
    Yaz ''
    Yaz "  $url" 'Cyan'
}

function Get-EngelTeshisi($Sistem, $Doh, [bool]$AgVar, [bool]$HizmetAcik, [bool]$Kapsamda = $true) {
    # Sistem DNS'i ve DoH ile yapılan iki HTTPS denemesinden engelin türünü çıkarır.
    # Kesin değildir: zaman aşımı DPI'nin paketleri sessizce düşürmesinden de olabilir.
    $tur = 'belirsiz'
    $aciklama = 'Engel türü belirlenemedi.'
    $oneri = '`rapor` çıktısıyla bir issue açın.'
    if (-not $AgVar) {
        $tur = 'internet-yok'; $aciklama = 'Genel internet bağlantısı yok; engel teşhisi yapılamaz.'
        $oneri = 'Modem ve ağ bağlantınızı denetleyin.'
    } elseif ($Sistem.Erisim) {
        $tur = 'engel-yok'
        $aciklama = if ($HizmetAcik) { 'Site açılıyor (GoodbyeDPI-TR açık).' } else { 'Site açılıyor; hizmet kapalıyken bile engel yok.' }
        $oneri = ''
    } elseif ($null -ne $Doh -and $Doh.Erisim) {
        $tur = 'dns'
        $aciklama = 'DNS engeli: sistem DNS sunucusu bu adı çözmüyor ya da yanlış adrese yönlendiriyor; şifreli DNS (DoH) ile site açılıyor.'
        $oneri = if ($HizmetAcik) { 'Hizmet açık olduğu hâlde DNS engeli sürüyor: `bul` ile DNS yönlendirmesini yeniden arayın.' } else { '`bul` ve `kur` ile DNS yönlendirmeli bir profil kurun.' }
    } elseif ($null -eq $Doh) {
        $aciklama = 'Site açılmıyor; DoH sunucularına ulaşılamadığı için DNS engeli ayırt edilemedi.'
    } else {
        switch ($Doh.Durum) {
            { $_ -in @('tls', 'aktarim', 'yanit') } {
                $tur = 'dpi'
                $aciklama = 'Sunucuya bağlanılıyor ama TLS el sıkışması kesiliyor: büyük olasılıkla SNI tabanlı DPI engeli.'
                $oneri = if ($HizmetAcik -and -not $Kapsamda) {
                    "Site hizmetin alan adı listesinde değil, bu yüzden DPI aşılmıyor: ``alan-ekle -Hedef $($Sistem.Alan)`` ile ekleyin."
                } elseif ($HizmetAcik) {
                    'Mevcut profil bu engeli aşamıyor: `bul -Onizleme` ile başka profilleri deneyin.'
                } else { 'GoodbyeDPI bu engeli aşabilir: `bul` ve `kur` çalıştırın.' }
            }
            { $_ -in @('baglanti', 'zaman-asimi') } {
                $tur = 'ip'
                $aciklama = 'Sunucuya TCP bağlantısı bile kurulamıyor: büyük olasılıkla IP engeli ya da site kapalı.'
                $oneri = 'GoodbyeDPI IP engelini aşamaz; VPN gerekir. Önce sitenin başka bir ağdan açıldığını doğrulayın.'
            }
            'sertifika' {
                $tur = 'araya-girme'
                $aciklama = 'Sertifika doğrulanamadı: bağlantı başka bir sunucuya (ör. İSS uyarı sayfasına) yönlendiriliyor olabilir.'
                $oneri = 'Tarayıcıda uyarıyı geçmeyin. `bul` ile DNS yönlendirmeli bir profil deneyin.'
            }
            'dns' {
                $tur = 'alan-yok'
                $aciklama = 'Ad şifreli DNS ile de çözülemedi: alan adı yanlış yazılmış ya da site kapanmış olabilir.'
                $oneri = 'Alan adını denetleyin.'
            }
        }
    }
    return [pscustomobject]@{
        Alan = $Sistem.Alan; Tur = $tur; Aciklama = $aciklama; Oneri = $oneri
        SistemDurumu = $Sistem.Durum; DohDurumu = $(if ($null -ne $Doh) { $Doh.Durum } else { $null }); HizmetAcik = $HizmetAcik
    }
}

function Test-ListeKapsami([string]$Alan, $Ayar, [string[]]$Liste) {
    # GoodbyeDPI kara listesi alan adını ve alt alan adlarını kapsar. Genel kapsamda veya liste
    # okunamadığında site kapsamda sayılır (yanlışlıkla "listede değil" denmesin).
    if ($null -eq $Ayar -or $Ayar.genel -eq $true -or $null -eq $Liste) { return $true }
    $a = ([string]$Alan).ToLowerInvariant()
    foreach ($l in $Liste) {
        if ($a -eq $l -or $a.EndsWith(".$l")) { return $true }
    }
    return $false
}

function Invoke-Neden([string[]]$Hedefler) {
    Baslik 'Engel teşhisi'
    $bilgi = $null
    try { $bilgi = Get-GdpiHizmetBilgisi } catch { $bilgi = $null }
    $hizmetAcik = $null -ne $bilgi -and $bilgi.State -eq 'Running'
    $ayar = $null
    try { $ayar = Read-Ayarlar } catch { $ayar = $null }
    $listeDosyasi = Join-Path $Script:KurulumDizini 'liste.txt'
    $liste = if (Test-Path -LiteralPath $listeDosyasi -PathType Leaf) { @(Read-AlanAdlari @($listeDosyasi)) } else { $null }
    $agVar = Test-AgVar
    $doh = if ($agVar) { Find-Doh } else { $null }
    if ($agVar -and -not $doh) { Uyari 'Şifreli DNS (DoH) sunucularına ulaşılamadı; DNS engeli ayırt edilemeyecek.' }
    foreach ($h in @($Hedefler | Select-Object -Unique)) {
        $sistem = Invoke-HttpsOlcum $h
        $dohSonucu = if ($doh -and -not $sistem.Erisim) { Invoke-HttpsOlcum $h $doh } else { $null }
        $t = Get-EngelTeshisi $sistem $dohSonucu $agVar $hizmetAcik (Test-ListeKapsami $h $ayar $liste)
        if ($t.Tur -eq 'engel-yok') { Basari "$($t.Alan): $($t.Aciklama)" } else { Uyari "$($t.Alan): $($t.Aciklama)" }
        if ($t.Oneri) { Yaz "      Öneri: $($t.Oneri)" }
    }
    Yaz '  Not: Teşhis iki ölçüme dayanır ve kesin değildir.' 'DarkGray'
}

function Write-HttpsSonucu($Olcum) {
    $mesaj = "$($Olcum.Alan): $($Olcum.Aciklama)"
    if (-not $Olcum.Erisim) {
        Hata $mesaj
    } elseif ($Olcum.HttpKodu -ge 400) {
        Uyari $mesaj
    } else {
        Basari $mesaj
    }
}

function Get-DurumOzeti {
    $sonuc = [ordered]@{
        SemaSurumu = 1
        Surum = $Script:Surum
        OkumaZamani = (Get-Date).ToUniversalTime().ToString('o')
        Hizmet = 'Unknown'
        Baslangic = $null
        Duraklatildi = $null
        DuraklatmaBitisi = $null
        Profil = $null
        Genel = $null
        AyarOkundu = $false
        SonOlcum = $null
        BekciSonDegisiklik = $null
        KapaliKategoriler = @()
        Uyarilar = @()
        Hatalar = @()
    }
    try {
        $hizmet = Get-GdpiHizmetBilgisi
        if ($hizmet) {
            $sonuc.Hizmet = [string]$hizmet.State
            $sonuc.Baslangic = [string]$hizmet.StartMode
            $sonuc.Duraklatildi = $hizmet.StartMode -eq 'Disabled'
            if ($sonuc.Duraklatildi) {
                $bitis = Read-DuraklatmaBitisi
                if ($bitis) { $sonuc.DuraklatmaBitisi = $bitis.ToString('s') }
            }
        } else {
            $sonuc.Hizmet = 'NotInstalled'
            $sonuc.Duraklatildi = $false
        }
    } catch {
        $sonuc.Hatalar += 'Hizmet bilgisi okunamadı.'
    }
    $uyarilar = New-Object 'System.Collections.Generic.List[string]'
    try {
        $ayar = Read-Ayarlar $uyarilar
        if ($ayar) {
            Get-HizmetKomutu $ayar | Out-Null
            $sonuc.Profil = [string]$ayar.profil
            $sonuc.Genel = [bool]$ayar.genel
            $sonuc.AyarOkundu = $true
        }
    } catch {
        $sonuc.Hatalar += 'Kaydedilmiş ayarlar okunamadı veya doğrulanamadı.'
    }
    $sonuc.KapaliKategoriler = @(Get-KapaliKategoriler $uyarilar)
    try {
        $bekci = Read-BekciDurumu
        if ($bekci.sonDegisiklik) {
            $sonuc.BekciSonDegisiklik = [pscustomobject]@{ Zaman = [string]$bekci.sonDegisiklik; Not = $bekci.sonDegisiklikNotu }
        }
    } catch {
        $sonuc.Hatalar += 'Bekçi durumu okunamadı.'
    }
    try {
        $olcumler = @(Read-OlcumGecmisi $uyarilar)
        if ($olcumler.Count -gt 0) { $sonuc.SonOlcum = $olcumler[$olcumler.Count - 1] }
    } catch {
        $sonuc.Hatalar += 'Ölçüm geçmişi okunamadı.'
    }
    $sonuc.Uyarilar = @($uyarilar.ToArray())
    return [pscustomobject]$sonuc
}

function Invoke-Durum {
    Baslik 'Durum'
    Show-YeniSurum
    $h = Get-Hizmet $Script:HizmetAdi
    $duraklatilmis = $h -and (Get-GdpiHizmetBilgisi).StartMode -eq 'Disabled'
    if ($h) { Yaz "  Hizmet: $($h.Status)" } else { Yaz '  Hizmet: kurulu değil' }
    if ($duraklatilmis) {
        $bitis = Read-DuraklatmaBitisi
        if ($bitis) {
            Yaz "  Otomatik başlatma: duraklatıldı ($($bitis.ToString('dd.MM HH:mm')) sonrasında bekçi yeniden açar)"
        } else {
            Yaz '  Otomatik başlatma: duraklatıldı'
        }
    }
    $g = Get-ScheduledTask -TaskName $Script:GorevAdi -ErrorAction SilentlyContinue
    if ($g) {
        $bilgi = $g | Get-ScheduledTaskInfo
        Yaz "  Bekçi: $($g.State), son çalışma $($bilgi.LastRunTime)"
        try {
            $bekci = Read-BekciDurumu
            if ($bekci.sonDegisiklik) { Yaz "  Bekçinin son değişikliği: $($bekci.sonDegisiklik) - $($bekci.sonDegisiklikNotu)" }
        } catch {
            Uyari "Bekçi durumu okunamadı: $($_.Exception.Message)"
        }
    } else { Yaz '  Bekçi: kurulu değil' }
    $ayar = Read-Ayarlar
    if ($ayar) {
        Yaz "  Profil: $($ayar.profil)  ($($ayar.arg))"
        if ($ayar.iss) { Yaz "  İSS:    $($ayar.iss) (AS$($ayar.asn))" }
        if ($ayar.dns) {
            $v6 = if ($ayar.dns.V6Etkin) { ', IPv6 dahil' } else { '' }
            Yaz "  DNS:    $($ayar.dns.Ad) $($ayar.dns.V4):$($ayar.dns.Port)$v6"
        } else { Yaz '  DNS:    yönlendirme yok' }
        if ($ayar.genel) { Yaz '  Kapsam: tüm trafik' } else { Yaz '  Kapsam: yalnızca listedeki alan adları' }
        if (Test-Path $Script:GunlukDosyasi) {
            Yaz '  Bekçi günlüğü (son 5):'
            Get-Content $Script:GunlukDosyasi -Tail 5 -Encoding UTF8 | ForEach-Object { Yaz "    $_" 'DarkGray' }
        }
        if (-not $duraklatilmis) { Invoke-Test -Hedefler @($ayar.hedefler) | Out-Null }
    }
}

# Yerel ve gizlilik korumalı teşhis: ağ istekleri, servis değişikliği veya log dökümü yok.
# Rapor; IP, DNS sunucu adresi, hedef alan adları, kullanıcı adı ve mutlak yol içermez.
function Get-TaniRapor {
    param([switch]$IssDahil)
    $ayar = $null
    $ayarGecerli = $true
    try { $ayar = Read-Ayarlar } catch { $ayarGecerli = $false }

    $hizmet = Get-Hizmet $Script:HizmetAdi
    $gorev = Get-ScheduledTask -TaskName $Script:GorevAdi -ErrorAction SilentlyContinue
    $listeYolu = Join-Path $Script:KurulumDizini 'liste.txt'
    $listeSayisi = $null
    if (Test-Path $listeYolu) {
        $listeSayisi = @(Get-Content $listeYolu -Encoding ASCII | Where-Object { $_.Trim() }).Count
    }
    $gunlukVar = Test-Path $Script:GunlukDosyasi

    $hizmetDurumu = 'NotInstalled'
    if ($hizmet) { $hizmetDurumu = [string]$hizmet.Status }
    $gorevDurumu = 'NotInstalled'
    if ($gorev) { $gorevDurumu = [string]$gorev.State }

    $profil = $null
    $dnsSaglayici = $null
    $kapsam = $null
    if ($ayar) {
        $profil = [string]$ayar.profil
        if ($ayar.dns) { $dnsSaglayici = [string]$ayar.dns.Ad }
        $kapsam = if ($ayar.genel) { 'all-traffic' } else { 'domain-list' }
    }

    $rapor = [pscustomobject][ordered]@{
        reportSchemaVersion = 1
        generatedUtc = (Get-Date).ToUniversalTime().ToString('o')
        applicationVersion = $Script:Surum
        architecture = Get-Mimari
        installationPresent = (Test-Path $Script:KurulumDizini)
        serviceStatus = $hizmetDurumu
        watchdogStatus = $gorevDurumu
        configurationReadable = [bool]$ayarGecerli
        configurationPresent = [bool]$ayar
        selectedProfile = $profil
        scope = $kapsam
        dnsProviderName = $dnsSaglayici
        activeDomainCount = $listeSayisi
        watchdogLogPresent = [bool]$gunlukVar
    }
    # İSS adı ve AS numarası yalnızca açıkça istenirse eklenir (kayıtlı ayardan; ağ isteği yok).
    if ($IssDahil) {
        $issAdi = $null; $issAsn = $null
        if ($ayar) {
            if ($ayar.iss -is [string] -and $ayar.iss.Length -le 100) { $issAdi = $ayar.iss }
            if ([string]$ayar.asn -match '^\d{1,10}$') { $issAsn = [string]$ayar.asn }
        }
        $rapor | Add-Member -NotePropertyName ispName -NotePropertyValue $issAdi
        $rapor | Add-Member -NotePropertyName ispAsn -NotePropertyValue $issAsn
    }
    return $rapor
}

function Invoke-Rapor {
    param([switch]$IssDahil)
    # Kullanıcının geçici klasörüne yazar; SYSTEM veya yönetici yetkisi gerektirmez.
    $ad = 'GoodbyeDPI-TR-rapor-{0}-{1}.json' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), ([guid]::NewGuid().ToString('N').Substring(0, 8))
    $hedef = Join-Path ([IO.Path]::GetTempPath()) $ad
    Get-TaniRapor -IssDahil:$IssDahil | ConvertTo-Json -Depth 4 | Set-Content -Path $hedef -Encoding UTF8
    Basari "Teşhis raporu oluşturuldu: $hedef"
    Uyari 'Raporun içinde IP adresleri, hedef siteler veya ham günlükler bulunmaz.'
    if ($IssDahil) { Uyari 'Rapor, isteğiniz üzerine İSS adı ve AS numarasını içerir.' }
}

function Invoke-Doktor {
    Baslik 'Doktor'
    if (Test-Yonetici) { Basari 'Yönetici yetkisi var' } else { Hata 'Yönetici yetkisi yok' }

    $mimari = Get-Mimari
    if ($mimari) { Basari "Mimari: $mimari" } else { Hata "Mimari desteklenmiyor: $env:PROCESSOR_ARCHITECTURE (WinDivert ARM64'te çalışmaz)" }

    if (Get-Curl) { Basari 'Windows curl.exe mevcut' } else { Hata 'Windows curl.exe yok (Windows 10 1803+ gerekir)' }

    $catisanlar = @(
        @{ Ad = 'Kaspersky';        Surec = @('avp', 'avpui');            Hizmet = @('AVP*', 'klif') }
        @{ Ad = 'Avast/AVG';        Surec = @('AvastSvc', 'AVGSvc');      Hizmet = @('aswSP', 'avgSP') }
        @{ Ad = 'zapret';           Surec = @('winws');                   Hizmet = @('winws1', 'zapret') }
        @{ Ad = 'ByeDPI';           Surec = @('ciadpi');                  Hizmet = @('ByeDPI') }
        @{ Ad = 'WireSock';         Surec = @('wiresock-client');         Hizmet = @('wiresock-client-service') }
        @{ Ad = 'ProxiFyre';        Surec = @('ProxiFyre');               Hizmet = @('ProxiFyre') }
        @{ Ad = 'Eski GoodbyeDPI';  Surec = @();                          Hizmet = @('GoodbyeDPI') }
    )
    $bulundu = $false
    foreach ($c in $catisanlar) {
        $var = @($c.Surec | ForEach-Object { Get-Process -Name $_ -ErrorAction SilentlyContinue }) +
               @($c.Hizmet | ForEach-Object { Get-Service -Name $_ -ErrorAction SilentlyContinue })
        if ($var | Where-Object { $_ }) { Uyari "$($c.Ad) bulundu: GoodbyeDPI ile çakışabilir"; $bulundu = $true }
    }
    foreach ($s in Get-YabanciGdpiSurecleri) { Uyari "Hizmet dışı goodbyedpi.exe çalışıyor (PID $($s.Id), $($s.Path))"; $bulundu = $true }
    if (-not $bulundu) { Basari 'Çakışan yazılım bulunmadı' }

    $wd = Get-Hizmet 'WinDivert'
    if ($wd) { Yaz "  WinDivert sürücüsü: $($wd.Status)" }

    $vpn = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and $_.InterfaceDescription -match 'TAP|WireGuard|Wintun|VPN|TUN' }
    foreach ($v in $vpn) { Uyari "Etkin VPN bağdaştırıcısı: $($v.Name) ($($v.InterfaceDescription))" }

    if (Test-GenelIPv6) { Yaz '  IPv6: genel adres var' } else { Yaz '  IPv6: genel adres yok' }
    $dnsler = Get-DnsClientServerAddress -ErrorAction SilentlyContinue | Where-Object { $_.ServerAddresses }
    foreach ($d in $dnsler) { Yaz "  DNS [$($d.InterfaceAlias)]: $($d.ServerAddresses -join ', ')" }

    $doh = Find-Doh
    if ($doh) { Basari "DoH erişilebilir: $doh" } else { Hata 'Hiçbir DoH sunucusuna ulaşılamıyor' }
    foreach ($k in $Script:KontrolSiteleri) { if (Test-Https $k) { Basari "$k açılıyor" } else { Hata "$k açılmıyor" } }
}

function Assert-ListeDegisikligi([string]$Eski, [string[]]$Yeni) {
    # Liste main dalından imzasız indirilir ve bekçi bunu SYSTEM olarak her gün uygular.
    # Hatalı bir birleştirme listeyi boşaltmasın veya ilgisiz alan adlarıyla şişirmesin:
    # tek otomatik güncellemede eski alanların yarısından fazlası silinemez, liste üç katından
    # büyüyemez. Kullanıcı liste-guncelle ile bilerek uygularsa sınır uyarıya dönüşür.
    $eskiAlanlar = @($Eski -split "`r?`n" | ForEach-Object { ($_ -replace '#.*$', '').Trim().ToLowerInvariant() } |
        Where-Object { $_ } | Select-Object -Unique)
    if ($eskiAlanlar.Count -lt 10) { return }
    $yeniKume = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($a in $Yeni) { [void]$yeniKume.Add($a) }
    $silinen = @($eskiAlanlar | Where-Object { -not $yeniKume.Contains($_) }).Count
    if ($silinen * 2 -gt $eskiAlanlar.Count) {
        throw "İndirilen liste mevcut $($eskiAlanlar.Count) alan adının $silinen tanesini siliyor; olağandışı değişiklik, güncellenmedi."
    }
    if ($yeniKume.Count -gt 3 * $eskiAlanlar.Count) {
        throw "İndirilen liste $($eskiAlanlar.Count) alan adından $($yeniKume.Count) alan adına çıkıyor; olağandışı değişiklik, güncellenmedi."
    }
}

function Update-Liste([switch]$Elle) {
    # Önce kaynağı ve birleşik listeyi ayrı dosyalarda doğrula. Bir hata varsa etkin
    # listeye dokunma; hizmet başlangıcı başarısızsa eski dosyaları geri yükle.
    $hedef = Join-Path $Script:KurulumDizini 'listeler\turkiye.txt'
    if (-not (Test-Path (Split-Path $hedef))) { throw 'GoodbyeDPI-TR kurulu değil.' }
    $oncekiTls = [Net.ServicePointManager]::SecurityProtocol
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $icerik = (Invoke-WebRequest -Uri $Script:ListeUrl -UseBasicParsing -TimeoutSec 15).Content
    } finally {
        [Net.ServicePointManager]::SecurityProtocol = $oncekiTls
    }
    $alanlar = @($icerik -split "`r?`n" | ForEach-Object { ($_ -replace '#.*$', '').Trim().ToLowerInvariant() } | Where-Object { $_ })
    $gecersiz = @($alanlar | Where-Object { -not (Test-AlanAdi $_) })
    if ($gecersiz.Count -gt 0 -or $alanlar.Count -lt 3 -or $alanlar.Count -gt 5000) {
        throw "İndirilen liste geçersiz ($($alanlar.Count) satır, $($gecersiz.Count) hatalı); güncellenmedi."
    }
    $eski = ''
    if (Test-Path -LiteralPath $hedef) { $eski = (Get-Content -LiteralPath $hedef -Raw -Encoding UTF8) -replace "`r", '' }
    if ($eski.Trim() -eq ($icerik -replace "`r", '').Trim()) { return $false }
    try {
        Assert-ListeDegisikligi $eski $alanlar
    } catch {
        if (-not $Elle) { throw }
        Uyari "$($_.Exception.Message -replace '; güncellenmedi\.$', '') Elle istendiği için uygulanıyor."
    }

    $ayar = Read-Ayarlar
    $ekler = @(); if ($ayar) { $ekler = @($ayar.hedefler) }
    $hizmet = Get-Hizmet $Script:HizmetAdi
    if ($hizmet -and $hizmet.Status -notin 'Running', 'Stopped') {
        throw "Hizmet kararlı bir durumda değil ($($hizmet.Status)); liste güncellenmedi."
    }
    $calisiyordu = $hizmet -and $hizmet.Status -eq 'Running'
    $yenidenBaslat = $calisiyordu -and (Get-GdpiHizmetBilgisi).StartMode -ne 'Disabled'
    if ($calisiyordu -and -not $yenidenBaslat) {
        throw 'Duraklatılan hizmet hâlâ çalışıyor; liste güncellenmedi.'
    }

    $kimlik = [Guid]::NewGuid().ToString('N')
    $birlesik = Join-Path $Script:KurulumDizini 'liste.txt'
    $dosyalar = foreach ($yol in $hedef, $birlesik) {
        [pscustomobject]@{
            Hedef = $yol
            Gecici = "$yol.$kimlik.tmp"
            Yedek = "$yol.$kimlik.bak"
            Degisti = $false
        }
    }
    $durdurmaDenendi = $false
    $yedekleriTut = $false
    try {
        [IO.File]::WriteAllText($dosyalar[0].Gecici, $icerik.TrimEnd(), [Text.Encoding]::UTF8)
        $kaynaklar = @(Get-ListeDosyalari $Script:KurulumDizini | Where-Object { $_ -ne $hedef })
        $kaynaklar += $dosyalar[0].Gecici
        Write-Liste $kaynaklar $ekler $dosyalar[1].Gecici | Out-Null
        if ($yenidenBaslat) {
            $durdurmaDenendi = $true
            Stop-Hizmet $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) { throw 'Hizmet durdurulamadı.' }
        }
        foreach ($dosya in $dosyalar) {
            if ([IO.Directory]::Exists($dosya.Hedef)) {
                throw "Liste dosyası yerine klasör var: $($dosya.Hedef)"
            }
            if ([IO.File]::Exists($dosya.Hedef)) {
                [IO.File]::Replace($dosya.Gecici, $dosya.Hedef, $dosya.Yedek)
            } else {
                [IO.File]::Move($dosya.Gecici, $dosya.Hedef)
            }
            $dosya.Degisti = $true
        }
        if ($yenidenBaslat) {
            Start-Service $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Yeni listeyle hizmet başlatılamadı.' }
        }
    } catch {
        $ilkHata = $_
        try {
            $degisenler = @($dosyalar | Where-Object { $_.Degisti -or [IO.File]::Exists($_.Yedek) })
            if ($durdurmaDenendi -and $degisenler) {
                Stop-Hizmet $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) { throw 'Geri alma için hizmet durdurulamadı.' }
            }
            foreach ($dosya in $degisenler) {
                if ([IO.File]::Exists($dosya.Yedek)) {
                    if ([IO.File]::Exists($dosya.Hedef)) {
                        [IO.File]::Replace($dosya.Yedek, $dosya.Hedef, [NullString]::Value)
                    } else {
                        [IO.File]::Move($dosya.Yedek, $dosya.Hedef)
                    }
                } else {
                    [IO.File]::Delete($dosya.Hedef)
                }
            }
            if ($durdurmaDenendi -and (Get-Hizmet $Script:HizmetAdi).Status -ne 'Running') {
                Start-Service $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet önceki listeyle başlatılamadı.' }
            }
        } catch {
            $yedekleriTut = $true
            throw "Liste güncellenemedi: $($ilkHata.Exception.Message) Geri alma başarısız: $($_.Exception.Message)"
        }
        throw $ilkHata
    } finally {
        foreach ($dosya in $dosyalar) {
            $temizlenecek = @($dosya.Gecici)
            if (-not $yedekleriTut) { $temizlenecek += $dosya.Yedek }
            foreach ($yol in $temizlenecek) {
                if ([IO.File]::Exists($yol)) {
                    try { [IO.File]::Delete($yol) } catch { Uyari "Geçici dosya silinemedi: $yol" }
                }
            }
        }
    }
    return $true
}

function Invoke-ListeGuncelle {
    Baslik 'Liste güncelleme'
    if (Update-Liste -Elle) { Basari 'Liste güncellendi. Hizmet çalışıyorsa yeniden başlatıldı.' } else { Basari 'Liste zaten güncel.' }
}

function Get-KullaniciListeYolu {
    $kurulu = Join-Path $Script:KurulumDizini 'listeler\kullanici.txt'
    if (Test-Path -LiteralPath (Split-Path $kurulu)) { return $kurulu }
    return (Join-Path $Script:KaynakDizini 'listeler\kullanici.txt')
}

function Get-KullaniciAlanlari {
    $yol = Get-KullaniciListeYolu
    $alanlar = if (Test-Path -LiteralPath $yol -PathType Leaf) { @(Read-AlanAdlari @($yol)) } else { @() }
    return [pscustomobject]@{
        Dosya   = $yol
        Alanlar = $alanlar
    }
}

function Invoke-ListeIslemi([string[]]$Yollar, [string]$HataBasligi, [scriptblock]$Hazirla) {
    # Dosyaları geçici kopyalara hazırlar, hizmeti durdurur, hepsini değiştirir ve yeniden başlatır.
    # Herhangi bir adım başarısız olursa dosyalar ve hizmet önceki durumuna döndürülür.
    $hizmet = Get-Hizmet $Script:HizmetAdi
    if ($hizmet -and $hizmet.Status -notin 'Running', 'Stopped') {
        throw "Hizmet kararlı bir durumda değil ($($hizmet.Status)); liste güncellenmedi."
    }
    $calisiyordu = $hizmet -and $hizmet.Status -eq 'Running'
    $yenidenBaslat = $calisiyordu -and (Get-GdpiHizmetBilgisi).StartMode -ne 'Disabled'
    if ($calisiyordu -and -not $yenidenBaslat) {
        throw 'Duraklatılan hizmet hâlâ çalışıyor; liste güncellenmedi.'
    }

    $kimlik = [Guid]::NewGuid().ToString('N')
    $dosyalar = @(foreach ($yol in $Yollar) {
        [pscustomobject]@{ Hedef = $yol; Gecici = "$yol.$kimlik.tmp"; Yedek = "$yol.$kimlik.bak"; Degisti = $false }
    })
    $durdurmaDenendi = $false
    $yedekleriTut = $false
    try {
        & $Hazirla $dosyalar

        if ($yenidenBaslat) {
            $durdurmaDenendi = $true
            Stop-Hizmet $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) { throw 'Hizmet durdurulamadı.' }
        }
        foreach ($dosya in $dosyalar) {
            if ([IO.File]::Exists($dosya.Hedef)) {
                [IO.File]::Replace($dosya.Gecici, $dosya.Hedef, $dosya.Yedek)
            } else {
                [IO.File]::Move($dosya.Gecici, $dosya.Hedef)
            }
            $dosya.Degisti = $true
        }
        if ($yenidenBaslat) {
            Start-Service $Script:HizmetAdi
            if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Yeni listeyle hizmet başlatılamadı.' }
        }
    } catch {
        $ilkHata = $_
        try {
            $degisenler = @($dosyalar | Where-Object { $_.Degisti -or [IO.File]::Exists($_.Yedek) })
            if ($durdurmaDenendi -and $degisenler) {
                Stop-Hizmet $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Stopped' 2)) { throw 'Geri alma için hizmet durdurulamadı.' }
            }
            foreach ($dosya in $degisenler) {
                if ([IO.File]::Exists($dosya.Yedek)) {
                    if ([IO.File]::Exists($dosya.Hedef)) {
                        [IO.File]::Replace($dosya.Yedek, $dosya.Hedef, [NullString]::Value)
                    } else {
                        [IO.File]::Move($dosya.Yedek, $dosya.Hedef)
                    }
                } else {
                    [IO.File]::Delete($dosya.Hedef)
                }
            }
            if ($durdurmaDenendi -and (Get-Hizmet $Script:HizmetAdi).Status -ne 'Running') {
                Start-Service $Script:HizmetAdi
                if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet önceki listeyle başlatılamadı.' }
            }
        } catch {
            $yedekleriTut = $true
            throw "$($HataBasligi): $($ilkHata.Exception.Message) Geri alma başarısız: $($_.Exception.Message)"
        }
        throw $ilkHata
    } finally {
        foreach ($dosya in $dosyalar) {
            $temizlenecek = @($dosya.Gecici)
            if (-not $yedekleriTut) { $temizlenecek += $dosya.Yedek }
            foreach ($yol in $temizlenecek) {
                if ([IO.File]::Exists($yol)) {
                    try { [IO.File]::Delete($yol) } catch { Uyari "Geçici dosya silinemedi: $yol" }
                }
            }
        }
    }
    return $true
}

function Update-KullaniciListesi {
    param(
        [string[]]$Ekle = @(),
        [string[]]$Sil = @()
    )
    $listeDizini = Join-Path $Script:KurulumDizini 'listeler'
    if (-not (Test-Path -LiteralPath $listeDizini)) { throw 'GoodbyeDPI-TR kurulu değil.' }
    $hedef = Join-Path $listeDizini 'kullanici.txt'
    $birlesik = Join-Path $Script:KurulumDizini 'liste.txt'

    $normEkle = @($Ekle | ForEach-Object { ConvertTo-AlanAdi $_ } | Where-Object { $_ } | Select-Object -Unique)
    $normSil = @($Sil | ForEach-Object { ConvertTo-AlanAdi $_ } | Where-Object { $_ } | Select-Object -Unique)
    foreach ($a in ($normEkle + $normSil)) {
        if (-not (Test-AlanAdi $a)) { throw "Geçersiz alan adı: $a" }
    }
    if ($normEkle.Count -eq 0 -and $normSil.Count -eq 0) { throw 'En az bir alan adı belirtin (-Hedef ornek.com).' }

    $mevcut = if (Test-Path -LiteralPath $hedef -PathType Leaf) { @(Read-AlanAdlari @($hedef)) } else { @() }
    $yeni = New-Object 'System.Collections.Generic.List[string]'
    foreach ($a in $mevcut) {
        # ConvertTo-AlanAdi "www." önekini atar; eski sürümlerden veya elle eklenmiş "www." satırları
        # da aynı alan adıyla silinebilsin.
        $karsilik = if ($a.StartsWith('www.')) { $a.Substring(4) } else { $a }
        if ($normSil -notcontains $a -and $normSil -notcontains $karsilik) { $yeni.Add($a) }
    }
    foreach ($a in $normEkle) {
        if (-not $yeni.Contains($a)) { $yeni.Add($a) }
    }
    $yeniDizi = @($yeni | Sort-Object -Unique)
    $mevcutDizi = @($mevcut | Sort-Object -Unique)
    if (($yeniDizi -join "`n") -eq ($mevcutDizi -join "`n")) { return $false }

    $ayar = Read-Ayarlar
    $ekler = @(); if ($ayar) { $ekler = @($ayar.hedefler) }
    # Betik bloğu çağıranın değişkenlerini ($hedef, $yeniDizi, $ekler) dinamik kapsamla okur.
    Invoke-ListeIslemi @($hedef, $birlesik) 'Özel liste güncellenemedi' {
        param($Dosyalar)
        $icerik = @('# Kullanıcı özel alan adı listesi (GoodbyeDPI-TR)') + $yeniDizi
        [IO.File]::WriteAllText($Dosyalar[0].Gecici, ($icerik -join "`r`n") + "`r`n", [Text.UTF8Encoding]::new($false))
        $kaynaklar = @(Get-ListeDosyalari $Script:KurulumDizini | Where-Object { $_ -ne $hedef })
        $kaynaklar += $Dosyalar[0].Gecici
        Write-Liste $kaynaklar $ekler $Dosyalar[1].Gecici | Out-Null
    } | Out-Null
    return $true
}

function Get-KategoriDurumu {
    $kok = if (Test-Path -LiteralPath (Join-Path $Script:KurulumDizini 'listeler')) { $Script:KurulumDizini } else { $Script:KaynakDizini }
    $kategoriler = Get-ListeKategorileri (Get-ListeDosyalari $kok)
    $kapali = @(Get-KapaliKategoriler)
    return @(foreach ($ad in $kategoriler.Keys) {
        [pscustomobject]@{ Ad = $ad; AlanSayisi = $kategoriler[$ad].Count; Acik = ($kapali -notcontains $ad) }
    })
}

function Invoke-KategoriListele {
    Baslik 'Liste kategorileri'
    $durum = @(Get-KategoriDurumu)
    if ($durum.Count -eq 0) { Yaz '  Listede kategori yok.' 'DarkGray' }
    foreach ($k in $durum) {
        $hal = if ($k.Acik) { 'açık' } else { 'kapalı' }
        Yaz ('  {0,-12} {1,4} alan adı  {2}' -f $k.Ad, $k.AlanSayisi, $hal)
    }
    Yaz '  Kayıtlı test hedefleri ve kullanici.txt kategoriden bağımsız olarak her zaman açıktır.' 'DarkGray'
    return $durum
}

function Set-KategoriDurumu([string]$Ad, [bool]$Acik) {
    $listeDizini = Join-Path $Script:KurulumDizini 'listeler'
    if (-not (Test-Path -LiteralPath $listeDizini)) { throw 'GoodbyeDPI-TR kurulu değil.' }
    $ad = ([string]$Ad).Trim().ToLowerInvariant()
    if ($ad -notmatch '^[a-z0-9-]{1,32}$') { throw "Geçersiz kategori adı: $Ad" }
    $kategoriler = Get-ListeKategorileri (Get-ListeDosyalari $Script:KurulumDizini)
    if (-not $kategoriler.Contains($ad)) {
        throw "Bilinmeyen kategori: $ad. Mevcut kategoriler: $(@($kategoriler.Keys) -join ', ')"
    }
    $kapali = @(Get-KapaliKategoriler)
    $ayar = Read-Ayarlar
    $ekler = @(); if ($ayar) { $ekler = @($ayar.hedefler) }
    if ($Acik) {
        if ($kapali -notcontains $ad) { return $false }
        $yeniKapali = @($kapali | Where-Object { $_ -ne $ad })
    } else {
        if ($kapali -contains $ad) { return $false }
        # Bekçi kayıtlı hedefleri denetler; onların kategorisi kapatılırsa sonuç yanıltıcı olur.
        $cakisan = @(foreach ($h in $ekler) {
            $k = ([string]$h).ToLowerInvariant()
            if (@($kategoriler[$ad] | Where-Object { $k -eq $_ -or $k.EndsWith(".$_") }).Count -gt 0) { $k }
        })
        if ($cakisan.Count -gt 0) {
            throw ("Kayıtlı test hedefi bu kategoride: $($cakisan -join ', '). " +
                'Önce başka hedeflerle yeniden kurun (kur -Hedef ornek.com).')
        }
        $yeniKapali = @($kapali) + $ad
    }
    $birlesik = Join-Path $Script:KurulumDizini 'liste.txt'
    $kategoriDosyasi = $Script:KategoriDosyasi
    # Betik bloğu çağıranın değişkenlerini ($yeniKapali, $ekler) dinamik kapsamla okur.
    Invoke-ListeIslemi @($kategoriDosyasi, $birlesik) 'Kategori ayarı değiştirilemedi' {
        param($Dosyalar)
        $json = [pscustomobject]@{ kapali = [string[]]@($yeniKapali) } | ConvertTo-Json -Depth 3
        [IO.File]::WriteAllText($Dosyalar[0].Gecici, $json, [Text.UTF8Encoding]::new($false))
        Write-Liste (Get-ListeDosyalari $Script:KurulumDizini) $ekler $Dosyalar[1].Gecici ([string[]]@($yeniKapali)) | Out-Null
    } | Out-Null
    return $true
}

function Invoke-KategoriAc([string]$Ad) {
    Baslik 'Kategori açma'
    if (Set-KategoriDurumu $Ad $true) { Basari "Kategori açıldı: $Ad. Hizmet çalışıyorsa yeniden başlatıldı." } else { Basari "Kategori zaten açık: $Ad" }
}

function Invoke-KategoriKapat([string]$Ad) {
    Baslik 'Kategori kapatma'
    if (Set-KategoriDurumu $Ad $false) { Basari "Kategori kapatıldı: $Ad. Hizmet çalışıyorsa yeniden başlatıldı." } else { Basari "Kategori zaten kapalı: $Ad" }
}

function Invoke-AlanListele {
    Baslik 'Özel alan adı listesi (kullanici.txt)'
    $veri = Get-KullaniciAlanlari
    if ($veri.Alanlar.Count -eq 0) {
        Yaz '  Özel alan adı listesi boş.' 'DarkGray'
    } else {
        foreach ($a in $veri.Alanlar) { Yaz "  - $a" }
    }
    return $veri
}

function Invoke-AlanEkle([string[]]$Alanlar) {
    Baslik 'Özel alan adı ekleme'
    if (Update-KullaniciListesi -Ekle $Alanlar) {
        Basari 'Özel liste güncellendi. Hizmet çalışıyorsa yeniden başlatıldı.'
    } else {
        Basari 'Belirtilen alan adları zaten özel listede.'
    }
}

function Invoke-AlanSil([string[]]$Alanlar) {
    Baslik 'Özel alan adı kaldırma'
    if (Update-KullaniciListesi -Sil $Alanlar) {
        Basari 'Özel listeden kaldırıldı. Hizmet çalışıyorsa yeniden başlatıldı.'
    } else {
        Uyari 'Belirtilen alan adları özel listede bulunamadı; değişiklik yapılmadı.'
    }
}

function Invoke-Bekci {
    # Bekçi görevi tarafından çalıştırılır. Sessizdir, bekci.log'a yazar.
    $Script:Sessiz = $true
    $hizmet = Get-Hizmet $Script:HizmetAdi
    if (-not $hizmet) { return }
    $hizmetBilgisi = Get-GdpiHizmetBilgisi
    if ($hizmetBilgisi.StartMode -eq 'Disabled') {
        # Yalnızca süresi dolmuş süreli duraklatma bitirilir; süresiz duraklatmaya dokunulmaz.
        $bitis = Read-DuraklatmaBitisi
        if ($null -eq $bitis -or (Get-Date) -lt $bitis) { return }
        try {
            Invoke-Devam
        } catch {
            Yaz "Süreli duraklatma bitti ancak hizmet açılamadı: $($_.Exception.Message)"
            return
        }
        $durum = Read-BekciDurumu
        # Duraklatmadan önce bekçinin koyduğu durdurma kaydı açık hizmette hedef denetimini kapatmasın.
        foreach ($alan in 'durduruldu', 'durdurmaNedeni') { $durum | Add-Member -NotePropertyName $alan -NotePropertyValue $null -Force }
        $durum | Add-Member -NotePropertyName 'ardisikHata' -NotePropertyValue 0 -Force
        Set-BekciDegisikligi $durum 'Süreli duraklatma bitti; hizmet yeniden açıldı.'
        Save-Json $durum $Script:BekciDosyasi
        Yaz 'Süreli duraklatma bitti; hizmet yeniden açıldı.'
        return
    }
    # Duraklatma başka yoldan (ör. services.msc) bittiyse eski kayıt ileride kullanıcının kendi
    # devre dışı bırakmasını geri almasın.
    if ([IO.File]::Exists($Script:DuraklatmaDosyasi) -or [IO.File]::Exists("$Script:DuraklatmaDosyasi.bak")) {
        Set-DuraklatmaBitisi $null
    }
    $ayar = Read-Ayarlar
    if (-not $ayar) { return }
    $durum = Read-BekciDurumu
    # Bekçinin durdurduğu hizmeti ve çöken (SCM kurtarma denemeleri tükenmiş) hizmeti kurtar.
    # Kullanıcının elle durdurduğu hizmete dokunma. Çöken hizmet en çok saatte bir başlatılır.
    $cokusKurtarma = $false
    if ($hizmet.Status -eq 'Stopped' -and -not $durum.durduruldu) {
        if (-not (Test-HizmetCokmus $hizmetBilgisi) -or
            -not (Test-SureGecti $durum.sonCokusKurtarma (New-TimeSpan -Hours 1))) { return }
        $cokusKurtarma = $true
    }
    if ($hizmet.Status -ne 'Running' -and $durum.durduruldu -and $durum.durdurmaNedeni -eq 'internet' -and
        -not (Test-SureGecti $durum.durduruldu $Script:YenidenBulAraligi)) { return }
    $kaydet = { Save-Json $durum $Script:BekciDosyasi }
    $kontrolAlani = $Script:KontrolSiteleri[0]

    # 0) Ağ hiç yoksa (modem kopuyor, Wi-Fi değişiyor) hiçbir şeye dokunma; sonraki denetimi bekle.
    if (-not (Test-AgVar)) {
        Yaz 'Ağ bağlantısı yok; değişiklik yapılmadı.'
        return
    }

    # 1) Yönlendirilen DNS sunucusu hâlâ yanıt veriyor mu? Vermiyorsa tüm DNS çöker.
    #    Tek bir kayıp paket yüzünden sunucu değiştirilmesin diye üç kez denenir.
    if ($ayar.dns -and -not (Test-DnsSunucusu $ayar.dns @($kontrolAlani) 3)) {
        Yaz "DNS sunucusu yanıt vermiyor: $($ayar.dns.Ad)"
        $yeni = Find-DnsSunucusu @($kontrolAlani)
        $degisti = $false
        if ($yeni) {
            $ayar.dns = $yeni
            try {
                Update-HizmetKomutu $ayar
                $degisti = $true
            } catch {
                # Geri alma hizmeti yanıt vermeyen eski DNS ile yeniden başlatmış olabilir;
                # o durumda bilgisayarın tüm ad çözümlemesi çöker. Aşağıda hizmet durdurulur.
                Yaz "Yeni DNS uygulanamadı: $($_.Exception.Message)"
            }
        }
        if ($degisti) {
            $durum.durduruldu = $null
            $durum.durdurmaNedeni = $null
            Set-BekciDegisikligi $durum "DNS değiştirildi: $($yeni.Ad)"
            Yaz "DNS değiştirildi: $($yeni.Ad)"
        } else {
            Stop-Hizmet $Script:HizmetAdi
            $durum.durduruldu = (Get-Date).ToString('s'); $durum.durdurmaNedeni = 'dns'
            Set-BekciDegisikligi $durum 'DNS sunucusuna ulaşılamadığı için hizmet durduruldu.'
            & $kaydet
            Yaz 'Hiçbir DNS sunucusuna ulaşılamıyor; internet kesilmesin diye hizmet durduruldu.'
            return
        }
    }

    # 2) Durdurulmuş hizmeti yeniden aç. DNS yüzünden durdurulduysa DNS şu an çalıştığı için
    #    hemen; hizmet interneti bozduğu için durdurulduysa bekleme süresi dolunca.
    $h = Get-Hizmet $Script:HizmetAdi
    if ($h.Status -ne 'Running') {
        if ($cokusKurtarma) {
            # Başlatma başarısız olsa da bir saat beklensin diye önce kaydedilir.
            $durum | Add-Member -NotePropertyName 'sonCokusKurtarma' -NotePropertyValue (Get-Date).ToString('s') -Force
            Set-BekciDegisikligi $durum 'Çöken hizmet yeniden başlatıldı.'
            & $kaydet
            Yaz "Hizmet beklenmedik şekilde durmuştu (çıkış kodu $($hizmetBilgisi.ExitCode)); yeniden başlatılıyor."
        }
        # Neden bilinmiyorsa (1.1.0'dan kalan kayıt) açılır; interneti bozarsa 3. adım yeniden durdurur.
        Start-Service $Script:HizmetAdi
        if (-not (Wait-HizmetDurumu $Script:HizmetAdi 'Running')) { throw 'Hizmet yeniden başlatılamadı.' }
        Start-Sleep -Seconds 3
        if ($durum.durduruldu) { Yaz 'Hizmet yeniden başlatıldı.' }
        $durum.durduruldu = $null; $durum.durdurmaNedeni = $null
    } elseif ($durum.durduruldu) {
        # Hizmet başka yoldan (devam, services.msc) açılmış. Eski kayıt kalırsa 4. adım hedefleri
        # denetlemez ve ardisikHata=99 yüzünden 6 saatte bir zorla profil aranıp hizmet yeniden başlatılır.
        Yaz 'Hizmet bekçi dışında yeniden açılmış; eski durdurma kaydı temizlendi.'
        $durum.durduruldu = $null; $durum.durdurmaNedeni = $null; $durum.ardisikHata = 0
    }

    # 3) Hizmet genel interneti bozuyor mu? Tek bir yavaş yanıt hizmeti saatlerce durdurmasın:
    #    hizmet açıkken iki ardışık denetim başarısız olmalı, kapalıyken bağlantı gelmeli.
    $internetVar = Test-Internet
    if (-not $internetVar) {
        Start-Sleep -Seconds 3
        $internetVar = Test-Internet
        if ($internetVar) { Yaz 'Geçici bağlantı kesintisi; hizmete dokunulmadı.' }
    }
    if (-not $internetVar) {
        Stop-Hizmet $Script:HizmetAdi
        Start-Sleep -Seconds 2
        if (-not (Test-Internet)) {
            Start-Service $Script:HizmetAdi -ErrorAction SilentlyContinue
            Yaz 'İnternet yok (hizmetten bağımsız); bekleniyor.'
            & $kaydet
            return
        }
        Yaz 'Hizmet interneti bozuyordu; durduruldu.'
        $durum.durduruldu = (Get-Date).ToString('s'); $durum.durdurmaNedeni = 'internet'
        Set-BekciDegisikligi $durum 'Hizmet interneti bozduğu için durduruldu.'
        $durum.ardisikHata = 99   # yeniden profil aramayı tetikle
    }

    # 4) Hedefler açılıyor mu? Üst üste iki kez açılmazsa (en çok 6 saatte bir) profili yeniden bul.
    if (-not $durum.durduruldu) {
        $sonuc = Test-Hedefler @($ayar.hedefler)
        if ($sonuc.Values -contains $false) { $durum.ardisikHata = [int]$durum.ardisikHata + 1 } else { $durum.ardisikHata = 0 }
    }
    if ([int]$durum.ardisikHata -ge 2 -and (Test-SureGecti $durum.sonYenidenBul $Script:YenidenBulAraligi)) {
        Yaz 'Hedefler açılmıyor; profil yeniden aranıyor.'
        $durum.sonYenidenBul = (Get-Date).ToString('s'); & $kaydet
        $yeni = Invoke-Bul -Hedefler @($ayar.hedefler) -Genel:([bool]$ayar.genel) -Kaydetme
        if ($yeni) {
            # Hizmet bekçi tarafından durdurulmuşsa (durduruldu) yeniden başlatmak için her durumda uygulanır.
            if (-not $durum.durduruldu -and (Test-AyniAyar $ayar $yeni)) {
                Yaz 'Profil yeniden arandı; mevcut profil ve DNS korundu, hizmet yeniden başlatılmadı.'
            } else {
                Update-HizmetKomutu $yeni
                Set-BekciDegisikligi $durum "Yeni profil uygulandı: $($yeni.profil)"
                Yaz "Yeni profil uygulandı: $($yeni.profil)"
            }
            $durum.ardisikHata = 0
            $durum.durduruldu = $null
            $durum.durdurmaNedeni = $null
        }
    }

    # 5) Başarılı güncellemeden sonra günde bir dene. Hata olursa bir saat sonra yeniden
    # dene; başarısız isteği son başarılı güncelleme olarak kaydetme.
    if ((Test-SureGecti $durum.sonListe (New-TimeSpan -Days 1)) -and
        (Test-SureGecti $durum.sonListeDeneme (New-TimeSpan -Hours 1))) {
        $durum.sonListeDeneme = (Get-Date).ToString('s')
        try {
            if (Update-Liste) { Yaz 'Alan adı listesi güncellendi.' }
            $durum.sonListe = (Get-Date).ToString('s')
        } catch {
            Yaz "Liste güncellenemedi; bir saat sonra yeniden denenecek: $($_.Exception.Message)"
        }
    }
    & $kaydet
}

function New-KilitGuvenligi {
    # Yalnızca SYSTEM ve Administrators. Program Files'tan devralınan "Users: Read" ile standart
    # bir kullanıcı dosyayı açık tutup bekçiyi ve yönetici komutlarını kalıcı olarak engelleyebilirdi.
    $guvenlik = New-Object Security.AccessControl.FileSecurity
    $guvenlik.SetAccessRuleProtection($true, $false)
    foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
        $kimlik = New-Object Security.Principal.SecurityIdentifier($sid)
        $guvenlik.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($kimlik, 'FullControl', 'Allow')))
    }
    return $guvenlik
}

function Open-KilitDosyasi([string]$Yol) {
    # PowerShell 7'de FileSecurity alan FileStream kurucusu yok; araç Windows PowerShell 5.1 içindir.
    if ($PSVersionTable.PSEdition -eq 'Core') {
        return [IO.File]::Open($Yol, 'OpenOrCreate', 'ReadWrite', 'None')
    }
    $guvenlik = New-KilitGuvenligi
    if (-not [IO.File]::Exists($Yol)) {
        try {
            # İzinler oluşturma anında verilir; standart kullanıcının araya girebileceği an kalmaz.
            return New-Object IO.FileStream($Yol, [IO.FileMode]::CreateNew,
                [Security.AccessControl.FileSystemRights]'Read, Write', [IO.FileShare]::None, 4096,
                [IO.FileOptions]::None, $guvenlik)
        } catch [IO.IOException] {
            if ([IO.File]::Exists($Yol) -eq $false) { throw }
        } catch [Management.Automation.MethodInvocationException] {
            if ([IO.File]::Exists($Yol) -eq $false) { throw }
        }
    }
    # Önceki sürümlerin oluşturduğu dosya; WRITE_DAC paylaşım kilidine takılmaz.
    try {
        [IO.File]::SetAccessControl($Yol, $guvenlik)
    } catch {
        Write-Verbose "Kilit dosyası izinleri güncellenemedi: $($_.Exception.Message)"
    }
    return [IO.File]::Open($Yol, 'Open', 'ReadWrite', 'None')
}

function Invoke-KilitliIslem([scriptblock]$Islem, [switch]$Bekci) {
    # Kilit kurulum dizininin dışında kalır; kaldırma işlemi de aynı kilidi tutar.
    $yol = $Script:KurulumDizini + '.lock'
    try {
        $kilit = Open-KilitDosyasi $yol
    } catch [IO.IOException] {
        $kod = $_.Exception.GetBaseException().HResult -band 0xFFFF
        if ($kod -notin 32, 33) { throw }
        if ($Bekci) { return }
        throw 'Başka bir GoodbyeDPI-TR işlemi devam ediyor. Tamamlandıktan sonra yeniden deneyin.'
    }
    try {
        & $Islem
    } finally {
        $kilit.Dispose()
        # Kaldırmadan sonra kilit dosyası Program Files içinde artık kalmasın.
        if (-not (Test-Path -LiteralPath $Script:KurulumDizini)) {
            try {
                [IO.File]::Delete($yol)
            } catch [IO.IOException] {
                Write-Verbose "Kilit dosyası silinemedi (başka bir işlem açmış olabilir): $yol"
            }
        }
    }
}

function Confirm-Islem([string]$Aciklama) {
    Uyari $Aciklama
    $yanit = Read-Host 'Devam etmek için E yazın'
    if (([string]$yanit).Trim() -in 'E', 'e', 'evet', 'Evet', 'EVET') { return $true }
    Yaz '  Vazgeçildi; değişiklik yapılmadı.'
    return $false
}

function Show-HizMenu {
    while ($true) {
        Yaz ''
        Yaz 'Hız ve Teşhis Menüsü' 'Cyan'
        Yaz '  1) Bağlantı süresi ölçümü'
        Yaz '  2) A/B karşılaştırma (hizmet kapalı vs açık)'
        Yaz '  3) DNS sunucularını gecikmeye göre sırala'
        Yaz '  4) Hız önerileri (salt okunur)'
        Yaz '  5) İsteğe bağlı gerçek indirme testi (en çok 5 MB/deneme)'
        Yaz '  6) Kayıtlı ölçüm geçmişi'
        Yaz '  0) Ana menüye dön'
        $sec = Read-Host 'Seçim'
        try {
            switch ($sec) {
                '1' { Invoke-Hiz -Hedefler $Script:Hedefler -Tekrar $Tekrar | Out-Null }
                '2' { Invoke-KilitliIslem { Invoke-HizAb -Hedefler $Script:Hedefler -Tekrar $Tekrar | Out-Null } }
                '3' { Invoke-DnsSiralamasi -Hedefler $Script:Hedefler | Out-Null }
                '4' { Invoke-Oneriler | Out-Null }
                '5' { Invoke-IndirmeHiz -Tekrar 3 | Out-Null }
                '6' { Invoke-OlcumGecmisi }
                '0' { return }
            }
        } catch {
            Hata $_.Exception.Message
        }
    }
}

function Show-AlanMenu {
    while ($true) {
        Yaz ''
        Yaz 'Alan Adı Listeleri' 'Cyan'
        Yaz '  1) Özel alan adlarını listele'
        Yaz '  2) Alan adı ekle'
        Yaz '  3) Alan adı kaldır'
        Yaz '  4) Kategorileri listele'
        Yaz '  5) Kategori aç'
        Yaz '  6) Kategori kapat'
        Yaz '  0) Ana menüye dön'
        $sec = Read-Host 'Seçim'
        try {
            switch ($sec) {
                '1' { Invoke-AlanListele | Out-Null }
                '2' {
                    $g = Read-Host 'Eklenecek alan adı (ör. ornek.com)'
                    if ($g) { Invoke-KilitliIslem { Invoke-AlanEkle @($g) } }
                }
                '3' {
                    $g = Read-Host 'Kaldırılacak alan adı (ör. ornek.com)'
                    if ($g) { Invoke-KilitliIslem { Invoke-AlanSil @($g) } }
                }
                '4' { Invoke-KategoriListele | Out-Null }
                '5' {
                    $g = Read-Host 'Açılacak kategori (ör. oyun)'
                    if ($g) { Invoke-KilitliIslem { Invoke-KategoriAc $g } }
                }
                '6' {
                    $g = Read-Host 'Kapatılacak kategori (ör. oyun)'
                    if ($g) { Invoke-KilitliIslem { Invoke-KategoriKapat $g } }
                }
                '0' { return }
            }
        } catch {
            Hata $_.Exception.Message
        }
    }
}

function Show-Menu {
    while ($true) {
        Yaz ''
        Yaz "GoodbyeDPI-TR $Script:Surum" 'Cyan'
        Show-YeniSurum
        Yaz '  1) Çalışan ayarı bul ve kur (önerilen)'
        Yaz '  2) Yalnızca çalışan ayarı bul'
        Yaz '  3) Durum ve erişim testi'
        Yaz '  4) Doktor (sorun tarama)'
        Yaz '  5) Engelli site listesini güncelle'
        Yaz '  6) Tamamen kaldır'
        Yaz '  7) Eski GoodbyeDPI hizmetini de kaldır'
        Yaz '  8) Duraklat'
        Yaz '  9) Devam et'
        Yaz '  10) Gizlilik korumalı teşhis raporu oluştur'
        Yaz '  11) Hız ve teşhis menüsü (ölçüm, A/B, DNS, öneriler, indirme)'
        Yaz '  12) Alan adı listeleri (özel liste, kategoriler)'
        Yaz '  13) Önceki profil/DNS ayarına dön'
        Yaz '  14) Yeni sürümü indir ve kur (guncelle)'
        Yaz '  0) Çıkış'
        $s = Read-Host 'Seçim'
        try {
            switch ($s) {
                '1' { Invoke-KilitliIslem { Invoke-Kur -Hedefler $Script:Hedefler -YenidenBul } }
                '2' { Invoke-KilitliIslem { Invoke-Bul -Hedefler $Script:Hedefler | Out-Null } }
                '3' { Invoke-Durum }
                '4' { Invoke-Doktor }
                '5' { Invoke-KilitliIslem { Invoke-ListeGuncelle } }
                '6' {
                    if (Confirm-Islem 'GoodbyeDPI-TR, bekçi görevi ve ayarları kaldırılacak.') {
                        Invoke-KilitliIslem { Invoke-Kaldir }
                    }
                }
                '7' {
                    if (Confirm-Islem 'Eski GoodbyeDPI hizmeti ile birlikte GoodbyeDPI-TR, bekçi görevi ve ayarları da kaldırılacak.') {
                        Invoke-KilitliIslem { Invoke-Kaldir -Eski }
                    }
                }
                '8' {
                    $sure = Read-Host 'Kaç dakika? (boş: süresiz, 5-1440)'
                    $dakikaSecimi = 0
                    if ($sure -and (-not [int]::TryParse($sure, [ref]$dakikaSecimi) -or
                            $dakikaSecimi -lt 5 -or $dakikaSecimi -gt 1440)) {
                        throw 'Süre 5 ile 1440 dakika arasında bir sayı olmalı.'
                    }
                    Invoke-KilitliIslem { Invoke-Duraklat -Dakika $dakikaSecimi }
                }
                '9' { Invoke-KilitliIslem { Invoke-Devam } }
                '10' { Invoke-Rapor }
                '11' { Show-HizMenu }
                '12' { Show-AlanMenu }
                '13' { Invoke-KilitliIslem { Invoke-GeriAl | Out-Null } }
                '14' { if (Invoke-Guncelle) { Update-HizmetKopyasi } }
                '0' { return }
            }
        } catch {
            Hata $_.Exception.Message
        }
    }
}

# --- Giriş ----------------------------------------------------------------

function Main {
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { $null = $_ }
    Reset-ModulYolu
    # -Json dahil her komuttan önce: 32 bit süreçte kilit ve ayarlar yanlış klasörden okunur.
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        # WOW64 altında Program Files ve System32 yönlendirilir; kurulum 64 bit bekçinin
        # bakmadığı "Program Files (x86)" klasörüne gider.
        Hata '32 bit PowerShell desteklenmiyor. GoodbyeDPI-TR.cmd dosyasını kullanın veya 64 bit PowerShell açın.'
        exit 1
    }
    $hedefVerildi = [bool]$Hedef
    $Script:Hedefler = $Hedef
    if (-not $Script:Hedefler) { $Script:Hedefler = $Script:VarsayilanHedefler }

    if ($Json) {
        if ($Komut -notin @('durum', 'hiz', 'test', 'alan-listele', 'kategori-listele')) {
            [Console]::Error.WriteLine('-Json yalnızca durum, hiz, test, alan-listele ve kategori-listele komutlarında kullanılabilir.')
            exit 1
        }
        if ($Komut -eq 'test') {
            $Script:JsonModu = $true
            ConvertTo-Json -InputObject @(Get-TestSonuclari $Script:Hedefler) -Depth 3
            return
        }
        if ($Komut -eq 'kategori-listele') {
            $Script:JsonModu = $true
            ConvertTo-Json -InputObject @(Get-KategoriDurumu) -Depth 3
            return
        }
        if ($Komut -eq 'durum') {
            # Yaz/Uyari çıktısı JSON'a karışmasın (bekçi ve kategori okumaları uyarı yazabilir).
            $Script:JsonModu = $true
            Get-DurumOzeti | ConvertTo-Json -Depth 5
            return
        }
        if ($Komut -eq 'alan-listele') {
            Get-KullaniciAlanlari | ConvertTo-Json -Depth 4
            return
        }
        if ($AB -and -not (Test-Yonetici)) {
            [Console]::Error.WriteLine('hiz -AB yönetici olarak çalıştırılmalı.')
            exit 1
        }
        $Script:JsonModu = $true
        try {
            if (@($Kaydet, $Gecmis, $DnsSirala, $Oneriler, $AB, $Indirme | Where-Object { $_ }).Count -gt 1) {
                throw '-Kaydet, -Gecmis, -DnsSirala, -Oneriler, -AB ve -Indirme birlikte kullanılamaz.'
            }
            if ($IndirmeUrl -and -not $Indirme) {
                throw '-IndirmeUrl yalnızca -Indirme ile birlikte kullanılabilir.'
            }
            $veri = if ($Indirme) {
                @(Invoke-IndirmeHiz -Adresler $IndirmeUrl -Tekrar $Tekrar)
            } elseif ($AB) {
                Invoke-KilitliIslem { Invoke-HizAb -Hedefler $Script:Hedefler -Tekrar $Tekrar }
            } elseif ($Oneriler) {
                Invoke-Oneriler
            } elseif ($DnsSirala) {
                @(Invoke-DnsSiralamasi -Hedefler $Script:Hedefler)
            } elseif ($Gecmis) {
                @(Read-OlcumGecmisi)
            } else {
                $ozetler = @(Invoke-Hiz -Hedefler $Script:Hedefler -Tekrar $Tekrar)
                if ($Kaydet) { Save-HizOlcumu $ozetler $Tekrar | Out-Null }
                $ozetler
            }
            $veri | ConvertTo-Json -Depth 6
            return
        } catch {
            [Console]::Error.WriteLine($_.Exception.Message)
            exit 1
        } finally {
            $Script:JsonModu = $false
        }
    }

    if (($Komut -notin @('test', 'rapor', 'hiz', 'alan-listele', 'kategori-listele', 'gunluk', 'neden', 'profil-paylas', 'yedekle') -or ($Komut -eq 'hiz' -and $AB)) -and -not (Test-Yonetici)) {
        Hata 'Bu araç yönetici olarak çalıştırılmalı (GoodbyeDPI-TR.cmd dosyasını kullanın).'
        exit 1
    }
    try {
        switch ($Komut) {
            'menu'   { Show-Menu }
            'bul'    {
                if ($Onizleme) {
                    Invoke-KilitliIslem { Invoke-BulOnizleme -Hedefler $Script:Hedefler -Genel:$Genel | Out-Null }
                } else {
                    Invoke-KilitliIslem { Invoke-Bul -Hedefler $Script:Hedefler -Genel:$Genel | Out-Null }
                }
            }
            # -Genel veya -Hedef verildiyse kayıtlı ayar yerine yeniden aranır.
            'kur'    { Invoke-KilitliIslem { Invoke-Kur -Hedefler $Script:Hedefler -Genel:$Genel -YenidenBul:($Genel -or $hedefVerildi) } }
            'kaldir' { Invoke-KilitliIslem { Invoke-Kaldir -Eski:$Eski -Temizle:$Temizle } }
            'geri-al' { Invoke-KilitliIslem { Invoke-GeriAl | Out-Null } }
            'durum'  { Invoke-Durum }
            'duraklat' { Invoke-KilitliIslem { Invoke-Duraklat -Dakika $Dakika } }
            'devam' { Invoke-KilitliIslem { Invoke-Devam } }
            'doktor' { Invoke-Doktor }
            'gunluk' { Invoke-Gunluk -Son $Son }
            'profil-paylas' { Invoke-ProfilPaylas }
            # Kilit dışında: yenilemeyi yapan "kur" aynı kilidi kendisi alır.
            'guncelle' { if (Invoke-Guncelle) { Update-HizmetKopyasi } }
            'yedekle' { Invoke-Yedekle -Dosya $Dosya | Out-Null }
            'geri-yukle' { Invoke-KilitliIslem { Invoke-GeriYukle -Dosya $Dosya -Onizleme:$Onizleme | Out-Null } }
            'neden' {
                if (-not $hedefVerildi) { throw 'Teşhis edilecek siteyi -Hedef ile belirtin (ör. neden -Hedef ornek.com).' }
                Invoke-Neden $Script:Hedefler
            }
            'rapor'  { Invoke-Rapor -IssDahil:$IssDahil }
            'test'   { Invoke-Test -Hedefler $Script:Hedefler | Out-Null }
            'hiz'    {
                if (@($Kaydet, $Gecmis, $DnsSirala, $Oneriler, $AB, $Indirme | Where-Object { $_ }).Count -gt 1) {
                    throw '-Kaydet, -Gecmis, -DnsSirala, -Oneriler, -AB ve -Indirme birlikte kullanılamaz.'
                }
                if ($IndirmeUrl -and -not $Indirme) {
                    throw '-IndirmeUrl yalnızca -Indirme ile birlikte kullanılabilir.'
                }
                if ($Indirme) {
                    Invoke-IndirmeHiz -Adresler $IndirmeUrl -Tekrar $Tekrar | Out-Null
                } elseif ($AB) {
                    Invoke-KilitliIslem { Invoke-HizAb -Hedefler $Script:Hedefler -Tekrar $Tekrar | Out-Null }
                } elseif ($Oneriler) {
                    Invoke-Oneriler | Out-Null
                } elseif ($DnsSirala) {
                    Invoke-DnsSiralamasi -Hedefler $Script:Hedefler | Out-Null
                } elseif ($Gecmis) {
                    Invoke-OlcumGecmisi
                } else {
                    $ozetler = Invoke-Hiz -Hedefler $Script:Hedefler -Tekrar $Tekrar
                    if ($Kaydet) { Save-HizOlcumu $ozetler $Tekrar | Out-Null }
                }
            }
            'alan-listele' { Invoke-AlanListele | Out-Null }
            'alan-ekle' {
                if (-not $hedefVerildi) { throw 'Eklenecek alan adını -Hedef ile belirtin (ör. alan-ekle -Hedef ornek.com).' }
                Invoke-KilitliIslem { Invoke-AlanEkle $Hedef }
            }
            'alan-sil' {
                if (-not $hedefVerildi) { throw 'Kaldırılacak alan adını -Hedef ile belirtin (ör. alan-sil -Hedef ornek.com).' }
                Invoke-KilitliIslem { Invoke-AlanSil $Hedef }
            }
            'kategori-listele' { Invoke-KategoriListele | Out-Null }
            'kategori-ac' {
                if (-not $Kategori) { throw 'Açılacak kategoriyi -Kategori ile belirtin (ör. kategori-ac -Kategori oyun).' }
                Invoke-KilitliIslem { Invoke-KategoriAc $Kategori }
            }
            'kategori-kapat' {
                if (-not $Kategori) { throw 'Kapatılacak kategoriyi -Kategori ile belirtin (ör. kategori-kapat -Kategori oyun).' }
                Invoke-KilitliIslem { Invoke-KategoriKapat $Kategori }
            }
            'liste-guncelle' { Invoke-KilitliIslem { Invoke-ListeGuncelle } }
            'bekci'  { Invoke-KilitliIslem { Invoke-Bekci } -Bekci }
        }
    } catch {
        Hata $_.Exception.Message
        exit 1
    }
}

# Testler dot-source ettiğinde Main çalışmasın.
if ($MyInvocation.InvocationName -ne '.') { Main }
