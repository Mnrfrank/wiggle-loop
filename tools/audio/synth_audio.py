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


def noise(sec, decay=0.05, lp=0.5):
    n = rng.standard_normal(int(sec * SR))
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


def write_wav(name, x, gain=0.8):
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


if __name__ == '__main__':
    sfx()
    music()
