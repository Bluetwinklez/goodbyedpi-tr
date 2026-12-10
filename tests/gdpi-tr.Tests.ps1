# Pester 3.4 (Windows ile gelir):  Invoke-Pester .\tests
. (Join-Path $PSScriptRoot '..\gdpi-tr.ps1')

Describe 'Get-DurumOzeti' {
    It 'duraklatılmış hizmeti ağ testi veya hizmet değişikliği yapmadan raporlar' {
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Stopped'; StartMode = 'Disabled' } }
        Mock Read-Ayarlar { [pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false } }
        Mock Read-OlcumGecmisi { @() }
        Mock Test-Internet { throw 'Durum okuma ağ testi yapmamalı.' }
        Mock Start-Service { throw 'Durum okuma hizmet başlatmamalı.' }
        $d = Get-DurumOzeti
        $d.Duraklatildi | Should Be $true
        $d.Hizmet | Should Be 'Stopped'
        $d.AyarOkundu | Should Be $true
        $d.Profil | Should Be 'modern-9'
        Assert-MockCalled Test-Internet -Times 0 -Exactly -Scope It
        Assert-MockCalled Start-Service -Times 0 -Exactly -Scope It
    }
    It 'okunamayan hizmeti kurulu değil gibi göstermez' {
        Mock Get-GdpiHizmetBilgisi { throw 'Erişim reddedildi.' }
        Mock Read-Ayarlar { throw 'Ayar okunamadı.' }
        Mock Read-OlcumGecmisi { @() }
        $d = Get-DurumOzeti
        $d.Hizmet | Should Be 'Unknown'
        $d.Duraklatildi | Should BeNullOrEmpty
        $d.Hatalar.Count | Should Be 2
    }
    It 'son ölçümü raporlar; okunamayan geçmişi hata olarak bildirir' {
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Running'; StartMode = 'Auto' } }
        Mock Read-Ayarlar { }
        Mock Read-OlcumGecmisi { @([pscustomobject]@{ Zaman = '2026-11-01T10:00:00.0000000Z'; Tekrar = 5 }, [pscustomobject]@{ Zaman = '2026-11-02T10:00:00.0000000Z'; Tekrar = 3 }) }
        (Get-DurumOzeti).SonOlcum.Tekrar | Should Be 3
        Mock Read-OlcumGecmisi { throw 'Bozuk.' }
        $d = Get-DurumOzeti
        $d.SonOlcum | Should BeNullOrEmpty
        $d.Hatalar -contains 'Ölçüm geçmişi okunamadı.' | Should Be $true
    }
}

Describe 'Bekçinin son değişikliği' {
    It 'durum -Json bekçinin son değişikliğini gösterir' {
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Running'; StartMode = 'Auto' } }
        Mock Read-Ayarlar { }
        Mock Read-OlcumGecmisi { @() }
        Mock Read-BekciDurumu { [pscustomobject]@{ sonDegisiklik = '2026-12-01T10:00:00'; sonDegisiklikNotu = 'DNS değiştirildi: OpenDNS' } }
        $d = Get-DurumOzeti
        $d.BekciSonDegisiklik.Zaman | Should Be '2026-12-01T10:00:00'
        $d.BekciSonDegisiklik.Not | Should Be 'DNS değiştirildi: OpenDNS'
    }
}

Describe 'Yeni sürüm denetimi' {
    BeforeEach { Mock Test-YonetimSureci { $false } }
    It 'yalnızca geçerli ve daha yeni etiketi bildirir, adresi etiketten kurar' {
        Get-SurumEtiketi '{"tag_name":"v1.3.0","html_url":"https://kotu.example/"}' | Should Be 'v1.3.0'
        Get-SurumEtiketi '{"tag_name":"v9.0.0 --insecure"}' | Should BeNullOrEmpty
        Get-SurumEtiketi 'json-degil' | Should BeNullOrEmpty
        $y = Get-YeniSurumSonucu 'v1.3.0' '1.2.0'
        $y.Surum | Should Be 'v1.3.0'
        $y.Adres | Should Be 'https://github.com/Bluetwinklez/goodbyedpi-tr/releases/tag/v1.3.0'
        Get-YeniSurumSonucu 'v1.2.0' '1.2.0' | Should BeNullOrEmpty
        Get-YeniSurumSonucu 'v1.1.9' '1.2.0' | Should BeNullOrEmpty
        Get-YeniSurumSonucu $null '1.2.0' | Should BeNullOrEmpty
    }
    It 'denetim sonucunu önbelleğe alır; önbellek geçerliyken ağa çıkmaz' {
        $eski = $Script:OlcumDosyasi
        $Script:OlcumDosyasi = Join-Path $TestDrive ('onbellek-' + [Guid]::NewGuid().ToString('N') + '\olcumler.json')
        $eskiOrtam = $env:GDPI_TR_GUNCELLEME_DENETIMI
        $env:GDPI_TR_GUNCELLEME_DENETIMI = $null
        try {
            function Sahte-SurumCurl { $global:LASTEXITCODE = 0; '{"tag_name":"v9.1.0"}' }
            Mock Get-Curl { 'Sahte-SurumCurl' }
            (Get-YeniSurum).Surum | Should Be 'v9.1.0'
            Mock Get-Curl { throw 'Önbellek geçerliyken ağa çıkılmamalı.' }
            (Get-YeniSurum).Surum | Should Be 'v9.1.0'
            $yol = Get-SurumOnbellekYolu
            (Get-Content $yol -Raw | ConvertFrom-Json).basarili | Should Be $true
            '{"denetim":"2000-01-01T00:00:00","etiket":"v9.1.0","basarili":true}' | Set-Content $yol
            Read-SurumOnbellegi | Should BeNullOrEmpty
            '{"denetim":"2999-01-01T00:00:00","etiket":"v9.1.0","basarili":true}' | Set-Content $yol
            Read-SurumOnbellegi | Should BeNullOrEmpty
        } finally {
            $Script:OlcumDosyasi = $eski
            $env:GDPI_TR_GUNCELLEME_DENETIMI = $eskiOrtam
        }
    }
    It 'başarısız denetimi de kaydeder; çevrimdışıyken her açılışta beklemez' {
        $eski = $Script:OlcumDosyasi
        $Script:OlcumDosyasi = Join-Path $TestDrive ('onbellek-' + [Guid]::NewGuid().ToString('N') + '\olcumler.json')
        $eskiOrtam = $env:GDPI_TR_GUNCELLEME_DENETIMI
        $env:GDPI_TR_GUNCELLEME_DENETIMI = $null
        try {
            function Sahte-BasarisizCurl { $global:LASTEXITCODE = 28; '' }
            Mock Get-Curl { 'Sahte-BasarisizCurl' }
            Get-YeniSurum | Should BeNullOrEmpty
            Mock Get-Curl { throw 'Başarısız denetimden sonra 6 saat ağa çıkılmamalı.' }
            Get-YeniSurum | Should BeNullOrEmpty
            (Get-Content (Get-SurumOnbellekYolu) -Raw | ConvertFrom-Json).basarili | Should Be $false
        } finally {
            $Script:OlcumDosyasi = $eski
            $env:GDPI_TR_GUNCELLEME_DENETIMI = $eskiOrtam
        }
    }
    It 'yönetici olarak kullanıcı klasörüne değil, yalnızca veri klasörüne yazar' {
        $eski = @($Script:OlcumDosyasi, $Script:VeriDizini)
        $kok = Join-Path $TestDrive ('yonetici-' + [Guid]::NewGuid().ToString('N'))
        $Script:OlcumDosyasi = Join-Path $kok 'kullanici\olcumler.json'
        $Script:VeriDizini = Join-Path $kok 'veri'
        try {
            Mock Test-YonetimSureci { $true }
            Get-SurumOnbellekYolu | Should BeNullOrEmpty
            Save-SurumOnbellegi 'v1.2.3' $true
            Test-Path (Split-Path $Script:OlcumDosyasi) | Should Be $false
            New-Item -ItemType Directory -Path $Script:VeriDizini | Out-Null
            Save-SurumOnbellegi 'v1.2.3' $true
            Test-Path (Join-Path $Script:VeriDizini 'surum-denetimi.json') | Should Be $true
            Test-Path (Split-Path $Script:OlcumDosyasi) | Should Be $false
            Get-KullaniciSurumOnbellekYolu | Should Be (Join-Path (Split-Path $Script:OlcumDosyasi) 'surum-denetimi.json')
        } finally {
            $Script:OlcumDosyasi, $Script:VeriDizini = $eski
        }
    }
    It 'GDPI_TR_GUNCELLEME_DENETIMI=0 iken ağa çıkmaz' {
        $eski = $env:GDPI_TR_GUNCELLEME_DENETIMI
        $env:GDPI_TR_GUNCELLEME_DENETIMI = '0'
        try {
            Mock Get-Curl { throw 'Ağa çıkılmamalı.' }
            Get-YeniSurum | Should BeNullOrEmpty
            Assert-MockCalled Get-Curl -Times 0 -Exactly -Scope It
        } finally {
            $env:GDPI_TR_GUNCELLEME_DENETIMI = $eski
        }
    }
    It 'durum -Json ağa çıkmaz' {
        Mock Get-GdpiHizmetBilgisi { $null }
        Mock Read-Ayarlar { }
        Mock Read-OlcumGecmisi { @() }
        Mock Read-BekciDurumu { [pscustomobject]@{ sonDegisiklik = $null } }
        Mock Get-YeniSurum { throw 'Ağa çıkılmamalı.' }
        Get-DurumOzeti | Out-Null
        Assert-MockCalled Get-YeniSurum -Times 0 -Exactly -Scope It
    }
}

Describe 'HTTPS teşhisi' {
    It 'URL veya komut içeren hedefi curl çalışmadan reddeder' {
        Mock Get-Curl { throw 'curl çalışmamalı.' }
        { Invoke-HttpsOlcum 'example.com/yonlendir' } | Should Throw 'geçerli bir alan adı'
        { Invoke-HttpsOlcum 'example.com --insecure' } | Should Throw 'geçerli bir alan adı'
        Assert-MockCalled Get-Curl -Times 0 -Exactly -Scope It
    }
    It 'DNS ve TLS hatalarını ayrı raporlar' {
        (Get-HttpsSonucu 'ornek.com' '000' 6).Durum | Should Be 'dns'
        (Get-HttpsSonucu 'ornek.com' '000' 35).Durum | Should Be 'tls'
        (Get-HttpsSonucu 'ornek.com' '000' 60).Durum | Should Be 'sertifika'
        (Get-HttpsSonucu 'ornek.com' '200' 28).Erisim | Should Be $false
    }
    It 'HTTP hatasını HTTPS bağlantısı kurulmasıyla birlikte raporlar' {
        $yasak = Get-HttpsSonucu 'ornek.com' '403' 0
        $yasak.Erisim | Should Be $true
        $yasak.Durum | Should Be 'http'
        (Get-HttpsSonucu 'ornek.com' '503' 0).Durum | Should Be 'sunucu'
        (Get-HttpsSonucu 'ornek.com' '000' 0).Erisim | Should Be $false
    }
    It 'normal test komutunda HTTP hatası için uyarı, DNS hatası için hata gösterir' {
        Mock Invoke-HttpsOlcum {
            if ($Alan -eq 'dns.example') { return Get-HttpsSonucu $Alan '000' 6 }
            Get-HttpsSonucu $Alan '403' 0
        }
        Mock Uyari { }
        Mock Hata { }
        Mock Baslik { }
        $sonuc = @(Invoke-Test -Hedefler @('http.example', 'dns.example'))
        $sonuc[0] | Should Be $true
        $sonuc[1] | Should Be $false
        Assert-MockCalled Hata -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match 'DNS adı çözülemedi' }
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match '^http.example:.*HTTP 403' }
    }
}

Describe 'Get-GdpiArgumanlari' {
    It 'liste modunda --blacklist ekler' {
        $a = Get-GdpiArgumanlari -Profil '-9' -ListeDosyalari 'C:\a b\liste.txt'
        $a | Should Be '-9 --blacklist "C:\a b\liste.txt"'
    }
    It 'genel modda listeyi eklemez' {
        Get-GdpiArgumanlari -Profil '-9' -ListeDosyalari 'x.txt' -Genel | Should Be '-9'
    }
    It 'max-payload içermeyen profile ekler' {
        Get-GdpiArgumanlari -Profil '--set-ttl 3' -Genel | Should Be '--set-ttl 3 --max-payload'
    }
    It 'DNS yönlendirmesini ekler' {
        $dns = @{ V4 = '1.2.3.4'; V6 = '::1'; Port = 5353; V6Etkin = $true }
        Get-GdpiArgumanlari -Profil '-5' -Dns $dns -Genel |
            Should Be '-5 --dns-addr 1.2.3.4 --dns-port 5353 --dnsv6-addr ::1 --dnsv6-port 5353'
    }
    It 'test edilmemiş IPv6 DNS yönlendirmesini eklemez' {
        $dns = @{ V4 = '1.2.3.4'; V6 = '::1'; Port = 5353; V6Etkin = $false }
        Get-GdpiArgumanlari -Profil '-5' -Dns $dns -Genel | Should Be '-5 --dns-addr 1.2.3.4 --dns-port 5353'
    }
}

Describe 'Update-HizmetKomutu' {
    It 'yeni ayarı ancak hizmet ve bağlantı denetimi geçince kaydeder' {
        $adimlar = New-Object 'System.Collections.Generic.List[string]'
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Stopped'; StartMode = 'Auto'; PathName = 'eski-komut' } }
        Mock Set-HizmetYolu { $adimlar.Add('komut') }
        Mock Start-Service { $adimlar.Add('başlat') }
        Mock Wait-HizmetDurumu { $adimlar.Add('hizmet'); $true }
        Mock Start-Sleep { }
        Mock Test-Internet { $adimlar.Add('bağlantı'); $true }
        Mock Save-Ayarlar { $adimlar.Add('kaydet') }
        Update-HizmetKomutu @{ profil = 'modern-9' }
        ($adimlar -join ',') | Should Be 'komut,başlat,hizmet,bağlantı,kaydet'
    }
    It '<Durum> durumundaki hizmette başarısız ayarı kalıcılaştırmaz' -TestCases @(
        @{ Durum = 'Running' }, @{ Durum = 'Stopped' }
    ) {
        param($Durum)
        $durumKaydi = @{ Status = $Durum }
        $yollar = New-Object 'System.Collections.Generic.List[string]'
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = $Durum; StartMode = 'Auto'; PathName = 'eski-komut' } }
        Mock Get-Hizmet { $durumKaydi }
        Mock Set-HizmetYolu { $yollar.Add($Yol) }
        Mock Stop-Hizmet { $durumKaydi.Status = 'Stopped' }
        Mock Start-Service { $durumKaydi.Status = 'Running' }
        Mock Wait-HizmetDurumu { $true }
        Mock Start-Sleep { }
        Mock Test-Internet { $false }
        Mock Save-Ayarlar { throw 'Başarısız ayar yazılmamalı.' }
        { Update-HizmetKomutu @{ profil = 'modern-9' } } | Should Throw 'bağlantı denetimi başarısız'
        $yollar.Count | Should Be 2
        $yollar[1] | Should Be 'eski-komut'
        $durumKaydi.Status | Should Be $Durum
        Assert-MockCalled Save-Ayarlar -Times 0 -Exactly -Scope It
    }
}

Describe 'Invoke-Kaldir' {
    It 'hizmet silinemediyse görevi veya dosyaları kaldırmaz' {
        Mock Assert-KurulumSilmeYolu { }
        Mock Get-KurulumSurucusu { @() }
        Mock Remove-Hizmet { throw 'Silinmesi bekleniyor.' }
        Mock Get-BekciGorevi { throw 'Göreve dokunulmamalı.' }
        Mock Remove-KurulumDizini { throw 'Dosyalara dokunulmamalı.' }
        { Invoke-Kaldir } | Should Throw 'Silinmesi bekleniyor.'
        Assert-MockCalled Get-BekciGorevi -Times 0 -Exactly -Scope It
        Assert-MockCalled Remove-KurulumDizini -Times 0 -Exactly -Scope It
    }
    function Invoke-GeciciKaldirma([scriptblock]$Govde) {
        $eski = @($Script:KurulumDizini, $Script:EskiVeriDizini, $Script:Kisayol, $Script:KaldirmaAnahtari)
        $Script:KurulumDizini = Join-Path $TestDrive 'kaldirma'
        $Script:EskiVeriDizini = Join-Path $TestDrive 'eski-veri'
        $Script:Kisayol = Join-Path $TestDrive 'kisayol'
        $Script:KaldirmaAnahtari = Join-Path $TestDrive 'kaldirma-anahtari'
        try {
            New-Item -ItemType Directory -Path (Join-Path $Script:KurulumDizini 'bin'), (Join-Path $Script:KurulumDizini 'veri') -Force | Out-Null
            & $Govde
        } finally {
            $Script:KurulumDizini, $Script:EskiVeriDizini, $Script:Kisayol, $Script:KaldirmaAnahtari = $eski
        }
    }
    It 'başka araçların WinDivert kaydı varken de bin dahil kurulum dizinini tamamen siler' {
        Invoke-GeciciKaldirma {
            Mock Assert-KurulumSilmeYolu { }
            Mock Get-CimInstance { [pscustomobject]@{ Name = 'WinDivert'; PathName = '\??\C:\Baska\WinDivert64.sys' } }
            Mock Remove-Hizmet { $true }
            Mock Get-BekciGorevi { }
            Mock Wait-KurulumSurucusuKalkar { throw 'Başka aracın sürücüsü beklenmemeli.' }
            Mock Register-YenidenBaslatmadaSil { throw 'Yeniden başlatma gerekmemeli.' }
            Mock Remove-KurulumDizini { Remove-Item -LiteralPath $Script:KurulumDizini -Recurse -Force; $true }
            Invoke-Kaldir
            Test-Path -LiteralPath $Script:KurulumDizini | Should Be $false
            Assert-MockCalled Wait-KurulumSurucusuKalkar -Times 0 -Exactly -Scope It
        }
    }
    It 'ana ve ek Başlat menüsü kısayollarını siler' {
        Invoke-GeciciKaldirma {
            $yollar = @(@($Script:Kisayol) + @(Get-EkKisayolYollari))
            foreach ($y in $yollar) { [IO.File]::WriteAllBytes($y, [byte[]]@(1)) }
            Mock Assert-KurulumSilmeYolu { }
            Mock Remove-Hizmet { $false }
            Mock Get-BekciGorevi { }
            Mock Remove-KurulumDizini { Remove-Item -LiteralPath $Script:KurulumDizini -Recurse -Force; $true }
            Invoke-Kaldir
            foreach ($y in $yollar) { Test-Path -LiteralPath $y | Should Be $false }
        }
    }
    It 'kendi sürücüsü yüklüyse kapanmasını bekler, silinemeyeni yeniden başlatmaya bırakır' {
        Invoke-GeciciKaldirma {
            Mock Assert-KurulumSilmeYolu { }
            Mock Get-KurulumSurucusu { @([pscustomobject]@{ Name = 'WinDivert' }) }
            Mock Wait-KurulumSurucusuKalkar { $false }
            Mock Remove-Hizmet { $true }
            Mock Get-BekciGorevi { }
            Mock Uyari { }
            Mock Remove-KurulumDizini { $false }
            Mock Register-YenidenBaslatmadaSil { }
            Invoke-Kaldir
            Assert-MockCalled Wait-KurulumSurucusuKalkar -Times 1 -Exactly -Scope It
            Assert-MockCalled Register-YenidenBaslatmadaSil -Times 1 -Exactly -Scope It -ParameterFilter { $Yol -eq $Script:KurulumDizini }
            Assert-MockCalled Uyari -Scope It -ParameterFilter { $Metin -match 'yeniden başlatıldığında silinecek' }
        }
    }
}

Describe 'Get-KurulumSurucusu' {
    It 'yalnızca bu kurulumun bin klasöründeki sürücü kayıtlarını döndürür' {
        $eski = $Script:KurulumDizini
        $Script:KurulumDizini = 'C:\Program Files\GoodbyeDPI-TR'
        try {
            Mock Get-CimInstance {
                [pscustomobject]@{ Name = 'WinDivert'; PathName = '\??\c:\program files\goodbyedpi-tr\bin\WinDivert64.sys' }
                [pscustomobject]@{ Name = 'WinDivert14'; PathName = 'C:\Program Files\GoodbyeDPI-TR-baska\bin\WinDivert64.sys' }
                [pscustomobject]@{ Name = 'WinDivert1'; PathName = 'C:\Araclar\WinDivert64.sys' }
            }
            $s = @(Get-KurulumSurucusu)
            $s.Count | Should Be 1
            $s[0].Name | Should Be 'WinDivert'
        } finally {
            $Script:KurulumDizini = $eski
        }
    }
}

Describe 'Get-HizmetKomutu' {
    It 'bilinen eski argümanları kabul eder ve DNS alanlarını türlerine göre işler' {
        $ayar = [pscustomobject]@{
            arg = '-9'
            genel = $false
            dns = @{ V4 = '192.0.2.1'; V6 = '2001:db8::1'; Port = [long]5353; V6Etkin = $true }
        }
        $exe = Join-Path $Script:KurulumDizini 'bin\goodbyedpi.exe'
        $liste = Join-Path $Script:KurulumDizini 'liste.txt'
        Get-HizmetKomutu $ayar |
            Should Be ('"{0}" -9 --blacklist "{1}" --dns-addr 192.0.2.1 --dns-port 5353 --dnsv6-addr 2001:db8::1 --dnsv6-port 5353' -f $exe, $liste)
    }
    It 'kayıtlı profilin ham komutunu değiştiren değeri reddeder' {
        { Get-HizmetKomutu @{ profil = 'modern-9'; arg = 'bilinmeyen' } } | Should Throw 'profil geçersiz'
    }
    It 'kapsamı yanlışlıkla genişletebilecek metin değerini reddeder' {
        { Get-HizmetKomutu @{ profil = 'modern-9'; genel = 'false' } } | Should Throw 'kapsam seçeneği geçersiz'
    }
    It 'geçersiz DNS alanlarını hizmet komutuna aktarmaz' {
        $ayar = @{ profil = 'modern-9'; dns = @{ V4 = '192.0.2.1'; Port = 65536 } }
        { Get-HizmetKomutu $ayar } | Should Throw 'DNS portu geçersiz'
        $ayar.dns.Port = 53
        $ayar.dns.V4 = '2001:db8::1'
        { Get-HizmetKomutu $ayar } | Should Throw 'IPv4 DNS adresi geçersiz'
    }
}

Describe 'Install-BekciGorevi' {
    It 'Windows PowerShell için sistem dizininden mutlak yol kullanır' {
        $beklenen = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        Mock New-ScheduledTaskAction { throw 'Eylem denetlendi.' }
        { Install-BekciGorevi } | Should Throw 'Eylem denetlendi.'
        Assert-MockCalled New-ScheduledTaskAction -Times 1 -Exactly -Scope It -ParameterFilter {
            $Execute -eq $beklenen
        }
    }
}

Describe 'Get-SiraliProfiller' {
    It 'bilinen İSS profilini başa alır, sayıyı korur' {
        $p = Get-SiraliProfiller '9121'
        $p[0].Ad | Should Be 'modern-5'
        $p.Count | Should Be $Script:Profiller.Count
    }
    It 'bilinmeyen İSS için varsayılan sırayı döndürür' {
        (Get-SiraliProfiller '1')[0].Ad | Should Be 'modern-9'
        (Get-SiraliProfiller $null)[0].Ad | Should Be 'modern-9'
    }
}

Describe 'Test-AlanAdi' {
    It 'geçerli alan adlarını kabul eder' {
        foreach ($a in 'discord.com', 'dis.gd', 'a-b.example.co', 'xn--bcher-kva.example') { Test-AlanAdi $a | Should Be $true }
    }
    It 'geçersiz satırları reddeder' {
        foreach ($a in 'discord', '-a.com', 'a..com', 'a.com --set-ttl 1', 'a.com"', '') { Test-AlanAdi $a | Should Be $false }
    }
}

