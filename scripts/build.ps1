#Requires -Version 5.1
<#
.SYNOPSIS
    Check, test, build and snapshot Bloodnotch.
.EXAMPLE
    pwsh -File scripts/build.ps1
    pwsh -File scripts/build.ps1 -SkipSnapshot -SkipLint
#>
param(
    [switch]$SkipLint,
    [switch]$SkipSnapshot,
    [switch]$StrictLint,
    [string]$Output = "dist\bloodnotch.exe",
    [string]$Version = "0.2.0"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$blood = Join-Path $env:LOCALAPPDATA "Programs\Blood\bin\blood.exe"
if (-not (Test-Path $blood)) { throw "Blood 0.0.23 not found at $blood. Run the installer first." }

# Make the per-user Blood + LLVM toolchains visible to blood test/build even when the
# caller's shell does not have them on PATH yet (blood test needs clang.exe).
foreach ($dir in @((Join-Path $env:LOCALAPPDATA "Programs\Blood\bin"), (Join-Path $env:LOCALAPPDATA "Programs\LLVM\bin"), "C:\Program Files\LLVM\bin")) {
    if ((Test-Path (Join-Path $dir "clang.exe")) -or (Test-Path (Join-Path $dir "blood.exe"))) {
        if (($env:PATH -split ';') -notcontains $dir) { $env:PATH = "$dir;$env:PATH" }
    }
}

Write-Host "==> blood pkg fetch" -ForegroundColor Cyan
& $blood pkg fetch
if ($LASTEXITCODE -ne 0) { throw "blood pkg fetch failed" }

Write-Host "==> blood check" -ForegroundColor Cyan
& $blood check
if ($LASTEXITCODE -ne 0) { throw "blood check failed" }

Write-Host "==> blood test" -ForegroundColor Cyan
& $blood test
if ($LASTEXITCODE -ne 0) { throw "blood test failed" }

if (-not $SkipLint) {
    Write-Host "==> blood lint (advisory)" -ForegroundColor Cyan
    & $blood lint
    if ($LASTEXITCODE -ne 0) {
        if ($StrictLint) { throw "blood lint failed" }
        Write-Host "blood lint reported findings (advisory); pass -StrictLint to make lint failures fatal." -ForegroundColor Yellow
    }
}

Write-Host "==> blood build $Output" -ForegroundColor Cyan
$outPath = Join-Path $root $Output
New-Item -ItemType Directory -Force -Path (Split-Path $outPath) | Out-Null
& $blood build bloodnotch.main -o $outPath
if ($LASTEXITCODE -ne 0) { throw "blood build failed" }

Write-Host "==> embed icon + version resource" -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "embed_resources.ps1") -Exe $outPath -Version $Version
if ($LASTEXITCODE -ne 0) { throw "resource embedding failed" }

# The timer / reminder alert chime ships next to the executable (PlaySoundW plays it async).
Write-Host "==> copy alert chime" -ForegroundColor Cyan
$chimeSrc = Join-Path $root "assets\chime.wav"
if (-not (Test-Path $chimeSrc)) { throw "missing $chimeSrc (generate it with: python scripts\make_chime.py)" }
$outDir = Split-Path -Parent $outPath
Copy-Item $chimeSrc (Join-Path $outDir "chime.wav") -Force
Write-Host ("  chime.wav -> {0}" -f $outDir)

if (-not $SkipSnapshot) {
    Write-Host "==> snapshots" -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot "snapshot.ps1")
    if ($LASTEXITCODE -ne 0) { throw "snapshot render failed" }
}

Write-Host "OK" -ForegroundColor Green
