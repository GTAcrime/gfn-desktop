<#
 Local GFN desktop setup. Run inside a GeForce NOW session:
   powershell -ExecutionPolicy Bypass -File Start-Gfn.ps1 [-Config config.json]
 Steps (each can fail without stopping the rest): data dir, dark mode, wallpaper,
 persisted registry restore, app installs, desktop shell, background loop.
#>
param([string]$Config = (Join-Path $PSScriptRoot 'config.json'))
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$boot = Join-Path $env:TEMP 'gfn-boot.log'
function BootLog($m) { $l = "{0} {1}" -f (Get-Date -Format s), $m; Write-Host $l; Add-Content $boot $l }
BootLog "start; user=$env:USERNAME; I: exists=$(Test-Path 'I:'); Asgard exists=$(Test-Path 'C:\Asgard'); PS=$($PSVersionTable.PSVersion)"

trap { BootLog "FATAL: $($_.Exception.Message) at line $($_.InvocationInfo.ScriptLineNumber)"; BootLog "log: $boot"; Read-Host 'Enter to close'; exit 1 }

if (-not (Test-Path 'C:\Asgard')) { BootLog '[!] C:\Asgard not found - not a GeForce NOW session?'; Read-Host 'Enter to close'; exit 1 }

$cfg  = Get-Content $Config -Raw | ConvertFrom-Json
$data = $cfg.dataDir
if (-not (Test-Path (Split-Path $data -Qualifier))) {
  $fallback = Join-Path $env:USERPROFILE 'Documents\GFNData'
  BootLog "drive for $data missing, using $fallback"
  $data = $fallback
}
$logf = Join-Path $data 'gfn.log'
New-Item -ItemType Directory -Force $data, "$data\Apps", "$data\Registry", "$data\Saves" | Out-Null
BootLog "dataDir=$data"

function Log($m, $lvl = 'INFO') {
  $l = "{0} [{1}] {2}" -f (Get-Date -Format s), $lvl, $m
  Write-Host $l; Add-Content $logf $l
}
function Step($name, [scriptblock]$body) {
  try { & $body; Log $name } catch { Log "$name FAILED: $($_.Exception.Message)" 'ERROR' }
}

# 1. Dark mode
if ($cfg.darkMode) { Step 'dark mode' {
  $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
  New-Item $k -Force | Out-Null
  Set-ItemProperty $k AppsUseLightTheme 0 -Type DWord
  Set-ItemProperty $k SystemUsesLightTheme 0 -Type DWord
} }

# 2. Wallpaper
if ($cfg.wallpaper -and (Test-Path $cfg.wallpaper)) { Step 'wallpaper' {
  Add-Type -Namespace W -Name N -MemberDefinition '[DllImport("user32.dll",CharSet=CharSet.Auto)] public static extern int SystemParametersInfo(int a,int b,string c,int d);'
  [W.N]::SystemParametersInfo(0x14, 0, (Resolve-Path $cfg.wallpaper).Path, 3) | Out-Null
} }

# 3. Restore persisted registry + saved paths
Step 'restore registry' {
  Get-ChildItem "$data\Registry\*.reg" -ErrorAction SilentlyContinue | ForEach-Object { reg import $_.FullName 2>&1 | Out-Null }
}
Step 'restore saved paths' {
  foreach ($p in $cfg.savedPaths) {
    $src = Join-Path "$data\Saves" (($p -replace '[^A-Za-z0-9]', '_'))
    $dst = [Environment]::ExpandEnvironmentVariables($p)
    if (Test-Path $src) { New-Item -ItemType Directory -Force $dst | Out-Null; robocopy $src $dst /E /NFL /NDL /NJH /NJS | Out-Null }
  }
}

# 4. Apps (installed once per version; version marker next to the installer)
foreach ($app in $cfg.apps) { Step "app $($app.name)" {
  $dir = Join-Path "$data\Apps" $app.name
  $mark = Join-Path $dir '.version'
  if ((Test-Path $mark) -and (Get-Content $mark) -eq $app.version) { return }
  New-Item -ItemType Directory -Force $dir | Out-Null
  $file = Join-Path $dir ([IO.Path]::GetFileName(([Uri]$app.url).AbsolutePath))
  Invoke-WebRequest $app.url -OutFile $file -UseBasicParsing
  if ($file -like '*.zip') { Expand-Archive $file $dir -Force }
  elseif ($app.silentArgs) { Start-Process $file -ArgumentList $app.silentArgs -Wait }
  Set-Content $mark $app.version
} }