Describe 'DNS paketleri' {
    It 'sorgu doğru kodlanır' {
        $q = New-DnsSorgusu 'a.bc'
        $q.Length | Should Be (12 + 1 + 1 + 1 + 2 + 1 + 4)
        $q[12] | Should Be 1
        $q[14] | Should Be 2
    }
    It 'sıkıştırılmış isimli A cevabını okur' {
        $q = New-DnsSorgusu 'a.bc'
        $c = [byte[]]($q[0..1] + @(0x81, 0x80, 0, 1, 0, 1, 0, 0, 0, 0) + $q[12..($q.Length - 1)] +
            @(0xC0, 0x0C, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4, 162, 159, 135, 232))
        Read-DnsCevabi $c | Should Be '162.159.135.232'
        Read-DnsCevabi $c 0x1234 | Should Be '162.159.135.232'
        Read-DnsCevabi $c 0x9999 | Should BeNullOrEmpty
    }
    It 'engel adresini tanır' {
        Test-EngelAdresi @('195.175.254.2') | Should Be $true
        Test-EngelAdresi @('162.159.135.232') | Should Be $false
    }
    It 'yalnızca beklenen soruya ait tam ve başarılı A cevabını kabul eder' {
        $sorgu = New-DnsSorgusu 'a.bc'
        $cevap = [byte[]]($sorgu[0..1] + @(0x81, 0x80, 0, 1, 0, 1, 0, 0, 0, 0) +
            $sorgu[12..($sorgu.Length - 1)] + @(0xC0, 0x0C, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4, 192, 0, 2, 1))
        Read-DnsCevabi $cevap 0x1234 $sorgu | Should Be '192.0.2.1'
        Read-DnsCevabi $cevap 0x1234 (New-DnsSorgusu 'b.bc') | Should BeNullOrEmpty
        Read-DnsCevabi ($cevap[0..($cevap.Length - 2)]) 0x1234 $sorgu | Should BeNullOrEmpty
        $cevap[2] = 0x83
        Read-DnsCevabi $cevap 0x1234 $sorgu | Should BeNullOrEmpty
    }
}

Describe 'Save-Json' {
    It 'ana dosya bozulduğunda önceki geçerli yedeği okur ve korur' {
        $yol = Join-Path $TestDrive 'kurtarma.json'
        Save-Json @{ ad = 'Geçerli' } $yol
        Save-Json @{ ad = 'Yeni' } $yol
        [IO.File]::WriteAllText($yol, '{yarim')
        (Read-Json $yol).ad | Should Be 'Geçerli'
        Save-Json @{ ad = 'Onarıldı' } $yol
        (Read-Json $yol).ad | Should Be 'Onarıldı'
        (Read-Json "$yol.bak").ad | Should Be 'Geçerli'
    }
    It 'boş veya nesne olmayan dosyayı ve bozuk yedeği reddeder' {
        $yol = Join-Path $TestDrive 'bozuk.json'
        foreach ($icerik in '', 'null', '[]', '1', '"metin"') {
            [IO.File]::WriteAllText($yol, $icerik)
            { Read-Json $yol } | Should Throw 'Ayar dosyası geçersiz'
        }
        [IO.File]::WriteAllText("$yol.bak", '{yarim')
        { Read-Json $yol } | Should Throw 'yedeği kullanılamıyor'
    }
    It 'üçüncü kayıtta yedeği bir önceki geçerli sürüme ilerletir' {
        $yol = Join-Path $TestDrive 'ucuncu.json'
        Save-Json @{ ad = 'Bir' } $yol
        Save-Json @{ ad = 'İki' } $yol
        Save-Json @{ ad = 'Üç' } $yol
        (Read-Json $yol).ad | Should Be 'Üç'
        (Read-Json "$yol.bak").ad | Should Be 'İki'
    }
    It 'özel karakterli dosyaya Türkçe veriyi yazar ve atomik olarak değiştirir' {
        $yol = Join-Path $TestDrive 'ayar[1].json'
        Save-Json @{ ad = 'Önceki' } $yol
        (Read-Json $yol).ad | Should Be 'Önceki'
        Save-Json @{ ad = 'Çalışıyor' } $yol
        (Read-Json $yol).ad | Should Be 'Çalışıyor'
        @(Get-ChildItem -LiteralPath $TestDrive -Filter '*.tmp').Count | Should Be 0
    }
    It 'serileştirme başarısız olursa geçerli ayarı korur' {
        $yol = Join-Path $TestDrive 'gecerli.json'
        Save-Json @{ ad = 'Önceki' } $yol
        Mock ConvertTo-Json { throw 'Ayar JSON biçimine çevrilemedi.' }
        { Save-Json @{ ad = 'Yeni' } $yol } | Should Throw 'Ayar JSON biçimine çevrilemedi.'
        (Read-Json $yol).ad | Should Be 'Önceki'
        @(Get-ChildItem -LiteralPath $TestDrive -Filter '*.tmp').Count | Should Be 0
    }
}

Describe 'Get-KurulumListeKopyalari' {
    It 'mevcut kullanıcı listesini korurken paket listesini yeniler' {
        $kaynak = Join-Path $TestDrive 'paket'
        $hedef = Join-Path $TestDrive 'kurulu'
        New-Item -ItemType Directory -Path (Join-Path $kaynak 'listeler'), $hedef | Out-Null
        Set-Content (Join-Path $kaynak 'listeler\kullanici.txt') '# paket şablonu'
        Set-Content (Join-Path $kaynak 'listeler\turkiye.txt') 'yeni.example'
        Set-Content (Join-Path $hedef 'kullanici.txt') 'benim.example'
        foreach ($dosya in Get-KurulumListeKopyalari $kaynak $hedef) {
            Copy-Item -LiteralPath $dosya.Kaynak -Destination $dosya.Hedef
        }
        Get-Content (Join-Path $hedef 'kullanici.txt') | Should Be 'benim.example'
        Get-Content (Join-Path $hedef 'turkiye.txt') | Should Be 'yeni.example'
    }
}

Describe 'Write-Liste' {
    It 'yorumları atar, tekrarları birleştirir, BOM yazmaz' {
        $kaynak = Join-Path $TestDrive 'k.txt'
        Set-Content $kaynak "# yorum`nDiscord.com  # satır sonu`n`ndiscord.com`nroblox.com`nkotu satir" -Encoding UTF8
        $cikti = Write-Liste @($kaynak) @('ornek.com') (Join-Path $TestDrive 'o\liste.txt')
        $satirlar = Get-Content $cikti
        ($satirlar -join ',') | Should Be 'discord.com,roblox.com,ornek.com'
        ([IO.File]::ReadAllBytes($cikti)[0]) | Should Be ([byte][char]'d')
    }
}

Describe 'Read-BekciDurumu' {
    It 'geçersiz son değişiklik notunu ve tarihini temizler' {
        $onceki = $Script:BekciDosyasi
        $Script:BekciDosyasi = Join-Path $TestDrive 'degisiklik.json'
        try {
            Save-Json ([pscustomobject]@{ ardisikHata = 0; sonDegisiklik = 'bozuk'; sonDegisiklikNotu = 'x'; sonCokusKurtarma = 5 }) $Script:BekciDosyasi
            Mock Uyari { }
            $d = Read-BekciDurumu
            $d.sonDegisiklik | Should BeNullOrEmpty
            $d.sonDegisiklikNotu | Should BeNullOrEmpty
            $d.sonCokusKurtarma | Should BeNullOrEmpty
        } finally {
            $Script:BekciDosyasi = $onceki
        }
    }
    It 'bozuk sayaç ve tarihleri onarır, bilinmeyen durdurma kaydını temizler' {
        $onceki = $Script:BekciDosyasi
        $Script:BekciDosyasi = Join-Path $TestDrive 'bozuk-alanlar.json'
        try {
            Save-Json ([pscustomobject]@{
                ardisikHata = 'sayi-degil'; sonYenidenBul = @()
                durduruldu = '2026-10-21T22:57:27'; durdurmaNedeni = 'bilinmeyen'; sonListe = 'bozuk'
            }) $Script:BekciDosyasi
            Mock Uyari { }
            $d = Read-BekciDurumu
            $d.ardisikHata | Should Be 0
            $d.sonYenidenBul | Should BeNullOrEmpty
            $d.sonListe | Should BeNullOrEmpty
            $d.durduruldu | Should BeNullOrEmpty
            $d.durdurmaNedeni | Should BeNullOrEmpty
        } finally {
            $Script:BekciDosyasi = $onceki
        }
    }
    It 'eski sürümün dosyasına eksik alanları ekler' {
        $Script:BekciDosyasi = Join-Path $TestDrive 'bekci.json'
        '{"ardisikHata":1,"sonYenidenBul":null,"durduruldu":"2026-10-21T22:57:27","sonListe":null}' | Set-Content $Script:BekciDosyasi
        $d = Read-BekciDurumu
        $d.ardisikHata | Should Be 1
        ($d.PSObject.Properties.Name -contains 'durdurmaNedeni') | Should Be $true
        ($d.PSObject.Properties.Name -contains 'sonListeDeneme') | Should Be $true
        { $d.durdurmaNedeni = 'dns' } | Should Not Throw
    }
}

Describe 'Test-SureGecti' {
    It 'bozuk veya gelecek tarih yüzünden kurtarmayı sürekli bekletmez' {
        $aralik = New-TimeSpan -Hours 6
        Test-SureGecti 'gecersiz' $aralik | Should Be $true
        Test-SureGecti ((Get-Date).AddHours(1).ToString('s')) $aralik | Should Be $true
        Test-SureGecti ((Get-Date).AddHours(-1).ToString('s')) $aralik | Should Be $false
        Test-SureGecti ((Get-Date).AddHours(-7).ToString('o')) $aralik | Should Be $true
    }
}

