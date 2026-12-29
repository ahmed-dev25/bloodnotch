#Requires -Version 5.1
<#
.SYNOPSIS
    Build Bloodnotch, embed the icon/version, make the portable zip and NSIS installer, and write
    SHA256SUMS.txt. Everything is unsigned (no code signing).
.DESCRIPTION
    Artifacts written to dist\:
      bloodnotch.exe                       - raw executable (icon + version embedded)
      chime.wav                            - timer / reminder alert sound played next to the exe
      Bloodnotch-<ver>-portable.zip        - exe + chime.wav + README + LICENSE + CHANGELOG
      Bloodnotch-<ver>-setup.exe           - per-user NSIS installer (Start Menu, uninstaller,
                                             optional autostart [on] and Desktop shortcut [off])
      SHA256SUMS.txt                       - SHA-256 for the artifacts above
.EXAMPLE
    pwsh -File scripts/package.ps1
    pwsh -File scripts/package.ps1 -SkipBuild -Version 0.2.0
#>
param(
    [string]$Version = "0.2.0",
    [switch]$SkipBuild,
    [switch]$RequireInstaller,
    [switch]$SkipLint,
    [string]$MakeNsis = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null

if (-not $SkipBuild) {
    Write-Host "==> build (scripts\build.ps1)" -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot "build.ps1") -Version $Version -SkipLint:$SkipLint
    if ($LASTEXITCODE -ne 0) { throw "build failed" }
}

$exe = Join-Path $dist "bloodnotch.exe"
if (-not (Test-Path $exe)) { throw "missing build output: $exe (run scripts\build.ps1 first)" }

# Make sure the icon + version resource are present even when -SkipBuild is used.
Write-Host "==> embed icon + version resource" -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "embed_resources.ps1") -Exe $exe -Version $Version
if ($LASTEXITCODE -ne 0) { throw "resource embedding failed" }

# The alert chime must sit next to the executable in dist\ (portable zip + installer payload).
$chime = Join-Path $dist "chime.wav"
$chimeSrc = Join-Path $root "assets\chime.wav"
if (-not (Test-Path $chimeSrc)) { throw "missing $chimeSrc (generate it with: python scripts\make_chime.py)" }
if (-not (Test-Path $chime) -or ((Get-FileHash $chime -Algorithm SHA256).Hash -ne (Get-FileHash $chimeSrc -Algorithm SHA256).Hash)) {
    Copy-Item $chimeSrc $chime -Force
}

# ---- Portable zip -------------------------------------------------------------------------
$portable = Join-Path $dist "Bloodnotch-$Version-portable.zip"
$stage = Join-Path $dist "_portable-stage"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force -Path $stage | Out-Null
Copy-Item $exe (Join-Path $stage "bloodnotch.exe")
Copy-Item $chime (Join-Path $stage "chime.wav")
foreach ($doc in @("README.md", "LICENSE", "CHANGELOG.md")) {
    $src = Join-Path $root $doc
    if (Test-Path $src) { Copy-Item $src (Join-Path $stage $doc) }
}
if (Test-Path $portable) { Remove-Item -Force $portable }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $portable -CompressionLevel Optimal
Remove-Item -Recurse -Force $stage
Write-Host ("  portable zip: {0} ({1:N0} bytes)" -f (Split-Path $portable -Leaf), (Get-Item $portable).Length)

# ---- NSIS installer -----------------------------------------------------------------------
$nsis = ""
if ($MakeNsis -and (Test-Path $MakeNsis)) { $nsis = $MakeNsis }
else {
    $cmd = Get-Command makensis.exe -ErrorAction SilentlyContinue
    if ($cmd) { $nsis = $cmd.Source }
    elseif (Test-Path "${env:ProgramFiles(x86)}\NSIS\makensis.exe") { $nsis = "${env:ProgramFiles(x86)}\NSIS\makensis.exe" }
    elseif (Test-Path "$env:ProgramFiles\NSIS\makensis.exe") { $nsis = "$env:ProgramFiles\NSIS\makensis.exe" }
}

$installer = Join-Path $dist "Bloodnotch-$Version-setup.exe"
if ($nsis) {
    if (Test-Path $installer) { Remove-Item -Force $installer }
    Write-Host "==> makensis packaging\bloodnotch.nsi" -ForegroundColor Cyan
    Push-Location (Join-Path $root "packaging")
    try {
        & $nsis /V2 "/DAPP_VERSION=$Version" "bloodnotch.nsi"
        if ($LASTEXITCODE -ne 0) { throw "makensis failed" }
    }
    finally { Pop-Location }
    if (-not (Test-Path $installer)) { throw "installer not produced: $installer" }
} else {
    $msg = "NSIS (makensis.exe) not found; installer skipped. Install NSIS 3 (winget install NSIS.NSIS) or pass -MakeNsis <path>."
    if ($RequireInstaller) { throw $msg }
    Write-Host "==> $msg" -ForegroundColor Yellow
}

# ---- Checksums ----------------------------------------------------------------------------
$lines = @()
foreach ($f in @($exe, $chime, $portable, $installer)) {
    if (Test-Path $f) {
        $h = (Get-FileHash $f -Algorithm SHA256).Hash.ToLowerInvariant()
        $lines += "$h  $(Split-Path $f -Leaf)"
    }
}
$sums = Join-Path $dist "SHA256SUMS.txt"
Set-Content -Path $sums -Value ($lines -join "`n") -Encoding ascii

Write-Host ""
Write-Host "Artifacts:" -ForegroundColor Green
Get-ChildItem $dist -File | Where-Object { $_.Name -match '^(bloodnotch\.exe|chime\.wav|Bloodnotch-.*-(setup|portable)\.(exe|zip))$' } |
    Sort-Object Name | ForEach-Object { "  {0,-34} {1,10:N0} bytes" -f $_.Name, $_.Length }
if (Test-Path $installer) { "  installer: $(Split-Path $installer -Leaf)" } else { "  installer: skipped" }
"  checksums: $sums"
