"""V-1: each world's own little sounds, made with ZzFX (tools/audio/zzfx.py).

Per world (day, night, mono, desert, rain):
  sfx_<world>_hop   — the board's reaction when the snake's neighbours hop (U-2):
                      a soft knock in the world's material, quiet under the trail notes
  sfx_<world>_amb0/1 — two ambient accents the play screen drops in every 7-15 s
                      while the player thinks (birdsong, fireflies, a brush stroke,
                      wind over sand, rain drips)
Deterministic (seeded), 16-bit mono 44.1 kHz WAVs in app/assets/audio, peak
normalised to the level of the existing effects. synth_audio.py is untouched,
so every older sound stays byte-identical.
ZzFX's filter: a NEGATIVE value is a low-pass (soft), a positive one a high-pass (crisp).
Run: python3 tools/audio/world_sounds.py   (needs numpy)
"""
import os
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from zzfx import SR, zzfx  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'app', 'assets', 'audio')
rng = np.random.default_rng(20261214)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def later(sec, x):
    return np.concatenate([np.zeros(int(sec * SR)), x])


def write(name, x, peak=0.5):
    x = np.asarray(x, dtype=float)
    fade = min(len(x), int(0.02 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)  # never ends on a click
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    data = (np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print(f'{name}: {len(x) / SR:.2f} s')


def z(**k):
    return zzfx(rng=rng, **k)


SOUNDS = {
    # Day: a hollow wooden knock (glazed tiles on oak); birdsong
    'day_hop': lambda: mix(z(frequency=420, attack=.002, release=.09, shape=1, slide=-6, filter=-2600),
                           z(volume=.35, frequency=840, release=.04, filter=-3200)),
    'day_amb0': lambda: mix(*[later(i * .13, z(volume=.7, frequency=2400 + 300 * i, attack=.01, sustain=.03, release=.06,
                                               slide=30, modulation=12, filter=900)) for i in range(3)]),
    'day_amb1': lambda: mix(z(volume=.6, frequency=1900, attack=.02, sustain=.08, release=.12, slide=-18, modulation=20),
                            later(.28, z(volume=.6, frequency=2300, attack=.02, sustain=.05, release=.1, slide=25, modulation=18))),
    # Night: a soft glass ding; a firefly shimmer; a distant owl
    'night_hop': lambda: z(frequency=1320, attack=.001, release=.22, decay=.02, sustain_volume=.6, filter=-4000),
    'night_amb0': lambda: mix(*[later(i * .07, z(volume=.45, frequency=2093 * (1 + .125 * (i % 3)), attack=.005, release=.25,
                                                 tremolo=.4, repeat_time=.05)) for i in range(5)]),
    'night_amb1': lambda: mix(z(volume=.8, frequency=360, attack=.06, sustain=.12, release=.2, slide=-2, filter=-900),
                              later(.45, z(volume=.7, frequency=330, attack=.06, sustain=.2, release=.3, slide=-2, filter=-900))),
    # Black & White: a crisp ink tick; a brush stroke; a pen tap pair
    'mono_hop': lambda: z(volume=.8, frequency=3000, attack=.001, release=.03, shape=4, noise=.4, filter=2500),
    'mono_amb0': lambda: z(volume=.7, frequency=600, attack=.08, sustain=.1, release=.25, shape=4, noise=1, slide=8, filter=-1800),
    'mono_amb1': lambda: mix(z(volume=.7, frequency=1800, release=.025, shape=4, noise=.3, filter=1500),
                             later(.16, z(volume=.6, frequency=1600, release=.025, shape=4, noise=.3, filter=1500))),
    # Desert: a puff of sand; a wind gust; a little rattle
    'desert_hop': lambda: z(volume=.9, frequency=900, attack=.004, release=.12, shape=4, noise=1, filter=-1400),
    'desert_amb0': lambda: z(volume=.8, frequency=300, attack=.5, sustain=.4, release=.9, shape=4, noise=1, slide=2,
                             tremolo=.35, repeat_time=.6, filter=-700),
    'desert_amb1': lambda: mix(*[later(i * .055, z(volume=.5 - .06 * i, frequency=2200, release=.03, shape=4, noise=.6,
                                                   filter=1800)) for i in range(6)]),
    # Rainy: a water drip; two drops on a puddle; distant thunder
    'rain_hop': lambda: z(frequency=700, attack=.001, release=.07, slide=60, filter=-3500),
    'rain_amb0': lambda: mix(z(volume=.8, frequency=900, attack=.001, release=.06, slide=70),
                             later(.21, z(volume=.6, frequency=1150, attack=.001, release=.05, slide=80))),
    'rain_amb1': lambda: z(volume=1, frequency=55, attack=.15, sustain=.5, release=1.6, shape=4, noise=1, slide=-.5,
                           tremolo=.5, repeat_time=.35, filter=-260),
}

# ===== W-1: TENSION + RELIEF + STREAK (shared by every world) =====
SHARED = {
    # a soft "lub-dub": two low thumps — the danger heartbeat as the snake nears a dead edge
    'heart': lambda: mix(z(volume=1, frequency=62, attack=.004, release=.11, slide=-4, filter=-300),
                         later(.16, z(volume=.7, frequency=55, attack=.004, release=.13, slide=-4, filter=-300))),
    # relief: a bright rising sweep with a little sparkle on top ("phew!")
    'relief': lambda: mix(z(volume=.7, frequency=300, attack=.02, sustain=.08, release=.25, slide=40, filter=-4000),
                          later(.18, z(volume=.4, frequency=1760, attack=.005, release=.3, tremolo=.4, repeat_time=.04))),
    # a streak milestone: three quick rising pings
    'streak': lambda: mix(*[later(i * .09, z(volume=.6 - .08 * i, frequency=880 * (1.26 ** i), attack=.003, release=.18))
                            for i in range(3)]),
}

PEAK = {'hop': .42, 'amb0': .4, 'amb1': .4}  # quiet: under the trail notes and the music
PEAK_SHARED = {'heart': .62, 'relief': .45, 'streak': .45}

if __name__ == '__main__':
    for name, make in SOUNDS.items():
        write('sfx_' + name, make(), peak=PEAK[name.split('_')[1]])
    for name, make in SHARED.items():
        write('sfx_' + name, make(), peak=PEAK_SHARED[name])