Describe 'Invoke-Bekci' {
    It 'bekçinin durdurmadığı bir hizmete veya ağa dokunmaz' {
        Mock Read-Ayarlar { [pscustomobject]@{ dns = $null } }
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
        Mock Read-BekciDurumu { [pscustomobject]@{ durduruldu = $null } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto' } }
        Mock Test-AgVar { throw 'Ağ denetimi çağrılmamalı.' }
        Mock Start-Service { throw 'Hizmet başlatılmamalı.' }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
            Assert-MockCalled Test-AgVar -Times 0 -Exactly -Scope It
            Assert-MockCalled Start-Service -Times 0 -Exactly -Scope It
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
    It 'önceki bekçi kaydından bağımsız olarak devre dışı hizmeti atlar' {
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Disabled' } }
        Mock Read-BekciDurumu { throw 'Bekçi önceki durumu okumamalı.' }
        Mock Test-AgVar { throw 'Ağ denetimi çağrılmamalı.' }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
            Assert-MockCalled Read-BekciDurumu -Times 0 -Exactly -Scope It
            Assert-MockCalled Test-AgVar -Times 0 -Exactly -Scope It
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
    It 'çöken (SCM çıkış kodu 1067) hizmeti yeniden başlatır ve değişikliği kaydeder' {
        $script:CokusDurumu = [pscustomobject]@{
            ardisikHata = 0; sonYenidenBul = $null; durduruldu = $null; durdurmaNedeni = $null
            sonListe = (Get-Date).ToString('s'); sonListeDeneme = (Get-Date).ToString('s'); sonCokusKurtarma = $null
        }
        $script:HizmetDurumu = 'Stopped'
        Mock Get-Hizmet { [pscustomobject]@{ Status = $script:HizmetDurumu } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto'; State = 'Stopped'; ExitCode = 1067 } }
        Mock Read-Ayarlar { [pscustomobject]@{ dns = $null; hedefler = @('x.example') } }
        Mock Read-BekciDurumu { $script:CokusDurumu }
        Mock Save-Json { }
        Mock Yaz { }
        Mock Test-AgVar { $true }
        Mock Start-Service { $script:HizmetDurumu = 'Running' }
        Mock Wait-HizmetDurumu { $true }
        Mock Start-Sleep { }
        Mock Test-Internet { $true }
        Mock Test-Hedefler { @{ 'x.example' = $true } }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
            Assert-MockCalled Start-Service -Times 1 -Exactly -Scope It
            $script:CokusDurumu.sonCokusKurtarma | Should Not BeNullOrEmpty
            $script:CokusDurumu.sonDegisiklikNotu | Should Match 'Çöken hizmet'
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
    It 'çöken hizmeti bir saat içinde ikinci kez başlatmaz' {
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto'; State = 'Stopped'; ExitCode = 1067 } }
        Mock Read-Ayarlar { [pscustomobject]@{ dns = $null } }
        Mock Read-BekciDurumu {
            [pscustomobject]@{ durduruldu = $null; sonCokusKurtarma = (Get-Date).AddMinutes(-10).ToString('s') }
        }
        Mock Test-AgVar { throw 'Ağ denetimi çağrılmamalı.' }
        Mock Start-Service { throw 'Hizmet başlatılmamalı.' }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
            Assert-MockCalled Start-Service -Times 0 -Exactly -Scope It
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
    It 'Test-HizmetCokmus yalnızca otomatik başlatılan ve hatayla çıkan hizmeti çökmüş sayar' {
        Test-HizmetCokmus ([pscustomobject]@{ StartMode = 'Auto'; State = 'Stopped'; ExitCode = 1067 }) | Should Be $true
        Test-HizmetCokmus ([pscustomobject]@{ StartMode = 'Auto'; State = 'Stopped'; ExitCode = 1066 }) | Should Be $true
        Test-HizmetCokmus ([pscustomobject]@{ StartMode = 'Auto'; State = 'Stopped'; ExitCode = 0 }) | Should Be $false
        Test-HizmetCokmus ([pscustomobject]@{ StartMode = 'Auto'; State = 'Stopped'; ExitCode = 1077 }) | Should Be $false
        Test-HizmetCokmus ([pscustomobject]@{ StartMode = 'Manual'; State = 'Stopped'; ExitCode = 1067 }) | Should Be $false
        Test-HizmetCokmus $null | Should Be $false
    }
    It 'internet arızası bekleme süresinde DNS değiştirip hizmeti başlatmaz' {
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto' } }
        Mock Read-Ayarlar { [pscustomobject]@{ dns = @{} } }
        Mock Read-BekciDurumu {
            [pscustomobject]@{ durduruldu = (Get-Date).AddMinutes(-5).ToString('s'); durdurmaNedeni = 'internet' }
        }
        Mock Test-AgVar { throw 'Bekleme sırasında ağa dokunulmamalı.' }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
            Assert-MockCalled Test-AgVar -Times 0 -Exactly -Scope It
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
}

Describe 'Duraklatma ve devam' {
    It 'hizmeti durdurmadan önce açılışta otomatik başlatmayı kapatır' {
        $adimlar = New-Object 'System.Collections.Generic.List[string]'
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
        Mock Set-Service { $adimlar.Add([string]$StartupType) }
        Mock Stop-Hizmet { $adimlar.Add('Stop') }
        Mock Wait-HizmetDurumu { $true }
        Invoke-Duraklat
        ($adimlar -join ',') | Should Be 'Disabled,Stop'
    }
    It 'devam ederken başlatma başarısız olursa duraklatmayı geri yükler' {
        $adimlar = New-Object 'System.Collections.Generic.List[string]'
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Disabled'; State = 'Stopped' } }
        Mock Set-Service { $adimlar.Add([string]$StartupType) }
        Mock Start-Service { $adimlar.Add('Start'); throw 'Sürücü başlatılamadı.' }
        Mock Stop-Hizmet { $adimlar.Add('Stop') }
        Mock Wait-HizmetDurumu { $true }
        { Invoke-Devam } | Should Throw 'Sürücü başlatılamadı.'
        ($adimlar -join ',') | Should Be 'Automatic,Start,Disabled,Stop'
    }
}

Describe 'Süreli duraklatma' {
    BeforeEach {
        $script:EskiDuraklatmaDosyasi = $Script:DuraklatmaDosyasi
        $Script:DuraklatmaDosyasi = Join-Path $TestDrive ('duraklatma-' + [Guid]::NewGuid().ToString('N') + '\duraklatma.json')
    }
    AfterEach { $Script:DuraklatmaDosyasi = $script:EskiDuraklatmaDosyasi }

    It 'süreli duraklatmada bitiş zamanını kaydeder' {
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
        Mock Set-Service { }
        Mock Stop-Hizmet { }
        Mock Wait-HizmetDurumu { $true }
        $once = Get-Date
        Invoke-Duraklat -Dakika 30
        $bitis = Read-DuraklatmaBitisi
        $bitis | Should Not BeNullOrEmpty
        ($bitis - $once).TotalMinutes | Should BeGreaterThan 28
        ($bitis - $once).TotalMinutes | Should BeLessThan 32
    }
    It 'süresiz duraklatma önceki süreli kaydı siler' {
        Set-DuraklatmaBitisi (Get-Date).AddMinutes(10)
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
        Mock Set-Service { }
        Mock Stop-Hizmet { }
        Mock Wait-HizmetDurumu { $true }
        Invoke-Duraklat
        Read-DuraklatmaBitisi | Should BeNullOrEmpty
        [IO.File]::Exists($Script:DuraklatmaDosyasi) | Should Be $false
    }
    It 'izin verilen aralık dışındaki süreyi hizmete dokunmadan reddeder' {
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
        Mock Set-Service { throw 'Hizmete dokunulmamalı.' }
        { Invoke-Duraklat -Dakika 3 } | Should Throw '5 ile 1440'
        { Invoke-Duraklat -Dakika 2000 } | Should Throw '5 ile 1440'
        Assert-MockCalled Set-Service -Times 0 -Exactly -Scope It
    }
    It 'bozuk veya çok uzak bitiş zamanını yok sayar (duraklatma süresiz kalır)' {
        Save-Json ([pscustomobject]@{ bitis = (Get-Date).AddDays(3).ToString('s') }) $Script:DuraklatmaDosyasi
        Read-DuraklatmaBitisi | Should BeNullOrEmpty
        Save-Json ([pscustomobject]@{ bitis = 'bozuk' }) $Script:DuraklatmaDosyasi
        Read-DuraklatmaBitisi | Should BeNullOrEmpty
        [IO.File]::WriteAllText($Script:DuraklatmaDosyasi, '{bozuk')
        Remove-Item -LiteralPath "$Script:DuraklatmaDosyasi.bak" -Force -ErrorAction SilentlyContinue
        Read-DuraklatmaBitisi | Should BeNullOrEmpty
    }
    It 'başarılı devam süreli kaydı siler' {
        Set-DuraklatmaBitisi (Get-Date).AddMinutes(10)
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Disabled'; State = 'Stopped' } }
        Mock Set-Service { }
        Mock Start-Service { }
        Mock Wait-HizmetDurumu { $true }
        Invoke-Devam
        Read-DuraklatmaBitisi | Should BeNullOrEmpty
    }
    It 'bekçi süresi dolan duraklatmayı bitirir ve değişikliği kaydeder' {
        $script:SureliDurum = [pscustomobject]@{ ardisikHata = 0 }
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Disabled'; State = 'Stopped' } }
        Mock Read-DuraklatmaBitisi { (Get-Date).AddMinutes(-1) }
        Mock Invoke-Devam { }
        Mock Read-BekciDurumu { $script:SureliDurum }
        Mock Save-Json { }
        Mock Yaz { }
        Mock Test-AgVar { throw 'Ağ denetimi çağrılmamalı.' }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
            Assert-MockCalled Invoke-Devam -Times 1 -Exactly -Scope It
            $script:SureliDurum.sonDegisiklikNotu | Should Match 'Süreli duraklatma bitti'
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
    It 'bekçi süresi dolmamış veya süresiz duraklatmaya dokunmaz' {
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Disabled'; State = 'Stopped' } }
        Mock Invoke-Devam { throw 'Devam çağrılmamalı.' }
        Mock Read-BekciDurumu { throw 'Bekçi durumu okunmamalı.' }
        $sessiz = $Script:Sessiz
        try {
            Mock Read-DuraklatmaBitisi { (Get-Date).AddMinutes(20) }
            Invoke-Bekci
            Mock Read-DuraklatmaBitisi { $null }
            Invoke-Bekci
            Assert-MockCalled Invoke-Devam -Times 0 -Exactly -Scope It
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
}

Describe 'Güvenlik sertleştirmeleri' {
    It 'ConvertTo-AlanAdi yapıştırılan adresi alan adına çevirir' {
        ConvertTo-AlanAdi 'https://www.Discord.com/channels/1?x=2#y' | Should Be 'discord.com'
        ConvertTo-AlanAdi '  http://kullanici@ornek.com.tr:8443/yol  ' | Should Be 'ornek.com.tr'
        ConvertTo-AlanAdi 'ornek.com.' | Should Be 'ornek.com'
        # Test dosyası BOM'suz; Windows PowerShell 5.1 onu Windows-1252 okur. Türkçe harf kod noktasıyla verilir.
        $c = [string][char]0x00E7
        ConvertTo-AlanAdi ($c + 'i' + $c + 'ek.com.tr') | Should Be 'xn--iek-1lab.com.tr'
        Test-AlanAdi (ConvertTo-AlanAdi ('https://' + [char]0x015E + 'EH' + [char]0x0130 + 'R.com/')) | Should Be $true
        Test-AlanAdi (ConvertTo-AlanAdi 'javascript:alert(1)') | Should Be $false
    }
    It 'bekçi yeni DNS uygulanamazsa hizmeti ölü DNS ile çalışır bırakmaz' {
        $script:DnsDurumu = [pscustomobject]@{
            ardisikHata = 0; sonYenidenBul = $null; durduruldu = $null; durdurmaNedeni = $null
            sonListe = (Get-Date).ToString('s'); sonListeDeneme = (Get-Date).ToString('s'); sonCokusKurtarma = $null
        }
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto'; State = 'Running'; ExitCode = 0 } }
        Mock Read-Ayarlar { [pscustomobject]@{ dns = [pscustomobject]@{ Ad = 'olu' }; hedefler = @('x.example') } }
        Mock Read-BekciDurumu { $script:DnsDurumu }
        Mock Test-AgVar { $true }
        Mock Test-DnsSunucusu { $false }
        Mock Find-DnsSunucusu { [pscustomobject]@{ Ad = 'yeni' } }
        Mock Update-HizmetKomutu { throw 'Yeni ayarla bağlantı denetimi başarısız.' }
        Mock Stop-Hizmet { }
        Mock Save-Json { }
        Mock Yaz { }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
            Assert-MockCalled Stop-Hizmet -Times 1 -Exactly -Scope It
            $script:DnsDurumu.durdurmaNedeni | Should Be 'dns'
            $script:DnsDurumu.durduruldu | Should Not BeNullOrEmpty
        } finally {
            $Script:Sessiz = $sessiz
        }
    }
    It 'duraklatma başka yoldan bittiyse eski süreli kaydı siler' {
        $eski = $Script:DuraklatmaDosyasi
        $Script:DuraklatmaDosyasi = Join-Path $TestDrive ('eski-' + [Guid]::NewGuid().ToString('N') + '\duraklatma.json')
        try {
            Set-DuraklatmaBitisi (Get-Date).AddMinutes(30)
            Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
            Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto'; State = 'Running' } }
            Mock Read-Ayarlar { }
            $sessiz = $Script:Sessiz
            try { Invoke-Bekci } finally { $Script:Sessiz = $sessiz }
            [IO.File]::Exists($Script:DuraklatmaDosyasi) | Should Be $false
        } finally {
            $Script:DuraklatmaDosyasi = $eski
        }
    }
    It 'Confirm-Islem yalnızca açık onayla devam eder' {
        Mock Uyari { }
        Mock Yaz { }
        Mock Read-Host { 'e' }
        Confirm-Islem 'x' | Should Be $true
        Mock Read-Host { '' }
        Confirm-Islem 'x' | Should Be $false
        Mock Read-Host { 'hayır' }
        Confirm-Islem 'x' | Should Be $false
    }
    It 'kilit dosyası izinleri yalnızca SYSTEM ve Administrators içerir' -Skip:($PSVersionTable.PSEdition -ne 'Desktop') {
        $g = New-KilitGuvenligi
        $g.AreAccessRulesProtected | Should Be $true
        $sidler = @($g.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) |
            ForEach-Object { $_.IdentityReference.Value } | Sort-Object)
        ($sidler -join ',') | Should Be 'S-1-5-18,S-1-5-32-544'
    }
    It 'yeni kilit dosyası korumalı izinlerle oluşturulur' -Skip:($PSVersionTable.PSEdition -ne 'Desktop') {
        $yol = Join-Path $TestDrive ('kilit-' + [Guid]::NewGuid().ToString('N') + '.lock')
        $akis = Open-KilitDosyasi $yol
        try {
            $acl = [IO.File]::GetAccessControl($yol)
            $acl.AreAccessRulesProtected | Should Be $true
            $kullanicilar = @($acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) |
                Where-Object { $_.IdentityReference.Value -eq 'S-1-5-32-545' })
            $kullanicilar.Count | Should Be 0
        } finally {
            $akis.Dispose()
        }
    }
}

Describe 'Assert-ListeDegisikligi' {
    BeforeAll {
        $script:EskiListe = (1..40 | ForEach-Object { "alan$_.example" }) -join "`n"
    }
    It 'olağan değişikliğe izin verir' {
        $yeni = @(1..38 | ForEach-Object { "alan$_.example" }) + @('yeni1.example', 'yeni2.example')
        { Assert-ListeDegisikligi $script:EskiListe $yeni } | Should Not Throw
    }
    It 'alanların yarısından fazlasını silen güncellemeyi reddeder' {
        $yeni = @(1..15 | ForEach-Object { "alan$_.example" })
        { Assert-ListeDegisikligi $script:EskiListe $yeni } | Should Throw 'olağandışı'
    }
    It 'listeyi üç katından fazla büyüten güncellemeyi reddeder' {
        $yeni = @(1..121 | ForEach-Object { "alan$_.example" })
        { Assert-ListeDegisikligi $script:EskiListe $yeni } | Should Throw 'olağandışı'
    }
    It 'küçük veya boş eski listede sınır uygulamaz (ilk kurulum)' {
        { Assert-ListeDegisikligi '' @('a.example', 'b.example', 'c.example') } | Should Not Throw
        { Assert-ListeDegisikligi "x.example`ny.example" @(1..100 | ForEach-Object { "z$_.example" }) } | Should Not Throw
    }
    It 'depodaki mevcut liste (16 alan) korumanın kapsamına girer' {
        $eski = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\listeler\turkiye.txt') -Raw -Encoding UTF8
        { Assert-ListeDegisikligi $eski @('tek.example') } | Should Throw 'olağandışı'
    }
    It 'yorum ve kategori başlıklarını alan adı saymaz' {
        $eski = "# [sohbet]`n" + $script:EskiListe + "`n# yorum"
        $yeni = @(1..40 | ForEach-Object { "alan$_.example" })
        { Assert-ListeDegisikligi $eski $yeni } | Should Not Throw
    }
}

Describe 'Invoke-Kur' {
    It 'paket hazırlanamazsa mevcut hizmeti kaldırmaz' {
        Mock Get-Hizmet { }
        Mock Get-YabanciGdpiSurecleri { }
        Mock Read-Ayarlar { [pscustomobject]@{ profil = 'modern-9' } }
        Mock Get-Ikililer { throw 'Paket doğrulanamadı.' }
        Mock Remove-Hizmet { throw 'Mevcut hizmete dokunulmamalı.' }
        { Invoke-Kur } | Should Throw 'Paket doğrulanamadı.'
        Assert-MockCalled Remove-Hizmet -Times 0 -Exactly -Scope It
    }
    It 'eski GoodbyeDPI hizmeti varsa kaldir -Eski seçeneğini gösterir' {
        Mock Get-Hizmet { if ($Ad -eq 'GoodbyeDPI') { [pscustomobject]@{ Status = 'Stopped' } } }
        Mock Get-YabanciGdpiSurecleri { }
        Mock Read-Ayarlar { throw 'Ayar okunmamalı.' }
        { Invoke-Kur } | Should Throw 'kaldir -Eski'
        Assert-MockCalled Read-Ayarlar -Times 0 -Exactly -Scope It
    }
    It '<Asama> başarısızsa önceki dosyaları ve hizmet komutunu geri yükler' -TestCases @(
        @{ Asama = 'internet denetimi' },
        @{ Asama = 'bekçi kaydı' },
        @{ Asama = 'kısayol kaydı' }
    ) {
        param($Asama)
        $eskiKurulum = $Script:KurulumDizini
        $eskiKaynak = $Script:KaynakDizini
        $eskiPaket = $Script:Paket
        $Script:KurulumDizini = Join-Path $TestDrive 'kurulu-surum'
        $Script:KaynakDizini = $Script:KurulumDizini
        $Script:Paket = @{ Dosyalar = @{ x86_64 = @{ 'goodbyedpi.exe' = 'test' } } }
        try {
            $gelen = Join-Path $TestDrive 'yeni-surum'
            $eskiExe = Join-Path $Script:KurulumDizini 'bin\goodbyedpi.exe'
            $liste = Join-Path $Script:KurulumDizini 'liste.txt'
            New-Item -ItemType Directory -Force -Path (Split-Path $eskiExe), $gelen | Out-Null
            Set-Content $eskiExe 'eski ikili'
            Set-Content (Join-Path $gelen 'goodbyedpi.exe') 'yeni ikili'
            Set-Content $liste 'eski.example'
            Mock Get-Hizmet { } -ParameterFilter { $Ad -eq 'GoodbyeDPI' }
            Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } } -ParameterFilter { $Ad -ne 'GoodbyeDPI' }
            Mock Get-YabanciGdpiSurecleri { }
            Mock Read-Ayarlar { [pscustomobject]@{ arg = '-9'; hedefler = @('yeni.example') } }
            Mock Get-Ikililer { $gelen }
            Mock Get-Mimari { 'x86_64' }
            Mock Test-IkiliHashleri { $true }
            Mock Get-CimInstance { [pscustomobject]@{ State = 'Running'; PathName = 'eski-hizmet-komutu' } }
            Mock Set-HizmetYolu { }
            Mock Stop-Hizmet { }
            Mock Start-Service { }
            Mock Wait-HizmetDurumu { $true }
            Mock Start-Sleep { }
            Mock Test-Internet { $Asama -ne 'internet denetimi' }
            Mock Get-KurulumKayitYedegi { @{ GorevXml = '<onceki/>' } }
            Mock Install-BekciGorevi { if ($Asama -eq 'bekçi kaydı') { throw 'bekçi kaydı başarısız' } }
            Mock Install-Kisayollar { throw 'kısayol kaydı başarısız' }
            Mock Restore-KurulumKayitlari { }
            Mock Save-Ayarlar { throw 'Başarısız deneme kaydedilmemeli.' }

            { Invoke-Kur } | Should Throw "$Asama başarısız"
            Get-Content $eskiExe | Should Be 'eski ikili'
            Get-Content $liste | Should Be 'eski.example'
            Assert-MockCalled Set-HizmetYolu -Times 1 -Exactly -Scope It -ParameterFilter { $Yol -eq 'eski-hizmet-komutu' }
            Assert-MockCalled Start-Service -Times 2 -Exactly -Scope It
            Assert-MockCalled Save-Ayarlar -Times 0 -Exactly -Scope It
            switch ($Asama) {
                'internet denetimi' { Assert-MockCalled Restore-KurulumKayitlari -Times 0 -Exactly -Scope It }
                'bekçi kaydı' {
                    Assert-MockCalled Restore-KurulumKayitlari -Times 1 -Exactly -Scope It -ParameterFilter {
                        $Yedek.GorevXml -eq '<onceki/>' -and -not $KisayolaDokunuldu
                    }
                }
                'kısayol kaydı' {
                    Assert-MockCalled Restore-KurulumKayitlari -Times 1 -Exactly -Scope It -ParameterFilter {
                        $Yedek.GorevXml -eq '<onceki/>' -and $KisayolaDokunuldu
                    }
                }
            }
        } finally {
            $Script:KurulumDizini = $eskiKurulum
            $Script:KaynakDizini = $eskiKaynak
            $Script:Paket = $eskiPaket
        }
    }
}

Describe 'Restore-KurulumKayitlari' {
    It 'ek kısayolları kurulumdan önceki hâline döndürür' {
        $eskiKisayol = $Script:Kisayol
        $eskiAnahtar = $Script:KaldirmaAnahtari
        $Script:Kisayol = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\GoodbyeDPI-TR.lnk')
        $Script:KaldirmaAnahtari = Join-Path $TestDrive 'olmayan-kayit'
        try {
            New-Item -ItemType Directory -Path (Split-Path $Script:Kisayol) -Force | Out-Null
            $ek = @(Get-EkKisayolYollari)
            $ek.Count | Should Be 3
            # Kurulumdan önce: yalnızca ilk ek kısayol vardı. Kurulum hepsini yazdı.
            $yedek = @{ GorevXml = $null; Kisayol = $null; AnahtarVardi = $false; EkKisayollar = @{} }
            $yedek.EkKisayollar[$ek[0]] = [byte[]]@(4, 5)
            $yedek.EkKisayollar[$ek[1]] = $null
            $yedek.EkKisayollar[$ek[2]] = $null
            foreach ($y in $ek) { [IO.File]::WriteAllBytes($y, [byte[]]@(7)) }
            [IO.File]::WriteAllBytes($Script:Kisayol, [byte[]]@(7))
            Mock Get-BekciGorevi { }
            Restore-KurulumKayitlari $yedek $true
            ([IO.File]::ReadAllBytes($ek[0]) -join ',') | Should Be '4,5'
            [IO.File]::Exists($ek[1]) | Should Be $false
            [IO.File]::Exists($ek[2]) | Should Be $false
            [IO.File]::Exists($Script:Kisayol) | Should Be $false
        } finally {
            $Script:Kisayol = $eskiKisayol
            $Script:KaldirmaAnahtari = $eskiAnahtar
        }
    }

    It 'ek kısayol argümanları yalnızca bilinen komutları çalıştırır' {
        foreach ($e in $Script:EkKisayollar) {
            ($e.Arguman -split ' ')[0] | Should BeIn @('duraklat', 'devam', 'durum')
            $e.Ad | Should Match '^GoodbyeDPI-TR - '
        }
    }

    It 'bekçi kaydı geri yüklenemezse bile kısayolu geri yükler' {
        $eskiKisayol = $Script:Kisayol
        $eskiAnahtar = $Script:KaldirmaAnahtari
        $Script:Kisayol = Join-Path $TestDrive 'GoodbyeDPI-TR.lnk'
        $Script:KaldirmaAnahtari = Join-Path $TestDrive 'olmayan-kayit'
        try {
            [IO.File]::WriteAllBytes($Script:Kisayol, [byte[]]@(9, 8))
            Mock Register-ScheduledTask { throw 'Görev Zamanlayıcı kullanılamıyor.' }
            $yedek = @{ GorevXml = '<Task/>'; Kisayol = [byte[]]@(1, 2, 3); AnahtarVardi = $false }
            { Restore-KurulumKayitlari $yedek $true } | Should Throw 'Görev Zamanlayıcı kullanılamıyor.'
            ([IO.File]::ReadAllBytes($Script:Kisayol) -join ',') | Should Be '1,2,3'
            Assert-MockCalled Register-ScheduledTask -Times 1 -Exactly -Scope It -ParameterFilter {
                $Xml -eq '<Task/>' -and $TaskPath -eq '\' -and $TaskName -eq $Script:GorevAdi
            }
        } finally {
            $Script:Kisayol = $eskiKisayol
            $Script:KaldirmaAnahtari = $eskiAnahtar
        }
    }
}

Describe 'Update-Liste' {
    It 'birleşik liste uygulanamazsa merkezi listeyi geri yükler' {
        $eskiKurulum = $Script:KurulumDizini
        $Script:KurulumDizini = Join-Path $TestDrive 'yazma-hatasi'
        try {
            $listeler = Join-Path $Script:KurulumDizini 'listeler'
            $birlesik = Join-Path $Script:KurulumDizini 'liste.txt'
            New-Item -ItemType Directory -Path $listeler, $birlesik | Out-Null
            $merkezi = Join-Path $listeler 'turkiye.txt'
            Set-Content $merkezi 'eski.example'
            Mock Invoke-WebRequest { @{ Content = "yeni.example`niki.example`nuc.example" } }
            Mock Read-Ayarlar { }
            Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
            { Update-Liste } | Should Throw 'Liste dosyası yerine klasör var'
            (Get-Content $merkezi) | Should Be 'eski.example'
            (Test-Path -LiteralPath $birlesik -PathType Container) | Should Be $true
            @(Get-ChildItem $Script:KurulumDizini -Recurse | Where-Object { $_.Extension -in '.bak', '.tmp' }).Count | Should Be 0
        } finally {
            $Script:KurulumDizini = $eskiKurulum
        }
    }

    It '<Senaryo> senaryosunda liste ve hizmet durumunu tutarlı bırakır' -TestCases @(
        @{ Senaryo = 'kapalı hizmet'; Durum = 'Stopped'; IlkBaslatmaHatasi = $false },
        @{ Senaryo = 'çalışan hizmet'; Durum = 'Running'; IlkBaslatmaHatasi = $false },
        @{ Senaryo = 'başlatma hatası'; Durum = 'Running'; IlkBaslatmaHatasi = $true }
    ) {
        param($Senaryo, $Durum, $IlkBaslatmaHatasi)
        $eskiKurulum = $Script:KurulumDizini
        $oncekiTls = [Net.ServicePointManager]::SecurityProtocol
        $Script:KurulumDizini = Join-Path $TestDrive $Senaryo
        try {
            $listeler = Join-Path $Script:KurulumDizini 'listeler'
            New-Item -ItemType Directory -Path $listeler | Out-Null
            $merkezi = Join-Path $listeler 'turkiye.txt'
            $ozel = Join-Path $listeler 'kullanici.txt'
            $birlesik = Join-Path $Script:KurulumDizini 'liste.txt'
            Set-Content $merkezi 'eski.example'
            Set-Content $ozel 'benim.example'
            Set-Content $birlesik @('benim.example', 'eski.example')

            $baslatmalardaListe = New-Object 'System.Collections.Generic.List[string]'
            $durumKaydi = @{ Status = $Durum }
            Mock Invoke-WebRequest { @{ Content = "yeni.example`niki.example`nuc.example" } }
            Mock Read-Ayarlar { [pscustomobject]@{ hedefler = @('ek.example') } }
            Mock Get-Hizmet { $durumKaydi }
            Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto' } }
            Mock Stop-Hizmet { $durumKaydi.Status = 'Stopped' }
            Mock Wait-HizmetDurumu { $durumKaydi.Status -eq $Durum }
            Mock Start-Service {
                $baslatmalardaListe.Add(((Get-Content $birlesik) -join ','))
                if ($IlkBaslatmaHatasi -and $baslatmalardaListe.Count -eq 1) { throw 'Başlatma hatası.' }
                $durumKaydi.Status = 'Running'
            }

            if ($IlkBaslatmaHatasi) {
                { Update-Liste } | Should Throw 'Başlatma hatası.'
                (Get-Content $merkezi) | Should Be 'eski.example'
                ((Get-Content $birlesik) -join ',') | Should Be 'benim.example,eski.example'
                $baslatmalardaListe.Count | Should Be 2
                $baslatmalardaListe[0] | Should Be 'benim.example,yeni.example,iki.example,uc.example,ek.example'
                $baslatmalardaListe[1] | Should Be 'benim.example,eski.example'
            } else {
                Update-Liste | Should Be $true
                ((Get-Content $merkezi) -join ',') | Should Be 'yeni.example,iki.example,uc.example'
                ((Get-Content $birlesik) -join ',') | Should Be 'benim.example,yeni.example,iki.example,uc.example,ek.example'
                $beklenen = if ($Durum -eq 'Running') { 1 } else { 0 }
                $baslatmalardaListe.Count | Should Be $beklenen
            }
            $durumKaydi.Status | Should Be $Durum
            (Get-Content $ozel) | Should Be 'benim.example'
            @(Get-ChildItem $Script:KurulumDizini -Recurse | Where-Object { $_.Extension -in '.bak', '.tmp' }).Count | Should Be 0
        } finally {
            $Script:KurulumDizini = $eskiKurulum
            [Net.ServicePointManager]::SecurityProtocol = $oncekiTls
        }
    }
}

Describe 'Invoke-KilitliIslem' {
    It 'çakışan komutu reddeder, bekçiyi atlar ve hata sonrasında kilidi bırakır' {
        $eskiDizin = $Script:KurulumDizini
        $Script:KurulumDizini = Join-Path $TestDrive 'kurulum'
        try {
            {
                Invoke-KilitliIslem {
                    { Invoke-KilitliIslem { throw 'İkinci işlem çalıştı.' } } |
                        Should Throw 'Başka bir GoodbyeDPI-TR işlemi'
                    Invoke-KilitliIslem { throw 'Bekçi çalıştı.' } -Bekci
                    throw 'İlk işlem başarısız.'
                }
            } | Should Throw 'İlk işlem başarısız.'
            Invoke-KilitliIslem { 'Kilit bırakıldı.' } | Should Be 'Kilit bırakıldı.'
            Test-Path -LiteralPath ($Script:KurulumDizini + '.lock') | Should Be $false
            New-Item -ItemType Directory -Path $Script:KurulumDizini | Out-Null
            Invoke-KilitliIslem { } | Out-Null
            Test-Path -LiteralPath ($Script:KurulumDizini + '.lock') | Should Be $true
        } finally {
            $Script:KurulumDizini = $eskiDizin
        }
    }
}

Describe 'Yabancı GoodbyeDPI işlemlerinin korunması' {
    It 'ölçümde çalışan eski hizmeti kendiliğinden durdurmaz' {
        Mock Get-Hizmet {
            if ($Ad -eq 'GoodbyeDPI') { return [pscustomobject]@{ Status = 'Running' } }
            return $null
        }
        Mock Get-YabanciGdpiSurecleri { @() }
        Mock Stop-Hizmet { }
        { Invoke-Bul -Hedefler @('discord.com') } | Should Throw
        Assert-MockCalled Stop-Hizmet -Times 0
    }

    It 'ölçümde başka goodbyedpi.exe süreçlerine dokunmaz' {
        Mock Get-Hizmet { return $null }
        Mock Get-YabanciGdpiSurecleri { return @([pscustomobject]@{ Id = 4242 }) }
        Mock Stop-Process { }
        { Invoke-Bul -Hedefler @('discord.com') } | Should Throw
        Assert-MockCalled Stop-Process -Times 0
    }

    It 'kurulumda eski hizmeti izinsiz kaldırmaz' {
        Mock Read-Ayarlar { return [pscustomobject]@{ profil = 'modern-9'; arg = '-9' } }
        Mock Get-Hizmet {
            if ($Ad -eq 'GoodbyeDPI') { return [pscustomobject]@{ Status = 'Stopped' } }
            return $null
        }
        Mock Remove-Hizmet { }
        { Invoke-Kur } | Should Throw
        Assert-MockCalled Remove-Hizmet -Times 0
    }
}


Describe 'Gizlilik korumalı rapor' {
    It 'yalnız yerel bilgileri toplar, özel ağ adresleri ve hedefleri sızdırmaz' {
        $once = $Script:KurulumDizini
        try {
            $Script:KurulumDizini = $TestDrive
            Set-Content (Join-Path $TestDrive 'liste.txt') -Value @('discord.com', 'roblox.com') -Encoding ASCII
            Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
            Mock Get-ScheduledTask { [pscustomobject]@{ State = 'Ready' } }
            Mock Get-Mimari { 'x86_64' }
            Mock Read-Ayarlar {
                [pscustomobject]@{
                    profil = 'modern-9'
                    genel = $false
                    dns = [pscustomobject]@{ Ad = 'Quad9'; V4 = '9.9.9.10' }
                    hedefler = @('secret.example.com')
                    iss = 'Private ISP account'
                }
            }
            Mock Test-Https { throw 'Ağ isteği yapılmamalı' }
            Mock Start-Service { throw 'Servis değiştirilmemeli' }
            $r = Get-TaniRapor
            $json = $r | ConvertTo-Json -Depth 4
            $r.serviceStatus | Should Be 'Running'
            $r.watchdogStatus | Should Be 'Ready'
            $r.activeDomainCount | Should Be 2
            $r.selectedProfile | Should Be 'modern-9'
            $r.configurationReadable | Should Be $true
            $json | Should Not Match '9\.9\.9\.10|secret\.example\.com|Private ISP|discord\.com|roblox\.com'
            Assert-MockCalled Test-Https -Times 0
            Assert-MockCalled Start-Service -Times 0
        } finally { $Script:KurulumDizini = $once }
    }
    It '-IssDahil yalnızca İSS adı ve ASN ekler, diğer özel bilgileri eklemez' {
        Mock Get-Hizmet { $null }
        Mock Get-ScheduledTask { $null }
        Mock Get-Mimari { 'x86_64' }
        Mock Read-Ayarlar {
            [pscustomobject]@{ profil = 'modern-5'; genel = $false; hedefler = @('secret.example.com'); iss = 'Turk Telekom'; asn = '9121'
                dns = [pscustomobject]@{ Ad = 'Quad9'; V4 = '9.9.9.10' } }
        }
        $r = Get-TaniRapor -IssDahil
        $r.ispName | Should Be 'Turk Telekom'
        $r.ispAsn | Should Be '9121'
        ($r | ConvertTo-Json) | Should Not Match '9\.9\.9\.10|secret\.example\.com'
        (Get-TaniRapor).PSObject.Properties.Name -contains 'ispName' | Should Be $false
    }
    It 'bozuk ayarlarda da yalnız hata durumu raporlar' {
        Mock Read-Ayarlar { throw 'C:\Users\secret-user\broken.json' }
        Mock Get-Hizmet { return $null }
        Mock Get-ScheduledTask { return $null }
        Mock Get-Mimari { 'x86_64' }
        $r = Get-TaniRapor
        $r.configurationReadable | Should Be $false
        $r.configurationPresent | Should Be $false
        ($r | ConvertTo-Json) | Should Not Match 'secret-user|broken\.json'
    }
}

Describe 'Güvenli alan adı listesi güncellemesi' {
    BeforeEach {
        $Script:EskiKurulum = $Script:KurulumDizini
        $Script:EskiVeri = $Script:VeriDizini
        $Script:KurulumDizini = Join-Path $TestDrive 'installed'
        $Script:VeriDizini = Join-Path $TestDrive 'data'
        $Script:KaynakListe = Join-Path $Script:KurulumDizini 'listeler\turkiye.txt'
        $Script:EtkinListe = Join-Path $Script:KurulumDizini 'liste.txt'
        New-Item -ItemType Directory -Force -Path (Split-Path $Script:KaynakListe) | Out-Null
        Set-Content -Path $Script:KaynakListe -Value @('discord.com', 'roblox.com', 'old.example') -Encoding UTF8
        Set-Content -Path $Script:EtkinListe -Value @('discord.com', 'roblox.com', 'old.example') -Encoding ASCII
        Mock Read-Ayarlar { $null }
        Mock Invoke-WebRequest {
            [pscustomobject]@{ Content = [string]::Join([Environment]::NewLine, @('discord.com', 'roblox.com', 'new.example')) }
        }
    }
    AfterEach {
        $Script:KurulumDizini = $Script:EskiKurulum
        $Script:VeriDizini = $Script:EskiVeri
    }
    It 'geçersiz uzak listeyi mevcut dosyalara dokunmadan reddeder' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = 'evil --set-ttl 1' } }
        Mock Stop-Hizmet { throw 'Hizmete dokunulmamalı' }
        { Update-Liste } | Should Throw
        (Get-Content $Script:KaynakListe -Raw -Encoding UTF8) | Should Match 'old.example'
        (Get-Content $Script:EtkinListe -Raw -Encoding ASCII) | Should Match 'old.example'
        Assert-MockCalled Stop-Hizmet -Times 0
    }
    It 'servis başlatılamazsa iki listeyi de geri yükler ve geçici dosyaları temizler' {
        $script:UpdateListHizmet = @{ Status = 'Running' }
        Mock Get-Hizmet { $script:UpdateListHizmet }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto' } }
        Mock Stop-Hizmet { $script:UpdateListHizmet.Status = 'Stopped' }
        Mock Wait-HizmetDurumu { $true }
        $script:UpdateListStarts = 0
        Mock Start-Service {
            $script:UpdateListStarts++
            if ($script:UpdateListStarts -eq 1) { throw 'Simulated startup failure' }
            $script:UpdateListHizmet.Status = 'Running'
        }
        { Update-Liste } | Should Throw
        (Get-Content $Script:KaynakListe -Raw -Encoding UTF8) | Should Match 'old.example'
        (Get-Content $Script:EtkinListe -Raw -Encoding ASCII) | Should Match 'old.example'
        (Get-Content $Script:EtkinListe -Raw -Encoding ASCII) | Should Not Match 'new.example'
        @(Get-ChildItem $Script:VeriDizini -File -ErrorAction SilentlyContinue).Count | Should Be 0
        Assert-MockCalled Start-Service -Times 2 -Scope It
    }
    It 'servis çalışmıyorken doğrulanmış listeleri günceller, servis başlatmaz' {
        Mock Get-Hizmet { $null }
        Mock Start-Service { throw 'Servis başlatılmamalı' }
        (Update-Liste) | Should Be $true
        (Get-Content $Script:KaynakListe -Raw -Encoding UTF8) | Should Match 'new.example'
        (Get-Content $Script:EtkinListe -Raw -Encoding ASCII) | Should Match 'new.example'
        Assert-MockCalled Start-Service -Times 0 -Scope It
    }
}

Describe 'Hız ölçümü' {
    $tam = '200|0.012000|0.036000|0.097000|0.215000|0.300000|1500000.000|450000'

    It 'curl çıktısını aşamalara ayırır' {
        $o = Get-HizOlcumuSonucu 'ornek.com' $tam 0
        $o.Erisim | Should Be $true
        $o.DnsMs | Should Be 12
        $o.TcpMs | Should Be 24
        $o.TlsMs | Should Be 61
        $o.SunucuMs | Should Be 118
        $o.IlkBaytMs | Should Be 215
        $o.ToplamMs | Should Be 300
        $o.VerimBps | Should Be 1500000
        $o.Bayt | Should Be 450000
    }
    It 'IP hedefinde DNS ve TLS yoksa bunları uydurmaz' {
        $o = Get-HizOlcumuSonucu '192.0.2.1' '200|0.000000|0.020000|0.000000|0.050000|0.060000|1000.000|100' 0
        $o.Erisim | Should Be $true
        $o.DnsMs | Should Be 0
        $o.TcpMs | Should Be 20
        $o.TlsMs | Should BeNullOrEmpty
        $o.SunucuMs | Should Be 30
    }
    It 'başarısız istekte süre üretmez ve nedeni korur' {
        $o = Get-HizOlcumuSonucu 'ornek.com' '000|0.000000|0.000000|0.000000|0.000000|10.000000|0.000|0' 28
        $o.Erisim | Should Be $false
        $o.Durum | Should Be 'zaman-asimi'
        $o.IlkBaytMs | Should BeNullOrEmpty
        $o.VerimBps | Should BeNullOrEmpty
    }
    It 'bozuk, eksik veya tutarsız çıktıdan süre çıkarmaz' {
        (Get-HizOlcumuSonucu 'ornek.com' 'anlamsiz' 0).Erisim | Should Be $false
        $eksik = Get-HizOlcumuSonucu 'ornek.com' '200|0.012000|0.036000' 0
        $eksik.Erisim | Should Be $true
        $eksik.IlkBaytMs | Should BeNullOrEmpty
        $sayiDegil = Get-HizOlcumuSonucu 'ornek.com' '200|abc|0.036000|0.097000|0.215000|0.3|1|1' 0
        $sayiDegil.IlkBaytMs | Should BeNullOrEmpty
        # İmkânsız sıralar: ilk bayt bağlantıdan önce; toplam ilk bayttan önce; TLS bağlantıdan önce.
        foreach ($imkansiz in '200|0.010000|0.300000|0.310000|0.200000|0.5|1|1',
            '200|0.010000|0.030000|0.090000|0.400000|0.3|1|1',
            '200|0.010000|0.090000|0.050000|0.400000|0.5|1|1') {
            (Get-HizOlcumuSonucu 'ornek.com' $imkansiz 0).IlkBaytMs | Should BeNullOrEmpty
        }
    }
    It 'çözümleyici bağlantıdan sonra yanıt verirse yalnızca TCP aşamasını boş bırakır (gerçek roblox örneği)' {
        $o = Get-HizOlcumuSonucu 'www.roblox.com' '200|0.141091|0.087419|0.146879|0.323995|0.409426|155432|63637' 0
        $o.DnsMs | Should Be 141.1
        $o.TcpMs | Should BeNullOrEmpty
        $o.TlsMs | Should Be 59.5
        $o.SunucuMs | Should Be 177.1
        $o.IlkBaytMs | Should Be 324
        $o.ToplamMs | Should Be 409.4
    }
    It 'hedef açılıp süre çıkarılamadıysa bunu özet satırında belirtir' {
        $o = Get-HizOlcumuSonucu 'a.example' '200|0.010000|0.300000|0.310000|0.200000|0.5|1|1' 0
        (Format-HizOzeti (Get-HizOzeti 'a.example' @($o))) | Should Match 'süre okunamadı'
    }
    It 'geçersiz süre metinlerini reddeder, geçerlileri kültürden bağımsız çözer' {
        foreach ($m in '-1', 'NaN', 'Infinity', 'abc', '', '0,5') {
            ConvertTo-Milisaniye $m | Should BeNullOrEmpty
        }
        ConvertTo-Milisaniye '0.0125' | Should Be 12.5
        ConvertTo-Milisaniye '0' | Should Be 0
    }
    It 'ortanca ve p90 değerlerini doğru hesaplar' {
        $a = Get-Istatistik @(5, 1, 3, 2, 4)
        $a.Ortanca | Should Be 3
        $a.P90 | Should Be 5
        $a.Say | Should Be 5
        $b = Get-Istatistik @(1, 2, 3, 4)
        $b.Ortanca | Should Be 2.5
        $b.P90 | Should Be 4
        (Get-Istatistik @(1..10)).P90 | Should Be 9
        (Get-Istatistik @(7)).Ortanca | Should Be 7
        (Get-Istatistik @(7)).P90 | Should Be 7
        Get-Istatistik @() | Should BeNullOrEmpty
    }
    It 'hedefi yalnızca alan adı veya IP olarak kabul eder' {
        Get-TestSunucusu 'discord.com' | Should Be 'discord.com'
        Get-TestSunucusu '192.0.2.1' | Should Be '192.0.2.1'
        Get-TestSunucusu '2001:db8::1' | Should Be '[2001:db8::1]'
        foreach ($k in 'example.com/yol', 'example.com --insecure', 'https://example.com', '') {
            { Get-TestSunucusu $k } | Should Throw 'geçerli bir alan adı'
        }
    }
    It 'kötü hedefte curl çalıştırmaz' {
        Mock Get-Curl { throw 'curl çalışmamalı.' }
        { Invoke-HizOlcumu 'example.com/yonlendir' } | Should Throw 'geçerli bir alan adı'
        Assert-MockCalled Get-Curl -Times 0 -Exactly -Scope It
    }
    It 'denemeleri özetler ve başarısızlıkları nedeniyle sayar' {
        $olcumler = @(
            (Get-HizOlcumuSonucu 'ornek.com' '200|0.010000|0.030000|0.090000|0.200000|0.3|1|1' 0),
            (Get-HizOlcumuSonucu 'ornek.com' '200|0.020000|0.050000|0.110000|0.240000|0.3|1|1' 0),
            (Get-HizOlcumuSonucu 'ornek.com' '200|0.030000|0.060000|0.120000|0.280000|0.3|1|1' 0),
            (Get-HizOlcumuSonucu 'ornek.com' '000|0|0|0|0|10|0|0' 28)
        )
        $o = Get-HizOzeti 'ornek.com' $olcumler
        $o.Deneme | Should Be 4
        $o.Basarili | Should Be 3
        $o.Hatalar.Count | Should Be 1
        $o.Hatalar[0].Durum | Should Be 'zaman-asimi'
        $o.IlkBayt.Ortanca | Should Be 240
        $o.Dns.Ortanca | Should Be 20
    }
    It 'verimi yalnızca yeterince büyük örnekte gösterir' {
        $kucuk = Get-HizOzeti 'ornek.com' @(Get-HizOlcumuSonucu 'ornek.com' '200|0.01|0.03|0.09|0.2|0.3|9000.0|2000' 0)
        $buyuk = Get-HizOzeti 'ornek.com' @(Get-HizOlcumuSonucu 'ornek.com' '200|0.01|0.03|0.09|0.2|0.3|2000000.0|500000' 0)
        (Format-HizOzeti $kucuk) | Should Not Match 'MB/s'
        (Format-HizOzeti $buyuk) | Should Match 'MB/s'
        (Format-HizOzeti $buyuk) | Should Match '1/1 başarılı'
    }
    It 'her hedefi tekrar sayısı kadar ölçer, kontrol sitelerini ekler, yinelenenleri atlar' {
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
        Mock Hata { }
        Mock Start-Sleep { }
        Mock Invoke-HizOlcumu {
            Get-HizOlcumuSonucu $Alan '200|0.010000|0.030000|0.090000|0.200000|0.3|1|1' 0
        }
        $sonuc = @(Invoke-Hiz -Hedefler @('a.example', 'www.google.com') -Tekrar 3)
        $sonuc.Count | Should Be 3
        Assert-MockCalled Invoke-HizOlcumu -Times 9 -Exactly -Scope It
        Assert-MockCalled Basari -Times 3 -Exactly -Scope It
        Assert-MockCalled Hata -Times 0 -Exactly -Scope It
    }
    It 'tamamen başarısız hedefi hata, kısmen başarısızı uyarı olarak gösterir' {
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
        Mock Hata { }
        Mock Start-Sleep { }
        $script:HizCagri = @{}
        Mock Invoke-HizOlcumu {
            $script:HizCagri[$Alan] = 1 + [int]$script:HizCagri[$Alan]
            if ($Alan -eq 'olu.example') { return Get-HizOlcumuSonucu $Alan '000|0|0|0|0|5|0|0' 6 }
            if ($Alan -eq 'yari.example' -and $script:HizCagri[$Alan] -eq 1) { return Get-HizOlcumuSonucu $Alan '000|0|0|0|0|5|0|0' 28 }
            Get-HizOlcumuSonucu $Alan '200|0.010000|0.030000|0.090000|0.200000|0.3|1|1' 0
        }
        Invoke-Hiz -Hedefler @('olu.example', 'yari.example') -Tekrar 2 | Out-Null
        Assert-MockCalled Hata -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match '^olu.example: 0/2' }
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match '^yari.example: 1/2' }
    }
}

