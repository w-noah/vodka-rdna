<#
.SYNOPSIS
    Collects what one game run left behind into a folder of its own, for the
    player's AI to read and, if the problem is not solved, for the developers.
    Run it after each try: every call is one record, named by -Label.

.DESCRIPTION
    Finds the launcher's folder (beside vodka-launcher.exe, F:\UserData\vodka-rdna-launcher
    or %APPDATA%\app.vglalala.vodka-rdna), its config, the data folder and the logs, and
    writes, in %LOCALAPPDATA%\vodka-rdna-help\<time>-<label>\:

      summary.txt        read this first: version, settings, switches, how the run ended,
                         checks of the PC, and the lines that identify the failure
      session.log        the last game session of launcher.log (what this run printed)
      launcher.log       the end of launcher.log (earlier sessions too)
      crashes.log        the end of crashes.log (crash reports, GPU breadcrumbs)
      boot-*.err, crash-*.dmp   the newest, if any
      settings.ini       the in-game (F10) settings
      launcher-config.json      the launcher's settings (non-LARP custom values hidden)
      specs.txt          card, driver, CPU, RAM, Windows, pagefile, free space

    and a zip of it beside the folder, with the Windows user name replaced by <user>.

    -Bundle packs every record in that folder (and issue.md, if the AI wrote one
    there) into one vodka-rdna-report-<time>.zip to attach to a GitHub issue.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File collect.ps1 -Label baseline
    powershell -ExecutionPolicy Bypass -File collect.ps1 -Label LARP_RT=off
    powershell -ExecutionPolicy Bypass -File collect.ps1 -Bundle
#>
param(
    [string]$Label = 'run',
    [string]$Launcher,
    [string]$Out = (Join-Path $env:LOCALAPPDATA 'vodka-rdna-help'),
    [switch]$Bundle
)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding $false
$user = if ($env:USERNAME) { [regex]::Escape($env:USERNAME) } else { $null }
function Redact([string]$text) {
    if ($null -eq $text) { return '' }
    if (-not $user) { return $text }
    return $text -replace "(?i)(Users[\\/])$user(?=[\\/])", '$1<user>'
}
function Tail([string]$path, [long]$bytes) {
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
        $start = [Math]::Max(0, $fs.Length - $bytes)
        $null = $fs.Seek($start, 'Begin')
        $buf = New-Object byte[] ($fs.Length - $start)
        $read = 0
        while ($read -lt $buf.Length) { $n = $fs.Read($buf, $read, $buf.Length - $read); if ($n -le 0) { break }; $read += $n }
        return [Text.Encoding]::UTF8.GetString($buf, 0, $read)
    } finally { $fs.Dispose() }
}
function Write-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, (Redact $text), $utf8) }
function Exists([string]$path, [string]$type = 'Any') { $path -and (Test-Path -LiteralPath $path -PathType $type) }

New-Item -ItemType Directory -Force -Path $Out | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

if ($Bundle) {
    $records = @(Get-ChildItem -LiteralPath $Out -Directory | Where-Object { $_.Name -match '^\d{8}-\d{6}-' } | Sort-Object Name)
    if (-not $records) { throw "No records in ${Out}: run collect.ps1 -Label <name> after a try first." }
    $zip = Join-Path $Out "vodka-rdna-report-$stamp.zip"
    $items = @($records.FullName)
    $issue = Join-Path $Out 'issue.md'
    if (Exists $issue 'Leaf') { $items += $issue }
    Compress-Archive -Path $items -DestinationPath $zip -Force
    $mb = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 1)
    Write-Host "Report: $zip ($mb MB, $($records.Count) records)"
    if ($mb -gt 25) { Write-Host 'GitHub takes files up to 25 MB: delete the .dmp files of the records that are not needed, and bundle again.' }
    return
}

# --- the launcher's folder and config (in the launcher's own order) ----------------
$here = Split-Path -Parent $PSScriptRoot   # the release folder, when the skill is in it
$candidates = @()
if ($Launcher) { $candidates += $Launcher }
$candidates += $here, $PSScriptRoot, 'F:\UserData\vodka-rdna-launcher'
if ($env:APPDATA) { $candidates += Join-Path $env:APPDATA 'app.vglalala.vodka-rdna' }
$base = $candidates | Where-Object { Exists ([IO.Path]::Combine($_, 'launcher-config.json')) 'Leaf' } | Select-Object -First 1
$config = $null
if ($base) {
    try { $config = [IO.File]::ReadAllText((Join-Path $base 'launcher-config.json')) | ConvertFrom-Json } catch { }
} else {
    $base = $candidates | Where-Object { Exists ([IO.Path]::Combine($_, 'logs')) 'Container' } | Select-Object -First 1
}
$paths = if ($config) { $config.paths } else { $null }
$launch = if ($config) { $config.launch } else { $null }

$game = if ($paths -and $paths.gameDir) { [string]$paths.gameDir } else { $null }
$dataDir = if ($paths -and $paths.dataDir) { [string]$paths.dataDir }
    elseif ($game -and (Exists (Join-Path $game 'data') 'Container')) { Join-Path $game 'data' }
    elseif ($base) { Join-Path $base 'data' } else { $null }
