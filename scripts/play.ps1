<#
.SYNOPSIS
Starts the game with vodka-rdna on an AMD Radeon card.
.DESCRIPTION
Run it from the folder vodka.exe is in (the extracted release). On every start it checks for
the latest replacement shaders from OG VODKA's latest release (skuza-oss/vodka), and on first
start it downloads Microsoft's Direct3D 12 runtime and AMD FidelityFX with get-runtimes.ps1.
Then it starts the game.
.PARAMETER Game
Your copy of the game: its folder (the one with MicrosoftGame.config), or its executable. Asked for once and
remembered in play.txt beside vodka.exe.
.PARAMETER Console
series-x (default) or series-s. Series S needs less card memory.
.PARAMETER Resolution
The output size, such as 1920x1080 or 2560x1440. Default: the game's own (4K on Series X).
.PARAMETER FrameRate
The frame rate cap. Default 60 (the game's own is 30).
.NOTES
Saves, settings and caches are the launcher's (vodka-launcher.exe): %APPDATA%\app.vglalala.vodka-rdna\data
and \cache, or the folders its launcher-config.json names. LARP_DATA_DIR and LARP_CACHE_DIR override them.
.EXAMPLE
.\play.ps1 -Game 'D:\Games\MyGame'
#>
[CmdletBinding()]
param(
    [string]$Game,
    [ValidateSet('series-x', 'series-s')] [string]$Console = 'series-x',
    [string]$Resolution,
    [ValidateRange(20, 240)] [int]$FrameRate = 60
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$exe = Join-Path $here 'vodka.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "vodka.exe is not beside this script ($here)." }

$note = Join-Path $here 'play.txt'
if (-not $Game -and (Test-Path -LiteralPath $note)) { $Game = (Get-Content -LiteralPath $note -TotalCount 1).Trim() }
if (-not $Game) { $Game = (Read-Host 'The folder of your copy of the game').Trim('"', ' ') }
if (Test-Path -LiteralPath $Game -PathType Container) {
    # The executable is the one the title's manifest (MicrosoftGame.config) names.
    $manifest = Join-Path $Game 'MicrosoftGame.config'
    if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) { throw "No MicrosoftGame.config in '$Game'. Give the game's folder." }
    $named = [regex]::Match((Get-Content -LiteralPath $manifest -Raw), '<Executable\s[^>]*?Name\s*=\s*["'']([^"''/\\:]+\.exe)["'']', 'IgnoreCase')
    if (-not $named.Success) { throw "MicrosoftGame.config in '$Game' names no executable." }
    $Game = Join-Path $Game $named.Groups[1].Value
}
if (-not (Test-Path -LiteralPath $Game -PathType Leaf)) { throw "No game at '$Game'. Give the folder that holds MicrosoftGame.config and the executable it names." }
Set-Content -LiteralPath $note -Value $Game -Encoding utf8

# Always pull the latest replacement shaders from OG VODKA (skuza-oss/vodka), falling back
# to existing local shaders if offline.
try {
    & (Join-Path $here 'scripts\get-runtimes.ps1') -Destination $here -Components Shaders
} catch {
    $shaderDir = Join-Path $here 'shader-replace'
    if (Test-Path -LiteralPath $shaderDir -PathType Container -and (Get-ChildItem -LiteralPath $shaderDir -Filter '*.dxil' -File -ErrorAction SilentlyContinue | Select-Object -First 1)) {
        Write-Warning "Could not check latest OG VODKA shaders ($($_.Exception.Message)); continuing with local shader-replace/."
    } else {
        throw
    }
}

$need = @()
if (-not (Test-Path -LiteralPath (Join-Path $here 'D3D12\D3D12Core.dll'))) { $need += 'D3D12' }
if (-not (Test-Path -LiteralPath (Join-Path $here 'fsr\amd_fidelityfx_loader_dx12.dll'))) { $need += 'FSR' }
if ($need) {
    Write-Host "Downloading $($need -join ', ') from their publishers..."
    & (Join-Path $here 'scripts\get-runtimes.ps1') -Destination $here -Components $need
}

# The launcher's folders, so the two share saves and the compiled caches: its config beside
# vodka.exe (a portable install) or in its own AppData folder; without one, its defaults.
$base = if (Test-Path -LiteralPath 'F:\UserData' -PathType Container) { 'F:\UserData\vodka-rdna-launcher' } else { Join-Path $env:APPDATA 'app.vglalala.vodka-rdna' }
$paths = $null
foreach ($cfg in @((Join-Path $here 'launcher-config.json'), (Join-Path $base 'launcher-config.json'))) {
    if (Test-Path -LiteralPath $cfg -PathType Leaf) {
        $base = Split-Path -LiteralPath $cfg
        try { $paths = (Get-Content -LiteralPath $cfg -Raw -Encoding UTF8 | ConvertFrom-Json).paths } catch { }
        break
    }
}
$gameData = Join-Path (Split-Path -LiteralPath $Game) 'data'
$dataDir = if ($paths -and $paths.dataDir) { $paths.dataDir } elseif (Test-Path -LiteralPath $gameData -PathType Container) { $gameData } else { Join-Path $base 'data' }
$cacheDir = if ($paths -and $paths.cacheDir) { $paths.cacheDir } else { Join-Path $base 'cache' }

# Set for this run only: a window that runs the script again starts clean.
$names = 'LARP_FSR_PATH', 'LARP_RESOLUTION', 'LARP_FRAME_RATE', 'LARP_DATA_DIR', 'LARP_CACHE_DIR'
$saved = @{}
foreach ($k in $names) { $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process') }
try {
    if (-not $env:LARP_FSR_PATH) { $env:LARP_FSR_PATH = Join-Path $here 'fsr' }
    if ($Resolution) { $env:LARP_RESOLUTION = $Resolution }
    if ($PSBoundParameters.ContainsKey('FrameRate') -or -not $env:LARP_FRAME_RATE) { $env:LARP_FRAME_RATE = "$FrameRate" }
    if (-not $env:LARP_DATA_DIR) { $env:LARP_DATA_DIR = $dataDir }
    if (-not $env:LARP_CACHE_DIR) { $env:LARP_CACHE_DIR = $cacheDir }
    New-Item -ItemType Directory -Force -Path $env:LARP_DATA_DIR, $env:LARP_CACHE_DIR | Out-Null
    Write-Host "Saves and settings: $env:LARP_DATA_DIR"
    Write-Host 'Starting. The first start compiles shaders and pipelines: 10 to 25 minutes at the start screen.'
    Write-Host 'If the game closes during that first start, run this again: what was compiled is kept.'
    & $exe run $Game --execute --console $Console
    $code = $LASTEXITCODE
} finally {
    foreach ($k in $names) { [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process') }
}
exit $code