Describe 'Ölçüm geçmişi' {
    BeforeEach {
        $Script:EskiOlcumDosyasi = $Script:OlcumDosyasi
        # Pester 3.4 TestDrive'ı It'ler arasında temizlemez; her test kendi klasörünü kullanır.
        $Script:OlcumDosyasi = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\olcumler.json')
    }
    AfterEach {
        $Script:OlcumDosyasi = $Script:EskiOlcumDosyasi
    }

    function Yeni-Hedef($Alan, $IlkBayt, $Basarili = 3, $Deneme = 3) {
        [pscustomobject]@{ Alan = $Alan; Deneme = $Deneme; Basarili = $Basarili; DnsMs = 10; TcpMs = 20; TlsMs = 30
            SunucuMs = 40; IlkBaytMs = $IlkBayt; IlkBaytP90Ms = $IlkBayt; VerimBps = $null }
    }
    function Yeni-Kayit($Zaman, $Hedefler, $Hizmet = 'Running', $Profil = 'modern-9') {
        [pscustomobject]@{ Zaman = $Zaman; Tekrar = 3; Hizmet = $Hizmet; Profil = $Profil; Hedefler = @($Hedefler) }
    }

    It 'özetten yalnızca sayısal alanlı kayıt üretir ve bağlamı ekler' {
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Running' } }
        Mock Read-Ayarlar { [pscustomobject]@{ profil = 'modern-9' } }
        $olcum = Get-HizOlcumuSonucu 'a.example' '200|0.010000|0.030000|0.090000|0.200000|0.3|2000000.0|500000' 0
        $kayit = ConvertTo-OlcumKaydi @(Get-HizOzeti 'a.example' @($olcum)) 3
        $kayit.Hizmet | Should Be 'Running'
        $kayit.Profil | Should Be 'modern-9'
        $kayit.Tekrar | Should Be 3
        $kayit.Hedefler.Count | Should Be 1
        $kayit.Hedefler[0].Alan | Should Be 'a.example'
        $kayit.Hedefler[0].IlkBaytMs | Should Be 200
        $kayit.Hedefler[0].VerimBps | Should Be 2000000
        $null -ne (ConvertTo-BekciZamani $kayit.Zaman) | Should Be $true
    }
    It 'hizmet veya ayar okunamazsa bağlamı bilinmiyor olarak kaydeder' {
        Mock Get-GdpiHizmetBilgisi { throw 'Erişim reddedildi.' }
        Mock Read-Ayarlar { throw 'Okunamadı.' }
        $kayit = ConvertTo-OlcumKaydi @() 5
        $kayit.Hizmet | Should Be 'Unknown'
        $kayit.Profil | Should BeNullOrEmpty
    }
    It 'kaydı diske yazıp aynen okur (tek hedefli kayıt dizi olarak kalır)' {
        Add-OlcumKaydi (Yeni-Kayit '2026-11-01T10:00:00.0000000Z' (Yeni-Hedef 'a.example' 100))
        $g = @(Read-OlcumGecmisi)
        $g.Count | Should Be 1
        @($g[0].Hedefler).Count | Should Be 1
        $g[0].Hedefler[0].IlkBaytMs | Should Be 100
        $g[0].Hizmet | Should Be 'Running'
    }
    It 'dosya yokken boş döner' {
        @(Read-OlcumGecmisi).Count | Should Be 0
    }
    It 'en fazla sınır kadar kayıt tutar ve en eskileri atar' {
        $Script:OlcumEnFazlaKayit = 3
        try {
            1..5 | ForEach-Object {
                Add-OlcumKaydi (Yeni-Kayit ('2026-11-0{0}T10:00:00.0000000Z' -f $_) (Yeni-Hedef 'a.example' (100 * $_)))
            }
            $g = @(Read-OlcumGecmisi)
            $g.Count | Should Be 3
            $g[0].Hedefler[0].IlkBaytMs | Should Be 300
            $g[2].Hedefler[0].IlkBaytMs | Should Be 500
        } finally {
            $Script:OlcumEnFazlaKayit = 50
        }
    }
    It 'geçersiz kayıtları atlar, geçerlileri korur' {
        $yol = $Script:OlcumDosyasi
        New-Item -ItemType Directory -Force -Path (Split-Path $yol) | Out-Null
        $icerik = @{
            SemaSurumu = 1
            Kayitlar = @(
                (Yeni-Kayit '2026-11-01T10:00:00.0000000Z' (Yeni-Hedef 'iyi.example' 100)),
                @{ Zaman = 'tarih-degil'; Hedefler = @() },
                @{ Hedefler = @() },
                (Yeni-Kayit '2026-11-02T10:00:00.0000000Z' @(@{ Alan = 5; Deneme = 1; Basarili = 1 }))
            )
        } | ConvertTo-Json -Depth 6
        [IO.File]::WriteAllText($yol, $icerik)
        $uyarilar = New-Object 'System.Collections.Generic.List[string]'
        $g = @(Read-OlcumGecmisi $uyarilar)
        $g.Count | Should Be 1
        $g[0].Hedefler[0].Alan | Should Be 'iyi.example'
        $uyarilar.Count | Should Be 1
    }
    It 'bozuk dosyayı sessizce ezmez: okuma ve ekleme hata verir, dosya olduğu gibi kalır' {
        $yol = $Script:OlcumDosyasi
        New-Item -ItemType Directory -Force -Path (Split-Path $yol) | Out-Null
        [IO.File]::WriteAllText($yol, '{yarim')
        { Read-OlcumGecmisi } | Should Throw 'Ölçüm geçmişi okunamadı'
        { Add-OlcumKaydi (Yeni-Kayit '2026-11-01T10:00:00.0000000Z' (Yeni-Hedef 'a.example' 1)) } | Should Throw 'Ölçüm geçmişi okunamadı'
        [IO.File]::ReadAllText($yol) | Should Be '{yarim'
    }
    It 'desteklenmeyen şema sürümünü reddeder' {
        $yol = $Script:OlcumDosyasi
        New-Item -ItemType Directory -Force -Path (Split-Path $yol) | Out-Null
        [IO.File]::WriteAllText($yol, '{"SemaSurumu":99,"Kayitlar":[]}')
        { Read-OlcumGecmisi } | Should Throw 'şema sürümü desteklenmiyor'
    }
    It 'kullanıcı klasörü bilinmiyorsa yazmaz' {
        $Script:OlcumDosyasi = $null
        { Read-OlcumGecmisi } | Should Throw 'LOCALAPPDATA'
    }
    It 'belirgin iyileşmeyi, belirgin yavaşlamayı ve gürültü düzeyindeki farkı ayırt eder' {
        $once = Yeni-Kayit '2026-11-01T10:00:00.0000000Z' @(
            (Yeni-Hedef 'hizli.example' 200), (Yeni-Hedef 'yavas.example' 200), (Yeni-Hedef 'gurultu.example' 200),
            (Yeni-Hedef 'kucuk.example' 40), (Yeni-Hedef 'yok.example' $null), (Yeni-Hedef 'sadece-eski.example' 100))
        $simdi = Yeni-Kayit '2026-11-02T10:00:00.0000000Z' @(
            (Yeni-Hedef 'hizli.example' 120), (Yeni-Hedef 'yavas.example' 300), (Yeni-Hedef 'gurultu.example' 215),
            (Yeni-Hedef 'kucuk.example' 70), (Yeni-Hedef 'yok.example' 100), (Yeni-Hedef 'yeni.example' 100))
        $f = @{}
        foreach ($x in @(Compare-OlcumKayitlari $once $simdi)) { $f[$x.Alan] = $x }
        $f.Count | Should Be 5
        $f['hizli.example'].Sonuc | Should Be 'daha-hizli'
        $f['hizli.example'].FarkMs | Should Be -80
        $f['hizli.example'].Yuzde | Should Be -40
        $f['yavas.example'].Sonuc | Should Be 'daha-yavas'
        $f['gurultu.example'].Sonuc | Should Be 'belirgin-degil'
        # 30 ms değişim ama %75: ms eşiğini geçer, yüzde geçer -> belirgin; 70-40=30 ms ve %75
        $f['kucuk.example'].Sonuc | Should Be 'daha-yavas'
        $f['yok.example'].Sonuc | Should Be 'karsilastirilamadi'
    }
    It 'yüzde yüksek ama mutlak fark küçükse belirgin saymaz' {
        $once = Yeni-Kayit '2026-11-01T10:00:00.0000000Z' (Yeni-Hedef 'a.example' 10)
        $simdi = Yeni-Kayit '2026-11-02T10:00:00.0000000Z' (Yeni-Hedef 'a.example' 25)
        (@(Compare-OlcumKayitlari $once $simdi))[0].Sonuc | Should Be 'belirgin-degil'
    }
    It 'karşılaştırma satırı yönü ve başarı oranı değişimini yazar' {
        $once = Yeni-Kayit '2026-11-01T10:00:00.0000000Z' (Yeni-Hedef 'a.example' 200 3 3)
        $simdi = Yeni-Kayit '2026-11-02T10:00:00.0000000Z' (Yeni-Hedef 'a.example' 100 2 3)
        $satir = Format-OlcumFarki (@(Compare-OlcumKayitlari $once $simdi))[0]
        $satir | Should Match 'a.example: ilk bayt 200 -> 100 ms'
        $satir | Should Match 'daha hızlı'
        $satir | Should Match 'başarı 3/3 -> 2/3'
    }
    It 'hiçbir hedef ölçülemediyse kaydetmez' {
        Mock Get-GdpiHizmetBilgisi { $null }
        Mock Read-Ayarlar { $null }
        Mock Uyari { }
        $olcum = Get-HizOlcumuSonucu 'a.example' '000|0|0|0|0|5|0|0' 6
        Save-HizOlcumu @(Get-HizOzeti 'a.example' @($olcum)) 3 | Should Be $false
        Test-Path -LiteralPath $Script:OlcumDosyasi | Should Be $false
    }
    It 'ikinci kayıtta öncekiyle karşılaştırır ve bağlam değişimini bildirir' {
        $durum = @{ Hizmet = 'Stopped' }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = $durum.Hizmet } }
        Mock Read-Ayarlar { [pscustomobject]@{ profil = 'modern-9' } }
        Mock Baslik { }
        Mock Basari { }
        Mock Uyari { }
        Mock Yaz { }
        $hizli = Get-HizOlcumuSonucu 'a.example' '200|0.010000|0.030000|0.090000|0.400000|0.5|1|1' 0
        Save-HizOlcumu @(Get-HizOzeti 'a.example' @($hizli)) 3 | Should Be $true
        $durum.Hizmet = 'Running'
        $hizli2 = Get-HizOlcumuSonucu 'a.example' '200|0.010000|0.030000|0.090000|0.200000|0.3|1|1' 0
        Save-HizOlcumu @(Get-HizOzeti 'a.example' @($hizli2)) 3 | Should Be $true
        @(Read-OlcumGecmisi).Count | Should Be 2
        Assert-MockCalled Yaz -Scope It -ParameterFilter { $Metin -match 'hizmet Stopped -> Running' }
        Assert-MockCalled Basari -Scope It -ParameterFilter { $Metin -match 'daha hızlı' }
    }
    It 'geçmişi listeler; kayıt yoksa bunu söyler' {
        Mock Baslik { }
        Mock Yaz { }
        Invoke-OlcumGecmisi
        Assert-MockCalled Yaz -Scope It -ParameterFilter { $Metin -match 'Kayıtlı ölçüm yok' }
        Add-OlcumKaydi (Yeni-Kayit '2026-11-01T10:00:00.0000000Z' (Yeni-Hedef 'a.example' 100))
        Invoke-OlcumGecmisi
        Assert-MockCalled Yaz -Scope It -ParameterFilter { $Metin -match 'a.example: ilk bayt 100 ms \(3/3 başarılı\)' }
    }
}

