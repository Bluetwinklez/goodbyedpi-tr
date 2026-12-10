<#
.SYNOPSIS
  Lantern'ın kurduğu Windows x64 MSI'ını derler: goodbyedpi-tr-<sürüm>-windows-x64.msi.
.DESCRIPTION
  Yönetici betiklerini -KaynakDizini'nden, paketleme dosyalarını (WiX tanımı, başlatıcı,
  simge) bu deponun packaging/msi klasöründen alır. Böylece eski bir etiketin kaynakları da
  bugünkü paketleme ile paketlenebilir.

  GoodbyeDPI ikilileri yalnızca resmi ValdikSS/GoodbyeDPI zip'i olarak, değiştirilmeden ve
  SHA-256'sı burada sabitlenmiş olarak girer; aynı değer gdpi-tr.ps1'deki $Script:Paket ile
  karşılaştırılır. Zip'in lisans metinleri ayrıca lisanslar\goodbyedpi altına açılır.

  Hiçbir şey kurmaz ve çalıştırmaz: yalnızca derler. Gerekenler: PATH'te WiX 5 (`wix`) ve
  WixToolset.Util.wixext, .NET Framework 4 csc.exe (Windows ile gelir).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')]
    [string]$Version,
    [string]$KaynakDizini = (Split-Path -Parent $PSScriptRoot),
    [string]$OutputDirectory = (Get-Location).Path,
    # Önceden indirilmiş resmi zip; verilmezse indirilir. Her iki durumda da hash doğrulanır.
    [string]$GdpiZip,
    # CI'daki deneme derlemeleri için: -Version gdpi-tr.ps1'deki $Script:Surum ile aynı olmayabilir.
    [switch]$SurumDenetimiYok
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$gdpiZipAdi = 'goodbyedpi-0.2.3rc3-2.zip'
$gdpiZipUrl = 'https://github.com/ValdikSS/GoodbyeDPI/releases/download/0.2.3rc3/goodbyedpi-0.2.3rc3-2.zip'
$gdpiZipSha = '37F96B32D050DADCC930A639EBA68E1CCD57ED5C04A5F77DFCA908F01905A4C5'
$gdpiLisanslari = @('LICENSE-goodbyedpi.txt', 'LICENSE-windivert.txt', 'LICENSE-getline.txt', 'LICENSE-uthash.txt')
$upgradeCode = '{4E1B7C52-6A0D-4F3B-9C8E-2D5A71B3E9F4}'

$parcalar = $Version.Split('.') | ForEach-Object { [int64]$_ }
if ($parcalar[0] -gt 255 -or $parcalar[1] -gt 255 -or $parcalar[2] -gt 65535) {
    throw "MSI sürümü en çok 255.255.65535 olabilir: $Version"
}

$paketleme = Join-Path (Split-Path -Parent $PSScriptRoot) 'packaging\msi'
$kaynak = [IO.Path]::GetFullPath($KaynakDizini)
$hedef = [IO.Path]::GetFullPath($OutputDirectory)
$msiAdi = "goodbyedpi-tr-$Version-windows-x64.msi"
$msi = Join-Path $hedef $msiAdi

$betik = Join-Path $kaynak 'gdpi-tr.ps1'
if (-not (Test-Path -LiteralPath $betik -PathType Leaf)) { throw "gdpi-tr.ps1 bulunamadı: $kaynak" }
$betikMetni = [IO.File]::ReadAllText($betik)
$surum = [regex]::Match($betikMetni, '(?m)^\$Script:Surum\s*=\s*''([^'']+)''').Groups[1].Value
if (-not $SurumDenetimiYok -and $surum -ne $Version) {
    throw "Sürüm uyuşmazlığı: -Version $Version ama gdpi-tr.ps1 `$Script:Surum = '$surum'"
}
# Paketteki zip, betiğin kabul edeceği zip olmalı.
$betikSha = [regex]::Match($betikMetni, '(?m)^\s*Sha256\s*=\s*''([0-9A-Fa-f]{64})''').Groups[1].Value
$betikUrl = [regex]::Match($betikMetni, '(?m)^\s*Url\s*=\s*''([^'']+)''').Groups[1].Value
if ($betikSha -ne $gdpiZipSha -or $betikUrl -ne $gdpiZipUrl) {
    throw "gdpi-tr.ps1 başka bir GoodbyeDPI sürümüne sabitlenmiş ($betikUrl, $betikSha). build-msi.ps1'deki sabitleri birlikte güncelleyin."
}

foreach ($komut in @('wix')) {
    if (-not (Get-Command $komut -ErrorAction SilentlyContinue)) { throw "$komut bulunamadı (WiX Toolset 5 gerekli)." }
}
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { throw "csc.exe bulunamadı: $csc" }

