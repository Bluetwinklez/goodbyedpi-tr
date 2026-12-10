<#
.SYNOPSIS
  CI'da MSI'ı kurar, dosyaları ve kayıtları denetler, (isteğe bağlı) yeni sürüme yükseltir ve kaldırır.
.DESCRIPTION
  Yalnızca GitHub Actions'ta çalışır: makineye program kurar ve kaldırır. GoodbyeDPI hizmeti
  kurulmaz, WinDivert yüklenmez ve ağ trafiğine dokunulmaz; MSI zaten yalnızca yönetici
  betiklerini ve resmi zip'i kopyalar. Kaldırmadaki "gdpi-tr.ps1 kaldir" adımı, kurulu hizmet
  olmadığı için yalnızca boş bir denetim yapar.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Msi,
    [Parameter(Mandatory)][string]$Version,
    [string]$KaynakDizini = (Split-Path -Parent $PSScriptRoot),
    [string]$YeniMsi,
    [string]$YeniVersion,
    [string]$GunlukDizini = (Get-Location).Path
)

$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') {
    throw 'test-msi.ps1 yalnızca CI''da çalışır: bu makineye program kurar ve kaldırır.'
}

$kurulum = Join-Path ${env:ProgramFiles} 'Bluetwinklez\GoodbyeDPI-TR'
$kisayol = Join-Path ${env:ProgramData} ('Microsoft\Windows\Start Menu\Programs\GoodbyeDPI-TR Y' + [char]0x00F6 + 'neticisi.lnk')
$kaldirmaKoku = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'