Describe 'DNS gecikme sıralaması' {
    function Yeni-Siralama($Iyi, $Kotu = @()) {
        [pscustomobject]@{ Kullanilabilir = @($Iyi); Kullanilamaz = @($Kotu) }
    }
    function Yeni-Olcum($Ad, $V4, $Port, $Ortanca, $Engelli = $false) {
        [pscustomobject]@{
            Aday = @{ Ad = $Ad; V4 = $V4; V6 = '2001:db8::1'; Port = $Port }
            Denenen = 3; Basarisiz = 0; Engelli = $Engelli; Kullanilabilir = (-not $Engelli)
            Ortanca = $Ortanca; P90 = $Ortanca; Sira = 0
        }
    }

    It 'ilk sorgusu yanıtsız adayı kullanılamaz sayar ve ölçümü orada keser' {
        Mock Resolve-UdpDns { @() }
        $aday = @{ Ad = 'Olu'; V4 = '192.0.2.1'; V6 = 'x'; Port = 53 }
        $o = Measure-DnsAdayi $aday @('a.example', 'b.example') 3
        $o.Kullanilabilir | Should Be $false
        $o.Denenen | Should Be 1
        Assert-MockCalled Resolve-UdpDns -Times 1 -Exactly -Scope It
    }
    It 'engelli adres döndüren adayı eler' {
        Mock Resolve-UdpDns { @('195.175.254.2') }
        $aday = @{ Ad = 'Zehirli'; V4 = '192.0.2.2'; V6 = 'x'; Port = 53 }
        $o = Measure-DnsAdayi $aday @('a.example') 3
        $o.Engelli | Should Be $true
        $o.Kullanilabilir | Should Be $false
    }
    It 'aralıklı paket kaybını (yarıdan azı) tolere eder, ortancayı yanıtlananlardan hesaplar' {
        $script:DnsCagri = 0
        Mock Resolve-UdpDns {
            $script:DnsCagri++
            if ($script:DnsCagri -eq 2) { return @() }
            @('192.0.2.9')
        }
        $aday = @{ Ad = 'Kayipli'; V4 = '192.0.2.3'; V6 = 'x'; Port = 53 }
        $o = Measure-DnsAdayi $aday @('a.example') 4
        $o.Denenen | Should Be 4
        $o.Basarisiz | Should Be 1
        $o.Kullanilabilir | Should Be $true
        $o.Ortanca | Should Not BeNullOrEmpty
    }
    It 'sorguların yarısından fazlası yanıtsızsa adayı kullanılamaz sayar' {
        $script:DnsCagri = 0
        Mock Resolve-UdpDns {
            $script:DnsCagri++
            if ($script:DnsCagri -eq 1) { return @('192.0.2.9') }
            @()
        }
        $aday = @{ Ad = 'Cok-kayipli'; V4 = '192.0.2.4'; V6 = 'x'; Port = 53 }
        $o = Measure-DnsAdayi $aday @('a.example') 4
        $o.Basarisiz | Should Be 3
        $o.Kullanilabilir | Should Be $false
    }
    It 'adayları ortanca gecikmeye göre sıralar, yanıtsızı ayırır' {
        Mock Resolve-UdpDns {
            if ($Sunucu -eq '9.9.9.10') { Start-Sleep -Milliseconds 90; return @('192.0.2.9') }
            if ($Sunucu -eq '208.67.222.222') { Start-Sleep -Milliseconds 5; return @('192.0.2.9') }
            @()
        }
        $s = Get-DnsSiralamasi @('a.example') 2
        @($s.Kullanilabilir).Count | Should Be 2
        $s.Kullanilabilir[0].Aday.Ad | Should Be 'OpenDNS'
        $s.Kullanilabilir[1].Aday.Ad | Should Be 'Quad9 (filtresiz)'
        @($s.Kullanilamaz).Count | Should Be 1
        $s.Kullanilamaz[0].Aday.Ad | Should Be 'Yandex'
    }
    It 'son çare adayını daha hızlı olsa bile diğer kullanılabilir adayların arkasına koyar' {
        Mock Resolve-UdpDns {
            if ($Sunucu -eq '77.88.8.8') { return @('192.0.2.9') }
            if ($Sunucu -eq '9.9.9.10') { Start-Sleep -Milliseconds 60; return @('192.0.2.9') }
            @()
        }
        $s = Get-DnsSiralamasi @('a.example') 2
        @($s.Kullanilabilir).Count | Should Be 2
        $s.Kullanilabilir[0].Aday.Ad | Should Be 'Quad9 (filtresiz)'
        $s.Kullanilabilir[1].Aday.Ad | Should Be 'Yandex'
    }
    It 'diğer adaylar kullanılamazsa son çare adayını seçer' {
        Mock Resolve-UdpDns { if ($Sunucu -eq '77.88.8.8') { return @('192.0.2.9') }; @() }
        $s = Get-DnsSiralamasi @('a.example') 2
        (Select-DnsAdayi $s $null).Aday.Ad | Should Be 'Yandex'
    }
    It 'mevcut son çare sunucusunu başka aday kullanılabilirken histerezisle korumaz' {
        $hizli = Yeni-Olcum 'Hizli' '1.1.1.1' 53 50
        $sonCare = Yeni-Olcum 'SonCare' '2.2.2.2' 443 20
        $sonCare.Aday.SonCare = $true
        $secim = Select-DnsAdayi (Yeni-Siralama @($hizli, $sonCare)) ([pscustomobject]@{ V4 = '2.2.2.2'; Port = 443 })
        $secim.Aday.Ad | Should Be 'Hizli'
    }
    It 'mevcut sunucu en iyiden yeterince yavaş değilse değiştirmez (histerezis)' {
        $hizli = Yeni-Olcum 'Hizli' '1.1.1.1' 53 50
        $mevcut = Yeni-Olcum 'Mevcut' '2.2.2.2' 443 74
        $secim = Select-DnsAdayi (Yeni-Siralama @($hizli, $mevcut)) ([pscustomobject]@{ V4 = '2.2.2.2'; Port = [long]443 })
        $secim.Aday.Ad | Should Be 'Mevcut'
    }
    It 'mevcut sunucu eşiği aşacak kadar yavaşsa en hızlıya geçer' {
        $hizli = Yeni-Olcum 'Hizli' '1.1.1.1' 53 50
        $mevcut = Yeni-Olcum 'Mevcut' '2.2.2.2' 443 76
        $secim = Select-DnsAdayi (Yeni-Siralama @($hizli, $mevcut)) ([pscustomobject]@{ V4 = '2.2.2.2'; Port = 443 })
        $secim.Aday.Ad | Should Be 'Hizli'
    }
    It 'mevcut sunucu kullanılamıyorsa veya yoksa en hızlıyı seçer; hiç aday yoksa $null döner' {
        $hizli = Yeni-Olcum 'Hizli' '1.1.1.1' 53 50
        (Select-DnsAdayi (Yeni-Siralama @($hizli)) ([pscustomobject]@{ V4 = '9.9.9.9'; Port = 53 })).Aday.Ad | Should Be 'Hizli'
        (Select-DnsAdayi (Yeni-Siralama @($hizli)) $null).Aday.Ad | Should Be 'Hizli'
        Select-DnsAdayi (Yeni-Siralama @()) $null | Should BeNullOrEmpty
    }
    It 'Find-DnsSunucusu en hızlı adayı döndürür, kullanılamayanı uyarıyla bildirir' {
        Mock Test-GenelIPv6 { $false }
        Mock Uyari { }
        Mock Yaz { }
        Mock Get-DnsSiralamasi {
            Yeni-Siralama @((Yeni-Olcum 'Hizli' '1.1.1.1' 53 10), (Yeni-Olcum 'Yavas' '2.2.2.2' 443 40)) @(
                [pscustomobject]@{ Aday = @{ Ad = 'Olu'; V4 = '3.3.3.3'; Port = 1 }; Engelli = $false },
                [pscustomobject]@{ Aday = @{ Ad = 'Zehirli'; V4 = '4.4.4.4'; Port = 2 }; Engelli = $true })
        }
        $d = Find-DnsSunucusu @('a.example')
        $d.Ad | Should Be 'Hizli'
        $d.V4 | Should Be '1.1.1.1'
        $d.Port | Should Be 53
        $d.V6Etkin | Should Be $false
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match '^Olu \(3.3.3.3:1\) kullanılamıyor' }
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match '^Zehirli .* engelli adres döndürdü' }
    }
    It 'Find-DnsSunucusu mevcut sunucuyu histerezisle korur ve aday yoksa $null döner' {
        Mock Test-GenelIPv6 { $false }
        Mock Uyari { }
        Mock Yaz { }
        Mock Get-DnsSiralamasi {
            Yeni-Siralama @((Yeni-Olcum 'Hizli' '1.1.1.1' 53 50), (Yeni-Olcum 'Mevcut' '2.2.2.2' 443 60))
        }
        (Find-DnsSunucusu @('a.example') ([pscustomobject]@{ V4 = '2.2.2.2'; Port = 443 })).Ad | Should Be 'Mevcut'
        Mock Get-DnsSiralamasi { Yeni-Siralama @() }
        Find-DnsSunucusu @('a.example') | Should BeNullOrEmpty
    }
    It 'hiz -DnsSirala çıktısı sıralamayı ve kullanılamayanları gösterir, ayar değiştirmez' {
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
        Mock Hata { }
        Mock Save-Ayarlar { throw 'Ayar yazılmamalı.' }
        Mock Get-DnsSiralamasi {
            Yeni-Siralama @((Yeni-Olcum 'Hizli' '1.1.1.1' 53 10), (Yeni-Olcum 'Yavas' '2.2.2.2' 443 40)) @(
                [pscustomobject]@{ Aday = @{ Ad = 'Olu'; V4 = '3.3.3.3'; Port = 1 }; Engelli = $false })
        }
        Invoke-DnsSiralamasi -Hedefler @('a.example') | Out-Null
        Assert-MockCalled Basari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match '^1\. Hizli \(1.1.1.1:53\): ortanca 10 ms' }
        Assert-MockCalled Yaz -Scope It -ParameterFilter { $Metin -match '2\. Yavas' }
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match 'Olu .* yanıt vermedi' }
        Assert-MockCalled Hata -Times 0 -Exactly -Scope It
    }
}

Describe 'Ölçüme dayalı profil seçimi' {
    function Yeni-Calisan($Ad, $Ortanca) { [pscustomobject]@{ Profil = @{ Ad = $Ad; Arg = '-x' }; Ortanca = $Ortanca } }

    It 'belirgin farkı yalnızca hem ms hem yüzde eşiği aşınca kabul eder' {
        Test-BelirginFark 100 60 | Should Be $true
        Test-BelirginFark 100 75 | Should Be $false
        Test-BelirginFark 200 160 | Should Be $true
        Test-BelirginFark 500 450 | Should Be $false
        Test-BelirginFark 0 0 | Should Be $false
        Test-BelirginFark 100 150 | Should Be $false
    }
    It 'profil hızını DNS hariç ölçer ve DoH adresini iletir' {
        Mock Invoke-HizOlcumu { Get-HizOlcumuSonucu $Alan '200|0.010000|0.030000|0.090000|0.110000|0.2|1|1' 0 }
        $h = Measure-ProfilHizi @('a.example', 'b.example') 'https://doh.example/dns-query' 2
        $h.Ortanca | Should Be 100
        $h.Denenen | Should Be 4
        $h.Olculen | Should Be 4
        Assert-MockCalled Invoke-HizOlcumu -Times 4 -Exactly -Scope It -ParameterFilter { $DohUrl -eq 'https://doh.example/dns-query' }
    }
    It 'örneklerin yarısından azı okunabildiyse hızı güvenilmez sayar' {
        $script:ProfilCagri = 0
        Mock Invoke-HizOlcumu {
            $script:ProfilCagri++
            if ($script:ProfilCagri -eq 1) { return Get-HizOlcumuSonucu $Alan '200|0.010000|0.030000|0.090000|0.110000|0.2|1|1' 0 }
            if ($script:ProfilCagri -eq 2) { throw 'curl yok' }
            Get-HizOlcumuSonucu $Alan '000|0|0|0|0|5|0|0' 28
        }
        $h = Measure-ProfilHizi @('a.example') 'https://doh.example/dns-query' 4
        $h.Denenen | Should Be 4
        $h.Olculen | Should Be 1
        $h.Ortanca | Should BeNullOrEmpty
    }
    It 'tek çalışan profili olduğu gibi seçer; aday yoksa $null döner' {
        (Select-ProfilAdayi @((Yeni-Calisan 'a' 100)) $null).Profil.Ad | Should Be 'a'
        Select-ProfilAdayi @() $null | Should BeNullOrEmpty
    }
    It 'fark belirgin değilse en güvenli (ilk) profili korur' {
        (Select-ProfilAdayi @((Yeni-Calisan 'guvenli' 100), (Yeni-Calisan 'hizli' 80)) $null).Profil.Ad | Should Be 'guvenli'
    }
    It 'başka profil belirgin hızlıysa onu seçer; eşitlikte güvenli olan kalır' {
        (Select-ProfilAdayi @((Yeni-Calisan 'guvenli' 200), (Yeni-Calisan 'orta' 120), (Yeni-Calisan 'hizli' 100)) $null).Profil.Ad | Should Be 'hizli'
        (Select-ProfilAdayi @((Yeni-Calisan 'guvenli' 200), (Yeni-Calisan 'a' 100), (Yeni-Calisan 'b' 100)) $null).Profil.Ad | Should Be 'a'
    }
    It 'güvenli profilin hızı ölçülemediyse karşılaştırma yapmadan onu seçer' {
        (Select-ProfilAdayi @((Yeni-Calisan 'guvenli' $null), (Yeni-Calisan 'hizli' 10)) $null).Profil.Ad | Should Be 'guvenli'
    }
    It 'kayıtlı profili belirgin yavaş değilse korur, belirgin yavaşsa bırakır' {
        $adaylar = @((Yeni-Calisan 'modern-9' 100), (Yeni-Calisan 'modern-7' 110))
        (Select-ProfilAdayi $adaylar 'modern-7').Profil.Ad | Should Be 'modern-7'
        $yavas = @((Yeni-Calisan 'modern-9' 100), (Yeni-Calisan 'modern-7' 135))
        (Select-ProfilAdayi $yavas 'modern-7').Profil.Ad | Should Be 'modern-9'
        (Select-ProfilAdayi $adaylar 'yok-boyle-profil').Profil.Ad | Should Be 'modern-9'
    }
}

Describe 'Invoke-Bul profil karşılaştırması' {
    BeforeEach {
        $script:SonProfil = $null
        $script:BaslatmaSayisi = 0
        $script:ProfilSonuc = @{}
        $script:KayitliAyar = $null
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
        Mock Hata { }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto'; State = 'Stopped' } }
        Mock Get-Hizmet { $null }
        Mock Get-YabanciGdpiSurecleri { @() }
        Mock Test-Internet { $true }
        Mock Find-Doh { 'https://doh.example/dns-query' }
        Mock Get-Ikililer { 'C:\sahte' }
        Mock Get-ListeDosyalari { @() }
        Mock Write-Liste { 'C:\sahte\liste.txt' }
        Mock Get-Iss { $null }
        Mock Read-Ayarlar { $script:KayitliAyar }
        Mock Find-DnsSunucusu { $null }
        Mock Test-Https { $true }
        Mock Start-GdpiGecici {
            $script:BaslatmaSayisi++
            $script:SonProfil = ($Argumanlar -split ' ')[0]
            [pscustomobject]@{ Id = 1 }
        }
        Mock Stop-GdpiGecici { $script:SonProfil = $null }
        Mock Test-Hedefler {
            $s = [ordered]@{}
            foreach ($h in $Hedefler) {
                $s[$h] = [bool]($script:SonProfil -and $script:ProfilSonuc.ContainsKey($script:SonProfil))
            }
            $s
        }
        Mock Measure-ProfilHizi { [pscustomobject]@{ Ortanca = $script:ProfilSonuc[$script:SonProfil]; Denenen = 3; Olculen = 3 } }
    }

    It 'ilk çalışandan sonra en çok iki ek aday dener ve belirgin hızlı olanı seçer' {
        $script:ProfilSonuc = @{ '-9' = 200; '-7' = 100; '-6' = 120; '-8' = 10 }
        $a = Invoke-Bul -Hedefler @('engelli.example') -Kaydetme
        $a.profil | Should Be 'modern-7'
        $script:BaslatmaSayisi | Should Be 3
    }
    It 'fark belirgin değilse en güvenli çalışan profilde kalır' {
        $script:ProfilSonuc = @{ '-9' = 100; '-7' = 95; '-6' = 90 }
        (Invoke-Bul -Hedefler @('engelli.example') -Kaydetme).profil | Should Be 'modern-9'
    }
    It 'ilk profiller başarısız olsa da karşılaştırma ilk çalışandan sonra başlar' {
        $script:ProfilSonuc = @{ '-7' = 100; '-6' = 90; '-8' = 40; '-5' = 10 }
        (Invoke-Bul -Hedefler @('engelli.example') -Kaydetme).profil | Should Be 'modern-8'
        $script:BaslatmaSayisi | Should Be 4
    }
    It 'riskli (--set-ttl) profilleri çalışan bir profil varken denemez' {
        $script:ProfilSonuc = @{ '-e' = 100 }
        (Invoke-Bul -Hedefler @('engelli.example') -Kaydetme).profil | Should Be 'sni-bolme'
        $script:BaslatmaSayisi | Should Be 6
    }
    It 'kayıtlı profil belirgin yavaş değilse korunur' {
        $script:KayitliAyar = [pscustomobject]@{ profil = 'modern-7'; dns = $null }
        $script:ProfilSonuc = @{ '-9' = 100; '-7' = 110 }
        (Invoke-Bul -Hedefler @('engelli.example') -Kaydetme).profil | Should Be 'modern-7'
    }
    It 'hiçbir profil çalışmazsa hata verir ve $null döner' {
        $script:ProfilSonuc = @{}
        Invoke-Bul -Hedefler @('engelli.example') -Kaydetme | Should BeNullOrEmpty
        Assert-MockCalled Hata -Scope It -ParameterFilter { $Metin -match 'Hiçbir profil engeli aşamadı' }
    }
    It 'engel yoksa profil denemez ve ilk profili seçer' {
        Mock Test-Hedefler { $s = [ordered]@{}; foreach ($h in $Hedefler) { $s[$h] = $true }; $s }
        (Invoke-Bul -Hedefler @('acik.example') -Kaydetme).profil | Should Be 'modern-9'
        $script:BaslatmaSayisi | Should Be 0
    }
}

Describe 'Sistem önerileri' {
    function Yeni-Adaptor($Ad, $Medya, $Hiz, $Durum = 'Up', $Duplex = $true, $Aciklama = 'Gercek Adaptor') {
        [pscustomobject]@{ Name = $Ad; MediaType = $Medya; Speed = $Hiz; Status = $Durum; FullDuplex = $Duplex; InterfaceDescription = $Aciklama }
    }
    function Yeni-Durum($Fiziksel = @(), $Tumu = $null, $Guc = '381b4222-f694-41f0-9685-ff5bb260df2e', $Proxy = $false) {
        if ($null -eq $Tumu) { $Tumu = $Fiziksel }
        [pscustomobject]@{ FizikselAgBagdastiricilari = $Fiziksel; TumAgBagdastiricilari = $Tumu; GucPlaniGuid = $Guc; ProxyAcik = $Proxy }
    }

    It '100 Mbps Ethernet için öneri üretir, gigabit için üretmez' {
        $o = @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]100000000)))))
        $o.Count | Should Be 1
        $o[0].Seviye | Should Be 'oneri'
        $o[0].Baslik | Should Match "Ethernet 100 Mbps'te bağlı"
        @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]1000000000))))).Count | Should Be 0
    }
    It 'hızı bilinmeyen veya bağlı olmayan bağdaştırıcı için öneri üretmez' {
        @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' $null)))).Count | Should Be 0
        @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]0))))).Count | Should Be 0
        @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]10000000) 'Disconnected')))).Count | Should Be 0
    }
    It 'yarım dupleks Ethernet için öneri üretir' {
        $o = @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]1000000000) 'Up' $false))))
        $o.Count | Should Be 1
        $o[0].Baslik | Should Match 'yarım dupleks'
    }
    It 'düşük Wi-Fi hızı için öneri üretir, yüksek hız için üretmez' {
        $o = @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Wi-Fi' 'Native 802.11' ([uint64]54000000)))))
        $o.Count | Should Be 1
        $o[0].Baslik | Should Match 'Wi-Fi bağlantı hızı düşük: 54 Mbps'
        @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Wi-Fi' 'Native 802.11' ([uint64]866000000))))).Count | Should Be 0
    }
    It 'birden fazla açık fiziksel bağdaştırıcıyı bilgi olarak bildirir' {
        $o = @(Get-SistemOnerileri (Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]1000000000)), (Yeni-Adaptor 'Wi-Fi' 'Native 802.11' ([uint64]866000000)))))
        $o.Count | Should Be 1
        $o[0].Seviye | Should Be 'bilgi'
        $o[0].Baslik | Should Match 'Ethernet, Wi-Fi'
    }
    It 'yalnızca açık VPN/tünel bağdaştırıcısını bildirir, sıradan bağdaştırıcıyı karıştırmaz' {
        $vpn = Yeni-Adaptor 'WireGuard' '802.3' ([uint64]1000000000) 'Up' $true 'WireGuard Tunnel'
        $kapali = Yeni-Adaptor 'NordLynx' '802.3' ([uint64]1000000000) 'Disconnected' $true 'NordLynx Tunnel'
        $normal = Yeni-Adaptor 'Ethernet' '802.3' ([uint64]1000000000) 'Up' $true 'Realtek PCIe GbE Family Controller'
        $o = @(Get-SistemOnerileri (Yeni-Durum @($normal) @($normal, $vpn, $kapali)))
        $o.Count | Should Be 1
        $o[0].Baslik | Should Match 'VPN/tünel bağdaştırıcısı etkin: WireGuard Tunnel'
    }
    It 'güç tasarrufu planını önerir, dengeli planı önermez' {
        $o = @(Get-SistemOnerileri (Yeni-Durum @() $null 'a1841308-3541-4fab-bc81-f71556f20b4a'))
        $o.Count | Should Be 1
        $o[0].Seviye | Should Be 'oneri'
        @(Get-SistemOnerileri (Yeni-Durum @() $null '381b4222-f694-41f0-9685-ff5bb260df2e')).Count | Should Be 0
    }
    It 'proxy açıksa bilgi verir, bilinmiyorsa susar' {
        $o = @(Get-SistemOnerileri (Yeni-Durum @() $null $null $true))
        $o.Count | Should Be 1
        $o[0].Baslik | Should Match 'proxy'
        @(Get-SistemOnerileri (Yeni-Durum @() $null $null $null)).Count | Should Be 0
    }
    It 'hiçbir bilgi toplanamadıysa hata vermeden boş döner' {
        $bos = [pscustomobject]@{ FizikselAgBagdastiricilari = $null; TumAgBagdastiricilari = $null; GucPlaniGuid = $null; ProxyAcik = $null }
        @(Get-SistemOnerileri $bos).Count | Should Be 0
    }
    It 'bağdaştırıcı sorgusu başarısız olsa da durum toplama hata vermez' {
        Mock Get-NetAdapter { throw 'Erişim reddedildi.' }
        $d = Get-SistemDurumu
        $d.FizikselAgBagdastiricilari | Should BeNullOrEmpty
        $d.TumAgBagdastiricilari | Should BeNullOrEmpty
    }
    It 'çıktıyı yazar: öneri uyarı, bilgi düz satır, hiçbiri yoksa dürüst bir not; ayar değiştirmez' {
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
        Mock Save-Ayarlar { throw 'Ayar yazılmamalı.' }
        Mock Get-SistemDurumu {
            Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]100000000)), (Yeni-Adaptor 'Wi-Fi' 'Native 802.11' ([uint64]866000000)))
        }
        $o = @(Invoke-Oneriler)
        $o.Count | Should Be 2
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match "Ethernet 100 Mbps'te bağlı" }
        Assert-MockCalled Yaz -Scope It -ParameterFilter { $Metin -match '^  \[i\] Birden fazla fiziksel' }
        Assert-MockCalled Basari -Times 0 -Exactly -Scope It
        Mock Get-SistemDurumu { Yeni-Durum @((Yeni-Adaptor 'Ethernet' '802.3' ([uint64]1000000000))) }
        Invoke-Oneriler | Out-Null
        Assert-MockCalled Basari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match 'garanti etmez' }
    }
    It 'bağdaştırıcılar okunamazsa bunu açıkça bildirir' {
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
        Mock Get-SistemDurumu {
            [pscustomobject]@{ FizikselAgBagdastiricilari = $null; TumAgBagdastiricilari = $null; GucPlaniGuid = $null; ProxyAcik = $null }
        }
        Invoke-Oneriler | Out-Null
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It -ParameterFilter { $Metin -match 'okunamadı' }
    }
}

