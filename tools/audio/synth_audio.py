"""F-7: procedural audio for Wiggle Loop 2 (Flutter).

Every sound is synthesised here from sine/noise building blocks; there are no
recorded samples. Same spirit as the web build's WebAudio synth, but rendered
offline, because Flutter has no live synthesiser.

  app/assets/audio/sfx_*.wav    short effects (16-bit mono 44.1 kHz)
  app/assets/audio/music_*.m4a  three ambient loops (AAC, plays on Android and iOS)

Deterministic: a fixed seed, so re-running gives byte-identical WAVs.
Run: python tools/audio/synth_audio.py   (needs numpy + ffmpeg)
"""
import os
import subprocess
import wave

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'app', 'assets', 'audio')
TMP = os.path.join(ROOT, 'tools', 'out', 'audio')
SR = 44100
rng = np.random.default_rng(20261111)

# C major pentatonic, two octaves from C5: the rising trail notes
PENTA = [523.25, 587.33, 659.25, 783.99, 880.00, 1046.50, 1174.66, 1318.51, 1567.98, 1760.00]


def t(sec):
    return np.arange(int(sec * SR)) / SR


def env(n, attack=0.004, decay=0.2, sustain=0.0):
    x = np.arange(n) / SR
    a = np.clip(x / max(attack, 1e-4), 0, 1)
    d = np.exp(-x / max(decay, 1e-4)) * (1 - sustain) + sustain
    return a * d


def tone(freq, sec, decay=0.25, harmonics=((1, 1.0), (2, 0.25), (3, 0.08)), attack=0.004, bend=0.0):
    x = t(sec)
    f = freq * (1 + bend * x / sec)
    phase = 2 * np.pi * np.cumsum(f) / SR
    s = sum(a * np.sin(h * phase) for h, a in harmonics)
    return s * env(len(x), attack, decay)


def noise(sec, decay=0.05, lp=0.5, r=None):
    n = (r or rng).standard_normal(int(sec * SR))
    out = np.zeros_like(n)
    acc = 0.0
    for i, v in enumerate(n):  # one-pole low-pass
        acc += lp * (v - acc)
        out[i] = acc
    return out * env(len(n), 0.001, decay)


def mix(*parts):
    n = max(len(p) for _, p in parts)
    out = np.zeros(n)
    for off, p in parts:
        i = int(off * SR)
        out[i:i + len(p)] += p[: max(0, n - i)]
    return out


# E-9: sounds the game no longer plays. Still synthesised (the random noise
# stream must stay the same, so every later sound is byte-identical), but no
# longer written into the app.
RETIRED = {'sfx_click', 'sfx_tick', 'sfx_ui'}


def write_wav(name, x, gain=0.8):
    if name in RETIRED:
        return
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    pcm = (np.clip(x, -1, 1) * 32767).astype('<i2')
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print('sfx', name, f'{len(x) / SR:.2f}s')


def sfx():
    write_wav('sfx_tick', mix((0, noise(0.03, 0.006, 0.7) * 0.6), (0, tone(1900, 0.05, 0.012, ((1, 1),)))), 0.45)
    write_wav('sfx_click', mix((0, tone(1320, 0.14, 0.05)), (0.012, tone(1980, 0.12, 0.04, ((1, 1),)) * 0.5)), 0.6)
    for i, f in enumerate(PENTA):  # marimba-ish trail notes
        write_wav(f'sfx_note{i}', tone(f, 0.45, 0.16, ((1, 1.0), (4, 0.12), (10, 0.03)), attack=0.002), 0.5)
    write_wav('sfx_star', mix(*[(k * 0.06, tone(f, 0.4, 0.18)) for k, f in enumerate([1318.5, 1568.0, 2093.0])],
                              (0.18, noise(0.3, 0.12, 0.9) * 0.15)), 0.7)
    write_wav('sfx_key', mix((0, tone(2349, 0.6, 0.3, ((1, 1), (2.76, 0.4), (5.4, 0.2)))), (0.05, tone(3136, 0.4, 0.2, ((1, 1),)) * 0.4)), 0.55)
    write_wav('sfx_bump', mix((0, tone(110, 0.25, 0.08, ((1, 1), (2, 0.3)), bend=-0.3)), (0, noise(0.12, 0.04, 0.25))), 0.8)
    write_wav('sfx_fail', mix(*[(k * 0.16, tone(f, 0.4, 0.2, bend=-0.08)) for k, f in enumerate([659.3, 523.3, 392.0])]), 0.6)
    arp = [523.3, 659.3, 784.0, 1046.5, 1318.5]
    write_wav('sfx_escape', mix(*[(k * 0.07, tone(f, 0.7, 0.35)) for k, f in enumerate(arp)],
                                (0.3, noise(0.6, 0.25, 0.95) * 0.08)), 0.7)
    write_wav('sfx_ui', mix((0, tone(880, 0.09, 0.03, ((1, 1),), bend=0.4))), 0.45)
    write_wav('sfx_rest', mix((0, tone(392, 0.9, 0.5, ((1, 1), (2, 0.2)))), (0.12, tone(587.3, 0.8, 0.45))), 0.45)
    fan = [523.3, 659.3, 784.0, 1046.5, 784.0, 1046.5, 1318.5, 1568.0]
    write_wav('sfx_chapter', mix(*[(k * 0.11, tone(f, 0.9, 0.4)) for k, f in enumerate(fan)],
                                 (0.8, noise(1.0, 0.4, 0.95) * 0.06)), 0.7)


