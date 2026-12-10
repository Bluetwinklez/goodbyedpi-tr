// goodbyedpi-tr.exe: MSI kurulumunun başlatıcısı. Lantern ve Başlat menüsü bu exe'yi açar;
// o da yanındaki GoodbyeDPI-TR.cmd'yi yeni bir konsol penceresinde çalıştırır. Yönetici
// yükseltmesini .cmd ister. Argüman almaz: komut satırı .cmd'ye hiç geçirilmez.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

[assembly: AssemblyTitle("GoodbyeDPI-TR")]
[assembly: AssemblyProduct("GoodbyeDPI-TR")]
[assembly: AssemblyCompany("Bluetwinklez")]
[assembly: AssemblyDescription("GoodbyeDPI-TR menüsünü açar")]

static class Baslatici
{
    static int Main()
    {
        string dizin = AppDomain.CurrentDomain.BaseDirectory;
        string betik = Path.Combine(dizin, "GoodbyeDPI-TR.cmd");
        if (!File.Exists(betik))
        {
            return 2;
        }
        // Tam yol: çalışma klasöründeki sahte bir cmd.exe kullanılamaz.
        string kabuk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "cmd.exe");
        var bilgi = new ProcessStartInfo(kabuk, "/c \"\"" + betik + "\"\"")
        {
            UseShellExecute = true,
            WorkingDirectory = dizin,
        };
        using (Process.Start(bilgi))
        {
        }
        return 0;
    }
}