Describe 'Bekçi kararlılığı' {
    $aday = @{ Ad = 'Test'; V4 = '192.0.2.53'; V6 = 'x'; Port = 53 }

    It 'tek kayıp paketi tekrar deneyerek tolere eder' {
        $script:DnsCagri = 0
        Mock Resolve-UdpDns {
            $script:DnsCagri++
            if ($script:DnsCagri -eq 1) { return @() }
            @('192.0.2.9')
        }
        Test-DnsSunucusu $aday @('a.example') 3 | Should Be $true
        $script:DnsCagri | Should Be 2
    }
    It 'varsayılan tek denemede eski davranışı korur' {
        Mock Resolve-UdpDns { @() }
        Test-DnsSunucusu $aday @('a.example') | Should Be $false
        Assert-MockCalled Resolve-UdpDns -Times 1 -Exactly -Scope It
    }
    It 'üç denemede de yanıt yoksa başarısız sayar' {
        Mock Resolve-UdpDns { @() }
        Test-DnsSunucusu $aday @('a.example', 'b.example') 3 | Should Be $false
        Assert-MockCalled Resolve-UdpDns -Times 3 -Exactly -Scope It
    }
    It 'engelli adres döndüren sunucuyu tekrar denemeden eler' {
        Mock Resolve-UdpDns { @('195.175.254.2') }
        Test-DnsSunucusu $aday @('a.example') 3 | Should Be $false
        Assert-MockCalled Resolve-UdpDns -Times 1 -Exactly -Scope It
    }
    It 'her hedefi ayrı doğrular' {
        Mock Resolve-UdpDns { if ($Alan -eq 'b.example') { @() } else { @('192.0.2.9') } }
        Test-DnsSunucusu $aday @('a.example', 'b.example') 2 | Should Be $false
        Test-DnsSunucusu $aday @('a.example') 2 | Should Be $true
    }

    It 'aynı profil ve DNS ise Test-AyniAyar doğru döner, herhangi bir fark yanlış döner' {
        $dns = @{ Ad = 'Quad9'; V4 = '9.9.9.10'; V6 = 'x'; Port = 9953; V6Etkin = $false }
        $eski = [pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; dns = [pscustomobject]@{ Ad = 'Quad9'; V4 = '9.9.9.10'; Port = [long]9953; V6Etkin = $false } }
        $ayni = [pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; dns = $dns }
        Test-AyniAyar $eski $ayni | Should Be $true
        Test-AyniAyar $eski ([pscustomobject]@{ profil = 'modern-7'; arg = '-7'; genel = $false; dns = $dns }) | Should Be $false
        Test-AyniAyar $eski ([pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $true; dns = $dns }) | Should Be $false
        $baskaDns = @{ Ad = 'OpenDNS'; V4 = '208.67.222.222'; V6 = 'x'; Port = 443; V6Etkin = $false }
        Test-AyniAyar $eski ([pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; dns = $baskaDns }) | Should Be $false
        Test-AyniAyar $eski ([pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; dns = $null }) | Should Be $false
        Test-AyniAyar ([pscustomobject]@{ profil = 'a'; arg = '-x'; genel = $false; dns = $null }) ([pscustomobject]@{ profil = 'a'; arg = '-x'; genel = $false; dns = $null }) | Should Be $true
        Test-AyniAyar $null $ayni | Should Be $false
    }

    Context 'yeniden profil araması' {
        BeforeEach {
            $script:BekciKayit = $null
            $script:Guncellenen = @()
            $script:Durum = [pscustomobject]@{
                ardisikHata = 1; sonYenidenBul = $null; durduruldu = $null; durdurmaNedeni = $null
                sonListe = (Get-Date).ToString('s'); sonListeDeneme = (Get-Date).ToString('s')
            }
            $script:MevcutAyar = [pscustomobject]@{
                profil = 'modern-9'; arg = '-9'; genel = $false; hedefler = @('x.example')
                dns = [pscustomobject]@{ Ad = 'Quad9'; V4 = '9.9.9.10'; Port = 9953; V6Etkin = $false }
            }
            Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
            Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto' } }
            Mock Read-Ayarlar { $script:MevcutAyar }
            Mock Read-BekciDurumu { $script:Durum }
            Mock Save-Json { }
            Mock Yaz { }
            Mock Test-AgVar { $true }
            Mock Test-DnsSunucusu { $true }
            Mock Test-Internet { $true }
            Mock Test-Hedefler { $s = [ordered]@{}; foreach ($h in $Hedefler) { $s[$h] = $false }; $s }
            Mock Update-HizmetKomutu { $script:Guncellenen += $Ayar.profil }
            Mock Update-Liste { $false }
            Mock Start-Sleep { }
        }
        AfterEach { $Script:Sessiz = $false }

        It 'arama aynı sonucu verirse hizmeti yeniden başlatmaz ve sayacı sıfırlar' {
            Mock Invoke-Bul { [pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; hedefler = @('x.example')
                dns = @{ Ad = 'Quad9'; V4 = '9.9.9.10'; Port = 9953; V6Etkin = $false } } }
            Invoke-Bekci
            Assert-MockCalled Invoke-Bul -Times 1 -Exactly -Scope It
            @($script:Guncellenen).Count | Should Be 0
            $script:Durum.ardisikHata | Should Be 0
            Assert-MockCalled Yaz -Scope It -ParameterFilter { $Metin -match 'hizmet yeniden başlatılmadı' }
        }
        It 'arama farklı profil bulursa uygular' {
            Mock Invoke-Bul { [pscustomobject]@{ profil = 'modern-7'; arg = '-7'; genel = $false; hedefler = @('x.example')
                dns = @{ Ad = 'Quad9'; V4 = '9.9.9.10'; Port = 9953; V6Etkin = $false } } }
            Invoke-Bekci
            @($script:Guncellenen) -join ',' | Should Be 'modern-7'
            $script:Durum.ardisikHata | Should Be 0
        }
        It 'hizmeti 2. adım zaten yeniden başlattıysa aynı profil çıkınca tekrar başlatmaz' {
            $script:Durum.durduruldu = (Get-Date).AddHours(-7).ToString('s')
            $script:Durum.durdurmaNedeni = 'internet'
            $script:Durum.ardisikHata = 99
            Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
            Mock Start-Service { }
            Mock Wait-HizmetDurumu { $true }
            Mock Invoke-Bul { [pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; hedefler = @('x.example')
                dns = @{ Ad = 'Quad9'; V4 = '9.9.9.10'; Port = 9953; V6Etkin = $false } } }
            Invoke-Bekci
            Assert-MockCalled Start-Service -Times 1 -Exactly -Scope It
            @($script:Guncellenen).Count | Should Be 0
        }
        It 'hizmet interneti bozduğu için durdurulduysa aynı profil çıksa da yeniden başlatmak için uygular' {
            $script:InternetCagri = 0
            # Hizmet açıkken iki ardışık başarısız denetim, kapalıyken başarılı denetim.
            Mock Test-Internet { $script:InternetCagri++; $script:InternetCagri -ge 3 }
            Mock Stop-Hizmet { }
            Mock Invoke-Bul { [pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; hedefler = @('x.example')
                dns = @{ Ad = 'Quad9'; V4 = '9.9.9.10'; Port = 9953; V6Etkin = $false } } }
            Invoke-Bekci
            @($script:Guncellenen) -join ',' | Should Be 'modern-9'
            $script:Durum.durduruldu | Should BeNullOrEmpty
        }
        It 'tek başarısız internet denetiminde hizmeti durdurmaz' {
            $script:InternetCagri = 0
            Mock Test-Internet { $script:InternetCagri++; $script:InternetCagri -ge 2 }
            Mock Stop-Hizmet { throw 'Geçici kesintide hizmet durdurulmamalı.' }
            Mock Test-Hedefler { $s = [ordered]@{}; foreach ($h in $Hedefler) { $s[$h] = $true }; $s }
            Invoke-Bekci
            Assert-MockCalled Stop-Hizmet -Times 0 -Exactly -Scope It
            $script:Durum.durdurmaNedeni | Should BeNullOrEmpty
        }
        It 'DNS denetimini üç denemeyle yapar' {
            $script:DnsDeneme = $null
            Mock Test-DnsSunucusu { $script:DnsDeneme = $Deneme; $true }
            Mock Test-Hedefler { $s = [ordered]@{}; foreach ($h in $Hedefler) { $s[$h] = $true }; $s }
            Invoke-Bekci
            $script:DnsDeneme | Should Be 3
        }
        It 'hedefler açılıyorsa profil aramaz' {
            Mock Test-Hedefler { $s = [ordered]@{}; foreach ($h in $Hedefler) { $s[$h] = $true }; $s }
            Mock Invoke-Bul { throw 'Arama yapılmamalı.' }
            Invoke-Bekci
            Assert-MockCalled Invoke-Bul -Times 0 -Exactly -Scope It
            $script:Durum.ardisikHata | Should Be 0
        }
    }
}

Describe 'hiz -AB' {
    It 'Compare-HizAb erişim açılmasını, kaybolmasını ve belirgin süre farkını ayırır' {
        $kapali = @(
            [pscustomobject]@{ Alan = 'engel.example'; Deneme = 3; Basarili = 0; IlkBayt = $null }
            [pscustomobject]@{ Alan = 'bozulan.example'; Deneme = 3; Basarili = 3; IlkBayt = [pscustomobject]@{ Ortanca = 100.0 } }
            [pscustomobject]@{ Alan = 'hizlanan.example'; Deneme = 3; Basarili = 3; IlkBayt = [pscustomobject]@{ Ortanca = 200.0 } }
            [pscustomobject]@{ Alan = 'benzer.example'; Deneme = 3; Basarili = 3; IlkBayt = [pscustomobject]@{ Ortanca = 200.0 } }
        )
        $acik = @(
            [pscustomobject]@{ Alan = 'engel.example'; Deneme = 3; Basarili = 3; IlkBayt = [pscustomobject]@{ Ortanca = 140.0 } }
            [pscustomobject]@{ Alan = 'bozulan.example'; Deneme = 3; Basarili = 0; IlkBayt = $null }
            [pscustomobject]@{ Alan = 'hizlanan.example'; Deneme = 3; Basarili = 3; IlkBayt = [pscustomobject]@{ Ortanca = 120.0 } }
            [pscustomobject]@{ Alan = 'benzer.example'; Deneme = 3; Basarili = 3; IlkBayt = [pscustomobject]@{ Ortanca = 190.0 } }
        )
        $f = @(Compare-HizAb $kapali $acik)
        $f.Count | Should Be 4
        ($f | Where-Object { $_.Alan -eq 'engel.example' }).Sonuc | Should Be 'erisim-acildi'
        ($f | Where-Object { $_.Alan -eq 'bozulan.example' }).Sonuc | Should Be 'erisim-kayboldu'
        ($f | Where-Object { $_.Alan -eq 'hizlanan.example' }).Sonuc | Should Be 'daha-hizli'
        ($f | Where-Object { $_.Alan -eq 'benzer.example' }).Sonuc | Should Be 'belirgin-degil'
        (Format-HizAbFarki ($f | Where-Object { $_.Alan -eq 'engel.example' })) | Should Match 'erişim açıldı'
    }

    It 'hizmet kurulu değilse veya duraklatılmışsa reddeder ve hizmete dokunmaz' {
        Mock Stop-Hizmet { throw 'Durdurmamalı.' }
        Mock Start-Service { throw 'Başlatmamalı.' }
        Mock Get-Hizmet { $null }
        { Invoke-HizAb -Hedefler @('x.example') -Tekrar 2 } | Should Throw 'kurulu değil'

        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Stopped' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Stopped'; StartMode = 'Disabled' } }
        { Invoke-HizAb -Hedefler @('x.example') -Tekrar 2 } | Should Throw 'duraklatılmış'
        Assert-MockCalled Stop-Hizmet -Times 0 -Exactly -Scope It
        Assert-MockCalled Start-Service -Times 0 -Exactly -Scope It
    }

    It 'çalışan hizmette açık ve kapalı ölçüm yapar, sonunda hizmeti tekrar başlatır' {
        $script:HizmetDurum = 'Running'
        Mock Yaz { }
        Mock Start-Sleep { }
        Mock Get-Hizmet { [pscustomobject]@{ Status = $script:HizmetDurum } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = $script:HizmetDurum; StartMode = 'Auto' } }
        Mock Stop-Hizmet { $script:HizmetDurum = 'Stopped' }
        Mock Start-Service { $script:HizmetDurum = 'Running' }
        Mock Wait-HizmetDurumu { $true }
        Mock Invoke-Hiz {
            if ($script:HizmetDurum -eq 'Running') {
                return @([pscustomobject]@{ Alan = 'x.example'; Deneme = 2; Basarili = 2; IlkBayt = [pscustomobject]@{ Ortanca = 110.0 } })
            }
            return @([pscustomobject]@{ Alan = 'x.example'; Deneme = 2; Basarili = 0; IlkBayt = $null })
        }

        $r = Invoke-HizAb -Hedefler @('x.example') -Tekrar 2
        $r.BaslangicDurumu | Should Be 'Running'
        $r.Farklar[0].Sonuc | Should Be 'erisim-acildi'
        $script:HizmetDurum | Should Be 'Running'
        Assert-MockCalled Stop-Hizmet -Times 1 -Exactly -Scope It
        Assert-MockCalled Start-Service -Times 1 -Exactly -Scope It
    }

    It 'ölçüm sırasında hata olsa bile çalışan hizmeti finally bloğunda geri açar' {
        $script:HizmetDurum = 'Running'
        $script:Cagri = 0
        Mock Yaz { }
        Mock Start-Sleep { }
        Mock Get-Hizmet { [pscustomobject]@{ Status = $script:HizmetDurum } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = $script:HizmetDurum; StartMode = 'Auto' } }
        Mock Stop-Hizmet { $script:HizmetDurum = 'Stopped' }
        Mock Start-Service { $script:HizmetDurum = 'Running' }
        Mock Wait-HizmetDurumu { $true }
        Mock Invoke-Hiz {
            $script:Cagri++
            if ($script:Cagri -eq 2) { throw 'Ölçüm kesildi.' }
            return @([pscustomobject]@{ Alan = 'x.example'; Deneme = 2; Basarili = 2; IlkBayt = [pscustomobject]@{ Ortanca = 110.0 } })
        }

        { Invoke-HizAb -Hedefler @('x.example') -Tekrar 2 } | Should Throw 'Ölçüm kesildi.'
        $script:HizmetDurum | Should Be 'Running'
        Assert-MockCalled Start-Service -Times 1 -Exactly -Scope It
    }

    It 'durmuş hizmette kapalı ve açık ölçüm yapar, sonunda hizmeti tekrar durdurur' {
        $script:HizmetDurum = 'Stopped'
        Mock Yaz { }
        Mock Start-Sleep { }
        Mock Get-Hizmet { [pscustomobject]@{ Status = $script:HizmetDurum } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = $script:HizmetDurum; StartMode = 'Auto' } }
        Mock Stop-Hizmet { $script:HizmetDurum = 'Stopped' }
        Mock Start-Service { $script:HizmetDurum = 'Running' }
        Mock Wait-HizmetDurumu { $true }
        Mock Invoke-Hiz {
            if ($script:HizmetDurum -eq 'Running') {
                return @([pscustomobject]@{ Alan = 'x.example'; Deneme = 2; Basarili = 2; IlkBayt = [pscustomobject]@{ Ortanca = 100.0 } })
            }
            return @([pscustomobject]@{ Alan = 'x.example'; Deneme = 2; Basarili = 2; IlkBayt = [pscustomobject]@{ Ortanca = 220.0 } })
        }

        $r = Invoke-HizAb -Hedefler @('x.example') -Tekrar 2
        $r.BaslangicDurumu | Should Be 'Stopped'
        $r.Farklar[0].Sonuc | Should Be 'daha-hizli'
        $script:HizmetDurum | Should Be 'Stopped'
        Assert-MockCalled Start-Service -Times 1 -Exactly -Scope It
        Assert-MockCalled Stop-Hizmet -Times 1 -Exactly -Scope It
    }
}

Describe 'hiz -Indirme' {
    It 'Test-IndirmeUrl yalnızca geçerli https URL adreslerini kabul eder' {
        Test-IndirmeUrl 'https://speed.cloudflare.com/__down?bytes=5242880' | Should Be $true
        Test-IndirmeUrl 'http://speed.cloudflare.com/__down' | Should Be $false
        Test-IndirmeUrl 'file:///C:/Windows/win.ini' | Should Be $false
        Test-IndirmeUrl 'https://example.com/a --insecure' | Should Be $false
        Test-IndirmeUrl '-https://example.com' | Should Be $false
    }

    It 'Get-IndirmeOlcumuSonucu geçerli 206 yanıtında Mbps ve MBps hesaplar' {
        $cikti = '206|0.010|0.020|0.050|0.080|1.000|5000000|5242880'
        $s = Get-IndirmeOlcumuSonucu 'https://example.com/test.bin' $cikti 0
        $s.Basarili | Should Be $true
        $s.Mbps | Should Be 40
        $s.MegabaytSn | Should Be 4.77
        $s.Bayt | Should Be 5242880
    }

    It 'Get-IndirmeOlcumuSonucu çok küçük örneği veya HTTP hatasını başarısız sayar' {
        $kucuk = Get-IndirmeOlcumuSonucu 'https://example.com/test.bin' '200|0.01|0.02|0.04|0.05|0.06|50000|1024' 0
        $kucuk.Basarili | Should Be $false
        $hata = Get-IndirmeOlcumuSonucu 'https://example.com/test.bin' '403|0.01|0.02|0.04|0.05|0.06|50000|5242880' 0
        $hata.Basarili | Should Be $false
    }

    It 'Invoke-IndirmeOlcumu yönlendirmeler dahil yalnızca HTTPS protokolüne izin verir' {
        function Sahte-Curl { $script:CurlArgumanlari = @($args); '206|0.01|0.02|0.04|0.05|1.0|5000000|5242880' }
        Mock Get-Curl { 'Sahte-Curl' }
        Invoke-IndirmeOlcumu 'https://example.com/dosya.bin' | Out-Null
        $a = $script:CurlArgumanlari
        $a[0] | Should Be '--disable'
        $a[[array]::IndexOf($a, '--proto') + 1] | Should Be '=https'
        $a[[array]::IndexOf($a, '--proto-redir') + 1] | Should Be '=https'
        $a[-1] | Should Be 'https://example.com/dosya.bin'
    }

    It 'Invoke-IndirmeHiz geçersiz URL verildiğinde curl çalıştırmadan reddeder' {
        Mock Invoke-IndirmeOlcumu { throw 'Çalışmamalı.' }
        { Invoke-IndirmeHiz -Adresler @('http://example.com/a') -Tekrar 2 } | Should Throw 'Geçersiz indirme adresi'
        Assert-MockCalled Invoke-IndirmeOlcumu -Times 0 -Exactly -Scope It
    }

    It 'Invoke-IndirmeHiz birden çok tekrarı özetler ve ortanca hızı biçimlendirir' {
        Mock Yaz { }
        Mock Start-Sleep { }
        Mock Invoke-IndirmeOlcumu {
            [pscustomobject]@{
                Url = $Url; Basarili = $true; HttpKodu = '206'; CikisKodu = 0
                Bayt = 5242880; SureMs = 1000; VerimBps = 5000000; Mbps = 40.0; MegabaytSn = 4.77; Aciklama = 'Tamam'
            }
        }
        $ozet = @(Invoke-IndirmeHiz -Adresler @('https://example.com/dosya.bin') -Tekrar 2)
        $ozet.Count | Should Be 1
        $ozet[0].Basarili | Should Be 2
        $ozet[0].Mbps.Ortanca | Should Be 40
        (Format-IndirmeOzeti $ozet[0]) | Should Match '40[.,]00 Mbps'
    }
}

Describe 'alan-ekle, alan-sil ve alan-listele' {
    It 'özel alan adı ekler, listeler, tekrar eklemede değişiklik yapmaz ve kaldırır' {
        $kok = Join-Path ([IO.Path]::GetTempPath()) ('gdpi-alan-' + [guid]::NewGuid().ToString('N'))
        $listeDir = Join-Path $kok 'listeler'
        $eskiKurulum = $Script:KurulumDizini
        try {
            New-Item -ItemType Directory -Path $listeDir -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $listeDir 'turkiye.txt') -Value "discord.com`r`n" -Encoding UTF8
            $Script:KurulumDizini = $kok
            Mock Read-Ayarlar { $null }
            Mock Get-Hizmet { $null }

            (Update-KullaniciListesi -Ekle @('Ornek.Com')) | Should Be $true
            $liste = Get-KullaniciAlanlari
            $liste.Alanlar -contains 'ornek.com' | Should Be $true
            (Get-Content -LiteralPath (Join-Path $kok 'liste.txt') -Encoding UTF8) -contains 'ornek.com' | Should Be $true

            # Aynı alan adı tekrar eklenirse değişiklik yok
            (Update-KullaniciListesi -Ekle @('ornek.com')) | Should Be $false

            # Silme
            (Update-KullaniciListesi -Sil @('ornek.com')) | Should Be $true
            (Get-KullaniciAlanlari).Alanlar.Count | Should Be 0
            (Update-KullaniciListesi -Sil @('ornek.com')) | Should Be $false
        } finally {
            $Script:KurulumDizini = $eskiKurulum
            if (Test-Path -LiteralPath $kok) { Remove-Item -LiteralPath $kok -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'geçersiz alan adını dosyalara dokunmadan reddeder' {
        $kok = Join-Path ([IO.Path]::GetTempPath()) ('gdpi-alan-bad-' + [guid]::NewGuid().ToString('N'))
        $listeDir = Join-Path $kok 'listeler'
        $eskiKurulum = $Script:KurulumDizini
        try {
            New-Item -ItemType Directory -Path $listeDir -Force | Out-Null
            $Script:KurulumDizini = $kok
            { Update-KullaniciListesi -Ekle @('kotu_alan.example') } | Should Throw 'Geçersiz alan adı'
            (Test-Path -LiteralPath (Join-Path $listeDir 'kullanici.txt')) | Should Be $false
        } finally {
            $Script:KurulumDizini = $eskiKurulum
            if (Test-Path -LiteralPath $kok) { Remove-Item -LiteralPath $kok -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'çalışan hizmet yeniden başlatılamazsa önceki kullanici.txt ve liste.txt dosyalarını geri yükler' {
        $kok = Join-Path ([IO.Path]::GetTempPath()) ('gdpi-alan-rb-' + [guid]::NewGuid().ToString('N'))
        $listeDir = Join-Path $kok 'listeler'
        $eskiKurulum = $Script:KurulumDizini
        try {
            New-Item -ItemType Directory -Path $listeDir -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $listeDir 'turkiye.txt') -Value "discord.com`r`n" -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $listeDir 'kullanici.txt') -Value "eski.example`r`n" -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $kok 'liste.txt') -Value "discord.com`r`neski.example`r`n" -Encoding UTF8
            $Script:KurulumDizini = $kok
            $script:StartSay = 0
            Mock Read-Ayarlar { $null }
            Mock Get-Hizmet { [pscustomobject]@{ Status = if ($script:StartSay -eq 0) { 'Running' } else { 'Stopped' } } }
            Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Running'; StartMode = 'Auto' } }
            Mock Stop-Hizmet { }
            Mock Start-Service { $script:StartSay++ }
            Mock Wait-HizmetDurumu {
                if ($Durum -eq 'Stopped') { return $true }
                return ($script:StartSay -ge 2)
            }

            { Update-KullaniciListesi -Ekle @('yeni.example') } | Should Throw 'Yeni listeyle hizmet başlatılamadı'
            $kurtarilan = @(Read-AlanAdlari @((Join-Path $listeDir 'kullanici.txt')))
            $kurtarilan -contains 'eski.example' | Should Be $true
            $kurtarilan -contains 'yeni.example' | Should Be $false
        } finally {
            $Script:KurulumDizini = $eskiKurulum
            if (Test-Path -LiteralPath $kok) { Remove-Item -LiteralPath $kok -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'JsonModu etkinken Yaz ekrana veya günlüğe yazmaz' {
        $eskiJson = $Script:JsonModu
        try {
            $Script:JsonModu = $true
            Mock Write-Gunluk { throw 'Yazmamalı.' }
            Yaz 'deneme'
            Assert-MockCalled Write-Gunluk -Times 0 -Exactly -Scope It
        } finally {
            $Script:JsonModu = $eskiJson
        }
    }
}

Describe 'Liste kategorileri' {
    function New-KategoriKurulumu {
        $Script:KurulumDizini = Join-Path $TestDrive ('kurulum-' + [Guid]::NewGuid().ToString('N'))
        $Script:VeriDizini = Join-Path $Script:KurulumDizini 'veri'
        $Script:KategoriDosyasi = Join-Path $Script:VeriDizini 'kategoriler.json'
        New-Item -ItemType Directory -Path (Join-Path $Script:KurulumDizini 'listeler'), $Script:VeriDizini -Force | Out-Null
        @('# baslik', 'genel.example', '# [sohbet]', 'sohbet.example', '# [oyun]', '# Oyun yorumu', 'oyun.example', 'cdn-oyun.example') |
            Set-Content (Join-Path $Script:KurulumDizini 'listeler\turkiye.txt') -Encoding UTF8
        @('# Kullanıcı', 'ozel.example') | Set-Content (Join-Path $Script:KurulumDizini 'listeler\kullanici.txt') -Encoding UTF8
    }
    BeforeEach {
        $script:EskiKategoriDegerleri = @($Script:KurulumDizini, $Script:VeriDizini, $Script:KategoriDosyasi)
        Mock Get-Hizmet { $null }
        Mock Baslik { }
        Mock Basari { }
        Mock Yaz { }
    }
    AfterEach {
        $Script:KurulumDizini, $Script:VeriDizini, $Script:KategoriDosyasi = $script:EskiKategoriDegerleri
    }

    It 'başlıkları okur, kapalı kategoriyi atlar ve başlıksız alanları her zaman tutar' {
        New-KategoriKurulumu
        $dosyalar = Get-ListeDosyalari $Script:KurulumDizini
        $k = Get-ListeKategorileri $dosyalar
        @($k.Keys) -join ',' | Should Be 'sohbet,oyun'
        $k['oyun'].Count | Should Be 2
        $alanlar = @(Read-AlanAdlari $dosyalar @('oyun'))
        $alanlar -contains 'oyun.example' | Should Be $false
        $alanlar -contains 'genel.example' | Should Be $true
        $alanlar -contains 'sohbet.example' | Should Be $true
        $alanlar -contains 'ozel.example' | Should Be $true
    }
    It 'kategori kapatınca birleşik listeden çıkarır, açınca geri ekler' {
        New-KategoriKurulumu
        Mock Read-Ayarlar { [pscustomobject]@{ hedefler = @('discord.com') } }
        Set-KategoriDurumu 'OYUN' $false | Should Be $true
        $liste = Get-Content (Join-Path $Script:KurulumDizini 'liste.txt')
        $liste -contains 'oyun.example' | Should Be $false
        $liste -contains 'discord.com' | Should Be $true
        @(Get-KapaliKategoriler) -join ',' | Should Be 'oyun'
        Set-KategoriDurumu 'oyun' $false | Should Be $false
        Set-KategoriDurumu 'oyun' $true | Should Be $true
        (Get-Content (Join-Path $Script:KurulumDizini 'liste.txt')) -contains 'oyun.example' | Should Be $true
        @(Get-KapaliKategoriler).Count | Should Be 0
    }
    It 'kayıtlı test hedefi kategorideyse kapatmayı reddeder' {
        New-KategoriKurulumu
        Mock Read-Ayarlar { [pscustomobject]@{ hedefler = @('www.oyun.example') } }
        { Set-KategoriDurumu 'oyun' $false } | Should Throw 'Kayıtlı test hedefi bu kategoride'
        Test-Path $Script:KategoriDosyasi | Should Be $false
    }
    It 'bilinmeyen veya geçersiz kategori adını reddeder' {
        New-KategoriKurulumu
        Mock Read-Ayarlar { $null }
        { Set-KategoriDurumu 'yok' $false } | Should Throw 'Bilinmeyen kategori'
        { Set-KategoriDurumu '../x' $false } | Should Throw 'Geçersiz kategori adı'
    }
    It 'bozuk kategori dosyası hiçbir kategoriyi kapatmaz' {
        New-KategoriKurulumu
        Mock Uyari { }
        '{"kapali":[1,"../x","oyun"]}' | Set-Content $Script:KategoriDosyasi
        @(Get-KapaliKategoriler) -join ',' | Should Be 'oyun'
        'bozuk' | Set-Content $Script:KategoriDosyasi
        @(Get-KapaliKategoriler).Count | Should Be 0
    }
    It 'depodaki turkiye.txt kategorileri tanımlar' {
        $k = Get-ListeKategorileri @((Join-Path $PSScriptRoot '..\listeler\turkiye.txt'))
        @($k.Keys) -join ',' | Should Be 'sohbet,oyun,okuma'
    }
}

Describe 'bul -Onizleme' {
    It 'ayar kaydetmez, hizmet komutunu değiştirmez ve farkı gösterir' {
        Mock Read-Ayarlar { [pscustomobject]@{ profil = 'modern-9'; arg = '-9'; genel = $false; dns = $null } }
        Mock Invoke-Bul {
            $Kaydetme | Should Be $true
            [pscustomobject]@{ profil = 'modern-5'; arg = '-5'; genel = $false; dns = $null }
        }
        Mock Save-Ayarlar { throw 'Ayar kaydedilmemeli.' }
        Mock Update-HizmetKomutu { throw 'Hizmet komutu değişmemeli.' }
        Mock Baslik { }
        Mock Yaz { }
        Mock Uyari { }
        Mock Basari { }
        $y = Invoke-BulOnizleme -Hedefler @('discord.com')
        $y.profil | Should Be 'modern-5'
        Assert-MockCalled Yaz -Scope It -ParameterFilter { $Metin -match 'modern-9 -> modern-5' }
        Assert-MockCalled Uyari -Scope It -ParameterFilter { $Metin -match 'kur -Hedef discord.com' }
    }
}

Describe 'Depodaki alan adı listeleri' {
    $listeler = @(Get-ChildItem (Join-Path $PSScriptRoot '..\listeler') -Filter *.txt)
    It '<Ad> yalnızca geçerli, tekrarsız alan adları içerir' -TestCases @($listeler | ForEach-Object { @{ Ad = $_.Name; Yol = $_.FullName } }) {
        param($Ad, $Yol)
        $alanlar = @(Get-Content -LiteralPath $Yol -Encoding UTF8 |
            ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ })
        @($alanlar | Where-Object { $_ -cne $_.ToLowerInvariant() }).Count | Should Be 0
        @($alanlar | Where-Object { -not (Test-AlanAdi $_) }).Count | Should Be 0
        @($alanlar | Group-Object | Where-Object Count -gt 1).Count | Should Be 0
        $alanlar.Count | Should BeLessThan 5001
    }
    It 'turkiye.txt güncelleme denetiminin alt sınırını karşılar' {
        @(Get-Content (Join-Path $PSScriptRoot '..\listeler\turkiye.txt') -Encoding UTF8 |
            ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ }).Count | Should BeGreaterThan 2
    }
}

Describe 'Windows PowerShell 5.1 kodlama uyumluluğu' {
    # PS 5.1, BOM'suz UTF-8 betiği ANSI kod sayfasıyla (1252/1254) okur: Türkçe mesajlar bozuk
    # görünür ("duraklatÄ±ldÄ±"), "—" gibi karakterler tırnağa dönüşüp ayrıştırmayı bozar.
    # Bu yüzden ASCII dışı karakter içeren her .ps1 UTF-8 BOM ile başlamalıdır.
    It '<Ad> ASCII dışı karakter içeriyorsa UTF-8 BOM ile başlar' -TestCases @(
        @{ Ad = 'gdpi-tr.ps1' }, @{ Ad = 'scripts\vm-verify.ps1' }, @{ Ad = 'scripts\package-release.ps1' },
        @{ Ad = 'scripts\build-msi.ps1' }, @{ Ad = 'scripts\test-msi.ps1' },
        @{ Ad = 'tests\gdpi-tr.Tests.ps1' }, @{ Ad = 'tests\vm-verify.Tests.ps1' }
    ) {
        param($Ad)
        $baytlar = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot "..\$Ad"))
        $bom = $baytlar.Length -ge 3 -and $baytlar[0] -eq 0xEF -and $baytlar[1] -eq 0xBB -and $baytlar[2] -eq 0xBF
        $asciiDisi = @($baytlar | Where-Object { $_ -gt 0x7F }).Count -gt 0
        if ($asciiDisi) { $bom | Should Be $true }
    }
    # BOM kaldırılırsa da betikler ANSI okumayla ayrışabilmeli (ikinci savunma hattı).
    It '<Ad> ANSI (1252) olarak okunduğunda da ayrışır' -TestCases @(
        @{ Ad = 'gdpi-tr.ps1' }, @{ Ad = 'scripts\vm-verify.ps1' }, @{ Ad = 'scripts\package-release.ps1' },
        @{ Ad = 'scripts\build-msi.ps1' }, @{ Ad = 'scripts\test-msi.ps1' }
    ) {
        param($Ad)
        if ($PSVersionTable.PSEdition -eq 'Core') {
            [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance)
        }
        $baytlar = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot "..\$Ad"))
        $bas = if ($baytlar.Length -ge 3 -and $baytlar[0] -eq 0xEF -and $baytlar[1] -eq 0xBB -and $baytlar[2] -eq 0xBF) { 3 } else { 0 }
        $metin = [Text.Encoding]::GetEncoding(1252).GetString($baytlar, $bas, $baytlar.Length - $bas)
        $hatalar = $null
        [Management.Automation.Language.Parser]::ParseInput($metin, [ref]$null, [ref]$hatalar) | Out-Null
        @($hatalar).Count | Should Be 0
    }
}

