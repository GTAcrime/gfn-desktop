using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;

// Same idea as SalsaNOWUpdater.exe: tiny exe, downloads the real script, runs it.
class GfnLauncher
{
    const string Base = "https://raw.githubusercontent.com/GTAcrime/gfn-desktop/main";

    static string PickDir()
    {
        string[] candidates = {
            @"I:\Apps\GFNData\boot",
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "GFNData", "boot"),
            Path.Combine(Path.GetTempPath(), "gfnboot")
        };
        foreach (var c in candidates)
        {
            try
            {
                Directory.CreateDirectory(c);
                string t = Path.Combine(c, ".w");
                File.WriteAllText(t, "x"); File.Delete(t);
                Console.WriteLine("dir ok: " + c);
                return c;
            }
            catch (Exception ex) { Console.WriteLine("dir FAIL " + c + ": " + ex.Message); }
        }
        throw new IOException("no writable directory");
    }

    const string PwshUrl = "https://github.com/PowerShell/PowerShell/releases/download/v7.5.4/PowerShell-7.5.4-win-x64.zip";

    // powershell.exe is blocked in the session; use a portable PowerShell 7 instead (like SalsaNOW does).
    static string EnsurePwsh(string dir)
    {
        string root = Path.Combine(Path.GetDirectoryName(dir), "pwsh");
        string exe = Path.Combine(root, "pwsh.exe");
        if (File.Exists(exe)) return exe;
        Directory.CreateDirectory(root);
        string zip = Path.Combine(Path.GetDirectoryName(dir), "pwsh.zip");
        Console.WriteLine("downloading PowerShell 7 (~110 MB)...");
        using (var wc = new WebClient()) wc.DownloadFile(PwshUrl, zip);
        Console.WriteLine("extracting...");
        ZipFile.ExtractToDirectory(zip, root);
        File.Delete(zip);
        return exe;
    }

    static int Main()
    {
        string step = "init";
        try
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            step = "pick dir";
            string dir = PickDir();
            string ps1 = Path.Combine(dir, "Start-Gfn.ps1");
            string cfg = Path.Combine(dir, "config.json");
            step = "download";
            if (File.Exists(ps1))
            {
                Console.WriteLine("using local script (delete it to re-download): " + ps1);
            }
            else
            {
                using (var wc = new WebClient())
                {
                    wc.Headers.Add("Cache-Control", "no-cache");
                    string v = "?t=" + DateTime.UtcNow.Ticks;
                    wc.DownloadFile(Base + "/Start-Gfn.ps1" + v, ps1);
                    if (!File.Exists(cfg)) wc.DownloadFile(Base + "/config.json" + v, cfg);
                }
                Console.WriteLine("downloaded to " + dir);
            }
            step = "get pwsh";
            string pwsh = EnsurePwsh(dir);
            step = "start pwsh";
            var p = Process.Start(new ProcessStartInfo
            {
                FileName = pwsh,
                Arguments = "-NoProfile -ExecutionPolicy Bypass -File \"" + ps1 + "\" -Config \"" + cfg + "\"",
                UseShellExecute = false
            });
            p.WaitForExit();
            Console.WriteLine("powershell exited: " + p.ExitCode);
            if (p.ExitCode != 0) { Console.WriteLine("Press Enter to close"); Console.ReadLine(); }
            return p.ExitCode;
        }
        catch (Exception ex)
        {
            Console.WriteLine("Launcher error at step [" + step + "]: " + ex.Message);
            Console.WriteLine("Press Enter to close");
            Console.ReadLine();
            return 1;
        }
    }
}
