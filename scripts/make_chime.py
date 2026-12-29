#!/usr/bin/env python3
"""Generate assets/chime.wav - Bloodnotch's timer / reminder alert.

A short, soft two-note "blood drop" chime: two rising sine plips (like drops landing in
liquid) with a quiet body tone for warmth. 16-bit mono PCM, 44.1 kHz, 0.85 s, peak -1.9 dBFS.
Pure standard library so it runs anywhere Python 3 does.

Usage:  python scripts/make_chime.py [out.wav]
"""
import math
import struct
import sys
import wave
from pathlib import Path

RATE = 44100
DURATION = 0.85
PEAK = 0.80


def note(t: float, start: float, f0: float, f1: float, glide: float, amp: float, tau: float) -> float:
    """A pitched drop: frequency glides f0 -> f1 with time constant `glide`; decays as exp(-u/tau)."""
    if t < start:
        return 0.0
    u = t - start
    # Phase is the integral of f(u) = f0 + (f1 - f0) * (1 - exp(-u / glide)).
    phase = 2.0 * math.pi * (f0 * u + (f1 - f0) * (u - glide * (1.0 - math.exp(-u / glide))))
    attack = 1.0 - math.exp(-u / 0.0035)
    env = attack * math.exp(-u / tau)
    body = math.sin(2.0 * math.pi * (f0 * 0.25) * u) * math.exp(-u / 0.045) * 0.22
    shimmer = math.sin(2.0 * phase) * math.exp(-u / (tau * 0.55)) * 0.16
    return amp * env * (math.sin(phase) + shimmer) + amp * body


def render() -> list[float]:
    n = int(RATE * DURATION)
    out = []
    for i in range(n):
        t = i / RATE
        s = note(t, 0.00, 659.25, 987.77, 0.045, 0.62, 0.105)   # E5 -> B5
        s += note(t, 0.165, 880.00, 1318.51, 0.045, 0.58, 0.165)  # A5 -> E6
        out.append(s)
    # Normalize and fade the tail so the file ends in silence.
    peak = max(abs(v) for v in out) or 1.0
    fade = int(RATE * 0.09)
    for i in range(len(out)):
        v = out[i] / peak * PEAK
        left = len(out) - i
        if left < fade:
            v *= left / fade
        out[i] = v
    return out


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "assets" / "chime.wav"
    out.parent.mkdir(parents=True, exist_ok=True)
    samples = render()
    with wave.open(str(out), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", max(-32767, min(32767, int(v * 32767.0)))) for v in samples))
    print(f"wrote {out} ({out.stat().st_size:,} bytes, {DURATION:.2f} s, {RATE} Hz mono 16-bit)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