# ===== G-4: TOUCH + SOUND =====
# A calm click family for the board. Own random stream (rng4), so the F-7
# sounds and loops above stay byte-identical when this file is re-run.
rng4 = np.random.default_rng(20261116)
LEAD = 0.075  # joint sounds wait for the ~120 ms rotation snap to land

# the chain chime climbs a C-major pentatonic from G4 as the den's route grows
CHIME = [392.0, 440.0, 523.25, 587.33, 659.25, 783.99, 880.0, 1046.5, 1174.66, 1318.51,
         1567.98, 1760.0, 2093.0, 2349.32, 2637.02]
# each rotatable piece has its own wooden voice (lighter pieces sit higher)
PIECE = {'corner': 760.0, 'straight': 640.0, 'tee': 540.0, 'cross': 450.0}
WOOD = ((1, 1.0), (2.32, 0.3), (4.13, 0.08))
BELL = ((1, 1.0), (2.0, 0.2), (3.0, 0.05), (4.2, 0.05))


def mixp(*parts):
    """mix() that also makes room for parts starting late (mix() keeps the
    longest part's length, which the F-7 sounds rely on)."""
    n = max(int(off * SR) + len(p) for off, p in parts)
    out = np.zeros(n)
    for off, p in parts:
        i = int(off * SR)
        out[i:i + len(p)] += p
    return out


def lead(x, sec=LEAD):
    return np.concatenate([np.zeros(int(sec * SR)), x])


def rot_click(f):
    """A light lift as the piece leaves, then the seat as it snaps home."""
    lift = noise(0.02, 0.003, 0.6, rng4) * 0.25
    seat = mixp((0, tone(f, 0.09, 0.022, WOOD, attack=0.001)), (0, noise(0.03, 0.006, 0.45, rng4) * 0.5),
               (0.006, tone(f * 0.5, 0.08, 0.03, ((1, 1),)) * 0.35))
    return mixp((0, lift), (0.092, seat))


