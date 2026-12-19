<#
.SYNOPSIS
Copies this fork's GitHub branches, tags and releases to the mirror on git.gtahub.st.
.DESCRIPTION
1. Pushes every branch and tag that GitHub (the origin remote) has to the mirror, so the mirror's
   branches and tags point where GitHub's do. A mirror branch that GitHub's moved past or
   rewrote is overwritten.
2. For each published GitHub release (drafts are skipped), creates or updates the release of the
   same tag on the mirror (title, notes, pre-release flag) and uploads every asset the mirror
   does not have yet with the same name and size. Releases are copied oldest first, so the
   mirror's "latest" release matches GitHub's. An asset past the mirror's upload limit (100 MB) is
   linked from the notes instead.

Git uses SSH by default (the key added to the VGLALALA account on git.gtahub.st). With an https
GitUrl, git authenticates with the token instead. Releases need an API token of that account with
the write:repository scope, in GTAHUB_TOKEN. Releases come from GitHub through the gh CLI, which
must be signed in, or have GH_TOKEN set.

.github/workflows/mirror-gtahub.yml runs this for every push (git only) and every published or
edited release.
.PARAMETER Tag
Only copy the releases of these tags. Default: every published release.
.PARAMETER GitUrl
Where to push. Default: ssh://git@ssh.gtahub.st/VGLALALA/vodka-rdna.git
.PARAMETER SkipGit
Do not push branches and tags.
.PARAMETER SkipReleases
Do not copy releases (no token needed).
.EXAMPLE
.\scripts\mirror-release.ps1
.EXAMPLE
.\scripts\mirror-release.ps1 -Tag v1.4.1-pre.4
#>
[CmdletBinding()]
param(
    [string[]]$Tag,
    [string]$GitUrl = 'ssh://git@ssh.gtahub.st/VGLALALA/vodka-rdna.git',
    [switch]$SkipGit,
    [switch]$SkipReleases,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'
if ($Help) {
    Get-Help $PSCommandPath -Detailed
    return
}

$GitHubRepo = 'VGLALALA/vodka-rdna'
$MirrorUser = 'VGLALALA'
$MirrorApi = 'https://git.gtahub.st/api/v1/repos/VGLALALA/vodka-rdna'
$Token = $env:GTAHUB_TOKEN
# Cloudflare, in front of the mirror, refuses an upload past 100 MB (413). Larger files are not copied: the mirror's
# notes link to them on GitHub instead.
$MaxAssetBytes = 99000000
# In Windows PowerShell 5.1, plain `curl` is Invoke-WebRequest.
$Curl = if ($env:OS -eq 'Windows_NT') { 'curl.exe' } else { 'curl' }

# gh prints UTF-8; release notes carry non-ASCII text. No BOM: it would reach curl's stdin.
$utf8 = New-Object Text.UTF8Encoding $false
[Console]::OutputEncoding = $utf8
$OutputEncoding = $utf8

function Invoke-Native {
    param([string]$File, [string[]]$Arguments)
    $output = & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$File $($Arguments[0]) failed (exit $LASTEXITCODE)." }
    return $output
}

function Push-Refs {
    Write-Host "Fetching branches and tags from GitHub..."
    Invoke-Native git @('fetch', '--quiet', '--prune', '--tags', '--force', 'origin', '+refs/heads/*:refs/remotes/origin/*') | Out-Null

    $refspecs = @()
    foreach ($line in (Invoke-Native git @('ls-remote', '--heads', 'origin'))) {
        $name = ($line -split "`t")[1] -replace '^refs/heads/', ''
        $refspecs += "+refs/remotes/origin/${name}:refs/heads/$name"
    }
    foreach ($line in (Invoke-Native git @('ls-remote', '--tags', 'origin'))) {
        $ref = ($line -split "`t")[1]
        if ($ref -like '*^{}') { continue }
        $refspecs += "+${ref}:$ref"
    }
    if (-not $refspecs) { throw 'GitHub reported no branches or tags.' }

    $saved = @{}
    if ($GitUrl -like 'https://*') {
        if (-not $Token) { throw 'Pushing over https needs GTAHUB_TOKEN.' }
        # In the environment rather than on the command line, so the token is not in the
        # process list.
        $basic = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${MirrorUser}:$Token"))
        $saved = @{ GIT_CONFIG_COUNT = $env:GIT_CONFIG_COUNT; GIT_CONFIG_KEY_0 = $env:GIT_CONFIG_KEY_0; GIT_CONFIG_VALUE_0 = $env:GIT_CONFIG_VALUE_0 }
        $env:GIT_CONFIG_COUNT = '1'
        $env:GIT_CONFIG_KEY_0 = 'http.extraHeader'
        $env:GIT_CONFIG_VALUE_0 = "Authorization: Basic $basic"
    }
    try {
        Write-Host "Pushing $($refspecs.Count) branches and tags to $GitUrl..."
        Invoke-Native git (@('push', '--porcelain', $GitUrl) + $refspecs) | Where-Object { $_ -match '^[+*!-]' } | ForEach-Object { Write-Host "  $_" }
    } finally {
        foreach ($key in $saved.Keys) { Set-Item "env:$key" $saved[$key] }
    }
}

function Invoke-Mirror {
    param([string]$Method, [string]$Path, $Body)
    $params = @{
        Method  = $Method
        Uri     = "$MirrorApi$Path"
        Headers = @{ Authorization = "token $Token"; Accept = 'application/json' }
        UseBasicParsing = $true
    }
    if ($null -ne $Body) {
        $params.Body = $utf8.GetBytes(($Body | ConvertTo-Json -Depth 5))
        $params.ContentType = 'application/json; charset=utf-8'
    }
    try {
        return Invoke-RestMethod @params
    } catch {
        $response = $_.Exception.Response
        if ($Method -eq 'GET' -and $response -and [int]$response.StatusCode -eq 404) { return $null }
        throw
    }
}

function Send-Asset {
    param([int]$ReleaseId, [string]$Path)
    $name = Split-Path $Path -Leaf
    $uri = "$MirrorApi/releases/$ReleaseId/assets?name=$([Uri]::EscapeDataString($name))"
    # The header goes in through stdin (-K -) so the token is not in the process list.
    $config = "header = `"Authorization: token $Token`""
    $out = $config | & $Curl -sS --fail-with-body -K - -X POST -F "attachment=@$Path" $uri
    if ($LASTEXITCODE -ne 0) { throw "Uploading $name failed: $out" }
}

function Copy-Release {
    param([string]$TagName, [string]$Scratch)
    $gh = Invoke-Native gh @('release', 'view', $TagName, '-R', $GitHubRepo, '--json', 'tagName,name,body,isDraft,isPrerelease,assets') | Out-String | ConvertFrom-Json
    if ($gh.isDraft) {
        Write-Host "${TagName}: draft on GitHub, skipped."
        return
    }

    $body = $gh.body
    $tooLarge = @($gh.assets | Where-Object { [int64]$_.size -gt $MaxAssetBytes })
    if ($tooLarge) {
        $links = $tooLarge | ForEach-Object { "- [$($_.name)]($($_.url)) ($([math]::Round($_.size / 1MB, 1)) MB)" }
        $body = "> **Too large for this mirror, download from GitHub:**`n$($links -join "`n")`n`n$body"
    }

    $fields = @{ tag_name = $TagName; name = $gh.name; body = $body; draft = $false; prerelease = [bool]$gh.isPrerelease }
    $mirror = Invoke-Mirror GET "/releases/tags/$([Uri]::EscapeDataString($TagName))"
    if ($mirror) {
        if ($mirror.name -ne $gh.name -or $mirror.body -ne $body -or [bool]$mirror.prerelease -ne [bool]$gh.isPrerelease -or $mirror.draft) {
            $mirror = Invoke-Mirror PATCH "/releases/$($mirror.id)" $fields
            Write-Host "${TagName}: release updated."
        }
    } else {
        $mirror = Invoke-Mirror POST '/releases' $fields
        Write-Host "${TagName}: release created."
    }

    $have = @{}
    foreach ($asset in @($mirror.assets)) { if ($asset) { $have[$asset.name] = $asset } }
    foreach ($asset in @($gh.assets)) {
        if ([int64]$asset.size -gt $MaxAssetBytes) {
            Write-Host "${TagName}: $($asset.name) is past the mirror's upload limit: linked from the notes."
            continue
        }
        $existing = $have[$asset.name]
        if ($existing -and [int64]$existing.size -eq [int64]$asset.size) { continue }
        if ($existing) {
            Invoke-Mirror DELETE "/releases/$($mirror.id)/assets/$($existing.id)" | Out-Null
        }
        $dir = Join-Path $Scratch ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir | Out-Null
        Invoke-Native gh @('release', 'download', $TagName, '-R', $GitHubRepo, '-D', $dir, '-p', $asset.name) | Out-Null
        $file = Join-Path $dir $asset.name
        if ((Get-Item -LiteralPath $file).Length -ne [int64]$asset.size) { throw "${TagName}: $($asset.name) downloaded with the wrong size." }
        Send-Asset $mirror.id $file
        Remove-Item -LiteralPath $dir -Recurse -Force
        Write-Host "${TagName}: uploaded $($asset.name) ($([math]::Round($asset.size / 1MB, 1)) MB)."
    }
}

if (-not $SkipGit) { Push-Refs }

if (-not $SkipReleases) {
    if (-not $Token) {
        throw 'Copying releases needs GTAHUB_TOKEN: an access token of the VGLALALA account on git.gtahub.st with the write:repository scope (Settings > Applications). Pass -SkipReleases to push git only.'
    }
    if (-not $Tag) {
        # gh lists newest first; copy oldest first.
        $Tag = @(Invoke-Native gh @('release', 'list', '-R', $GitHubRepo, '-L', '1000', '--json', 'tagName,isDraft', '-q', '.[] | select(.isDraft | not) | .tagName'))
        [array]::Reverse($Tag)
    }
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('mirror-release-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $scratch | Out-Null
    try {
        foreach ($t in $Tag) { Copy-Release $t $scratch }
    } finally {
        Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host 'Mirror is up to date: https://git.gtahub.st/VGLALALA/vodka-rdna'
