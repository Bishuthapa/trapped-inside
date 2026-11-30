"""Generate the game's background music (standard-library Python only).

Three looping tracks, all in A minor so they sit together:

  explore  - calm dungeon ambience: soft pads, low drone, sparse plucks
  boss     - champion / boss fights: drums, bass ostinato, dark chords
  menu     - slow title theme

Every track is rendered with a reverb tail and the tail is wrapped back onto
the start, so the WAV loops seamlessly. Output: assets/audio/music/*.wav
(Music autoload sets loop points at runtime).

    python tools/generate_music.py

Deterministic (fixed seeds), so re-running doesn't churn git.
"""

import math
import os
import random
import struct
import sys
import wave

sys.path.insert(0, os.path.dirname(__file__))
from generate_sfx import RATE, lowpass, highpass, note  # noqa: E402

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "music")


# --- small synth helpers (fast paths for long tracks) ---------------------------

def osc(freq, n, kind="sine", detune=0.0, vib=0.0, vib_rate=5.0, phase=0.0):
    out = [0.0] * n
    f = freq * (1.0 + detune)
    step = 2.0 * math.pi * f / RATE
    two_pi = 2.0 * math.pi
    for i in range(n):
        if vib:
            phase += step * (1.0 + vib * math.sin(two_pi * vib_rate * i / RATE))
        else:
            phase += step
        if kind == "sine":
            out[i] = math.sin(phase)
        elif kind == "tri":
            x = (phase / two_pi) % 1.0
            out[i] = 4.0 * abs(x - 0.5) - 1.0
        elif kind == "saw":
            out[i] = 2.0 * ((phase / two_pi) % 1.0) - 1.0
    return out


def adsr(samples, attack, release, peak=1.0):
    n = len(samples)
    a = max(1, int(RATE * attack))
    r = max(1, int(RATE * release))
    out = samples[:]
    for i in range(n):
        g = peak
        if i < a:
            g *= i / a
        if i > n - r:
            g *= max(0.0, (n - i) / r)
        out[i] *= g
    return out


def decay(samples, seconds):
    k = 1.0 / seconds
    return [x * math.exp(-k * i / RATE) for i, x in enumerate(samples)]


def add(buf, samples, start_sec, gain=1.0):
    s = int(start_sec * RATE)
    n = len(buf)
    for i, x in enumerate(samples):
        j = s + i
        if 0 <= j < n:
            buf[j] += x * gain


def reverb(dry, wet=0.25, room=0.8):
    """Small Schroeder reverb: 4 parallel combs + 2 allpasses."""
    n = len(dry)
    combs = [int(RATE * t) for t in (0.0297, 0.0371, 0.0411, 0.0437)]
    acc = [0.0] * n
    for d in combs:
        buf = [0.0] * d
        idx = 0
        fb = room
        for i in range(n):
            y = buf[idx]
            buf[idx] = dry[i] + y * fb
            idx = (idx + 1) % d
            acc[i] += y
    for d, g in ((int(RATE * 0.005), 0.5), (int(RATE * 0.0017), 0.5)):
        buf = [0.0] * d
        idx = 0
        for i in range(n):
            bo = buf[idx]
            x = acc[i]
            y = -g * x + bo
            buf[idx] = x + g * y
            idx = (idx + 1) % d
            acc[i] = y
    return [dry[i] * (1.0 - wet) + acc[i] * wet * 0.25 for i in range(n)]


def wrap_loop(buf, loop_samples):
    """Fold everything past the loop end back onto the start (seamless loop)."""
    out = buf[:loop_samples]
    for i in range(loop_samples, len(buf)):
        out[(i - loop_samples) % loop_samples] += buf[i]
    return out


def write(name, samples, peak=0.8):
    m = max(abs(x) for x in samples) or 1.0
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x * peak / m * 32767)) for x in samples))
    print("wrote %s (%.1fs)" % (os.path.relpath(path), len(samples) / RATE))


CHORDS = {
    "Am": (57, 60, 64), "F": (53, 57, 60), "Dm": (50, 53, 57), "E": (52, 56, 59),
    "C": (48, 52, 55), "G": (55, 59, 62), "Em": (52, 55, 59),
}
PENTA = [69, 72, 74, 76, 79, 81, 84]  # A minor pentatonic, A4..C6


def pad_chord(buf, chord, start, length, gain, cutoff=900.0):
    n = int((length + 1.5) * RATE)
    for m in CHORDS[chord]:
        f = note(m)
        v = [a + b for a, b in zip(osc(f, n, "tri", -0.0015), osc(f, n, "tri", 0.0015, phase=1.3))]
        v = adsr(lowpass(v, cutoff), 1.2, 1.6)
        add(buf, v, start, gain)


# --- tracks -------------------------------------------------------------------------

