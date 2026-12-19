<#
.SYNOPSIS
    Writes switches.md: every LARP_* switch the source reads, where it is read, and
    what the README and the source's comments say about it. The troubleshooting skill
    (.claude/skills/vodka-rdna-fix) ships it, so a player's AI can find the switch for
    a problem without the source. build-release.ps1 runs this for each release.

.EXAMPLE
    pwsh scripts/switch-list.ps1                       # updates the skill's copy
    pwsh scripts/switch-list.ps1 -Out dist\switches.md
#>
param(
    [string]$Out
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not $Out) { $Out = Join-Path $repo '.claude/skills/vodka-rdna-fix/switches.md' }

function Clean([string]$text) {
    $t = $text -replace '^\s*(///?!?|//|[-*]|\|)\s*', '' -replace '\s*\|\s*$', '' -replace '\|', '/' -replace '\s+', ' '
    $t = $t.Trim()
    if ($t.Length -gt 400) { $t = $t.Substring(0, 397) + '...' }
    return $t
}

function Relative([string]$path) {
    $full = [IO.Path]::GetFullPath($path)
    $root = [IO.Path]::GetFullPath($repo).TrimEnd('\', '/')
    return $full.Substring($root.Length + 1) -replace '\\', '/'
}

$files = @(Get-ChildItem -Path (Join-Path $repo 'crates'), (Join-Path $repo 'apps') -Recurse -Filter '*.rs' -File |
    Where-Object { $_.FullName -notmatch '[\\/]target[\\/]' })

# The switches the launcher sets from its own settings: a player's Custom
# Environment Variable of the same name overrides the setting.
$managed = @{}
$proc = [IO.File]::ReadAllText((Join-Path $repo 'launcher/src-tauri/src/process.rs'))
$block = [regex]::Match($proc, '(?s)MANAGED_LARP_ENV_KEYS: &\[&str\] = &\[(.*?)\];')
foreach ($m in [regex]::Matches($block.Groups[1].Value, '"(LARP_[A-Z0-9_]+)"')) { $managed[$m.Groups[1].Value] = $true }

$sites = @{}   # name -> @{ file; line; weak }
$texts = @{}   # file -> lines
foreach ($f in $files) {
    $lines = [IO.File]::ReadAllLines($f.FullName)
    $rel = Relative $f.FullName
    $texts[$rel] = $lines
    for ($i = 0; $i -lt $lines.Length; $i++) {
        $line = $lines[$i]
        if ($line -notmatch '"LARP_') { continue }
        # The cache manifest only lists names, and a test only checks a value.
        $weak = ($rel -match 'manifest\.rs$') -or ($line -match 'assert')
        foreach ($m in [regex]::Matches($line, '"(LARP_[A-Z0-9_]+)"')) {
            $name = $m.Groups[1].Value
            $have = $sites[$name]
            if (-not $have -or ($have.weak -and -not $weak)) {
                $sites[$name] = @{ file = $rel; line = $i + 1; weak = $weak }
            }
        }
    }
}
foreach ($name in $managed.Keys) {
    if (-not $sites.ContainsKey($name)) { $sites[$name] = @{ file = 'launcher/src-tauri/src/process.rs'; line = 0; weak = $true } }
}

$readme = [IO.File]::ReadAllLines((Join-Path $repo 'README.md'))
# Comments anywhere that name a switch in backticks, for a read with none above it.
$docs = @{}
foreach ($rel in $texts.Keys) {
    foreach ($line in $texts[$rel]) {
        if ($line -match '^\s*//' -and $line -match '`(LARP_[A-Z0-9_]+)[`= ]') {
            if (-not $docs.ContainsKey($Matches[1])) { $docs[$Matches[1]] = Clean $line }
        }
    }
}

$rows = foreach ($name in ($sites.Keys | Sort-Object)) {
    $s = $sites[$name]
    $what = @()
    $r = $readme | Where-Object { $_ -match "``$name[``= ]" } | Select-Object -First 1
    if ($r) { $what += 'README: ' + (Clean $r) }
    $note = $null
    if ($s.line -gt 0) {
        $lines = $texts[$s.file]
        # The nearest block of comment lines above the read, whole.
        for ($i = $s.line - 2; $i -ge [Math]::Max(0, $s.line - 14); $i--) {
            if ($lines[$i] -match '^\s*//') {
                $end = $i
                while ($i -gt 0 -and $lines[$i - 1] -match '^\s*//' -and ($end - $i) -lt 8) { $i-- }
                $note = Clean ((($lines[$i..$end] | ForEach-Object { $_ -replace '^\s*///?!?\s*', '' }) -join ' '))
                break
            }
        }
    }
    if (-not $note -and $docs.ContainsKey($name)) { $note = $docs[$name] }
    if ($note) { $what += $note }
    $where = if ($s.line -gt 0) { "$($s.file):$($s.line)" } else { $s.file }
    $by = if ($managed.ContainsKey($name)) { 'launcher setting' } else { '' }
    "| ``$name`` | $by | $where | $($what -join ' / ') |"
}

$commit = & git -C $repo rev-parse --short=12 HEAD 2>$null
if (-not $commit) { $commit = 'unknown' }
$head = @(
    '# vodka-rdna switches',
    '',
    "Every ``LARP_*`` switch the source reads ($($sites.Count)), generated from commit $commit by",
    '`scripts/switch-list.ps1`. Search this file for a word of the symptom (ray, mesh, pipeline,',
    'stall, pacing...). Before using a switch, read what it says here and, if you can go online,',
    "the line it is read at: https://github.com/VGLALALA/vodka-rdna/blob/$commit/<file>#L<line>.",
    '',
    'A player sets one in the launcher: Settings, Custom Environment Variables (or',
    '`switch.ps1 -Set NAME=value`). "launcher setting": the launcher sets it from one of',
    'its own settings, and a custom variable of the same name overrides that setting.',
    '',
    '| Switch | Set by | Read at | What the README and the source say |',
    '| --- | --- | --- | --- |'
)
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Out) | Out-Null
[IO.File]::WriteAllLines($Out, [string[]]($head + $rows), (New-Object Text.UTF8Encoding $false))
Write-Host "$($sites.Count) switches -> $Out"
