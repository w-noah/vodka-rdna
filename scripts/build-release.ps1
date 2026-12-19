<#
.SYNOPSIS
Builds and packages the portable Windows x64 release (vodka.exe and vodka-launcher.exe).
.DESCRIPTION
Both programs are built from the current checkout with a fresh build ID (commit + time) that is
compiled into them (apps/larp/build.rs, launcher/src-tauri/build.rs). Before and after zipping,
the script checks that both executables carry that ID, so an executable left over from an
earlier build or another target folder can never be packaged (v0.4.14 shipped a stale
vodka.exe that way). It also refuses a checkout with uncommitted changes and versions that
disagree between the launcher manifests and CHANGELOG.md.
.PARAMETER TargetDir
Cargo output directory. Defaults to CARGO_TARGET_DIR, then the checkout's target directory.
The launcher is built into <TargetDir>\launcher.
The game program is built twice: vodka.exe for any x86-64-v3 CPU, and vodka-znver5.exe for AMD
Zen 5 (-C target-cpu=znver5, AVX-512), in <TargetDir>\znver5. The launcher starts the Zen 5 one
only on a CPU that runs it.
.PARAMETER NoZen5
Leaves out vodka-znver5.exe (a quicker test package).
.PARAMETER SkipBuild
Packages existing builds. Both must carry a build ID of the current commit, from the same run
of this script.
.PARAMETER AllowDirty
Packages a checkout with uncommitted changes to tracked files (test builds only).
.PARAMETER NrDir
The nr folder native/nr/build.sh makes (the artifact of the vodka_nr workflow): packaged as
vodka-nr-win64.zip, to be extracted beside vodka.exe. Refused with a model or a file of NVIDIA's in it.
.EXAMPLE
.\scripts\build-release.ps1 -TargetDir F:\DevCaches\vodka-fat
#>
[CmdletBinding()]
param(
    [string]$TargetDir = $env:CARGO_TARGET_DIR,
    [switch]$SkipBuild,
    [switch]$SkipInstaller,
    [switch]$NoZen5,
    [switch]$AllowDirty,
    [string]$NrDir,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'
if ($Help) {
    Get-Help $PSCommandPath -Detailed
    return
}

# Neural rendering's files, checked before anything is built. The models are NVIDIA's: each player
# makes them from a DLL of their own, and none is ever shipped.
if ($NrDir) {
    $NrDir = (Resolve-Path -LiteralPath $NrDir).ProviderPath
    $models = @(Get-ChildItem -LiteralPath $NrDir -Recurse -File -Force |
        Where-Object { $_.Name -like 'CC_*.bin' -or $_.Name -like 'nvngx*' })
    if ($models) { throw "A model or a file of NVIDIA's is in -NrDir: $($models.FullName -join ', ')" }
    foreach ($name in 'vodka_nr.dll', 'dlssnr_extract_model.exe', 'dlssnr-amd', 'licenses') {
        if (-not (Test-Path -LiteralPath (Join-Path $NrDir $name))) { throw "-NrDir has no $name." }
    }
}

function Find-Dxc {
    if ($env:DXC) {
        $command = Get-Command -Name $env:DXC -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if (-not $command) { throw "DXC points to '$env:DXC', which could not be found." }
        return $command.Source
    }

    $kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
    foreach ($root in @($kits, 'C:\VulkanSDK')) {
        $relativeDxc = if ($root -eq $kits) { 'x64\dxc.exe' } else { 'Bin\dxc.exe' }
        $versions = Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue |
            Where-Object Name -Match '^\d+\.\d+(\.\d+){0,2}$' |
            Sort-Object { [version]$_.Name } -Descending
        foreach ($version in $versions) {
            $candidate = Join-Path $version.FullName $relativeDxc
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        }
    }

    $command = Get-Command -Name dxc.exe -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) { return $command.Source }
    throw 'DXC could not be found. Install the Windows or Vulkan SDK, or set DXC to dxc.exe.'
}