def sfx_touch():
    for name, f in PIECE.items():
        write_wav(f'sfx_rot_{name}', rot_click(f), 0.42)
        write_wav(f'sfx_rot_{name}_ccw', rot_click(f * 0.89), 0.4)  # a turn back sits a step lower
    for i, f in enumerate(CHIME):  # glass chime, softer as it climbs
        write_wav(f'sfx_chime{i}', lead(mixp((0, tone(f, 0.9, 0.5, BELL, attack=0.003)),
                                            (0, tone(f * 2, 0.4, 0.12, ((1, 1),)) * 0.08))), 0.5 - i * 0.012)
    write_wav('sfx_link', lead(mixp((0, tone(330, 0.08, 0.028, WOOD, attack=0.001)), (0, noise(0.03, 0.008, 0.35, rng4) * 0.4))), 0.32)
    write_wav('sfx_unlink', tone(560, 0.16, 0.07, ((1, 1), (2, 0.1)), bend=-0.25), 0.2)
    write_wav('sfx_sealed', lead(mixp(*[(k * 0.045, tone(f, 1.3, 0.7, BELL, attack=0.004)) for k, f in enumerate([523.25, 659.25, 783.99, 1046.5])],
                                     (0.12, noise(0.8, 0.35, 0.92, rng4) * 0.04))), 0.55)
    write_wav('sfx_locked', mixp((0, tone(170, 0.12, 0.045, ((1, 1), (2.1, 0.2)), attack=0.002)), (0, noise(0.06, 0.02, 0.15, rng4) * 0.6)), 0.5)
    write_wav('sfx_keydown', mixp((0, tone(250, 0.07, 0.02, ((1, 1), (2.4, 0.15)), attack=0.001)), (0, noise(0.025, 0.006, 0.3, rng4) * 0.5)), 0.38)
    write_wav('sfx_keyup', mixp((0, noise(0.015, 0.003, 0.7, rng4) * 0.4), (0, tone(990, 0.06, 0.016, ((1, 1),)))), 0.3)
    write_wav('sfx_switch_on', mixp((0, tone(1400, 0.05, 0.012, ((1, 1),))), (0.035, tone(2100, 0.06, 0.016, ((1, 1),)))), 0.32)
    write_wav('sfx_switch_off', mixp((0, tone(1800, 0.05, 0.012, ((1, 1),))), (0.035, tone(1200, 0.06, 0.016, ((1, 1),)))), 0.3)


def soften(x, cutoff=2400.0):
    """Gentle low-pass (FFT, smooth roll-off) for the calm loop."""
    spec = np.fft.rfft(x)
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    spec *= 1 / (1 + (fr / cutoff) ** 4)
    return np.fft.irfft(spec, len(x))


