using System;
using System.Diagnostics;
using System.IO;
using System.Net;

// Same idea as SalsaNOWUpdater.exe: tiny exe, downloads the real script, runs it.
class GfnLauncher
{
    const string Base = "https://raw.githubusercontent.com/GTAcrime/gfn-desktop/main";

    static int Main()
    {
        try
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            string dir = Directory.Exists(@"I:\") ? @"I:\GFNData\boot" : Path.Combine(Path.GetTempPath(), "gfnboot");
            Directory.CreateDirectory(dir);
            string ps1 = Path.Combine(dir, "Start-Gfn.ps1");
            string cfg = Path.Combine(dir, "config.json");
            using (var wc = new WebClient())
            {
                wc.Headers.Add("Cache-Control", "no-cache");
                string v = "?t=" + DateTime.UtcNow.Ticks;
                wc.DownloadFile(Base + "/Start-Gfn.ps1" + v, ps1);
                if (!File.Exists(cfg)) wc.DownloadFile(Base + "/config.json" + v, cfg);
            }
            var p = Process.Start(new ProcessStartInfo
            {
                FileName = "powershell.exe",
                Arguments = "-NoProfile -ExecutionPolicy Bypass -File \"" + ps1 + "\" -Config \"" + cfg + "\"",
                UseShellExecute = false
            });
            p.WaitForExit();
            return p.ExitCode;
        }
        catch (Exception ex)
        {
            Console.WriteLine("Launcher error: " + ex.Message);
            Console.WriteLine("Press Enter to close");
            Console.ReadLine();
            return 1;
        }
    }
}