Describe 'Ayar geçmişi ve geri-al' {
    BeforeEach {
        $script:EskiAyarYollari = @($Script:AyarDosyasi, $Script:AyarGecmisiDosyasi)
        $dizin = Join-Path $TestDrive ([Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dizin | Out-Null
        $Script:AyarDosyasi = Join-Path $dizin 'ayarlar.json'
        $Script:AyarGecmisiDosyasi = Join-Path $dizin 'ayar-gecmisi.json'
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
    }
    AfterEach {
        $Script:AyarDosyasi, $Script:AyarGecmisiDosyasi = $script:EskiAyarYollari
    }
    function Yeni-Ayar($Profil, $Arg, $Dns = $null) {
        [pscustomobject]@{ profil = $Profil; arg = $Arg; genel = $false; dns = $Dns; hedefler = @('discord.com') }
    }

    It 'yalnızca profil/DNS değişince önceki ayarı geçmişe ekler ve sınırı korur' {
        Save-Ayarlar (Yeni-Ayar 'modern-9' '-9')
        @(Read-AyarGecmisi).Count | Should Be 0
        Save-Ayarlar (Yeni-Ayar 'modern-9' '-9')
        @(Read-AyarGecmisi).Count | Should Be 0
        Save-Ayarlar (Yeni-Ayar 'modern-5' '-5')
        $g = @(Read-AyarGecmisi)
        $g.Count | Should Be 1
        $g[0].ayar.profil | Should Be 'modern-9'
        for ($i = 0; $i -lt 8; $i++) {
            $p = if ($i % 2) { 'modern-5' } else { 'modern-9' }
            Save-Ayarlar (Yeni-Ayar $p ('-' + $p.Substring(7)))
        }
        @(Read-AyarGecmisi).Count | Should Be $Script:AyarGecmisiSiniri
    }
    It 'geri-al önceki profili hedefleri koruyarak uygular' {
        $dns = [pscustomobject]@{ Ad = 'Quad9 (filtresiz)'; V4 = '9.9.9.10'; V6 = '2620:fe::10'; Port = 9953; V6Etkin = $false }
        Save-Ayarlar (Yeni-Ayar 'modern-9' '-9' $dns)
        $yeni = Yeni-Ayar 'modern-5' '-5'
        $yeni.hedefler = @('ornek.com')
        Save-Ayarlar $yeni
        Mock Update-HizmetKomutu { $script:Uygulanan = $Ayar }
        Invoke-GeriAl | Should Be $true
        $script:Uygulanan.profil | Should Be 'modern-9'
        $script:Uygulanan.dns.V4 | Should Be '9.9.9.10'
        @($script:Uygulanan.hedefler) -join ',' | Should Be 'ornek.com'
    }
    It 'dönülecek farklı ayar yoksa hizmete dokunmaz' {
        Save-Ayarlar (Yeni-Ayar 'modern-9' '-9')
        Mock Update-HizmetKomutu { throw 'Hizmet değişmemeli.' }
        Invoke-GeriAl | Should Be $false
        Assert-MockCalled Update-HizmetKomutu -Times 0 -Exactly -Scope It
    }
    It 'geçmişteki geçersiz profili uygulamaz' {
        Save-Ayarlar (Yeni-Ayar 'modern-9' '-9')
        Save-Json ([pscustomobject]@{ kayitlar = @([pscustomobject]@{ tarih = '2026-12-01T10:00:00'; ayar = (Yeni-Ayar 'kotu' '--evil') }) }) $Script:AyarGecmisiDosyasi
        Mock Update-HizmetKomutu { throw 'Hizmet değişmemeli.' }
        { Invoke-GeriAl } | Should Throw
        Assert-MockCalled Update-HizmetKomutu -Times 0 -Exactly -Scope It
    }
}

Describe 'test -Json ve durum kategorileri' {
    It 'Get-TestSonuclari hedef ve kontrol sonuçlarını ekrana yazmadan döndürür' {
        Mock Invoke-HttpsOlcum { [pscustomobject]@{ Alan = $Alan; Erisim = ($Alan -ne 'engelli.example'); HttpKodu = '200'; Durum = 'x'; Aciklama = 'y' } }
        Mock Write-HttpsSonucu { throw 'Ekrana yazılmamalı.' }
        $r = @(Get-TestSonuclari @('engelli.example', 'engelli.example'))
        @($r | Where-Object Tur -eq 'hedef').Count | Should Be 1
        ($r | Where-Object Tur -eq 'hedef').Erisim | Should Be $false
        @($r | Where-Object Tur -eq 'kontrol').Count | Should Be @($Script:KontrolSiteleri).Count
    }
    It 'durum -Json kapalı kategorileri gösterir, okuma uyarısını çıktıya karıştırmaz' {
        Mock Get-GdpiHizmetBilgisi { $null }
        Mock Read-Ayarlar { }
        Mock Read-OlcumGecmisi { @() }
        Mock Read-BekciDurumu { [pscustomobject]@{ sonDegisiklik = $null } }
        Mock Read-Json { throw 'bozuk' } -ParameterFilter { $Yol -eq $Script:KategoriDosyasi }
        Mock Uyari { throw 'Uyari doğrudan yazılmamalı.' }
        $d = Get-DurumOzeti
        @($d.KapaliKategoriler).Count | Should Be 0
        @($d.Uyarilar | Where-Object { $_ -match 'Kategori ayarı okunamadı' }).Count | Should Be 1
    }
}

Describe 'Kullanıcı klasöründe bağlantı koruması' {
    BeforeEach {
        Mock Test-YonetimSureci { $false }
        $Script:EskiOlcumDosyasi = $Script:OlcumDosyasi
        $kok = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $Script:BaglantiHedefi = Join-Path $kok 'baska-yer'
        New-Item -ItemType Directory -Path $Script:BaglantiHedefi -Force | Out-Null
        $baglanti = Join-Path $kok 'GoodbyeDPI-TR'
        # Windows'ta junction yönetici yetkisi istemez; diğer sistemlerde sembolik bağlantı kullanılır.
        $tur = if ($env:OS -eq 'Windows_NT') { 'Junction' } else { 'SymbolicLink' }
        New-Item -ItemType $tur -Path $baglanti -Value $Script:BaglantiHedefi | Out-Null
        $Script:OlcumDosyasi = Join-Path $baglanti 'olcumler.json'
    }
    AfterEach {
        $Script:OlcumDosyasi = $Script:EskiOlcumDosyasi
    }

    It 'bağlantı olmayan klasörü yönlendirmeli saymaz' {
        $Script:OlcumDosyasi = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\GoodbyeDPI-TR\olcumler.json')
        New-Item -ItemType Directory -Path (Split-Path $Script:OlcumDosyasi) -Force | Out-Null
        Test-KullaniciYoluYonlendirmeli @($Script:OlcumDosyasi) | Should Be $false
    }

    It 'bağlantılı klasöre ölçüm yazmaz' {
        Test-KullaniciYoluYonlendirmeli @($Script:OlcumDosyasi) | Should Be $true
        $kayit = [pscustomobject]@{ Zaman = '2026-01-01T00:00:00Z'; Tekrar = 3; Hizmet = 'Running'; Profil = 'modern-9'; Hedefler = @() }
        { Add-OlcumKaydi $kayit } | Should Throw 'bağlantı'
        @(Get-ChildItem -LiteralPath $Script:BaglantiHedefi -Force).Count | Should Be 0
    }

    It 'sürüm önbelleğini bağlantılı klasöre yazmaz' {
        Save-SurumOnbellegi 'v1.2.3' $true
        @(Get-ChildItem -LiteralPath $Script:BaglantiHedefi -Force).Count | Should Be 0
    }

    It 'kaldir -Temizle bağlantının hedefindeki dosyaları silmez' {
        '[]' | Set-Content (Join-Path $Script:BaglantiHedefi 'olcumler.json')
        $eski = @($Script:KurulumDizini, $Script:EskiVeriDizini, $Script:Kisayol, $Script:KaldirmaAnahtari)
        $Script:KurulumDizini = Join-Path $TestDrive 'yok-kurulum'
        $Script:EskiVeriDizini = Join-Path $TestDrive 'yok-eski'
        $Script:Kisayol = Join-Path $TestDrive 'yok-kisayol'
        $Script:KaldirmaAnahtari = Join-Path $TestDrive 'yok-anahtar'
        try {
            Mock Assert-KurulumSilmeYolu { }
            Mock Remove-Hizmet { $false }
            Mock Get-BekciGorevi { }
            Mock Baslik { }
            Mock Yaz { }
            Mock Basari { }
            Mock Uyari { }
            Invoke-Kaldir -Temizle
            Test-Path (Join-Path $Script:BaglantiHedefi 'olcumler.json') | Should Be $true
            Assert-MockCalled Uyari -ParameterFilter { $Metin -like '*bağlantı*' } -Times 1 -Exactly
        } finally {
            $Script:KurulumDizini, $Script:EskiVeriDizini, $Script:Kisayol, $Script:KaldirmaAnahtari = $eski
        }
    }
}

Describe 'gunluk' {
    BeforeEach {
        $Script:EskiGunluk = $Script:GunlukDosyasi
        $Script:GunlukDosyasi = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '.log')
    }
    AfterEach {
        $Script:GunlukDosyasi = $Script:EskiGunluk
    }

    It 'günlük yoksa boş döner ve bunu söyler' {
        @(Get-GunlukSatirlari 10).Count | Should Be 0
        Mock Baslik { }
        Mock Yaz { }
        Invoke-Gunluk -Son 10
        Assert-MockCalled Yaz -ParameterFilter { $Metin -like '*henüz yok*' } -Times 1 -Exactly
    }

    It 'yalnızca son N satırı sırasıyla döndürür' {
        Set-Content -LiteralPath $Script:GunlukDosyasi -Value @(1..30 | ForEach-Object { "2026-01-01 00:00:00 satir $_" }) -Encoding UTF8
        $satirlar = @(Get-GunlukSatirlari 3)
        $satirlar.Count | Should Be 3
        $satirlar[0] | Should Be '2026-01-01 00:00:00 satir 28'
        $satirlar[2] | Should Be '2026-01-01 00:00:00 satir 30'
    }

    It 'hizmeti durduran satırları vurgular' {
        Set-Content -LiteralPath $Script:GunlukDosyasi -Value @('2026-01-01 00:00:00 Denetim tamam', '2026-01-01 00:15:00 Hizmet interneti bozuyor; durduruldu') -Encoding UTF8
        Mock Baslik { }
        Mock Yaz { }
        Invoke-Gunluk -Son 50
        Assert-MockCalled Yaz -ParameterFilter { $Metin -like '*durduruldu*' -and $Renk -eq 'Yellow' } -Times 1 -Exactly
        Assert-MockCalled Yaz -ParameterFilter { $Metin -like '*Denetim tamam*' -and $Renk -eq 'Gray' } -Times 1 -Exactly
    }
}

Describe 'profil-paylas' {
    $tarih = [datetime]'2026-12-07'
    It 'İSS formunu yalnızca İSS, AS ve profil ile doldurur' {
        $ayar = [pscustomobject]@{ profil = 'modern-5'; iss = 'Türk Telekom'; asn = 9121; dns = [pscustomobject]@{ V4 = '1.1.1.1' }; hedefler = @('gizli.example') }
        $url = Get-ProfilPaylasimUrl $ayar $tarih
        $url | Should Match '^https://github\.com/Bluetwinklez/goodbyedpi-tr/issues/new\?template=iss-profil\.yml&'
        $url | Should Match '&profil=modern-5&'
        $url | Should Match '&tarih=2026-12-07$'
        [Uri]::UnescapeDataString($url) | Should Match ('iss=T' + [char]0x00FC + 'rk Telekom \(AS9121\)')
        $url | Should Not Match '1\.1\.1\.1'
        $url | Should Not Match 'gizli'
    }
    It 'İSS bilinmiyorsa yine de bağlantı üretir' {
        $url = Get-ProfilPaylasimUrl ([pscustomobject]@{ profil = 'modern-9' }) $tarih
        $url | Should Match '&iss=Bilinmiyor&'
    }
    It 'profil yoksa veya geçersizse reddeder' {
        { Get-ProfilPaylasimUrl $null $tarih } | Should Throw 'bul'
        { Get-ProfilPaylasimUrl ([pscustomobject]@{ profil = 'a&b=c' }) $tarih } | Should Throw 'geçersiz'
    }
    It 'İSS adındaki ayırıcıları kodlar, soruya alan eklenemez' {
        $url = Get-ProfilPaylasimUrl ([pscustomobject]@{ profil = 'modern-5'; iss = 'A&labels=x#y'; asn = 'bad' }) $tarih
        $url | Should Match 'iss=A%26labels%3Dx%23y&'
        $url | Should Not Match 'AS'
    }
}

Describe 'neden (engel teşhisi)' {
    function Sonuc([int]$Kod, [string]$Http = '000') { Get-HttpsSonucu 'site.example' $Http $Kod }

    It 'site açılıyorsa engel yok der' {
        (Get-EngelTeshisi (Sonuc 0 '200') $null $true $false).Tur | Should Be 'engel-yok'
    }
    It 'genel internet yoksa teşhis yapmaz' {
        (Get-EngelTeshisi (Sonuc 7) (Sonuc 7) $false $false).Tur | Should Be 'internet-yok'
    }
    It 'sistem DNS başarısız, DoH başarılıysa DNS engeli der' {
        $t = Get-EngelTeshisi (Sonuc 6) (Sonuc 0 '200') $true $false
        $t.Tur | Should Be 'dns'
        $t.Oneri | Should Match 'bul'
    }
    It 'DoH ile TLS kesiliyorsa DPI engeli, hizmet açıksa başka profil önerir' {
        (Get-EngelTeshisi (Sonuc 35) (Sonuc 35) $true $false).Tur | Should Be 'dpi'
        (Get-EngelTeshisi (Sonuc 56) (Sonuc 56) $true $false).Tur | Should Be 'dpi'
        (Get-EngelTeshisi (Sonuc 35) (Sonuc 35) $true $true).Oneri | Should Match 'Onizleme'
    }
    It 'DoH ile TCP kurulamıyorsa IP engeli der ve VPN gerektiğini söyler' {
        $t = Get-EngelTeshisi (Sonuc 7) (Sonuc 7) $true $true
        $t.Tur | Should Be 'ip'
        $t.Oneri | Should Match 'VPN'
        (Get-EngelTeshisi (Sonuc 28) (Sonuc 28) $true $true).Tur | Should Be 'ip'
    }
    It 'TCP kurulduktan sonraki zaman aşımını DPI sayar, VPN önermez' {
        $tls = Get-HttpsSonucu 'site.example' '000' 28 '0.153000'
        $tls.Durum | Should Be 'tls'
        (Get-HttpsSonucu 'site.example' '000' 28 '0.000000').Durum | Should Be 'zaman-asimi'
        (Get-HttpsSonucu 'site.example' '000' 28 'bozuk').Durum | Should Be 'zaman-asimi'
        $t = Get-EngelTeshisi $tls $tls $true $true
        $t.Tur | Should Be 'dpi'
        $t.Oneri | Should Not Match 'VPN'
    }
    It 'curl çıktısındaki bağlantı süresini okur' {
        function Sahte-TlsCurl { $global:LASTEXITCODE = 28; '000|0.081' }
        Mock Get-Curl { 'Sahte-TlsCurl' }
        try {
            (Invoke-HttpsOlcum 'site.example').Durum | Should Be 'tls'
        } finally {
            # CI adımı son $LASTEXITCODE ile çıkar; sahte curl'ün 28'i sızmasın.
            $global:LASTEXITCODE = 0
        }
    }
    It 'liste modunda site listede değilse alan-ekle önerir' {
        $t = Get-EngelTeshisi (Sonuc 35) (Sonuc 35) $true $true $false
        $t.Tur | Should Be 'dpi'
        $t.Oneri | Should Match 'alan-ekle -Hedef site.example'
        (Get-EngelTeshisi (Sonuc 35) (Sonuc 35) $true $false $false).Oneri | Should Match 'kur'
    }
    It 'liste kapsamını alt alan adlarıyla ve genel kapsamla değerlendirir' {
        $liste = @('discord.com', 'x.example')
        $ayar = [pscustomobject]@{ genel = $false }
        Test-ListeKapsami 'cdn.discord.com' $ayar $liste | Should Be $true
        Test-ListeKapsami 'Discord.com' $ayar $liste | Should Be $true
        Test-ListeKapsami 'notdiscord.com' $ayar $liste | Should Be $false
        Test-ListeKapsami 'baska.example' $ayar $liste | Should Be $false
        Test-ListeKapsami 'baska.example' ([pscustomobject]@{ genel = $true }) $liste | Should Be $true
        Test-ListeKapsami 'baska.example' $null $liste | Should Be $true
        Test-ListeKapsami 'baska.example' $ayar $null | Should Be $true
    }
    It 'sertifika hatasını araya girme, DoH ile de çözülemeyen adı alan-yok sayar' {
        (Get-EngelTeshisi (Sonuc 60) (Sonuc 60) $true $false).Tur | Should Be 'araya-girme'
        (Get-EngelTeshisi (Sonuc 6) (Sonuc 6) $true $false).Tur | Should Be 'alan-yok'
    }
    It 'DoH yoksa belirsiz kalır' {
        (Get-EngelTeshisi (Sonuc 35) $null $true $false).Tur | Should Be 'belirsiz'
    }
    It 'site açılıyorsa DoH ile ikinci ölçüm yapmaz' {
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ State = 'Running' } }
        Mock Test-AgVar { $true }
        Mock Find-Doh { 'https://doh.example/dns-query' }
        Mock Invoke-HttpsOlcum { Get-HttpsSonucu $Alan '200' 0 }
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Invoke-Neden @('a.example', 'a.example')
        Assert-MockCalled Invoke-HttpsOlcum -Times 1 -Exactly -Scope It
        Assert-MockCalled Basari -Times 1 -Exactly -Scope It
    }
}