$cacheDir = if ($paths -and $paths.cacheDir) { [string]$paths.cacheDir } elseif ($base) { Join-Path $base 'cache' } else { $null }
$title = if ($dataDir) { Join-Path $dataDir '7952987A' } else { $null }

$name = "$stamp-" + ($Label -replace '[^\w.=-]', '_')
$rec = Join-Path $Out $name
New-Item -ItemType Directory -Force -Path $rec | Out-Null

# --- logs ---------------------------------------------------------------------
$logDir = if ($base) { Join-Path $base 'logs' } else { $null }
$log = if ($logDir) { Tail (Join-Path $logDir 'launcher.log') 4MB } else { $null }
$session = ''
if ($log) {
    Write-Text (Join-Path $rec 'launcher.log') $log
    $at = $log.LastIndexOf('==================== SESSION START')
    $session = if ($at -ge 0) { $log.Substring($at) } else { $log }
    Write-Text (Join-Path $rec 'session.log') $session
}
$crashes = if ($title) { Tail (Join-Path $title 'crashes.log') 4MB } else { $null }
if ($crashes) { Write-Text (Join-Path $rec 'crashes.log') $crashes }

$dirs = @($logDir, $base, $title, $dataDir, $here) | Where-Object { Exists $_ 'Container' }
function Newest([string]$pattern) {
    $dirs | ForEach-Object { Get-ChildItem -LiteralPath $_ -Filter $pattern -File -ErrorAction SilentlyContinue } |
        Sort-Object LastWriteTime | Select-Object -Last 1
}
$boot = Newest 'boot-*.err'
if ($boot) { Write-Text (Join-Path $rec $boot.Name) ([IO.File]::ReadAllText($boot.FullName)) }
$dmp = Newest 'crash-*.dmp'
$dmpNote = 'none'
if ($dmp) {
    $age = [int]((Get-Date) - $dmp.LastWriteTime).TotalMinutes
    if ($dmp.Length -le 32MB -and $age -le 120) { Copy-Item -LiteralPath $dmp.FullName -Destination $rec; $dmpNote = "$($dmp.Name) ($age min old)" }
    else { $dmpNote = "$($dmp.Name) not copied ($age min old, $([math]::Round($dmp.Length / 1MB)) MB)" }
}
if (Exists $dataDir 'Container') {
    $ini = Get-ChildItem -LiteralPath $dataDir -Recurse -Filter 'settings.ini' -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($ini) { Write-Text (Join-Path $rec 'settings.ini') ([IO.File]::ReadAllText($ini.FullName)) }
}
$customEnv = [ordered]@{}
if ($config) {
    $copy = $config | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    if ($copy.launch -and $copy.launch.customEnv) {
        foreach ($p in @($copy.launch.customEnv.PSObject.Properties)) {
            if ($p.Name -notlike 'LARP_*') { $p.Value = '<hidden>' }
            $customEnv[$p.Name] = [string]$p.Value
        }
    }
    Write-Text (Join-Path $rec 'launcher-config.json') ($copy | ConvertTo-Json -Depth 20)
}

# --- the PC -------------------------------------------------------------------
$specs = @()
$gpus = @(Get-CimInstance Win32_VideoController)
foreach ($v in $gpus) {
    $date = if ($v.DriverDate) { $v.DriverDate.ToString('yyyy-MM-dd') } else { '?' }
    $specs += "gpu: $($v.Name) (driver $($v.DriverVersion), $date)"
}
$specs += 'cpu: ' + (Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim()
$cs = Get-CimInstance Win32_ComputerSystem
$specs += "ram: $([math]::Round($cs.TotalPhysicalMemory / 1GB, 1)) GB"
$os = Get-CimInstance Win32_OperatingSystem
$specs += "windows: $($os.Caption) $($os.Version) ($($os.OSArchitecture))"
$pagefile = if ($cs.AutomaticManagedPagefile) { 'system managed' } else {
    $pf = @(Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue)
    if ($pf) { ($pf | ForEach-Object { "$($_.Name) $($_.InitialSize)-$($_.MaximumSize) MB" }) -join ', ' } else { 'NONE (no pagefile)' }
}
$specs += "pagefile: $pagefile"
$specs += "commit limit: $([math]::Round($os.TotalVirtualMemorySize / 1MB, 1)) GB"
$drives = [ordered]@{}
foreach ($p in @($env:SystemDrive, $game, $cacheDir, $dataDir) | Where-Object { $_ }) {
    try { $d = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($p)) } catch { continue }
    if ($d -and -not $drives.Contains($d)) {
        $info = New-Object IO.DriveInfo $d
        if ($info.IsReady) { $drives[$d] = [math]::Round($info.AvailableFreeSpace / 1GB, 1) }
    }
}
$specs += 'free space: ' + (($drives.Keys | ForEach-Object { "$_ $($drives[$_]) GB" }) -join ', ')
Write-Text (Join-Path $rec 'specs.txt') (($specs -join "`r`n") + "`r`n")