def music_still():
    """'Still': the calmest loop — slow open chords, a rare soft bell, no beat."""
    r = rng4
    bpm, beat = 46, 60 / 46
    chords = [[174.6, 261.6, 329.6, 440.0], [220.0, 261.6, 329.6, 392.0], [130.8, 196.0, 246.9, 329.6], [196.0, 246.9, 293.7, 392.0]] * 2
    total = len(chords) * 4 * beat
    out = np.zeros(int(total * SR) + SR * 3)
    for b, ch in enumerate(chords):
        x = t(4 * beat + 2.0)
        s = sum(np.sin(2 * np.pi * f * x + r.uniform(0, 6.28)) * (1 + 0.15 * np.sin(2 * np.pi * 0.11 * x + k)) for k, f in enumerate(ch))
        fade = np.minimum(1, np.minimum(x / 2.0, (x[-1] - x) / 2.0))
        i = int(b * 4 * beat * SR)
        out[i:i + len(x)] += s * fade * 0.1
        for step in range(4):
            if r.random() < 0.22:
                f = [523.25, 587.33, 659.25, 783.99, 880.0][r.integers(5)]
                n = tone(f, 2.4, 0.9, BELL, attack=0.006) * 0.16
                j = int((b * 4 + step) * beat * SR)
                out[j:j + len(n)] += n[: max(0, len(out) - j)]
    tail = out[int(total * SR):]
    out = out[: int(total * SR)]
    out[: len(tail)] += tail
    out = soften(out)
    out = out / (np.max(np.abs(out)) + 1e-9) * 0.5
    os.makedirs(TMP, exist_ok=True)
    wav = os.path.join(TMP, 'music_still.wav')
    with wave.open(wav, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((out * 32767).astype('<i2').tobytes())
    m4a = os.path.join(OUT, 'music_still.m4a')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', wav, '-c:a', 'aac', '-b:a', '80k', m4a], check=True)
    print('music music_still', f'{total:.1f}s', os.path.getsize(m4a) // 1024, 'KB')


# ---- ambient music: three gentle loops -------------------------------------------
def pad(freqs, sec, vol=0.12):
    x = t(sec)
    s = sum(np.sin(2 * np.pi * f * x + rng.uniform(0, 6.28)) + 0.3 * np.sin(2 * np.pi * f * 2.001 * x) for f in freqs)
    fade = np.minimum(1, np.minimum(x / 1.2, (sec - x) / 1.2))
    return s * fade * vol


def loop(name, bpm, chords, scale, density, seed, bell=False):
    r = np.random.default_rng(seed)
    beat = 60 / bpm
    bars = len(chords)
    total = bars * 4 * beat
    out = np.zeros(int(total * SR) + SR * 2)
    for b, ch in enumerate(chords):
        p = pad(ch, 4 * beat + 1.2)
        i = int(b * 4 * beat * SR)
        out[i:i + len(p)] += p
        for step in range(8):
            if r.random() < density:
                f = scale[r.integers(len(scale))]
                harm = ((1, 1.0), (2.76, 0.25), (5.4, 0.1)) if bell else ((1, 1.0), (4, 0.1))
                n = tone(f, 1.6 if bell else 0.8, 0.6 if bell else 0.3, harm, attack=0.003) * (0.22 if bell else 0.18)
                j = int((b * 4 + step * 0.5) * beat * SR)
                out[j:j + len(n)] += n[: max(0, len(out) - j)]
    # wrap the tail onto the head so the loop is seamless
    tail = out[int(total * SR):]
    out = out[: int(total * SR)]
    out[: len(tail)] += tail
    out = out / (np.max(np.abs(out)) + 1e-9) * 0.55
    os.makedirs(TMP, exist_ok=True)
    wav = os.path.join(TMP, name + '.wav')
    with wave.open(wav, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((out * 32767).astype('<i2').tobytes())
    m4a = os.path.join(OUT, name + '.m4a')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', wav, '-c:a', 'aac', '-b:a', '80k', m4a], check=True)
    print('music', name, f'{total:.1f}s', os.path.getsize(m4a) // 1024, 'KB')


def music():
    C, F, G, Am, Dm, Em = ([261.6, 329.6, 392.0], [174.6, 220.0, 261.6], [196.0, 246.9, 293.7],
                           [220.0, 261.6, 329.6], [146.8, 174.6, 220.0], [164.8, 196.0, 246.9])
    loop('music_meadow', 84, [C, Am, F, G, C, Em, F, G], PENTA[:7], 0.45, 1)
    loop('music_breeze', 66, [F, C, Dm, Am, F, C, G, G], [523.25, 587.33, 659.25, 783.99, 880.0], 0.28, 2)
    loop('music_night', 58, [Am, Em, F, C, Dm, Am, Em, Em], [440.0, 523.25, 587.33, 659.25, 783.99, 880.0], 0.3, 3, bell=True)


# ===== O-1: TRAIL PARTY =====
# Celebration sounds for the tiles the snake crosses. Own random stream (rng6),
# so every earlier sound and loop stays byte-identical.
rng6 = np.random.default_rng(20261125)
SPARKLE = [2093.0, 2349.32, 2637.02, 3135.96]  # a glint on each bar's downbeat, the bars climbing


def sfx_party():
    for i, f in enumerate(SPARKLE):
        glint = mixp((0, tone(f, 0.35, 0.09, ((1, 1.0), (2.01, 0.25)), attack=0.002)),
                     (0.03, tone(f * 1.5, 0.3, 0.07, ((1, 1),)) * 0.35),
                     (0, noise(0.12, 0.03, 0.95, rng6) * 0.12))
        write_wav(f'sfx_sparkle{i}', glint, 0.3)
    for k in range(7):  # x2 .. x8: a rising swish + a bright chord a step higher each time
        root = 523.25 * 2 ** (k * 2 / 12)
        swish = noise(0.25, 0.12, 0.6 + k * 0.04, rng6) * np.linspace(0.2, 1, int(0.25 * SR)) * 0.25
        chord = mixp(*[(j * 0.03, tone(root * r, 0.7, 0.3, BELL, attack=0.003)) for j, r in enumerate([1, 1.25, 1.5, 2])])
        write_wav(f'sfx_combo{k + 2}', mixp((0, swish), (0.16, chord)), 0.42 + k * 0.01)
    gliss = mixp(*[(j * 0.035, tone(f, 0.5, 0.18, BELL, attack=0.002) * (0.6 + j * 0.05)) for j, f in enumerate(CHIME[5:])],
                 (0.05, noise(0.6, 0.3, 0.97, rng6) * 0.05))
    write_wav('sfx_wave', gliss, 0.36)


if __name__ == '__main__':
    import sys as _sys
    if '--party' in _sys.argv:  # O-1 only (the rest is unchanged)
        sfx_party()
        raise SystemExit
    sfx()
    music()
    sfx_touch()
    music_still()
    sfx_party()
