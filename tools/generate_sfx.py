"""Generate the game's synthesized sound effects.

Pure standard-library Python (no numpy): every sound is built from simple
oscillators, filtered noise and envelopes, then written as 16-bit mono WAV
into assets/audio/sfx/gen/. Re-run after tweaking a recipe:

    python tools/generate_sfx.py

Sounds are deterministic (fixed random seed) so re-running doesn't churn git.
"""

import math
import os
import random
import struct
import wave

RATE = 22050
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "sfx", "gen")
rng = random.Random(1234)


# --- building blocks ---------------------------------------------------------

def silence(seconds):
    return [0.0] * int(RATE * seconds)


def tone(freq, seconds, wave_type="sine", freq_end=None, vibrato=0.0, vib_rate=6.0):
    n = int(RATE * seconds)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        f = freq if freq_end is None else freq + (freq_end - freq) * (i / n)
        if vibrato:
            f *= 1.0 + vibrato * math.sin(2 * math.pi * vib_rate * t)
        phase += 2 * math.pi * f / RATE
        if wave_type == "sine":
            s = math.sin(phase)
        elif wave_type == "square":
            s = 1.0 if math.sin(phase) >= 0 else -1.0
        elif wave_type == "saw":
            s = 2.0 * ((phase / (2 * math.pi)) % 1.0) - 1.0
        elif wave_type == "tri":
            s = 2.0 * abs(2.0 * ((phase / (2 * math.pi)) % 1.0) - 1.0) - 1.0
        else:
            raise ValueError(wave_type)
        out.append(s)
    return out


def noise(seconds):
    return [rng.uniform(-1.0, 1.0) for _ in range(int(RATE * seconds))]


def lowpass(samples, cutoff, cutoff_end=None):
    """One-pole low-pass; cutoff can sweep linearly to cutoff_end."""
    out = []
    y = 0.0
    n = len(samples)
    for i, x in enumerate(samples):
        c = cutoff if cutoff_end is None else cutoff + (cutoff_end - cutoff) * (i / max(n, 1))
        a = 1.0 - math.exp(-2.0 * math.pi * c / RATE)
        y += a * (x - y)
        out.append(y)
    return out


def highpass(samples, cutoff):
    lp = lowpass(samples, cutoff)
    return [x - l for x, l in zip(samples, lp)]


def envelope(samples, attack=0.005, decay=0.1, sustain=0.0, release=0.05, hold=0.0):
    """ADSR over the sample length (sustain level held for `hold` seconds)."""
    n = len(samples)
    a, d, h, r = (int(RATE * x) for x in (attack, decay, hold, release))
    out = []
    for i, x in enumerate(samples):
        if i < a:
            g = i / max(a, 1)
        elif i < a + d:
            g = 1.0 - (1.0 - sustain) * ((i - a) / max(d, 1))
        elif i < a + d + h:
            g = sustain
        else:
            k = (i - a - d - h) / max(r, 1)
            g = sustain * max(0.0, 1.0 - k) if sustain > 0 else 0.0
        out.append(x * g)
    return out


def exp_decay(samples, seconds):
    k = 1.0 / max(seconds, 1e-4)
    return [x * math.exp(-k * i / RATE) for i, x in enumerate(samples)]


def mix(*tracks, gains=None):
    n = max(len(t) for t in tracks)
    gains = gains or [1.0] * len(tracks)
    out = [0.0] * n
    for t, g in zip(tracks, gains):
        for i, x in enumerate(t):
            out[i] += x * g
    return out


def concat(*tracks):
    out = []
    for t in tracks:
        out.extend(t)
    return out


def offset(track, seconds):
    return silence(seconds) + track


def normalize(samples, peak=0.85):
    m = max((abs(x) for x in samples), default=0.0)
    if m < 1e-9:
        return samples
    return [x * peak / m for x in samples]


def fade_out(samples, seconds=0.02):
    n = int(RATE * seconds)
    out = list(samples)
    for i in range(min(n, len(out))):
        out[-1 - i] *= i / n
    return out


def write(name, samples, peak=0.85):
    samples = fade_out(normalize(samples, peak))
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, x)) * 32767)) for x in samples))
    print("wrote", os.path.relpath(path))


def note(n):
    """MIDI note number -> Hz."""
    return 440.0 * 2 ** ((n - 69) / 12.0)


# --- recipes -------------------------------------------------------------------

def footstep(variant):
    # Soft scuff on stone: short low-passed noise thump.
    cut = [700, 850, 600][variant]
    body = exp_decay(lowpass(noise(0.12), cut), 0.025)
    thump = exp_decay(tone(90 + variant * 12, 0.08), 0.02)
    return mix(body, thump, gains=[1.0, 0.5])


def dash():
    # Whoosh: band of noise sweeping up then fading.
    n = highpass(lowpass(noise(0.32), 600, 3800), 300)
    return envelope(n, attack=0.04, decay=0.28, sustain=0.0)


def pickup():
    # Bone: two quick bright blips.
    a = envelope(tone(note(84), 0.06, "square"), 0.002, 0.06)
    b = envelope(tone(note(91), 0.09, "square"), 0.002, 0.09)
    return lowpass(concat(a, b), 5000)


def heart():
    # Warm rising chime.
    parts = [exp_decay(tone(note(n), 0.35, "sine"), 0.18) for n in (72, 76, 79)]
    return mix(parts[0], offset(parts[1], 0.06), offset(parts[2], 0.12))


