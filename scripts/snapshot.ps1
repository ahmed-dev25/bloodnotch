#Requires -Version 5.1
<#
.SYNOPSIS
    Render the headless design snapshots of Bloodnotch into dist\preview.
.DESCRIPTION
    Runs dist\bloodnotch.exe --snapshot <dir> (offscreen D3D12, no visible window) and verifies
    that the 15 expected PNGs were written: collapsed (idle wordmark), collapsed_timer,
    collapsed_battery, collapsed_reminder, mid_expand, mid_reveal, expanded_media,
    expanded_clock, expanded_system, expanded_timer, expanded_calendar (with agenda),
    expanded_shelf, expanded_settings, drips_open and expanded_media_classic.
.EXAMPLE
    pwsh -File scripts/snapshot.ps1
#>
param(
    [string]$Exe = (Join-Path (Split-Path -Parent $PSScriptRoot) "dist\bloodnotch.exe"),
    [string]$OutDir = (Join-Path (Split-Path -Parent $PSScriptRoot) "dist\preview")
)

$ErrorActionPreference = "Stop"
if (-not (Test-Path $Exe)) { throw "missing $Exe (run scripts\build.ps1 first)" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Get-ChildItem $OutDir -Filter *.png -ErrorAction SilentlyContinue | Remove-Item -Force

$full = (Resolve-Path $OutDir).Path
$p = Start-Process -FilePath $Exe -ArgumentList "--snapshot", $full -PassThru -Wait -NoNewWindow
if ($p.ExitCode -ne 0) { throw "bloodnotch --snapshot failed with exit code $($p.ExitCode)" }

$expected = @("collapsed", "collapsed_timer", "collapsed_battery", "collapsed_reminder", "mid_expand", "mid_reveal", "expanded_media", "expanded_clock", "expanded_system", "expanded_timer", "expanded_calendar", "expanded_shelf", "expanded_settings", "drips_open", "expanded_media_classic")
foreach ($name in $expected) {
    $f = Join-Path $full "$name.png"
    if (-not (Test-Path $f)) { throw "missing snapshot $f" }
    $len = (Get-Item $f).Length
    if ($len -lt 2000) { throw "snapshot too small ($len bytes): $f" }
    Write-Host ("  {0,-20} {1,8:N0} bytes" -f "$name.png", $len)
}
Write-Host "snapshots OK -> $full" -ForegroundColor Green
exit 0