Describe 'kaldir -Temizle' {
    It 'ölçüm geçmişini yalnızca -Temizle ile siler' {
        $eski = @($Script:KurulumDizini, $Script:EskiVeriDizini, $Script:Kisayol, $Script:KaldirmaAnahtari, $Script:OlcumDosyasi)
        $Script:KurulumDizini = Join-Path $TestDrive 'yok-kurulum'
        $Script:EskiVeriDizini = Join-Path $TestDrive 'yok-eski'
        $Script:Kisayol = Join-Path $TestDrive 'yok-kisayol'
        $Script:KaldirmaAnahtari = Join-Path $TestDrive 'yok-anahtar'
        $Script:OlcumDosyasi = Join-Path $TestDrive 'kullanici\GoodbyeDPI-TR\olcumler.json'
        try {
            New-Item -ItemType Directory -Path (Split-Path $Script:OlcumDosyasi) -Force | Out-Null
            '[]' | Set-Content $Script:OlcumDosyasi
            Mock Assert-KurulumSilmeYolu { }
            Mock Remove-Hizmet { $false }
            Mock Get-BekciGorevi { }
            Mock Baslik { }
            Mock Yaz { }
            Mock Basari { }
            Invoke-Kaldir
            Test-Path $Script:OlcumDosyasi | Should Be $true
            Invoke-Kaldir -Temizle
            Test-Path $Script:OlcumDosyasi | Should Be $false
            Test-Path (Split-Path $Script:OlcumDosyasi) | Should Be $false
        } finally {
            $Script:KurulumDizini, $Script:EskiVeriDizini, $Script:Kisayol, $Script:KaldirmaAnahtari, $Script:OlcumDosyasi = $eski
        }
    }
}

Describe 'Yükseltilmiş süreç yolları' {
    It 'modül arama yolunda yalnızca sistem klasörleri kalır' {
        $eski = @($env:PSModulePath, $Script:WindowsMu)
        try {
            $Script:WindowsMu = $true
            $env:PSModulePath = 'C:\Users\u\Documents\WindowsPowerShell\Modules;C:\kotu'
            Reset-ModulYolu
            $env:PSModulePath | Should Not Match 'Users|kotu'
            ($env:PSModulePath -split ';')[0] | Should Be (Join-Path $PSHOME 'Modules')
        } finally {
            $env:PSModulePath, $Script:WindowsMu = $eski
        }
    }
    It 'Windows dışında modül yoluna dokunmaz' {
        $eski = @($env:PSModulePath, $Script:WindowsMu)
        try {
            $Script:WindowsMu = $false
            $env:PSModulePath = 'x'
            Reset-ModulYolu
            $env:PSModulePath | Should Be 'x'
        } finally {
            $env:PSModulePath, $Script:WindowsMu = $eski
        }
    }
    It 'kurulum ve kısayol yolları ortam değişkeninden okunmaz' {
        $kaynak = Get-Content (Join-Path $PSScriptRoot '..\gdpi-tr.ps1') -Raw
        $kaynak -match 'Join-Path \$env:Program(Files|Data)' | Should Be $false
        if ($env:OS -eq 'Windows_NT') {
            $Script:KurulumDizini | Should Be (Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'GoodbyeDPI-TR')
        }
    }
    It '32 bit denetimi -Json dalından önce çalışır' {
        $kaynak = Get-Content (Join-Path $PSScriptRoot '..\gdpi-tr.ps1') -Raw
        $kaynak.IndexOf('Is64BitProcess') | Should BeLessThan $kaynak.IndexOf('if ($Json) {')
    }
}

Describe 'yedekle ve geri-yukle' {
    function New-YedekKurulumu {
        $Script:KurulumDizini = Join-Path $TestDrive ('yedek-' + [Guid]::NewGuid().ToString('N'))
        $Script:VeriDizini = Join-Path $Script:KurulumDizini 'veri'
        $Script:KategoriDosyasi = Join-Path $Script:VeriDizini 'kategoriler.json'
        $Script:AyarDosyasi = Join-Path $Script:VeriDizini 'ayarlar.json'
        $Script:AyarGecmisiDosyasi = Join-Path $Script:VeriDizini 'ayar-gecmisi.json'
        New-Item -ItemType Directory -Path (Join-Path $Script:KurulumDizini 'listeler'), $Script:VeriDizini -Force | Out-Null
        @('# [sohbet]', 'sohbet.example', '# [oyun]', 'oyun.example') |
            Set-Content (Join-Path $Script:KurulumDizini 'listeler\turkiye.txt') -Encoding UTF8
        @('# Kullanıcı', 'ozel.example') | Set-Content (Join-Path $Script:KurulumDizini 'listeler\kullanici.txt') -Encoding UTF8
        $dns = [pscustomobject]@{ Ad = 'Quad9 (filtresiz)'; V4 = '9.9.9.10'; V6 = '2620:fe::10'; Port = 9953; V6Etkin = $false }
        Save-Json ([pscustomobject]@{ profil = 'modern-9'; arg = '-9'; dns = $dns; genel = $false; hedefler = @('discord.com'); iss = 'Gizli ISS'; asn = '9121' }) $Script:AyarDosyasi
        '{"kapali":["oyun"]}' | Set-Content $Script:KategoriDosyasi
    }
    function Write-YedekJson($Nesne) {
        $yol = Join-Path $TestDrive ([Guid]::NewGuid().ToString('N') + '.json')
        [IO.File]::WriteAllText($yol, ($Nesne | ConvertTo-Json -Depth 5))
        return $yol
    }
    function New-YedekNesnesi {
        [pscustomobject]@{
            bicim = 'goodbyedpi-tr-yedek'; surum = 1; uygulama = '1.2.0'; tarih = '2026-12-01T10:00:00'
            ayar = [pscustomobject]@{ profil = 'modern-5'; dns = $null; genel = $false; hedefler = @('ornek.com') }
            kullanici = @('yeni.example'); kapali = @('sohbet')
        }
    }
    BeforeEach {
        $script:EskiYedekDegerleri = @($Script:KurulumDizini, $Script:VeriDizini, $Script:KategoriDosyasi, $Script:AyarDosyasi, $Script:AyarGecmisiDosyasi)
        Mock Get-Hizmet { $null }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto'; State = 'Running'; PathName = 'x' } }
        Mock Baslik { }
        Mock Basari { }
        Mock Yaz { }
        Mock Uyari { }
    }
    AfterEach {
        $Script:KurulumDizini, $Script:VeriDizini, $Script:KategoriDosyasi, $Script:AyarDosyasi, $Script:AyarGecmisiDosyasi = $script:EskiYedekDegerleri
    }

    It 'yedek tercihleri içerir, İSS bilgisini içermez ve var olan dosyanın üzerine yazmaz' {
        New-YedekKurulumu
        $yol = Join-Path $TestDrive ([Guid]::NewGuid().ToString('N') + '.json')
        Invoke-Yedekle -Dosya $yol | Should Be $yol
        $metin = [IO.File]::ReadAllText($yol)
        $metin -match 'Gizli ISS' | Should Be $false
        $metin -match '9121' | Should Be $false
        $y = ConvertFrom-Json $metin
        $y.bicim | Should Be 'goodbyedpi-tr-yedek'
        $y.ayar.profil | Should Be 'modern-9'
        $y.ayar.dns.V4 | Should Be '9.9.9.10'
        @($y.kullanici) -join ',' | Should Be 'ozel.example'
        @($y.kapali) -join ',' | Should Be 'oyun'
        { Invoke-Yedekle -Dosya $yol } | Should Throw 'üzerine yazılmaz'
    }
    It 'yedeği kendi ürettiği dosyadan doğrulayıp aynen geri okur' {
        New-YedekKurulumu
        $yol = Invoke-Yedekle -Dosya (Join-Path $TestDrive ([Guid]::NewGuid().ToString('N') + '.json'))
        $g = Read-YedekDosyasi $yol
        $g.Profil | Should Be 'modern-9'
        $g.Arg | Should Be '-9'
        $g.Dns.Port | Should Be 9953
        @($g.Kapali) -join ',' | Should Be 'oyun'
        @($g.Uyarilar).Count | Should Be 0
    }
    It 'listeleri ve profili uygular, hedefi içeren kategoriyi açık bırakır' {
        New-YedekKurulumu
        $y = New-YedekNesnesi
        $y.ayar.hedefler = @('sohbet.example')
        Mock Update-HizmetKomutu { $script:YuklenenAyar = $Ayar }
        Invoke-GeriYukle -Dosya (Write-YedekJson $y) | Should Be $true
        $script:YuklenenAyar.profil | Should Be 'modern-5'
        $script:YuklenenAyar.arg | Should Be '-5'
        $script:YuklenenAyar.dns | Should Be $null
        $script:YuklenenAyar.iss | Should Be 'Gizli ISS'
        $kullanici = Get-Content (Join-Path $Script:KurulumDizini 'listeler\kullanici.txt')
        $kullanici -contains 'yeni.example' | Should Be $true
        $kullanici -contains 'ozel.example' | Should Be $false
        @(Get-KapaliKategoriler).Count | Should Be 0
        $liste = Get-Content (Join-Path $Script:KurulumDizini 'liste.txt')
        $liste -contains 'oyun.example' | Should Be $true
        $liste -contains 'yeni.example' | Should Be $true
        Assert-MockCalled Uyari -Scope It -ParameterFilter { $Metin -match 'açık bırakıldı: sohbet' }
    }
    It '-Onizleme hiçbir şeyi değiştirmez' {
        New-YedekKurulumu
        $once = [IO.File]::ReadAllText((Join-Path $Script:KurulumDizini 'listeler\kullanici.txt'))
        Mock Update-HizmetKomutu { throw 'Hizmet değişmemeli.' }
        Invoke-GeriYukle -Dosya (Write-YedekJson (New-YedekNesnesi)) -Onizleme | Should Be $false
        [IO.File]::ReadAllText((Join-Path $Script:KurulumDizini 'listeler\kullanici.txt')) | Should Be $once
        Test-Path (Join-Path $Script:KurulumDizini 'liste.txt') | Should Be $false
        @(Get-KapaliKategoriler) -join ',' | Should Be 'oyun'
    }
    It 'duraklatılmış hizmette listelere dokunmadan reddeder' {
        New-YedekKurulumu
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Disabled'; State = 'Stopped'; PathName = 'x' } }
        Mock Update-HizmetKomutu { throw 'Hizmet değişmemeli.' }
        { Invoke-GeriYukle -Dosya (Write-YedekJson (New-YedekNesnesi)) } | Should Throw 'Hiçbir şey değişmedi'
        (Get-Content (Join-Path $Script:KurulumDizini 'listeler\kullanici.txt')) -contains 'ozel.example' | Should Be $true
    }
    It 'tanımsız profili, yabancı biçimi ve yeni biçim sürümünü reddeder' {
        New-YedekKurulumu
        Mock Update-HizmetKomutu { throw 'Hizmet değişmemeli.' }
        $y = New-YedekNesnesi; $y.ayar.profil = '-9 --dns-addr 6.6.6.6'
        { Invoke-GeriYukle -Dosya (Write-YedekJson $y) } | Should Throw 'tanımlı değil: (geçersiz ad)'
        $y = New-YedekNesnesi; $y.bicim = 'baska'
        { Read-YedekDosyasi (Write-YedekJson $y) } | Should Throw 'yedeği değil'
        $y = New-YedekNesnesi; $y.surum = 2
        { Read-YedekDosyasi (Write-YedekJson $y) } | Should Throw 'desteklenmiyor'
        $y = New-YedekNesnesi; $y.surum = '1'
        { Read-YedekDosyasi (Write-YedekJson $y) } | Should Throw 'desteklenmiyor'
        $y = New-YedekNesnesi; $y.ayar.genel = 'true'
        { Read-YedekDosyasi (Write-YedekJson $y) } | Should Throw 'kapsam'
        (Get-Content (Join-Path $Script:KurulumDizini 'listeler\kullanici.txt')) -contains 'ozel.example' | Should Be $true
    }
    It 'komut satırına sızabilecek alan adlarını atlar, DNS''i yalnızca sabit tablodan alır' {
        $y = New-YedekNesnesi
        $y.kullanici = @('iyi.example', 'kotu.example --set-ttl 1', 'a.com"&calc', 42, 'IYI.example')
        $y.ayar.hedefler = @('ornek.com', '..\..\x')
        $y.ayar | Add-Member dns ([pscustomobject]@{ V4 = '9.9.9.10'; V6 = '6.6.6.6'; Port = 53; V6Etkin = $true }) -Force
        $y.kapali = @('oyun', '../x', 7)
        $g = Read-YedekDosyasi (Write-YedekJson $y)
        @($g.Kullanici) -join ',' | Should Be 'iyi.example'
        @($g.Hedefler) -join ',' | Should Be 'ornek.com'
        @($g.Kapali) -join ',' | Should Be 'oyun'
        $g.Dns.Port | Should Be 9953
        $g.Dns.V6 | Should Be '2620:fe::10'
        $g.Dns.V6Etkin | Should Be $true
        @($g.Uyarilar).Count | Should Be 2

        $y.ayar.dns = [pscustomobject]@{ V4 = '6.6.6.6'; Port = 53 }
        $g = Read-YedekDosyasi (Write-YedekJson $y)
        $g.Dns | Should Be $null
        $g.DnsKoru | Should Be $true
    }
    It 'sınırları aşan veya bozuk dosyayı reddeder' {
        $y = New-YedekNesnesi
        $y.ayar.hedefler = @(1..21 | ForEach-Object { "h$_.example" })
        { Read-YedekDosyasi (Write-YedekJson $y) } | Should Throw 'çok fazla test hedefi'
        $buyuk = Join-Path $TestDrive 'buyuk.json'
        [IO.File]::WriteAllText($buyuk, ('{"x":"' + ('a' * 1100000) + '"}'))
        { Read-YedekDosyasi $buyuk } | Should Throw 'çok büyük'
        $bozuk = Join-Path $TestDrive 'bozuk.json'
        [IO.File]::WriteAllText($bozuk, '[1,2]')
        { Read-YedekDosyasi $bozuk } | Should Throw 'geçerli JSON değil'
        { Read-YedekDosyasi (Join-Path $TestDrive 'yok.json') } | Should Throw 'bulunamadı'
        { Read-YedekDosyasi '' } | Should Throw '-Dosya'
    }
}

Describe 'Bekçi eski durdurma kaydı' {
    It 'hizmet bekçi dışında açılmışsa kaydı temizler ve hedefleri yeniden denetler' {
        $script:EskiKayit = [pscustomobject]@{
            ardisikHata = 99; sonYenidenBul = (Get-Date).ToString('s'); durduruldu = (Get-Date).AddHours(-1).ToString('s'); durdurmaNedeni = 'internet'
            sonListe = (Get-Date).ToString('s'); sonListeDeneme = (Get-Date).ToString('s'); sonCokusKurtarma = $null; sonDegisiklik = $null
        }
        Mock Get-Hizmet { [pscustomobject]@{ Status = 'Running' } }
        Mock Get-GdpiHizmetBilgisi { [pscustomobject]@{ StartMode = 'Auto'; State = 'Running' } }
        Mock Read-Ayarlar { [pscustomobject]@{ dns = $null; hedefler = @('x.example') } }
        Mock Read-BekciDurumu { $script:EskiKayit }
        Mock Save-Json { }
        Mock Yaz { }
        Mock Test-AgVar { $true }
        Mock Test-Internet { $true }
        Mock Test-Hedefler { @{ 'x.example' = $true } }
        Mock Invoke-Bul { throw 'Profil aranmamalı.' }
        Mock Update-HizmetKomutu { throw 'Hizmet yeniden başlatılmamalı.' }
        $sessiz = $Script:Sessiz
        try {
            Invoke-Bekci
        } finally {
            $Script:Sessiz = $sessiz
        }
        $script:EskiKayit.durduruldu | Should BeNullOrEmpty
        $script:EskiKayit.durdurmaNedeni | Should BeNullOrEmpty
        $script:EskiKayit.ardisikHata | Should Be 0
        Assert-MockCalled Test-Hedefler -Times 1 -Exactly -Scope It
    }
}

Describe 'alan-sil www. satırları' {
    It 'www. ile kaydedilmiş satırı aynı alan adıyla siler' {
        $eski = $Script:KurulumDizini
        $Script:KurulumDizini = Join-Path $TestDrive ('www-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $Script:KurulumDizini 'listeler') -Force | Out-Null
        @('# Kullanıcı', 'www.ornek.com', 'kalan.example') | Set-Content (Join-Path $Script:KurulumDizini 'listeler\kullanici.txt') -Encoding UTF8
        try {
            Mock Get-Hizmet { $null }
            Mock Read-Ayarlar { $null }
            Update-KullaniciListesi -Sil @('www.ornek.com') | Should Be $true
            $kalan = Get-Content (Join-Path $Script:KurulumDizini 'listeler\kullanici.txt')
            $kalan -contains 'www.ornek.com' | Should Be $false
            $kalan -contains 'kalan.example' | Should Be $true
        } finally {
            $Script:KurulumDizini = $eski
        }
    }
}

Describe 'MSI paketindeki resmi zip' {
    BeforeEach {
        $script:EskiKaynak = $Script:KaynakDizini
        $script:EskiVeri = $Script:VeriDizini
        $script:EskiSha = $Script:Paket.Sha256
        $kok = Join-Path $TestDrive ('paket-' + [Guid]::NewGuid().ToString('N'))
        $Script:KaynakDizini = Join-Path $kok 'kaynak'
        $Script:VeriDizini = Join-Path $kok 'veri'
        $ic = Join-Path $kok ('zip\' + $Script:Paket.Klasor + '\x86_64')
        New-Item -ItemType Directory -Force -Path $ic, (Join-Path $Script:KaynakDizini 'paket') | Out-Null
        Set-Content -LiteralPath (Join-Path $ic 'goodbyedpi.exe') -Value 'deneme'
        $script:PaketZip = Join-Path $Script:KaynakDizini ('paket\' + $Script:Paket.Klasor + '.zip')
        Compress-Archive -LiteralPath (Join-Path $kok ('zip\' + $Script:Paket.Klasor)) -DestinationPath $script:PaketZip
        $Script:Paket.Sha256 = (Get-FileHash -LiteralPath $script:PaketZip -Algorithm SHA256).Hash
    }
    AfterEach {
        $Script:KaynakDizini = $script:EskiKaynak
        $Script:VeriDizini = $script:EskiVeri
        $Script:Paket.Sha256 = $script:EskiSha
    }

    It 'hash''i sabitle aynı olan paket zip''ini verir' {
        Get-PaketZipi | Should Be $script:PaketZip
    }

    It 'hash''i tutmayan paket zip''ini kullanmaz' {
        Mock Uyari { }
        $Script:Paket.Sha256 = '0' * 64
        Get-PaketZipi | Should BeNullOrEmpty
        Assert-MockCalled Uyari -Times 1 -Exactly -Scope It
    }

    It 'paket klasörü yoksa hiçbir şey vermez' {
        Remove-Item -LiteralPath $script:PaketZip -Force
        Get-PaketZipi | Should BeNullOrEmpty
    }

    It 'Get-Ikililer paketteki zip''i indirmeden açar' {
        Mock Get-Mimari { 'x86_64' }
        Mock Invoke-WebRequest { throw 'Paket varken indirilmemeli.' }
        $script:HashCagrisi = 0
        Mock Test-IkiliHashleri { $script:HashCagrisi++; $script:HashCagrisi -gt 1 }
        $bin = Get-Ikililer
        $bin | Should Be (Join-Path $Script:VeriDizini ('onbellek\' + $Script:Paket.Klasor + '\x86_64'))
        Test-Path -LiteralPath (Join-Path $bin 'goodbyedpi.exe') | Should Be $true
        Assert-MockCalled Invoke-WebRequest -Times 0 -Exactly -Scope It
    }
}

Describe 'guncelle (MSI)' {
    BeforeEach {
        $script:EskiSurum = $Script:Surum
        $Script:Surum = '1.1.1'
        Mock Baslik { }
        Mock Yaz { }
        Mock Basari { }
        Mock Uyari { }
        $script:MsiIcerik = [Text.Encoding]::ASCII.GetBytes('sahte msi')
        $sha = [Security.Cryptography.SHA256]::Create()
        $script:MsiOzet = ([BitConverter]::ToString($sha.ComputeHash($script:MsiIcerik))).Replace('-', '').ToLowerInvariant()
        $sha.Dispose()
        $script:Indirilen = @()
        Mock Invoke-GuncellemeIndirmesi {
            param($Url, $Hedef, $EnFazlaBayt)
            $script:Indirilen += $Url
            if ($Url -like '*/SHA256SUMS.txt') {
                [IO.File]::WriteAllText($Hedef, "$($script:MsiOzet)  goodbyedpi-tr-1.2.0-windows-x64.msi`n0000000000000000000000000000000000000000000000000000000000000000  GoodbyeDPI-TR-v1.2.0.zip`n")
            } else {
                [IO.File]::WriteAllBytes($Hedef, $script:MsiIcerik)
            }
        }
        Mock Test-MsiKimligi { $true }
        Mock Invoke-Msiexec { 0 }
    }
    AfterEach {
        $Script:Surum = $script:EskiSurum
    }

    It 'özet dosyasından yalnızca adı tam tutan tek satırı alır' {
        $a = 'a' * 64; $b = 'B' * 64
        $metin = "$a  goodbyedpi-tr-1.2.0-windows-x64.msi`r`n$b *diger.msi`n"
        Get-OzetDegeri $metin 'goodbyedpi-tr-1.2.0-windows-x64.msi' | Should Be $a
        Get-OzetDegeri $metin 'diger.msi' | Should Be ('b' * 64)
        Get-OzetDegeri $metin 'goodbyedpi-tr-1.2.0-windows-x64.ms' | Should BeNullOrEmpty
        Get-OzetDegeri "$a  x.msi`n$b  x.msi" 'x.msi' | Should BeNullOrEmpty
    }

    It 'paket adreslerini etiketten kurar ve bozuk etiketi reddeder' {
        $p = Get-GuncellemePaketi 'v1.2.0'
        $p.Msi | Should Be 'goodbyedpi-tr-1.2.0-windows-x64.msi'
        $p.MsiUrl | Should Be 'https://github.com/Bluetwinklez/goodbyedpi-tr/releases/download/v1.2.0/goodbyedpi-tr-1.2.0-windows-x64.msi'
        $p.OzetUrl | Should Be 'https://github.com/Bluetwinklez/goodbyedpi-tr/releases/download/v1.2.0/SHA256SUMS.txt'
        { Get-GuncellemePaketi 'v1.2.0/../x' } | Should Throw
    }

    It 'güncelse hiçbir şey indirmez' {
        Mock Get-SonSurumEtiketi { 'v1.1.1' }
        Invoke-Guncelle | Should Be $false
        Assert-MockCalled Invoke-GuncellemeIndirmesi -Times 0 -Exactly -Scope It
        Assert-MockCalled Invoke-Msiexec -Times 0 -Exactly -Scope It
    }

    It 'sürüm bilgisi alınamazsa hata verir' {
        Mock Get-SonSurumEtiketi { $null }
        { Invoke-Guncelle } | Should Throw
        Assert-MockCalled Invoke-Msiexec -Times 0 -Exactly -Scope It
    }

    It 'doğrulanan yeni paketi kurar' {
        Mock Get-SonSurumEtiketi { 'v1.2.0' }
        Invoke-Guncelle | Should Be $true
        $script:Indirilen.Count | Should Be 2
        Assert-MockCalled Test-MsiKimligi -Times 1 -Exactly -Scope It -ParameterFilter { $Surum -eq '1.2.0' }
        Assert-MockCalled Invoke-Msiexec -Times 1 -Exactly -Scope It -ParameterFilter { $Msi -like '*goodbyedpi-tr-1.2.0-windows-x64.msi' }
    }

    It 'hash''i tutmayan paketi kurmaz' {
        Mock Get-SonSurumEtiketi { 'v1.2.0' }
        $script:MsiOzet = 'c' * 64
        { Invoke-Guncelle } | Should Throw
        Assert-MockCalled Invoke-Msiexec -Times 0 -Exactly -Scope It
    }

    It 'kimliği tutmayan paketi kurmaz' {
        Mock Get-SonSurumEtiketi { 'v1.2.0' }
        Mock Test-MsiKimligi { $false }
        { Invoke-Guncelle } | Should Throw
        Assert-MockCalled Invoke-Msiexec -Times 0 -Exactly -Scope It
    }

    It 'Windows Installer hatasını başarı saymaz' {
        Mock Get-SonSurumEtiketi { 'v1.2.0' }
        Mock Invoke-Msiexec { 1603 }
        { Invoke-Guncelle } | Should Throw
    }

    It 'hizmet kurulu değilse kopyayı yenilemeye çalışmaz' {
        Mock Get-Hizmet { $null }
        Mock Test-Path { throw 'Hizmet yokken yol denetlenmemeli.' }
        Update-HizmetKopyasi
        Assert-MockCalled Test-Path -Times 0 -Exactly -Scope It
    }
}