def unlock():
    # Purchase: bright arpeggio with a shimmer tail.
    seq = [72, 76, 79, 84]
    parts = [offset(exp_decay(tone(note(n), 0.5, "tri"), 0.25), i * 0.07) for i, n in enumerate(seq)]
    shimmer = offset(exp_decay(tone(note(96), 0.6, "sine", vibrato=0.01, vib_rate=9), 0.3), 0.28)
    return mix(*parts, shimmer, gains=[1, 1, 1, 1, 0.4])


def upgrade_pick():
    # Choosing an upgrade: soft major chord swell.
    chord = [note(n) for n in (67, 71, 74, 79)]
    tracks = [envelope(tone(f, 0.7, "tri"), 0.01, 0.65) for f in chord]
    sparkle = offset(exp_decay(tone(note(91), 0.3), 0.12), 0.05)
    return mix(*tracks, sparkle, gains=[1, 0.8, 0.8, 0.6, 0.5])


def door_open():
    # Exit unlocks: stone grind + clear chime.
    grind = envelope(lowpass(noise(0.6), 250), 0.05, 0.55)
    chime = offset(exp_decay(tone(note(79), 0.8, "sine"), 0.35), 0.15)
    chime2 = offset(exp_decay(tone(note(86), 0.8, "sine"), 0.35), 0.22)
    return mix(grind, chime, chime2, gains=[0.9, 0.6, 0.45])


def enrage():
    # Low growl: detuned saws with vibrato, plus breathy noise.
    a = tone(70, 0.75, "saw", freq_end=55, vibrato=0.04, vib_rate=11)
    b = tone(73, 0.75, "saw", freq_end=57, vibrato=0.05, vib_rate=9)
    breath = lowpass(noise(0.75), 900)
    g = lowpass(mix(a, b, breath, gains=[0.6, 0.6, 0.5]), 1200)
    return envelope(g, 0.05, 0.2, sustain=0.7, hold=0.3, release=0.2)


def champion_horn():
    # Brass-ish horn call: two notes, saw through a closing filter.
    def horn(n, length):
        s = tone(note(n), length, "saw", vibrato=0.006, vib_rate=5)
        s = mix(s, tone(note(n) * 1.003, length, "saw"), gains=[0.6, 0.4])
        s = lowpass(s, 1800, 700)
        return envelope(s, 0.06, 0.1, sustain=0.8, hold=length - 0.3, release=0.14)
    return concat(horn(50, 0.45), horn(57, 0.9))


def perfect_dodge():
    # Reverse whoosh into a glassy ping.
    swell = list(reversed(dash()))
    ping = exp_decay(mix(tone(note(96), 0.6), tone(note(103), 0.6), gains=[0.6, 0.4]), 0.2)
    return concat(swell[: int(RATE * 0.2)], ping)


def crit():
    # Metallic ping: inharmonic partials with fast decay.
    parts = [exp_decay(tone(f, 0.35), 0.09) for f in (1320, 2110, 3170)]
    return mix(*parts, gains=[1.0, 0.6, 0.35])


def defeat():
    # Game over: slow descending minor line.
    seq = [(64, 0.35), (60, 0.35), (57, 0.35), (52, 1.0)]
    out = []
    for n, d in seq:
        out += envelope(lowpass(tone(note(n), d, "saw"), 900), 0.02, d * 0.6, sustain=0.3, release=d * 0.3)
    return out


def victory():
    # Win: rising major fanfare and a held chord.
    seq = [(60, 0.14), (64, 0.14), (67, 0.14), (72, 0.5)]
    lead = []
    for n, d in seq:
        lead += envelope(lowpass(tone(note(n), d, "square"), 3000), 0.01, d * 0.5, sustain=0.6, release=d * 0.3)
    chord = offset(mix(*[envelope(tone(note(n), 1.2, "tri"), 0.05, 1.1) for n in (60, 64, 67, 72)]), 0.42)
    return mix(lead, chord, gains=[0.7, 0.6])


def block():
    # Shield block: bright metallic clang with a short noisy attack.
    clang = mix(*[exp_decay(tone(f, 0.4), 0.07) for f in (880, 1390, 2250, 3010)], gains=[1.0, 0.7, 0.5, 0.3])
    hit = exp_decay(highpass(noise(0.05), 1500), 0.01)
    return mix(clang, hit, gains=[1.0, 0.8])


def heal():
    # Shaman heal: soft rising shimmer.
    parts = [offset(exp_decay(tone(note(n), 0.5, "sine", vibrato=0.01, vib_rate=7), 0.25), i * 0.05) for i, n in enumerate((79, 83, 86, 91))]
    return mix(*parts)


def summon():
    # Enemies appear: low rising whoosh with a hollow tone.
    whoosh = envelope(lowpass(noise(0.7), 300, 1600), 0.3, 0.4)
    hum = envelope(tone(110, 0.7, "tri", freq_end=165), 0.25, 0.45)
    return mix(whoosh, hum, gains=[0.8, 0.5])


def main():
    for v in range(3):
        write("footstep_%d" % v, footstep(v), peak=0.28)
    write("dash", dash(), peak=0.6)
    write("pickup", pickup(), peak=0.35)
    write("heart", heart(), peak=0.6)
    write("unlock", unlock())
    write("upgrade_pick", upgrade_pick(), peak=0.7)
    write("door_open", door_open(), peak=0.75)
    write("enrage", enrage())
    write("champion_horn", champion_horn())
    write("perfect_dodge", perfect_dodge(), peak=0.7)
    write("crit", crit(), peak=0.55)
    write("defeat", defeat(), peak=0.75)
    write("victory", victory(), peak=0.75)
    write("block", block(), peak=0.6)
    write("heal", heal(), peak=0.55)
    write("summon", summon(), peak=0.5)


if __name__ == "__main__":
    main()