function Invoke-Msiexec([string[]]$Argumanlar, [string]$Gunluk) {
    $tum = @($Argumanlar) + @('/qn', '/norestart', '/l*v', "`"$Gunluk`"")
    $p = Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'msiexec.exe') -ArgumentList $tum -Wait -PassThru
    if ($p.ExitCode -notin 0, 3010) {
        Get-Content -LiteralPath $Gunluk -Tail 80 -ErrorAction SilentlyContinue
        throw "msiexec $($Argumanlar -join ' ') başarısız: $($p.ExitCode)"
    }
}

function Get-KaldirmaKayitlari {
    @(Get-ChildItem -LiteralPath $kaldirmaKoku | ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath } |
        Where-Object { $_.DisplayName -eq 'GoodbyeDPI-TR' -and $_.Publisher -eq 'Bluetwinklez' -and $_.PSChildName -match '^\{[0-9A-F-]{36}\}$' })
}

function Assert-Kurulu([string]$Surum) {
    $kayitlar = @(Get-KaldirmaKayitlari)
    if ($kayitlar.Count -ne 1) { throw "Bir kaldırma kaydı bekleniyordu, $($kayitlar.Count) bulundu." }
    $kayit = $kayitlar[0]
    if ($kayit.DisplayVersion -ne $Surum) { throw "DisplayVersion '$($kayit.DisplayVersion)', beklenen '$Surum'" }
    # Lantern exe'yi InstallLocation'dan bulur.
    if ($kayit.InstallLocation.TrimEnd('\') -ne $kurulum) { throw "InstallLocation '$($kayit.InstallLocation)', beklenen '$kurulum'" }
    $exe = Join-Path $kayit.InstallLocation 'goodbyedpi-tr.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Başlatıcı yok: $exe" }
    $bilgi = (Get-Item -LiteralPath $exe).VersionInfo
    if ($bilgi.ProductName -ne 'GoodbyeDPI-TR' -or $bilgi.ProductVersion -ne $Surum) {
        throw "Başlatıcı kimliği beklenmedik: $($bilgi.ProductName) $($bilgi.ProductVersion)"
    }

    foreach ($dosya in @('gdpi-tr.ps1', 'GoodbyeDPI-TR.cmd', 'README.md', 'README.tr.md', 'SECURITY.md', 'LICENSE', 'listeler\turkiye.txt', 'listeler\kullanici.txt')) {
        $kurulu = Join-Path $kurulum $dosya
        # Eski etiketlerde olmayan belgeler pakete de girmez.
        if ($dosya -in 'README.tr.md', 'SECURITY.md' -and -not (Test-Path -LiteralPath (Join-Path $KaynakDizini $dosya))) {
            if (Test-Path -LiteralPath $kurulu) { throw "Kaynakta olmayan dosya kuruldu: $dosya" }
            continue
        }
        if (-not (Test-Path -LiteralPath $kurulu -PathType Leaf)) { throw "Kurulu dosya yok: $dosya" }
        $beklenen = (Get-FileHash -LiteralPath (Join-Path $KaynakDizini $dosya) -Algorithm SHA256).Hash
        if ((Get-FileHash -LiteralPath $kurulu -Algorithm SHA256).Hash -ne $beklenen) { throw "Kurulu dosya kaynaktan farklı: $dosya" }
    }
    foreach ($dosya in @('UCUNCU-TARAF.md', 'lisanslar\goodbyedpi\LICENSE-goodbyedpi.txt', 'lisanslar\goodbyedpi\LICENSE-windivert.txt', 'lisanslar\goodbyedpi\LICENSE-getline.txt', 'lisanslar\goodbyedpi\LICENSE-uthash.txt')) {
        if (-not (Test-Path -LiteralPath (Join-Path $kurulum $dosya) -PathType Leaf)) { throw "Kurulu dosya yok: $dosya" }
    }
    # Resmi zip bayt bayt aynı olmalı: betik başka bir hash'i kabul etmez.
    $zip = Join-Path $kurulum 'paket\goodbyedpi-0.2.3rc3-2.zip'
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne '37F96B32D050DADCC930A639EBA68E1CCD57ED5C04A5F77DFCA908F01905A4C5') {
        throw 'Paketteki GoodbyeDPI zip''i resmi sürümle aynı değil.'
    }
    # İkililer zip dışında, açık hâlde kurulmamalı (hizmeti yalnızca "kur" kurar).
    # (-Include, -LiteralPath ile PS 5.1'de yok sayılır; ad burada süzülür.)
    $acikIkililer = @(Get-ChildItem -LiteralPath $kurulum -Recurse -File |
        Where-Object { $_.Extension -eq '.sys' -or $_.Name -in 'goodbyedpi.exe', 'WinDivert.dll' })
    if ($acikIkililer) { throw "MSI açık ikili dosya kurmamalı: $($acikIkililer.FullName -join ', ')" }

    $hatalar = $null
    [void][Management.Automation.Language.Parser]::ParseFile((Join-Path $kurulum 'gdpi-tr.ps1'), [ref]$null, [ref]$hatalar)
    if ($hatalar) { throw "Kurulu gdpi-tr.ps1 ayrıştırılamadı: $($hatalar[0].Message)" }

    if (-not (Test-Path -LiteralPath $kisayol -PathType Leaf)) { throw "Başlat menüsü kısayolu yok: $kisayol" }
    $kabuk = New-Object -ComObject WScript.Shell
    $hedef = $kabuk.CreateShortcut($kisayol).TargetPath
    if ($hedef -ne $exe) { throw "Kısayol '$hedef' hedefliyor, beklenen '$exe'" }
    if (Get-Service -Name 'GoodbyeDPI-TR' -ErrorAction SilentlyContinue) { throw 'MSI hizmet kurmamalı.' }
    return $kayit
}

$msiYolu = (Resolve-Path -LiteralPath $Msi).Path
Write-Output "Kuruluyor: $msiYolu"
Invoke-Msiexec @('/i', "`"$msiYolu`"", 'ALLUSERS=1') (Join-Path $GunlukDizini 'kur.log')
$kayit = Assert-Kurulu $Version
Write-Output "Kuruldu: $($kayit.PSChildName) $Version"

if ($YeniMsi) {
    $yeniYol = (Resolve-Path -LiteralPath $YeniMsi).Path
    # Kullanıcının düzenlediği liste güncellemede korunmalı.
    $kullanici = Join-Path $kurulum 'listeler\kullanici.txt'
    Add-Content -LiteralPath $kullanici -Value 'ornek-ci.example' -Encoding UTF8
    Write-Output "Yükseltiliyor: $yeniYol"
    Invoke-Msiexec @('/i', "`"$yeniYol`"", 'ALLUSERS=1') (Join-Path $GunlukDizini 'yukselt.log')
    if (-not (Select-String -LiteralPath $kullanici -SimpleMatch 'ornek-ci.example' -Quiet)) {
        throw 'Güncelleme kullanıcının listesini ezdi.'
    }
    # Kullanıcı listesi değiştirildi; geri kalanı kaynakla aynı olmalı.
    $yedek = Get-Content -LiteralPath $kullanici -Raw
    Copy-Item -LiteralPath (Join-Path $KaynakDizini 'listeler\kullanici.txt') -Destination $kullanici -Force
    $kayit = Assert-Kurulu $YeniVersion
    Set-Content -LiteralPath $kullanici -Value $yedek -NoNewline
    if (Select-String -LiteralPath (Join-Path $GunlukDizini 'yukselt.log') -SimpleMatch 'Doing action: HizmetiKaldir' -Quiet) {
        throw 'Yükseltme hizmeti kaldırma adımını çalıştırmamalı.'
    }
    Write-Output "Yükseltildi: $($kayit.PSChildName) $YeniVersion"
}

$kaldirGunlugu = Join-Path $GunlukDizini 'kaldir.log'
Invoke-Msiexec @('/x', $kayit.PSChildName) $kaldirGunlugu
if (-not (Select-String -LiteralPath $kaldirGunlugu -SimpleMatch 'Doing action: HizmetiKaldir' -Quiet)) {
    throw 'Kaldırma, hizmeti kaldırma adımını (gdpi-tr.ps1 kaldir) çalıştırmadı.'
}
if (@(Get-KaldirmaKayitlari).Count -ne 0) { throw 'Kaldırmadan sonra kaldırma kaydı kaldı.' }
if (Test-Path -LiteralPath $kurulum) { throw "Kaldırmadan sonra klasör kaldı: $kurulum" }
if (Test-Path -LiteralPath $kisayol) { throw 'Kaldırmadan sonra kısayol kaldı.' }
Write-Output 'Kaldırıldı; dosya, kısayol ve kayıt kalmadı.'