# 5. Desktop shell
$shellExe = $null
if ($cfg.desktop.run) { Step 'desktop shell' {
  $d = $cfg.desktop; $dir = Join-Path $data $d.name; $mark = Join-Path $dir '.version'
  $ver = [IO.Path]::GetFileName(([Uri]$d.url).AbsolutePath)
  if (-not ((Test-Path $mark) -and (Get-Content $mark) -eq $ver)) {
    Get-Process ([IO.Path]::GetFileNameWithoutExtension($d.exeName)) -ErrorAction SilentlyContinue | Stop-Process -Force
    Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory $dir | Out-Null
    $zip = Join-Path $data "$($d.name).zip"
    Invoke-WebRequest $d.url -OutFile $zip -UseBasicParsing
    Expand-Archive $zip $dir -Force; Remove-Item $zip
    Set-Content $mark $ver
  }
  $script:shellExe = Join-Path $dir $d.exeName
  Start-Process $script:shellExe -WorkingDirectory $dir
} }

# 5b. Startup batch (config.startupBatch, one command per line)
if ($cfg.startupBatch -and $cfg.startupBatch.Count -gt 1) { Step 'startup batch' {
  $bat = Join-Path $data 'StartupBatch.bat'
  Set-Content $bat $cfg.startupBatch -Encoding ASCII
  Start-Process cmd.exe -ArgumentList '/c', "`"$bat`"" -WindowStyle Hidden
} }

# 6. Background loop
Add-Type -Namespace G -Name U -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Auto)] public static extern IntPtr FindWindow(string cls, string cap);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
'@
function Get-WinInfo($cls, $ids) {
  $h = [G.U]::FindWindow($cls, $null)
  if ($h -eq [IntPtr]::Zero) { return "$cls=none" }
  $vis = [G.U]::IsWindowVisible($h)
  [uint32]$wpid = 0
  [void][G.U]::GetWindowThreadProcessId($h, [ref]$wpid)
  $pname = (Get-Process -Id $wpid -ErrorAction SilentlyContinue).ProcessName
  $ok = $vis -and ($ids -contains [int]$wpid)
  return [pscustomobject]@{ Text = "$cls=found vis=$vis pid=$wpid proc=$pname"; Ok = $ok }
}
function Test-Desktop {
  $ids = @(Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
  $p = Get-WinInfo 'Progman' $ids
  $t = Get-WinInfo 'Shell_TrayWnd' $ids
  $script:desktopInfo = "explorer pids=[$($ids -join ',')] " + $(if ($p -is [string]) { $p } else { $p.Text }) + ' | ' + $(if ($t -is [string]) { $t } else { $t.Text })
  return ((($p -isnot [string]) -and $p.Ok) -or (($t -isnot [string]) -and $t.Ok))
}

Log 'running; Ctrl+C to stop'
$eac = 'EasyAntiCheat_EOS_Setup','EasyAntiCheat_Setup','EasyAntiCheat','EasyAntiCheat_EOS'
$tick = 0
$lastShellStart = (Get-Date).AddMinutes(-1); $desktopLogged = $false
while ($true) {
  Start-Sleep -Milliseconds 500; $tick++
  try {
    # GFN's own black "CustomExplorer" window covers the desktop: close it (same as SalsaNOW)
    $w = [G.U]::FindWindow($null, 'CustomExplorer')
    if ($w -ne [IntPtr]::Zero) { [void][G.U]::SendMessage($w, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }

    if ($tick % 10 -eq 0) {   # every 5 s
      if ($cfg.killAntiCheat) {
        $p = Get-Process $eac -ErrorAction SilentlyContinue
        if ($p) { $p | Stop-Process -Force; Log 'killed anti-cheat process(es)' 'WARN' }
      }
      if ($shellExe -and -not (Test-Desktop)) {
        if (((Get-Date) - $lastShellStart).TotalSeconds -ge 30) {
          Log "desktop not available ($desktopInfo), starting shell" 'WARN'
          Start-Process $shellExe -WorkingDirectory (Split-Path $shellExe)
          $lastShellStart = Get-Date
        }
      } elseif (-not $desktopLogged) { Log "desktop ok ($desktopInfo)"; $desktopLogged = $true }
    }
    if ($tick % 60 -eq 0) {   # every 30 s
      foreach ($r in $cfg.registryKeys) { reg export $r.key (Join-Path "$data\Registry" $r.file) /y 2>&1 | Out-Null }
      foreach ($p in $cfg.savedPaths) {
        $src = [Environment]::ExpandEnvironmentVariables($p)
        $dst = Join-Path "$data\Saves" (($p -replace '[^A-Za-z0-9]', '_'))
        if (Test-Path $src) { robocopy $src $dst /E /NFL /NDL /NJH /NJS | Out-Null }
      }
    }
  } catch { Log $_.Exception.Message 'ERROR' }
}
