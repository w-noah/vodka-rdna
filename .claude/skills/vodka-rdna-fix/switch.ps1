<#
.SYNOPSIS
    Sets or removes switches in the launcher's Custom Environment Variables, and turns
    Diagnostic Mode on or off, so the next Play from vodka-launcher.exe runs with them.
    The same as Settings, Custom Environment Variables in the launcher.

.DESCRIPTION
    Changes only launch.customEnv and launch.diagnosticMode in launcher-config.json.
    The first change keeps the original as launcher-config.json.before-ai; -Restore
    puts it back. The launcher must be closed (it writes its config when it closes).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File switch.ps1 -List
    powershell -ExecutionPolicy Bypass -File switch.ps1 -Diagnostic on -Set LARP_RT=off
    powershell -ExecutionPolicy Bypass -File switch.ps1 -Remove LARP_RT
    powershell -ExecutionPolicy Bypass -File switch.ps1 -Restore
#>
param(
    [string[]]$Set = @(),
    [string[]]$Remove = @(),
    [ValidateSet('on', 'off', '')] [string]$Diagnostic = '',
    [switch]$List,
    [switch]$Restore,
    [string]$Launcher
)
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $PSScriptRoot
$candidates = @()
if ($Launcher) { $candidates += $Launcher }
$candidates += $here, $PSScriptRoot, 'F:\UserData\vodka-rdna-launcher'
if ($env:APPDATA) { $candidates += Join-Path $env:APPDATA 'app.vglalala.vodka-rdna' }
$base = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath ([IO.Path]::Combine($_, 'launcher-config.json')) -PathType Leaf) } | Select-Object -First 1
if (-not $base) { throw 'No launcher-config.json found: start vodka-launcher.exe once and close it, or give -Launcher <the folder that holds launcher-config.json>.' }
$file = Join-Path $base 'launcher-config.json'
$backup = "$file.before-ai"

function Show($config) {
    $envs = @()
    if ($config.launch.customEnv) { $envs = @($config.launch.customEnv.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) }
    Write-Host "config: $file"
    Write-Host "diagnostic mode: $($config.launch.diagnosticMode)"
    Write-Host "custom environment variables: $(if ($envs) { $envs -join ' ' } else { 'none' })"
    if (Test-Path -LiteralPath $backup) { Write-Host "original kept as: $backup (-Restore puts it back)" }
}

$config = [IO.File]::ReadAllText($file) | ConvertFrom-Json
if ($List -and -not ($Set -or $Remove -or $Diagnostic -or $Restore)) { Show $config; return }

$running = @(Get-Process -Name 'vodka-launcher', 'vodka', 'vodka-znver5' -ErrorAction SilentlyContinue)
if ($running) { throw "Close the launcher and the game first ($(($running.Name | Select-Object -Unique) -join ', ') running): the launcher writes its config when it closes, over this change." }

if ($Restore) {
    if (-not (Test-Path -LiteralPath $backup)) { throw "Nothing to restore: no $backup." }
    Copy-Item -LiteralPath $backup -Destination $file -Force
    Remove-Item -LiteralPath $backup
    Write-Host 'Restored the launcher settings from before the changes.'
    Show ([IO.File]::ReadAllText($file) | ConvertFrom-Json)
    return
}

$reserved = 'PATH', 'PATHEXT', 'SYSTEMROOT', 'WINDIR', 'COMSPEC', 'APPDATA', 'LOCALAPPDATA', 'USERPROFILE', 'TEMP', 'TMP',
    'LARP_GAME_DIR', 'LARP_DATA_DIR', 'LARP_CACHE_DIR', 'LARP_SHADER_REPLACE', 'LARP_MFG_UNLOCKER', 'LARP_DLSS_PATH',
    'LARP_FSR_PATH', 'LARP_XESS_PATH', 'LARP_STREAMLINE_DIR', 'LARP_MNK_BINDINGS'

if (-not $config.launch) { $config | Add-Member -NotePropertyName launch -NotePropertyValue ([pscustomobject]@{}) }
if (-not $config.launch.customEnv) {
    $config.launch | Add-Member -NotePropertyName customEnv -NotePropertyValue ([pscustomobject]@{}) -Force
}
$envs = $config.launch.customEnv

foreach ($pair in $Set) {
    $k, $v = $pair -split '=', 2
    $k = "$k".Trim()
    if (-not $k -or $null -eq $v) { throw "Not NAME=value: $pair" }
    if ($k -notmatch '^[A-Za-z0-9_]{1,128}$') { throw "Not a variable name: $k" }
    if ($reserved -contains $k.ToUpperInvariant()) { throw "The launcher manages $k itself; it cannot be set here." }
    if ($v -match "[`r`n`0]") { throw "The value of $k has a line break." }
    # The launcher refuses two names that differ only in case.
    foreach ($p in @($envs.PSObject.Properties)) { if ($p.Name -ieq $k) { $envs.PSObject.Properties.Remove($p.Name) } }
    $envs | Add-Member -NotePropertyName $k -NotePropertyValue $v.Trim() -Force
}
foreach ($k in $Remove) {
    foreach ($p in @($envs.PSObject.Properties)) { if ($p.Name -ieq $k.Trim()) { $envs.PSObject.Properties.Remove($p.Name) } }
}
if ($Diagnostic) {
    $config.launch | Add-Member -NotePropertyName diagnosticMode -NotePropertyValue ($Diagnostic -eq 'on') -Force
}

if (-not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $file -Destination $backup }
$tmp = "$file.tmp"
[IO.File]::WriteAllText($tmp, ($config | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding $false))
Move-Item -LiteralPath $tmp -Destination $file -Force
Show $config
Write-Host 'Start vodka-launcher.exe and press Play: the next run uses these.'