def explore():
    rng = random.Random(7)
    beat = 60.0 / 70.0
    bar = beat * 4
    prog = ["Am", "F", "Dm", "E", "Am", "F", "C", "E"]   # 2 bars each
    loop = bar * 2 * len(prog)
    buf = [0.0] * int((loop + 5.0) * RATE)
    for i, ch in enumerate(prog):
        pad_chord(buf, ch, i * bar * 2, bar * 2, 0.11)
        # soft root an octave below
        root = note(CHORDS[ch][0] - 12)
        n = int((bar * 2 + 1.5) * RATE)
        add(buf, adsr(osc(root, n, "sine"), 1.0, 1.5), i * bar * 2, 0.10)
    # drone with slow swell
    n = len(buf)
    drone = osc(note(33), n, "sine")
    add(buf, [x * (0.6 + 0.4 * math.sin(2 * math.pi * i / (RATE * 13.0))) for i, x in enumerate(drone)], 0, 0.08)
    # sparse plucks on eighth notes
    t = 0.0
    while t < loop:
        if rng.random() < 0.26:
            m = rng.choice(PENTA)
            n2 = int(RATE * 1.2)
            p = [a + 0.3 * b for a, b in zip(osc(note(m), n2), osc(note(m) * 2.0, n2))]
            add(buf, decay(p, 0.45), t, 0.07)
        t += beat / 2
    out = lowpass(reverb(buf, wet=0.35, room=0.84), 3800)
    return wrap_loop(out, int(loop * RATE))


def boss():
    rng = random.Random(11)
    beat = 60.0 / 116.0
    bar = beat * 4
    prog = ["Am", "Am", "F", "G", "Am", "Am", "F", "E"] * 2   # 1 bar each
    loop = bar * len(prog)
    buf = [0.0] * int((loop + 3.0) * RATE)

    def kick(t, g=0.55):
        n = int(RATE * 0.25)
        ph = 0.0
        out = []
        for i in range(n):
            f = 40.0 + 70.0 * math.exp(-i / (RATE * 0.03))
            ph += 2 * math.pi * f / RATE
            out.append(math.sin(ph) * math.exp(-i / (RATE * 0.11)))
        add(buf, out, t, g)

    def snare(t, g=0.18):
        n = int(RATE * 0.2)
        nz = [rng.uniform(-1, 1) for _ in range(n)]
        body = decay(lowpass(highpass(nz, 900), 4500), 0.07)
        tone_ = decay(osc(190.0, n), 0.05)
        add(buf, [a + 0.5 * b for a, b in zip(body, tone_)], t, g)

    def hat(t, g=0.035):
        n = int(RATE * 0.05)
        add(buf, decay(highpass([rng.uniform(-1, 1) for _ in range(n)], 6000), 0.015), t, g)

    for b, ch in enumerate(prog):
        t0 = b * bar
        kick(t0)
        kick(t0 + 2 * beat)
        if b % 2 == 1:
            kick(t0 + 3.5 * beat, 0.4)
        snare(t0 + beat)
        snare(t0 + 3 * beat)
        for e in range(8):
            hat(t0 + e * beat / 2, 0.035 if e % 2 else 0.05)
        # bass ostinato (eighths): root root oct root 5th root oct root
        root = CHORDS[ch][0] - 24
        pattern = [0, 0, 12, 0, 7, 0, 12, 0]
        for e, iv in enumerate(pattern):
            n = int(RATE * beat * 0.48)
            v = adsr(lowpass(osc(note(root + iv), n, "saw"), 420), 0.005, 0.06)
            add(buf, v, t0 + e * beat / 2, 0.20)
        pad_chord(buf, ch, t0, bar, 0.05, cutoff=1300.0)
    # lead motif every 4 bars
    motif = [(0.0, 69, 0.5), (0.5, 72, 0.5), (1.0, 76, 1.0), (2.0, 74, 0.75), (3.0, 72, 1.0)]
    for start_bar in range(0, len(prog), 4):
        for off, m, d in motif:
            n = int(RATE * beat * d)
            v = adsr(lowpass(osc(note(m), n, "tri", vib=0.004, vib_rate=5.5), 2200), 0.02, 0.15)
            add(buf, v, start_bar * bar + off * beat, 0.07)
    out = lowpass(reverb(buf, wet=0.18, room=0.78), 5000)
    return wrap_loop(out, int(loop * RATE))


def menu():
    beat = 60.0 / 60.0
    bar = beat * 4
    prog = ["Am", "C", "G", "Em", "F", "C", "Dm", "E"]   # 1.5 bars each
    seg = bar * 1.5
    loop = seg * len(prog)
    buf = [0.0] * int((loop + 5.0) * RATE)
    for i, ch in enumerate(prog):
        pad_chord(buf, ch, i * seg, seg, 0.10, cutoff=800.0)
    melody = [(0, 76, 2), (2, 74, 1), (3, 72, 3), (6, 71, 2), (8, 72, 2), (10, 74, 1), (11, 76, 4),
              (18, 79, 2), (20, 76, 2), (22, 74, 2), (24, 72, 3), (27, 71, 2), (29, 69, 4), (36, 68, 3), (39, 69, 6)]
    for start, m, d in melody:
        n = int(RATE * (d * beat + 1.0))
        v = [a + 0.25 * b for a, b in zip(osc(note(m), n, "sine", vib=0.003), osc(note(m) * 2, n, "sine"))]
        add(buf, adsr(v, 0.08, 0.9), start * beat, 0.09)
    out = lowpass(reverb(buf, wet=0.4, room=0.86), 3500)
    return wrap_loop(out, int(loop * RATE))


def main():
    write("explore", explore())
    write("boss", boss(), peak=0.75)
    write("menu", menu())


if __name__ == "__main__":
    main()