function Find-Makensis {
    if ($env:MAKENSIS) {
        $command = Get-Command -Name $env:MAKENSIS -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if (-not $command) { throw "MAKENSIS points to '$env:MAKENSIS', which could not be found." }
        return $command.Source
    }
    $command = Get-Command -Name makensis.exe -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) { return $command.Source }
    foreach ($candidate in @(
        (Join-Path ${env:ProgramFiles(x86)} 'NSIS\makensis.exe'),
        (Join-Path $env:ProgramFiles 'NSIS\makensis.exe')
    )) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $candidate }
    }
    throw 'NSIS makensis.exe could not be found. Install NSIS, set MAKENSIS, or pass -SkipInstaller.'
}

# The build IDs (`VODKA-BUILD-ID:<commit12>-<yyyyMMddHHmmss>;`) found in an executable's bytes.
function Get-BuildIds([byte[]]$Bytes) {
    $text = [Text.Encoding]::GetEncoding(28591).GetString($Bytes)
    @([regex]::Matches($text, 'VODKA-BUILD-ID:([0-9a-f]{12}-\d{14});') | ForEach-Object { $_.Groups[1].Value } |
        Select-Object -Unique)
}

# Throws unless the executable carries exactly the expected build ID.
function Assert-BuildId([string]$Name, [byte[]]$Bytes, [string]$Expected) {
    $ids = @(Get-BuildIds $Bytes)
    if ($ids.Count -ne 1 -or $ids[0] -ne $Expected) {
        $found = if ($ids.Count) { $ids -join ', ' } else { 'none (a build made outside this script)' }
        throw "$Name has build ID $found, expected $Expected. Refusing to package a stale or foreign build."
    }
}

