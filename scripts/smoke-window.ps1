#Requires -Version 5.1
<#
.SYNOPSIS
    Live smoke test for the real Bloodnotch overlay window (v0.2).
.DESCRIPTION
    Launches dist\bloodnotch.exe with an isolated settings directory (BLOODNOTCH_DATA_DIR) and
    drives the real Win32 overlay:
      - styles: WS_POPUP, topmost, tool window, no-activate, no redirection bitmap, no caption;
      - idle 196x30 notch at top-centre;
      - click on the collapsed notch pins it open with a blood-drip burst: the window grows to
        580x404, then settles to 580x210 at top-centre once the drips end;
      - tab clicks (Media, Clock, System, Timer, Calendar) each work and drip/settle back;
      - body click + leave unpins and collapses; leave on a collapsed notch keeps it closed;
      - Ctrl+Alt+N (WM_HOTKEY 1) expands with a burst and collapses again;
      - Ctrl+Alt+T (WM_HOTKEY 3) toggles the timer without changing the window;
      - Settings page: the six switch cards (theme, chime, drips, shelf, agenda, autostart)
        persist to settings.json; autostart also writes / removes the HKCU Run value;
      - WM_DROPFILES with a synthetic HDROP drops a file onto the shelf and opens it;
      - clear-all + body click + leave collapses; quit hotkey exits with code 0;
      - --probe reads agenda.txt from the isolated data folder and reports its entries;
      - chime.wav is present next to the executable.
    The HKCU Run value "Bloodnotch" is saved before the test and restored afterwards.
    The real cursor is moved to the bottom-left corner for the duration (so the host's hover
    probe does not treat the panel as hovered) and restored afterwards. Mouse input is posted to
    the window so the test also works when the interactive desktop is locked.
.EXAMPLE
    pwsh -File scripts/smoke-window.ps1
#>
param(
    [string]$Exe = (Join-Path (Split-Path -Parent $PSScriptRoot) "dist\bloodnotch.exe")
)

$ErrorActionPreference = "Stop"

Add-Type @"
using System;
using System.IO;
using System.Text;
using System.Runtime.InteropServices;
public static class BnSmoke {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder sb, int n);
  [DllImport("user32.dll", EntryPoint="GetWindowLongPtrW")] public static extern IntPtr GetWindowLongPtr(IntPtr h, int idx);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int index);
  [DllImport("kernel32.dll")] public static extern IntPtr GlobalAlloc(uint flags, UIntPtr bytes);
  [DllImport("kernel32.dll")] public static extern IntPtr GlobalLock(IntPtr h);
  [DllImport("kernel32.dll")] public static extern bool GlobalUnlock(IntPtr h);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }

  public static IntPtr Find(uint pid, string title) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((h, l) => {
      uint wp; GetWindowThreadProcessId(h, out wp);
      if (wp == pid) {
        var t = new StringBuilder(256); GetWindowTextW(h, t, 256);
        if (t.ToString() == title) { found = h; return false; }
      }
      return true;
    }, IntPtr.Zero);
    return found;
  }
  public static long Style(IntPtr h) { return (long)GetWindowLongPtr(h, -16) & 0xFFFFFFFFL; }
  public static long ExStyle(IntPtr h) { return (long)GetWindowLongPtr(h, -20) & 0xFFFFFFFFL; }
  public static RECT Rect(IntPtr h) { RECT r; GetWindowRect(h, out r); return r; }
  public static string Sig(IntPtr h) {
    RECT r = Rect(h);
    return string.Format("{0}x{1}@{2},{3} style=0x{4:X8} ex=0x{5:X8} visible={6}", r.R - r.L, r.B - r.T, r.L, r.T, Style(h), ExStyle(h), IsWindowVisible(h));
  }
  public static IntPtr LP(int x, int y) { return (IntPtr)((y << 16) | (x & 0xFFFF)); }
  public static void Click(IntPtr h, int x, int y) {
    PostMessageW(h, 0x0201, (IntPtr)1, LP(x, y)); // WM_LBUTTONDOWN
    System.Threading.Thread.Sleep(45);
    PostMessageW(h, 0x0202, IntPtr.Zero, LP(x, y)); // WM_LBUTTONUP
  }
  // Builds a wide DROPFILES block (pFiles=20, fWide=1) usable as an HDROP with DragQueryFileW.
  public static IntPtr MakeHDrop(string[] paths) {
    using (var ms = new MemoryStream()) {
      ms.Write(new byte[20], 0, 20);
      foreach (var p in paths) {
        var b = Encoding.Unicode.GetBytes(p);
        ms.Write(b, 0, b.Length);
        ms.WriteByte(0); ms.WriteByte(0);
      }
      ms.WriteByte(0); ms.WriteByte(0);
      var data = ms.ToArray();
      BitConverter.GetBytes(20).CopyTo(data, 0);
      BitConverter.GetBytes(1).CopyTo(data, 16);
      IntPtr h = GlobalAlloc(0x0042, (UIntPtr)data.Length);
      IntPtr ptr = GlobalLock(h);
      Marshal.Copy(data, 0, ptr, data.Length);
      GlobalUnlock(h);
      return h;
    }
  }
}
"@