$gecici = Join-Path ([IO.Path]::GetTempPath()) ('gdpi-msi-' + [guid]::NewGuid().ToString('N'))
$yuk = Join-Path $gecici 'payload'
try {
    New-Item -ItemType Directory -Force -Path $hedef, $yuk, (Join-Path $yuk 'listeler'), (Join-Path $yuk 'paket'),
        (Join-Path $yuk 'lisanslar\goodbyedpi') | Out-Null

    foreach ($dosya in @('gdpi-tr.ps1', 'GoodbyeDPI-TR.cmd', 'README.md', 'LICENSE', 'listeler\turkiye.txt', 'listeler\kullanici.txt')) {
        $yol = Join-Path $kaynak $dosya
        if (-not (Test-Path -LiteralPath $yol -PathType Leaf)) { throw "Paket için gerekli dosya eksik: $dosya" }
        Copy-Item -LiteralPath $yol -Destination (Join-Path $yuk $dosya)
    }
    # Eski etiketlerde (ör. v1.1.1) olmayan belgeler: varsa pakete girer.
    $belgeler = @{}
    foreach ($dosya in @('README.tr.md', 'SECURITY.md')) {
        $yol = Join-Path $kaynak $dosya
        $belgeler[$dosya] = [int](Test-Path -LiteralPath $yol -PathType Leaf)
        if ($belgeler[$dosya]) { Copy-Item -LiteralPath $yol -Destination (Join-Path $yuk $dosya) }
    }
    Copy-Item -LiteralPath (Join-Path $paketleme 'UCUNCU-TARAF.md') -Destination $yuk

    # Resmi zip: verilen dosya ya da resmi adres; hash tutmazsa paket derlenmez.
    $zip = Join-Path $yuk "paket\$gdpiZipAdi"
    if ($GdpiZip) {
        Copy-Item -LiteralPath $GdpiZip -Destination $zip
    } else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $gdpiZipUrl -OutFile $zip -UseBasicParsing
    }
    $zipSha = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
    if ($zipSha -ne $gdpiZipSha) { throw "GoodbyeDPI zip'inin hash'i tutmuyor ($zipSha)." }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $arsiv = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($ad in $gdpiLisanslari) {
            $girdi = $arsiv.GetEntry("goodbyedpi-0.2.3rc3-2/licenses/$ad")
            if (-not $girdi) { throw "Resmi zip'te lisans yok: $ad" }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($girdi, (Join-Path $yuk "lisanslar\goodbyedpi\$ad"))
        }
    } finally {
        $arsiv.Dispose()
    }

    # Simge: 256 px PNG'yi taşıyan tek girdili ICO (Windows Vista ve sonrası okur).
    $png = [IO.File]::ReadAllBytes((Join-Path $paketleme 'simge.png'))
    $ico = Join-Path $gecici 'simge.ico'
    $akis = New-Object IO.MemoryStream
    $yazar = New-Object IO.BinaryWriter($akis)
    $yazar.Write([uint16]0); $yazar.Write([uint16]1); $yazar.Write([uint16]1)
    $yazar.Write([byte]0); $yazar.Write([byte]0); $yazar.Write([byte]0); $yazar.Write([byte]0)
    $yazar.Write([uint16]1); $yazar.Write([uint16]32); $yazar.Write([uint32]$png.Length); $yazar.Write([uint32]22)
    $yazar.Write($png)
    $yazar.Flush()
    [IO.File]::WriteAllBytes($ico, $akis.ToArray())

    # Başlatıcı: Lantern'ın açtığı goodbyedpi-tr.exe.
    $exe = Join-Path $yuk 'goodbyedpi-tr.exe'
    $surumBilgisi = Join-Path $gecici 'Surum.cs'
    "[assembly: System.Reflection.AssemblyVersion(""$Version.0"")]`r`n[assembly: System.Reflection.AssemblyFileVersion(""$Version.0"")]`r`n[assembly: System.Reflection.AssemblyInformationalVersion(""$Version"")]" |
        Set-Content -LiteralPath $surumBilgisi -Encoding UTF8
    & $csc /nologo /codepage:65001 /target:winexe /platform:anycpu /optimize+ "/win32icon:$ico" "/out:$exe" (Join-Path $paketleme 'Baslatici.cs') $surumBilgisi
    if ($LASTEXITCODE -ne 0) { throw "Başlatıcı derlenemedi ($LASTEXITCODE)." }

    if (Test-Path -LiteralPath $msi) { Remove-Item -LiteralPath $msi -Force }
    & wix build -arch x64 -ext WixToolset.Util.wixext `
        -d "Version=$Version" -d "Payload=$yuk" -d "Icon=$ico" -d "GdpiZipName=$gdpiZipAdi" `
        -d "ReadmeTr=$($belgeler['README.tr.md'])" -d "Security=$($belgeler['SECURITY.md'])" `
        -o $msi (Join-Path $paketleme 'GoodbyeDPI-TR.wxs')
    if ($LASTEXITCODE -ne 0) { throw "wix build başarısız ($LASTEXITCODE)." }

    # Lantern'ın denetlediği kimlik: ad, yayımcı, tam sürüm ve sabit UpgradeCode.
    $kurucu = New-Object -ComObject WindowsInstaller.Installer
    $vt = $kurucu.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $kurucu, @([string]$msi, 0))
    try {
        $beklenen = [ordered]@{ ProductName = 'GoodbyeDPI-TR'; Manufacturer = 'Bluetwinklez'; ProductVersion = $Version; UpgradeCode = $upgradeCode }
        foreach ($ad in $beklenen.Keys) {
            $gorunum = $vt.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $vt, @("SELECT Value FROM Property WHERE Property='$ad'"))
            $null = $gorunum.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $gorunum, $null)
            $satir = $gorunum.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $gorunum, $null)
            $deger = if ($satir) { $satir.GetType().InvokeMember('StringData', 'GetProperty', $null, $satir, @(1)) } else { $null }
            $null = $gorunum.GetType().InvokeMember('Close', 'InvokeMethod', $null, $gorunum, $null)
            if ($deger -ne $beklenen[$ad]) { throw "MSI $ad = '$deger', beklenen '$($beklenen[$ad])'" }
        }
    } finally {
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($vt)
    }

    $hash = (Get-FileHash -LiteralPath $msi -Algorithm SHA256).Hash.ToLowerInvariant()
    $sums = Join-Path $hedef 'SHA256SUMS.txt'
    [IO.File]::WriteAllText($sums, "$hash  $msiAdi`n", [Text.Encoding]::ASCII)
    Write-Output $msi
    Write-Output $sums
} finally {
    if (Test-Path -LiteralPath $gecici) { Remove-Item -LiteralPath $gecici -Recurse -Force -ErrorAction SilentlyContinue }
}