# Runs a native command in a folder with extra environment variables, restoring them after.
function Invoke-Build([string]$Dir, [hashtable]$Env, [scriptblock]$Command) {
    $previous = @{}
    foreach ($name in $Env.Keys) {
        $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
        [Environment]::SetEnvironmentVariable($name, $Env[$name], 'Process')
    }
    Push-Location -LiteralPath $Dir
    # cargo and pnpm report progress on stderr; with output redirected, Windows PowerShell
    # turns each line into an error record, so failure is judged by the exit code alone.
    $ErrorActionPreference = 'Continue'
    try {
        & $Command
        if ($LASTEXITCODE -ne 0) { throw "Build step in '$Dir' failed with exit code $LASTEXITCODE." }
    } finally {
        Pop-Location
        foreach ($name in $previous.Keys) {
            [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
        }
    }
}

$repo = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
if (-not $TargetDir) { $TargetDir = Join-Path $repo 'target' }
$TargetDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($TargetDir)
$launcherTargetDir = Join-Path $TargetDir 'launcher'
$targetTriple = 'x86_64-pc-windows-msvc'
$launcherDir = Join-Path $repo 'launcher'

# The commit being released, and a clean checkout so the build matches it.
$commit = (& git -C $repo rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $commit -notmatch '^[0-9a-f]{40}$') { throw 'Could not read the checkout commit.' }
$dirty = & git -C $repo status --porcelain --untracked-files=no
if ($dirty -and -not $AllowDirty) {
    throw "The checkout has uncommitted changes:`n$($dirty -join "`n")`nCommit them or pass -AllowDirty."
}

# One version everywhere: the launcher reads its own to offer updates.
$version = ([regex]::Match((Get-Content -Raw (Join-Path $launcherDir 'src-tauri\Cargo.toml')),
    '(?m)^version\s*=\s*"([^"]+)"')).Groups[1].Value
$versions = [ordered]@{
    'launcher/src-tauri/Cargo.toml' = $version
    'launcher/src-tauri/tauri.conf.json' = (Get-Content -Raw (Join-Path $launcherDir 'src-tauri\tauri.conf.json') | ConvertFrom-Json).version
    'launcher/package.json' = (Get-Content -Raw (Join-Path $launcherDir 'package.json') | ConvertFrom-Json).version
    'CHANGELOG.md' = ([regex]::Match((Get-Content -Raw (Join-Path $repo 'CHANGELOG.md')), '(?m)^## (\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)')).Groups[1].Value
}
if (-not $version -or @($versions.Values | Select-Object -Unique).Count -ne 1) {
    throw "Versions disagree: $(($versions.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ')."
}

$exe = Join-Path $TargetDir "$targetTriple\release\vodka.exe"
$launcherExe = Join-Path $launcherTargetDir 'release\larp-launcher.exe'
# The Zen 5 build: its own target folder, so the two RUSTFLAGS never rebuild each other.
$zen5TargetDir = Join-Path $TargetDir 'znver5'
$zen5Exe = Join-Path $zen5TargetDir "$targetTriple\release\vodka.exe"
# Game programs in the package: (file name in the package) = (built file).
$gameExes = [ordered]@{ 'vodka.exe' = $exe }
if (-not $NoZen5) { $gameExes['vodka-znver5.exe'] = $zen5Exe }

if ($SkipBuild) {
    foreach ($path in @(@($gameExes.Values) + $launcherExe)) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Release executable missing at '$path'. Run the script without -SkipBuild first."
        }
    }
    $ids = @(Get-BuildIds ([IO.File]::ReadAllBytes($exe)))
    if ($ids.Count -ne 1 -or -not $ids[0].StartsWith($commit.Substring(0, 12) + '-')) {
        throw "'$exe' was not built by this script from commit $($commit.Substring(0, 12)). Run without -SkipBuild."
    }
    $buildId = $ids[0]
} else {
    $buildId = $commit.Substring(0, 12) + '-' + (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')
    $dxc = Find-Dxc
    & $dxc -help | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "DXC failed to start at '$dxc'." }

    # pnpm builds the launcher's web UI: check for it (or corepack's) before the long fat-LTO
    # build rather than failing after it (#128).
    $pnpm = @(if (Get-Command pnpm -ErrorAction SilentlyContinue) {
        'pnpm'
    } elseif (Get-Command corepack -ErrorAction SilentlyContinue) {
        'corepack', 'pnpm'
    } else {
        throw "pnpm not found on PATH, and corepack is unavailable. Install pnpm or run 'corepack enable' before building a release."
    })
    $pnpmArgs = @($pnpm | Select-Object -Skip 1)
    # (judged by the exit code alone, as Invoke-Build does: corepack's pnpm writes a download
    # notice to stderr on first use)
    $preference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $pnpm[0] @pnpmArgs --version | Out-Null
    } finally {
        $ErrorActionPreference = $preference
    }
    if ($LASTEXITCODE -ne 0) { throw "pnpm failed to start ('$($pnpm -join ' ') --version')." }

    # vodka.exe: fat LTO and one codegen unit, as the published builds are.
    Invoke-Build $repo @{
        DXC = $dxc
        RUSTFLAGS = '-C target-cpu=x86-64-v3'
        CARGO_ENCODED_RUSTFLAGS = $null
        CARGO_TARGET_DIR = $TargetDir
        CARGO_PROFILE_RELEASE_LTO = 'fat'
        CARGO_PROFILE_RELEASE_CODEGEN_UNITS = '1'
        VODKA_BUILD_ID = $buildId
    } { cargo build --release --locked -p larp --target $targetTriple }

    # vodka-znver5.exe: the same program for AMD Zen 5 (the launcher checks the CPU first).
    if (-not $NoZen5) {
        Invoke-Build $repo @{
            DXC = $dxc
            RUSTFLAGS = '-C target-cpu=znver5'
            CARGO_ENCODED_RUSTFLAGS = $null
            CARGO_TARGET_DIR = $zen5TargetDir
            CARGO_PROFILE_RELEASE_LTO = 'fat'
            CARGO_PROFILE_RELEASE_CODEGEN_UNITS = '1'
            VODKA_BUILD_ID = $buildId
        } { cargo build --release --locked -p larp --target $targetTriple }
    }

    # vodka-launcher.exe: the web UI, then the Tauri program that embeds it.
    Invoke-Build $launcherDir @{} { & $pnpm[0] @pnpmArgs install --frozen-lockfile }
    Invoke-Build $launcherDir @{} { & $pnpm[0] @pnpmArgs build }
    Invoke-Build (Join-Path $launcherDir 'src-tauri') @{
        RUSTFLAGS = $null
        CARGO_ENCODED_RUSTFLAGS = $null
        CARGO_TARGET_DIR = $launcherTargetDir
        VODKA_BUILD_ID = $buildId
    } { cargo build --release --locked }
}