$script:failures = 0
function Check([bool]$cond, [string]$name, [string]$detail = "") {
    if ($cond) { Write-Host "  PASS  $name" -ForegroundColor Green }
    else { Write-Host "  FAIL  $name  $detail" -ForegroundColor Red; $script:failures += 1 }
}
function Get-Rect([IntPtr]$h) { return [BnSmoke]::Rect($h) }
function Wait-For([scriptblock]$cond, [int]$timeoutMs = 2500) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $timeoutMs) {
        if (& $cond) { return $true }
        Start-Sleep -Milliseconds 25
    }
    return (& $cond)
}
function Test-CollapsedAt([IntPtr]$h, [int]$x) { $r = Get-Rect $h; return (($r.R - $r.L) -eq 196 -and ($r.B - $r.T) -eq 30 -and $r.L -eq $x -and $r.T -eq 0) }
function Test-ExpandedAny([IntPtr]$h, [int]$x) { $r = Get-Rect $h; $hh = $r.B - $r.T; return (($r.R - $r.L) -eq 580 -and ($hh -eq 210 -or $hh -eq 404) -and $r.L -eq $x -and $r.T -eq 0) }
function Test-TallAt([IntPtr]$h, [int]$x) { $r = Get-Rect $h; return (($r.R - $r.L) -eq 580 -and ($r.B - $r.T) -eq 404 -and $r.L -eq $x -and $r.T -eq 0) }
function Test-SettledAt([IntPtr]$h, [int]$x) { $r = Get-Rect $h; return (($r.R - $r.L) -eq 580 -and ($r.B - $r.T) -eq 210 -and $r.L -eq $x -and $r.T -eq 0) }
function Click([IntPtr]$h, [int]$x, [int]$y) { [BnSmoke]::Click($h, $x, $y) }
function Leave([IntPtr]$h) { [void][BnSmoke]::PostMessageW($h, 0x02A3, [IntPtr]::Zero, [IntPtr]::Zero) } # WM_MOUSELEAVE
function Hotkey([IntPtr]$h, [int]$id) { [void][BnSmoke]::PostMessageW($h, 0x0312, [IntPtr]$id, [IntPtr]::Zero) } # WM_HOTKEY

if (-not (Test-Path $Exe)) { throw "missing $Exe (build first: scripts\build.ps1)" }
$exeFull = (Resolve-Path $Exe).Path
$sw = [BnSmoke]::GetSystemMetrics(0)
$sh = [BnSmoke]::GetSystemMetrics(1)
Write-Host "screen (logical, primary): $sw x $sh"

