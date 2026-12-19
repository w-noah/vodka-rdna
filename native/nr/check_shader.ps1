# picture_copy_cs.h is picture_copy.hlsl, compiled: compiles it again and compares. Exit code 1 when they differ.
$ErrorActionPreference = 'Stop'
$fxc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\fxc.exe" |
    Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
if (-not $fxc) { throw 'no fxc.exe: the Windows SDK is not there' }
$made = Join-Path ([IO.Path]::GetTempPath()) "picture_copy_cs-$PID.h"
& $fxc.FullName /nologo /T cs_5_0 /E main /O3 /Qstrip_reflect /Qstrip_debug /Vn kPictureCopyCs /Fh $made "$PSScriptRoot\picture_copy.hlsl"
if ($LASTEXITCODE) { throw "fxc: $LASTEXITCODE" }
# The program's bytes: what stands between the braces.
function Get-Program([string]$path) {
    if ([IO.File]::ReadAllText($path) -notmatch '(?s)kPictureCopyCs\[\]\s*=\s*\{([^}]+)\}') { throw "no program in $path" }
    $Matches[1] -replace '\s', ''
}
$same = (Get-Program $made) -ceq (Get-Program "$PSScriptRoot\picture_copy_cs.h")
Remove-Item $made
if (-not $same) { Write-Host 'picture_copy_cs.h is not what picture_copy.hlsl compiles to: make it again (the command is in the .hlsl)'; exit 1 }
Write-Host "picture_copy_cs.h is picture_copy.hlsl, compiled ($($fxc.Directory.Parent.Name))"