# --- the game folder ----------------------------------------------------------
$gameCheck = 'not set in the launcher'
if ($game) {
    if (-not (Exists $game 'Container')) { $gameCheck = "MISSING: $game" }
    elseif (-not (Exists (Join-Path $game 'MicrosoftGame.config') 'Leaf')) { $gameCheck = "no MicrosoftGame.config in $game" }
    else {
        $rpf = @(Get-ChildItem -LiteralPath $game -Recurse -Filter '*.rpf' -File -ErrorAction SilentlyContinue)
        $empty = @($rpf | Where-Object { $_.Length -eq 0 })
        $gameCheck = "ok: $($rpf.Count) .rpf files, $([math]::Round(($rpf | Measure-Object Length -Sum).Sum / 1GB, 1)) GB"
        if ($empty) { $gameCheck += "; EMPTY: $(($empty | Select-Object -First 5).Name -join ', ')" }
    }
}

# --- summary ------------------------------------------------------------------
function First([string]$text, [string]$pattern) { ([regex]::Match($text, $pattern)).Value.Trim() }
$version = First $session 'launcher: [^\r\n]+'
$hardware = First $session 'hardware: [^\r\n]+'
$options = First $session 'options: [^\r\n]+'
$build = First $session '[^\r\n]*vodka build[^\r\n]*'
$ended = @([regex]::Matches($session, '[^\r\n]*(exit code|ended|exited|0x[0-9A-Fa-f]{8})[^\r\n]*') | ForEach-Object { $_.Value.Trim() } | Select-Object -Last 6)
$sig = '0x[0-9A-Fa-f]{8}|\+0x[0-9a-f]+|device (removed|hung|reset)|DRED|breadcrumb|command \d+ \(op \d+\)|page fault|stall|panicked|exception|assert|os error|out of memory|\bERROR\b|\bWARN\b'
$lines = @()
foreach ($pair in @(@('session.log', $session), @('crashes.log', $crashes))) {
    if (-not $pair[1]) { continue }
    $hit = @(($pair[1] -split "`r?`n") | Where-Object { $_ -match $sig })
    $lines += $hit | Select-Object -Last 60 | ForEach-Object { "$($pair[0]): $_" }
}
$gpuNames = ($gpus | ForEach-Object { $_.Name }) -join ' + '
$checks = @()
if ($gpuNames -notmatch 'Radeon|AMD') { $checks += 'NO AMD CARD found: vodka-rdna is made for AMD Radeon (on NVIDIA use VODKA itself).' }
if ($gpus.Count -gt 1) { $checks += "more than one GPU ($gpuNames): vodka.exe must run on the Radeon (Windows Settings, Display, Graphics: High performance)." }
if ($pagefile -match 'NONE') { $checks += 'NO PAGEFILE: set it to System managed (launcher PC Setup does this).' }
elseif (-not $cs.AutomaticManagedPagefile) { $checks += "pagefile is fixed ($pagefile): System managed is recommended." }
foreach ($d in $drives.Keys) { if ($drives[$d] -lt 20) { $checks += "only $($drives[$d]) GB free on $d (20+ GB recommended for the pagefile and caches)." } }
if ($gameCheck -notmatch '^ok' -or $gameCheck -match 'EMPTY') { $checks += "game folder: $gameCheck" }
if (-not $log) { $checks += 'no launcher.log found: was the game started from vodka-launcher.exe?' }
if (-not $config) { $checks += 'no launcher-config.json found: open vodka-launcher.exe once, or give -Launcher <its folder>.' }

$na = '?'
$sum = @(
    "record: $name",
    "collected: $((Get-Date).ToString('s'))",
    "launcher folder: $base",
    "version: $version",
    "game build line: $build",
    $hardware,
    $options,
    "diagnostic mode: $(if ($launch) { $launch.diagnosticMode } else { $na })",
    "console: $(if ($launch) { $launch.console } else { $na }), resolution: $(if ($launch) { $launch.resolution } else { $na })",
    "custom environment variables: $(if ($customEnv.Count) { ($customEnv.Keys | ForEach-Object { "$_=$($customEnv[$_])" }) -join ' ' } else { 'none' })",
    "game folder: $gameCheck",
    "minidump: $dmpNote",
    '',
    'how the session ended:'
)
$sum += @($ended | ForEach-Object { "  $_" })
$sum += '', 'checks:'
$sum += if ($checks) { @($checks | ForEach-Object { "  - $_" }) } else { '  (nothing found)' }
$sum += '', 'specs:'
$sum += @($specs | ForEach-Object { "  $_" })
$sum += '', 'lines that identify the failure (the last 60 of each file):'
$sum += $lines
Write-Text (Join-Path $rec 'summary.txt') (($sum -join "`r`n") + "`r`n")

$zip = "$rec.zip"
Compress-Archive -Path (Join-Path $rec '*') -DestinationPath $zip -Force
Write-Host "Record: $rec"
Write-Host "Zip:    $zip"
Write-Host "Read first: $(Join-Path $rec 'summary.txt')"