# The autostart switch writes HKCU\...\Run "Bloodnotch"; remember any pre-existing value.
$runKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$origRun = $null
try { $origRun = (Get-ItemProperty -Path $runKey -Name "Bloodnotch" -ErrorAction Stop).Bloodnotch } catch { $origRun = $null }
function Get-RunValue {
    try { return (Get-ItemProperty -Path $runKey -Name "Bloodnotch" -ErrorAction Stop).Bloodnotch } catch { return $null }
}

# Isolated settings directory so the test never touches real user settings.
$dataDir = Join-Path $env:TEMP ("bloodnotch-smoke-" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
$settingsFile = Join-Path $dataDir "settings.json"
$dropFile = Join-Path $env:TEMP "bloodnotch-smoke-drop.txt"
Set-Content -Path $dropFile -Value "smoke shelf file" -Encoding utf8
$oldDataEnv = $env:BLOODNOTCH_DATA_DIR
$env:BLOODNOTCH_DATA_DIR = $dataDir
$savedCursor = New-Object BnSmoke+POINT
[void][BnSmoke]::GetCursorPos([ref]$savedCursor)
[void][BnSmoke]::SetCursorPos(8, $sh - 8)
# Start from a clean Run value so the in-app autostart switch starts off (restored in finally).
if ($null -ne $origRun) { Remove-ItemProperty -Path $runKey -Name "Bloodnotch" -ErrorAction SilentlyContinue }

$outFile = Join-Path $env:TEMP "bloodnotch-smoke-out.txt"
Remove-Item $outFile -ErrorAction SilentlyContinue
$p = Start-Process -FilePath $exeFull -RedirectStandardOutput $outFile -PassThru -WindowStyle Hidden
$h = [IntPtr]::Zero
try {
    $found = Wait-For {
        $script:h = [BnSmoke]::Find([uint32]$p.Id, "Bloodnotch")
        return ($script:h -ne [IntPtr]::Zero)
    } 5000
    if (-not $found) { throw "Bloodnotch window not found (pid $($p.Id))" }
    Start-Sleep -Milliseconds 450

    # --- idle geometry and styles -------------------------------------------------------
    $r = Get-Rect $h
    $style = [BnSmoke]::Style($h)
    $ex = [BnSmoke]::ExStyle($h)
    $wantX = [int](($sw - 196) / 2)
    $wantBigX = [int](($sw - 580) / 2)
    Check (Test-CollapsedAt $h $wantX) "idle is 196x30 at top-centre ($wantX,0)" ("got " + [BnSmoke]::Sig($h))
    Check (($style -band 0x80000000) -ne 0) "WS_POPUP set"
    Check (($style -band 0x00C00000) -eq 0) "no WS_CAPTION"
    Check (($ex -band 0x00000008) -ne 0) "WS_EX_TOPMOST set"
    Check (($ex -band 0x00000080) -ne 0) "WS_EX_TOOLWINDOW set"
    Check (($ex -band 0x08000000) -ne 0) "WS_EX_NOACTIVATE set"
    Check (($ex -band 0x00200000) -ne 0) "WS_EX_NOREDIRECTIONBITMAP set (DComp)"
    Check ([BnSmoke]::IsWindowVisible($h)) "window visible"
    Check (-not $p.HasExited) "process alive"
    Check (Test-Path (Join-Path (Split-Path -Parent $exeFull) "chime.wav")) "chime.wav ships next to bloodnotch.exe"

    # --- click on collapsed notch: pin + open drip burst (tall window) --------------------
    Click $h (98) (15)
    $tall = Wait-For { Test-TallAt $h $wantBigX } 1500
    Check $tall "open drip burst grows the overlay to 580x404 at top-centre" ("got " + [BnSmoke]::Sig($h))
    $settled = Wait-For { Test-SettledAt $h $wantBigX } 5000
    Check $settled "drips finish and the window settles to 580x210 at top-centre" ("got " + [BnSmoke]::Sig($h))
    Leave $h
    Start-Sleep -Milliseconds 450
    Check (Test-SettledAt $h $wantBigX) "pinned notch stays open after leave" ("got " + [BnSmoke]::Sig($h))

    # --- tab clicks (new 5-tab geometry): each page drips and settles ---------------------
    $tabs = @(
        @{ n = "Clock";    x = 30 + 162; y = 151 },
        @{ n = "System";   x = 30 + 236; y = 151 },
        @{ n = "Timer";    x = 30 + 312; y = 151 },
        @{ n = "Calendar"; x = 30 + 392; y = 151 },
        @{ n = "Media";    x = 30 + 91;  y = 151 }
    )
    $sawTall = $false
    foreach ($t in $tabs) {
        Click $h ($t.x) ($t.y)
        Start-Sleep -Milliseconds 140
        if (Test-TallAt $h $wantBigX) { $sawTall = $true }
    }
    $settled2 = Wait-For { Test-SettledAt $h $wantBigX } 5000
    Check ((-not $p.HasExited) -and $sawTall) "tab clicks (incl. Timer) trigger page drip bursts" ("tall=$sawTall " + [BnSmoke]::Sig($h))
    Check $settled2 "tab drips settle back to 580x210 while pinned" ("got " + [BnSmoke]::Sig($h))

    # --- click panel body unpins; leave collapses to the notch ----------------------------
    Click $h (30 + 283) (50)
    Leave $h
    $collapsed = Wait-For { Test-CollapsedAt $h $wantX } 6000
    Check $collapsed "clicking the body unpins; leave collapses to 196x30 at ($wantX,0)" ("got " + [BnSmoke]::Sig($h))

    # --- leave on collapsed notch must not reopen it --------------------------------------
    Leave $h
    Start-Sleep -Milliseconds 450
    Check (Test-CollapsedAt $h $wantX) "leave on collapsed notch keeps it closed" ("got " + [BnSmoke]::Sig($h))

    # --- hotkey toggle: expand with burst, settle, then collapse --------------------------
    Hotkey $h 1
    $tall2 = Wait-For { Test-TallAt $h $wantBigX } 1500
    $settled3 = Wait-For { Test-SettledAt $h $wantBigX } 5000
    Check ($tall2 -and $settled3) "pin hotkey expands with drip burst (580x404) and settles (580x210)" ("got " + [BnSmoke]::Sig($h))
    Hotkey $h 1
    $collapsed2 = Wait-For { Test-CollapsedAt $h $wantX } 6000
    Check $collapsed2 "pin hotkey again collapses to 196x30 at top-centre" ("got " + [BnSmoke]::Sig($h))

    # --- timer hotkey starts/pauses the compact activity without resizing -----------------
    Hotkey $h 3
    Start-Sleep -Milliseconds 250
    $timer_ok = Test-CollapsedAt $h $wantX
    Hotkey $h 3
    Start-Sleep -Milliseconds 200
    Check ($timer_ok -and (Test-CollapsedAt $h $wantX) -and (-not $p.HasExited)) "timer hotkey starts/pauses without resizing the collapsed notch" ("got " + [BnSmoke]::Sig($h))

    # --- settings page: six switch cards (2 x 3 grid) persist to settings.json -----------
    # Card centres in window coordinates (panel_x = 30): theme (170,49), chime (410,49),
    # drips (170,82), shelf (410,82), agenda (170,115), autostart (410,115).
    Hotkey $h 1
    [void](Wait-For { Test-SettledAt $h $wantBigX } 5000)
    Click $h (30 + 36) (151)     # brand drop -> Settings
    Start-Sleep -Milliseconds 250
    Click $h (170) (49)          # theme Blood -> Classic
    $classic_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"theme":\s*"classic"') } 2500
    Click $h (170) (49)          # back to Blood
    $blood_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"theme":\s*"blood"') } 2500
    Check ($classic_ok -and $blood_ok) "theme switch toggles Blood/Classic and persists to settings.json" ("classic=$classic_ok blood=$blood_ok")
    Click $h (170) (82)          # drips off
    $drips_off_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"drips":\s*false') } 2500
    Click $h (170) (82)          # drips on -> page burst while open
    $drips_on_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"drips":\s*true') } 2500
    $settled4 = Wait-For { Test-SettledAt $h $wantBigX } 5000
    Check ($drips_off_ok -and $drips_on_ok -and $settled4) "drips switch persists off/on and re-enabling settles after a burst" ("off=$drips_off_ok on=$drips_on_ok settled=$settled4 " + [BnSmoke]::Sig($h))
    Click $h (410) (49)          # chime off
    $chime_off_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"chime":\s*false') } 2500
    Click $h (410) (49)          # chime on
    $chime_on_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"chime":\s*true') } 2500
    Check ($chime_off_ok -and $chime_on_ok) "timer chime switch persists off/on" ("off=$chime_off_ok on=$chime_on_ok")
    Click $h (410) (82)          # shelf off
    $shelf_off_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"shelf":\s*false') } 2500
    Click $h (410) (82)          # shelf on
    $shelf_on_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"shelf":\s*true') } 2500
    Check ($shelf_off_ok -and $shelf_on_ok) "shelf switch persists off/on" ("off=$shelf_off_ok on=$shelf_on_ok")
    Click $h (170) (115)         # agenda reminders off
    $agenda_off_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"agenda":\s*false') } 2500
    Click $h (170) (115)         # agenda reminders on
    $agenda_on_ok = Wait-For { (Test-Path $settingsFile) -and ((Get-Content $settingsFile -Raw) -match '"agenda":\s*true') } 2500
    Check ($agenda_off_ok -and $agenda_on_ok) "agenda reminders switch persists off/on" ("off=$agenda_off_ok on=$agenda_on_ok")
    # Autostart: writes the HKCU Run value pointing at this executable, and removes it again.
    $wantRun = '"' + $exeFull + '"'
    Click $h (410) (115)         # autostart on
    $auto_on_ok = Wait-For { ((Get-Content $settingsFile -Raw -ErrorAction SilentlyContinue) -match '"autostart":\s*true') -and ((Get-RunValue) -eq $wantRun) } 3000
    $run_on = Get-RunValue
    Click $h (410) (115)         # autostart off
    $auto_off_ok = Wait-For { ((Get-Content $settingsFile -Raw -ErrorAction SilentlyContinue) -match '"autostart":\s*false') -and ((Get-RunValue) -eq $null) } 3000
    $run_off = Get-RunValue
    Check ($auto_on_ok -and $auto_off_ok) "autostart switch writes and removes HKCU Run `"Bloodnotch`" and persists" ("on=$auto_on_ok run_on=[$run_on] off=$auto_off_ok run_off=[$run_off] want=[$wantRun]")
    Click $h (30 + 91) (151)     # Media tab
    Start-Sleep -Milliseconds 250
    [void](Wait-For { Test-SettledAt $h $wantBigX } 5000)

    # --- file drop: synthetic HDROP -> shelf page, window stays open ---------------------
    $hdrop = [BnSmoke]::MakeHDrop(@($dropFile))
    [void][BnSmoke]::PostMessageW($h, 0x0233, $hdrop, [IntPtr]::Zero) # WM_DROPFILES
    Start-Sleep -Milliseconds 250
    $drop_ok = Wait-For { Test-ExpandedAny $h $wantBigX } 1500
    $drop_settled = Wait-For { Test-SettledAt $h $wantBigX } 5000
    Check ((-not $p.HasExited) -and $drop_ok -and $drop_settled) "WM_DROPFILES adds the file to the shelf (page drip) and stays open" ("got " + [BnSmoke]::Sig($h))
    # Clear all (Shelf page header button) then click the body and leave to collapse.
    Click $h (30 + 462) (20)
    Start-Sleep -Milliseconds 200
    Click $h (30 + 283) (50)
    Leave $h
    $collapsed3 = Wait-For { Test-CollapsedAt $h $wantX } 6000
    Check $collapsed3 "clearing the shelf, body click + leave collapses to 196x30" ("got " + [BnSmoke]::Sig($h))

    # --- quit hotkey ----------------------------------------------------------------------
    Hotkey $h 2
    $exited = $p.WaitForExit(3000)
    Check $exited "quit hotkey exits the app"
    if ($exited) { Check ($p.ExitCode -eq 0) "exit code is 0" ("got $($p.ExitCode)") }
    if ($exited) { $h = [IntPtr]::Zero }

    # --- persisted settings + agenda probe -------------------------------------------------
    $finalSettings = if (Test-Path $settingsFile) { Get-Content $settingsFile -Raw } else { "" }
    $saved_ok = $finalSettings -match '"theme":\s*"blood"' -and $finalSettings -match '"drips":\s*true' -and $finalSettings -match '"shelf":\s*true' -and $finalSettings -match '"chime":\s*true' -and $finalSettings -match '"agenda":\s*true' -and $finalSettings -match '"autostart":\s*false'
    Check $saved_ok "settings.json holds the final defaults (blood, all switches on, autostart off)" ("got: " + ($finalSettings -replace "`r?`n", " "))
    $due = (Get-Date).AddMinutes(45)
    $agendaFile = Join-Path $dataDir "agenda.txt"
    Set-Content -Path $agendaFile -Encoding utf8 -Value @(
        "# smoke agenda",
        ("today {0} Smoke reminder" -f $due.ToString("HH:mm")),
        "today All day smoke"
    )
    $probeOut = Join-Path $env:TEMP "bloodnotch-probe-out.txt"
    Remove-Item $probeOut -ErrorAction SilentlyContinue
    $pp = Start-Process -FilePath $exeFull -ArgumentList "--probe" -RedirectStandardOutput $probeOut -PassThru -Wait -WindowStyle Hidden
    $probeText = if (Test-Path $probeOut) { Get-Content $probeOut -Raw } else { "" }
    Remove-Item $probeOut -ErrorAction SilentlyContinue
    Check (($pp.ExitCode -eq 0) -and ($probeText -match 'agenda items=2 today=2') -and ($probeText -match 'agenda\.txt') -and ($probeText -match 'chime=true agenda=true autostart=false')) "probe parses agenda.txt in the data folder and reports the new settings" ("exit=$($pp.ExitCode) out=" + ($probeText -replace "`r?`n", " | "))
} finally {
    [void][BnSmoke]::SetCursorPos($savedCursor.X, $savedCursor.Y)
    if ($h -ne [IntPtr]::Zero -and -not $p.HasExited) {
        [void][BnSmoke]::PostMessageW($h, 0x0312, [IntPtr]2, [IntPtr]::Zero)
        Start-Sleep -Milliseconds 500
        if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
    }
    # Restore the HKCU Run value the test may have written.
    try {
        if ($origRun -ne $null) { Set-ItemProperty -Path $runKey -Name "Bloodnotch" -Value $origRun }
        else { Remove-ItemProperty -Path $runKey -Name "Bloodnotch" -ErrorAction SilentlyContinue }
    } catch {}
    if ($null -eq $oldDataEnv) { Remove-Item Env:\BLOODNOTCH_DATA_DIR -ErrorAction SilentlyContinue } else { $env:BLOODNOTCH_DATA_DIR = $oldDataEnv }
    Remove-Item -Recurse -Force $dataDir -ErrorAction SilentlyContinue
    Remove-Item -Force $dropFile -ErrorAction SilentlyContinue
}
if (Test-Path $outFile) {
    $outText = (Get-Content $outFile -Raw -ErrorAction SilentlyContinue)
    if ($null -ne $outText -and $outText.Trim().Length -gt 0) { Write-Host "stdout: $($outText.Trim())" }
}
Write-Host ""
if ($script:failures -gt 0) {
    Write-Host "SMOKE FAILED ($script:failures checks)" -ForegroundColor Red
    exit 1
}
Write-Host "SMOKE OK" -ForegroundColor Green
exit 0
