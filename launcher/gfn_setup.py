# -*- coding: utf-8 -*-
# Run in PythonWin (File > New > Python Script, paste, File > Run). Python 2.7 compatible.
# Writes GfnLauncher.cs, compiles it with the .NET csc.exe (no admin) and puts the exe at the game path.
import os, sys, shutil, subprocess

SRC_DIR = r"I:\Apps"
EXE_NAME = "GfnLauncher.exe"
GAME_EXE = r"C:\Program Files (x86)\Steam\steamapps\common\Warface Clutch\WarfaceClutchSteamLoader.exe"
if len(sys.argv) > 1:          # test mode: python gfn_setup.py <dir>
    SRC_DIR = sys.argv[1]; GAME_EXE = os.path.join(SRC_DIR, "game_copy.exe")

CSC = None
for fw in ("Framework64", "Framework"):
    p = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Microsoft.NET", fw, "v4.0.30319", "csc.exe")
    if os.path.exists(p):
        CSC = p; break
if CSC is None:
    raise SystemExit("csc.exe not found")

SOURCE = r'''using System;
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
            using (var wc = new WebClient())
            {
                wc.Headers.Add("Cache-Control", "no-cache");
                string v = "?t=" + DateTime.UtcNow.Ticks;
                wc.DownloadFile(Base + "/Start-Gfn.ps1" + v, ps1);
                if (!File.Exists(cfg)) wc.DownloadFile(Base + "/config.json" + v, cfg);
            }
            Console.WriteLine("downloaded to " + dir);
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
'''

if not os.path.isdir(SRC_DIR):
    os.makedirs(SRC_DIR)
cs = os.path.join(SRC_DIR, "GfnLauncher.cs")
exe = os.path.join(SRC_DIR, EXE_NAME)
with open(cs, "wb") as f:
    f.write(SOURCE.encode("utf-8"))
print("csc: " + CSC)
cmd = [CSC, "/nologo", "/target:exe", "/r:System.IO.Compression.dll",
       "/r:System.IO.Compression.FileSystem.dll", "/out:" + exe, cs]
p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
out = p.communicate()[0]
print(out)
print("compile exit code: %s" % p.returncode)
if p.returncode == 0 and os.path.exists(exe):
    print("built: " + exe)
    try:
        shutil.copyfile(exe, GAME_EXE)
        print("copied to: " + GAME_EXE)
    except Exception as e:
        print("copy to game path FAILED: %s" % e)