foreach ($name in $gameExes.Keys) {
    Assert-BuildId $name ([IO.File]::ReadAllBytes($gameExes[$name])) $buildId
}
Assert-BuildId 'vodka-launcher.exe' ([IO.File]::ReadAllBytes($launcherExe)) $buildId

# No replacement shader files in the release (twelve are built into the executables,
# apps/larp/src/guarded.rs): the launcher and play.ps1 download
# VODKA v0.6.1's own (scripts/shader-pack.sha256 lists them). Only that list is shipped.
$shaderFiles = @()


$package = 'vodka-rdna-win64'
$zipName = "$package.zip"
$setupName = 'VODKA-Setup.exe'
$nrZipName = 'vodka-nr-win64.zip'
$dist = Join-Path $repo 'dist'
$release = Join-Path $dist $package
$stage = Join-Path $dist ('.release-' + [guid]::NewGuid().ToString('N') + '.part')
$payload = Join-Path $stage $package
$backup = Join-Path $stage 'previous'
$makensis = if (-not $SkipInstaller) { Find-Makensis } else { $null }

$rootFiles = @('vodka.exe', 'vodka-znver5.exe', 'vodka-launcher.exe', 'LICENSE', 'README.md', 'README.zh-CN.md', 'CHANGELOG.md', 'play.ps1')
$subfolders = @{
    'scripts' = '^(get-runtimes\.ps1|shader-pack\.sha256)$'
    'licenses' = '^(D3D12MA-(LICENSE|NOTICES)|VI-Ultrawide-CREDITS)\.txt$'
    'pipelines-list' = '^(created-pipelines\.bin|quad-pipelines\.txt)$'
    # The troubleshooting skill for a player's own AI (.claude/skills/vodka-rdna-fix).
    'vodka-rdna-fix' = '^(SKILL\.md|switches\.md|collect\.ps1|switch\.ps1|HOW-TO-USE(\.zh-CN)?\.md)$'
}
$copies = [ordered]@{
    'LICENSE' = 'LICENSE'
    'README.md' = 'README.md'
    'README.zh-CN.md' = 'README.zh-CN.md'
    'play.ps1' = 'scripts\play.ps1'
    'CHANGELOG.md' = 'CHANGELOG.md'
    'scripts/get-runtimes.ps1' = 'scripts\get-runtimes.ps1'
    'scripts/shader-pack.sha256' = 'scripts\shader-pack.sha256'
    'licenses/D3D12MA-LICENSE.txt' = 'crates\larp-gpu\d3d12ma\LICENSE.txt'
    'licenses/D3D12MA-NOTICES.txt' = 'crates\larp-gpu\d3d12ma\NOTICES.txt'
    'licenses/VI-Ultrawide-CREDITS.txt' = 'crates\larp-ultrawide\CREDITS.txt'
    'vodka-rdna-fix/SKILL.md' = '.claude\skills\vodka-rdna-fix\SKILL.md'
    'vodka-rdna-fix/collect.ps1' = '.claude\skills\vodka-rdna-fix\collect.ps1'
    'vodka-rdna-fix/switch.ps1' = '.claude\skills\vodka-rdna-fix\switch.ps1'
    'vodka-rdna-fix/switches.md' = '.claude\skills\vodka-rdna-fix\switches.md'
    'vodka-rdna-fix/HOW-TO-USE.md' = '.claude\skills\vodka-rdna-fix\HOW-TO-USE.md'
    'vodka-rdna-fix/HOW-TO-USE.zh-CN.md' = '.claude\skills\vodka-rdna-fix\HOW-TO-USE.zh-CN.md'
}
# The list of the game's pipelines, when the owner put one in pipelines-list/ (not in the
# repository; see pipelines-list/README.md): hashes and render state only. Its shaders
# (created-shaders.bin) are game code and never shipped; prepare-shaders makes them locally.
foreach ($name in @('created-pipelines.bin', 'quad-pipelines.txt')) {
    if (Test-Path -LiteralPath (Join-Path $repo "pipelines-list\$name") -PathType Leaf) {
        $copies["pipelines-list/$name"] = "pipelines-list\$name"
    }
}
if (Test-Path -LiteralPath (Join-Path $repo 'pipelines-list\created-shaders.bin')) {
    Write-Warning 'pipelines-list\created-shaders.bin holds the game''s own shaders: it is never shipped.'
}

