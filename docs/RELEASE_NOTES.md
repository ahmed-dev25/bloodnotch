**Bloodnotch 0.2.0** — a native macOS-style notch for Windows, written in pure Blood 0.0.23.

This build is **unsigned** (no code signing). Windows SmartScreen may show `Windows protected your PC` the first time: choose **More info -> Run anyway**. You can verify downloads against `SHA256SUMS.txt`.

### What's inside

- Full blood theme (oxblood lacquer, crimson rim and shadow) with **Classic black** as a switchable theme
- Animated idle wordmark: Bloodnotch with a letter ripple and red shimmer above a flowing blood wave ribbon
- Falling blood on open, page switch, timer completion, reminder and shelf drop (toggleable)
- Media controls, Clock + analog face, System stats, Calendar and Timer/Stopwatch pages
- Timer / reminder chime (`chime.wav`) and local agenda reminders from `%LOCALAPPDATA%\Bloodnotch\agenda.txt`
- Compact live activities in the collapsed notch: timer ring, reminder bell, mini equalizer, charging / low-battery glyph, or the idle wordmark
- File Shelf: drag files onto the notch to hold them; open, remove or clear
- Settings (click the blood drop): Blood theme, Timer chime, Blood drips, File shelf, Agenda reminders, Start with Windows, Quit; persisted to `%LOCALAPPDATA%\Bloodnotch\settings.json`
- Hotkeys: Ctrl+Alt+N toggle pin, Ctrl+Alt+T timer start/pause, Ctrl+Alt+Q quit

### Demo video

- `bloodnotch-demo.mp4` — 44 s, 1080p60 tour of the real app: hover + drips, the five pages, timer in the pill, an agenda reminder with chime, file shelf, Blood/Classic switch
- `poster.png` / `poster-live.png` — cover frames for the video

### Downloads

- `Bloodnotch-0.2.0-setup.exe` — per-user installer (no admin): Start Menu shortcuts, uninstaller, optional sign-in start; installs `chime.wav` next to the exe
- `Bloodnotch-0.2.0-portable.zip` — portable folder: `bloodnotch.exe` + `chime.wav` + README, LICENSE, CHANGELOG
- `bloodnotch.exe` + `chime.wav` — the executable and its alert sound, side by side (missing chime falls back to a Windows system sound)
- `SHA256SUMS.txt` — SHA-256 checksums for the exe, chime, portable zip and installer

### Requirements

64-bit Windows 10 or 11. The installer is per-user (no admin); the portable zip needs no install. MIT licensed. See the README for the full tour, settings, `agenda.txt` format and hotkeys.
