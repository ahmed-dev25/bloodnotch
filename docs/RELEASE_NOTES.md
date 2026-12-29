# Bloodnotch 0.2.0

**Bloodnotch 0.2.0** — a native macOS-style notch for Windows, written in pure Blood 0.0.23.

This build is **unsigned** (no code signing). Windows SmartScreen may show `Windows protected your PC` the first time: choose **More info → Run anyway**. You can verify downloads against `SHA256SUMS.txt`.

## What's inside

- Full **blood theme** (oxblood lacquer, crimson rim and shadow) with **Classic black** as a switchable theme
- **Animated idle wordmark**: "Bloodnotch" with a letter ripple and red shimmer above a flowing blood wave ribbon
- **Falling blood** on open, page switch, timer completion, reminder and shelf drop (toggleable)
- **Media** controls, **Clock** + analog face, **System** stats, **Calendar** and **Timer / Stopwatch** pages
- **Timer chime**: a soft two-note alert when a countdown ends or a reminder fires (toggleable)
- **Agenda & reminders**: add `YYYY-MM-DD HH:MM text` lines (or `today` / `tomorrow`) to `%LOCALAPPDATA%\Bloodnotch\agenda.txt` — the Calendar page lists the selected day's entries with marker dots, and timed entries chime once and show a bell + label in the collapsed notch for 60 seconds
- **Compact live activities** in the collapsed notch: timer ring, reminder bell, mini equalizer, charging / low-battery glyph, or the idle wordmark
- **File Shelf**: drag files onto the notch to hold them; open, remove or clear
- **Settings** (click the blood drop): Blood theme, Timer chime, Blood drips, File shelf, Agenda reminders, Start with Windows, Quit; persisted to `%LOCALAPPDATA%\Bloodnotch\settings.json`
- Hotkeys: `Ctrl+Alt+N` toggle pin, `Ctrl+Alt+T` timer start/pause, `Ctrl+Alt+Q` quit

## Downloads

- `Bloodnotch-0.2.0-setup.exe` — per-user installer (no admin): Start Menu shortcuts, uninstaller, optional sign-in start; installs `chime.wav` next to the exe
- `Bloodnotch-0.2.0-portable.zip` — portable folder: `bloodnotch.exe` + `chime.wav` + README, LICENSE, CHANGELOG
- `bloodnotch.exe` + `chime.wav` — the executable and its alert sound, side by side
- `SHA256SUMS.txt` — SHA-256 checksums for the files above

## Requirements

64-bit Windows 10 or 11. No installer needed for the portable zip; the installer is per-user (no admin). MIT licensed.