# A release folder where someone installed runtimes or copied personal data is in use.
if (Test-Path -LiteralPath $release) {
    $existing = Get-Item -LiteralPath $release -Force
    if (-not $existing.PSIsContainer -or $existing.FullName -ne $release -or
        ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a normal release folder at '$release'."
    }
    foreach ($item in Get-ChildItem -LiteralPath $release -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Move '$($item.FullName)' out of the release folder before rebuilding."
        }
        if ($item.PSIsContainer -and $subfolders.ContainsKey($item.Name)) {
            foreach ($file in Get-ChildItem -LiteralPath $item.FullName -Force) {
                if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                    $file.Name -notmatch $subfolders[$item.Name]) {
                    throw "Move '$($file.FullName)' out of the release folder before rebuilding."
                }
            }
        } elseif ($item.PSIsContainer -or $item.Name -notin $rootFiles) {
            throw "Move '$($item.FullName)' out of the release folder before rebuilding."
        }
    }
}

try {
    New-Item -ItemType Directory -Path $payload -Force | Out-Null
    foreach ($folder in $subfolders.Keys) {
        New-Item -ItemType Directory -Path (Join-Path $payload $folder) | Out-Null
    }
    foreach ($name in $gameExes.Keys) {
        Copy-Item -LiteralPath $gameExes[$name] -Destination (Join-Path $payload $name)
    }
    Copy-Item -LiteralPath $launcherExe -Destination (Join-Path $payload 'vodka-launcher.exe')
    foreach ($name in $copies.Keys) {
        Copy-Item -LiteralPath (Join-Path $repo $copies[$name]) -Destination (Join-Path $payload $name)
    }
    # The switch list from this build's own source, not the copy last committed.
    & (Join-Path $PSScriptRoot 'switch-list.ps1') -Out (Join-Path $payload 'vodka-rdna-fix\switches.md')
    foreach ($shader in $shaderFiles) {
        Copy-Item -LiteralPath $shader.FullName -Destination (Join-Path $payload 'shader-replace')
    }

    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = Join-Path $stage $zipName
    $entryNames = @($gameExes.Keys) + @('vodka-launcher.exe') + @($copies.Keys) +
        @($shaderFiles | ForEach-Object { "shader-replace/$($_.Name)" })
    $archive = [IO.Compression.ZipFile]::Open($zip, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($entryName in $entryNames) {
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $archive, (Join-Path $payload $entryName), $entryName, [IO.Compression.CompressionLevel]::Optimal)
        }
    } finally {
        $archive.Dispose()
    }

    # Check what was zipped, not only what was built: every file present, both programs this build.
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $entries = @{}
        foreach ($entry in $archive.Entries) { $entries[$entry.FullName] = $entry }
        $missing = @($entryNames | Where-Object { -not $entries.ContainsKey($_) })
        if ($missing) { throw "The zip is missing: $($missing -join ', ')." }
        foreach ($name in @(@($gameExes.Keys) + 'vodka-launcher.exe')) {
            $memory = New-Object IO.MemoryStream
            $stream = $entries[$name].Open()
            try { $stream.CopyTo($memory) } finally { $stream.Dispose() }
            Assert-BuildId "zipped $name" $memory.ToArray() $buildId
        }
    } finally {
        $archive.Dispose()
    }

    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant()
    $sumLines = New-Object System.Collections.Generic.List[string]
    $sumLines.Add("$hash  $zipName")

    $setup = $null
    if ($makensis) {
        $nsi = Join-Path $PSScriptRoot 'vodka-setup.nsi'
        $icon = Join-Path $launcherDir 'src-tauri\icons\icon.ico'
        $setup = Join-Path $stage $setupName
        # Derive the uninstaller from the ZIP allowlist. User scripts and
        # custom replacements can share the same directories.
        $uninstallFiles = Join-Path $stage 'uninstall-files.nsh'
        $deletes = foreach ($entryName in $entryNames) {
            if ($entryName -notmatch '^[a-zA-Z0-9_./-]+$' -or $entryName.Contains('..')) {
                throw "Unexpected package name: $entryName"
            }
            'Delete "$INSTDIR\' + $entryName.Replace('/', '\') + '"'
        }
        Set-Content -LiteralPath $uninstallFiles -Value $deletes -Encoding ascii
        Invoke-Build $repo @{} {
            & $makensis /V2 "/DVERSION=$version" "/DPAYLOAD=$payload" "/DICON=$icon" "/DOUTFILE=$setup" "/DUNINSTALL_FILES=$uninstallFiles" $nsi
        }
        if (-not (Test-Path -LiteralPath $setup -PathType Leaf) -or (Get-Item -LiteralPath $setup).Length -lt 1MB) {
            throw "NSIS installer '$setup' is missing or unexpectedly small."
        }
        $setupHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $setup).Hash.ToLowerInvariant()
        $sumLines.Add("$setupHash  $setupName")
    }

    $nrZip = $null
    if ($NrDir) {
        $nrZip = Join-Path $stage $nrZipName
        $archive = [IO.Compression.ZipFile]::Open($nrZip, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($file in Get-ChildItem -LiteralPath $NrDir -Recurse -File) {
                if ($file.Name -eq 'nr_bench.exe') { continue }
                $entryName = 'nr/' + $file.FullName.Substring($NrDir.TrimEnd('\').Length + 1).Replace('\', '/')
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $archive, $file.FullName, $entryName, [IO.Compression.CompressionLevel]::Optimal)
            }
        } finally {
            $archive.Dispose()
        }
        $nrHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $nrZip).Hash.ToLowerInvariant()
        $sumLines.Add("$nrHash  $nrZipName")
    }

    $sums = Join-Path $stage 'SHA256SUMS.txt'
    Set-Content -LiteralPath $sums -Value $sumLines -Encoding ascii

    if (Test-Path -LiteralPath $release) { [IO.Directory]::Move($release, $backup) }
    try {
        [IO.Directory]::Move($payload, $release)
    } catch {
        if (Test-Path -LiteralPath $backup) { [IO.Directory]::Move($backup, $release) }
        throw
    }
    Move-Item -LiteralPath $zip -Destination (Join-Path $dist $zipName) -Force
    if ($setup) {
        Move-Item -LiteralPath $setup -Destination (Join-Path $dist $setupName) -Force
    }
    if ($nrZip) {
        Move-Item -LiteralPath $nrZip -Destination (Join-Path $dist $nrZipName) -Force
    }
    Move-Item -LiteralPath $sums -Destination (Join-Path $dist 'SHA256SUMS.txt') -Force
} finally {
    $preserveBackup = (Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $release)
    if ($preserveBackup) {
        Write-Warning "The previous release folder is still at '$backup'."
    } elseif (Test-Path -LiteralPath $stage -PathType Container) {
        $resolvedStage = (Resolve-Path -LiteralPath $stage).ProviderPath
        if ($resolvedStage -eq $stage -and $resolvedStage.StartsWith("$dist\", [StringComparison]::OrdinalIgnoreCase)) {
            Remove-Item -LiteralPath $resolvedStage -Recurse -Force
        }
    }
}

$installerNote = if ($makensis) { ", $(Join-Path $dist $setupName)" } else { '' }
Write-Host "Wrote $(Join-Path $dist $zipName)$installerNote and SHA256SUMS.txt: v$version, build $buildId ($(@($shaderFiles).Count) shader files)."
