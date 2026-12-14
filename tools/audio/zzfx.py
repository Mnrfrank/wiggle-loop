"""V-1: ZzFX — Zuper Zmall Zound Zynth, ported to Python for offline bakes.

Port of ZzFXMicro v1.4.0 by Frank Force (MIT License, Copyright 2019 Frank Force,
https://github.com/KilledByAPixel/ZzFX). The game can't synthesise live, so the
same parameter set renders to a numpy array here and is written as a WAV by
tools/audio/world_sounds.py. Two changes from the original:
  - randomness uses a seeded generator (bakes are byte-identical every run);
  - the master volume (zzfxV, 0.3 in the original) is a parameter, default 1.
"""
import math

import numpy as np

SR = 44100


def zzfx(volume=1, randomness=.05, frequency=220, attack=0, sustain=0, release=.1, shape=0, shape_curve=1,
         slide=0, delta_slide=0, pitch_jump=0, pitch_jump_time=0, repeat_time=0, noise=0, modulation=0,
         bit_crush=0, delay=0, sustain_volume=1, decay=0, tremolo=0, filter=0, rng=None, master=1.0):
    """Returns float samples in -1..1 (mono, 44.1 kHz). Parameters as in ZzFX."""
    rnd = rng.random() if rng is not None else 0.5
    PI2 = math.pi * 2
    sign = lambda v: -1 if v < 0 else 1
    slide *= 500 * PI2 / SR / SR
    start_slide = slide
    frequency *= (1 + randomness * 2 * rnd - randomness) * PI2 / SR
    start_frequency = frequency
    mod_offset = 0
    repeat = 0
    crush = 0
    jump = 1
    t = 0.0
    s = 0.0
    quality = 2
    w = PI2 * abs(filter) * 2 / SR
    cos_w = math.cos(w)
    alpha = math.sin(w) / 2 / quality
    a0 = 1 + alpha
    a1 = -2 * cos_w / a0
    a2 = (1 - alpha) / a0
    b0 = (1 + sign(filter) * cos_w) / 2 / a0
    b1 = -(sign(filter) + cos_w) / a0
    b2 = b0
    x2 = x1 = y2 = y1 = 0.0

    min_attack = 9
    attack = attack * SR or min_attack
    decay *= SR
    sustain *= SR
    release *= SR
    delay *= SR
    delta_slide *= 500 * PI2 / SR ** 3
    modulation *= PI2 / SR
    pitch_jump *= PI2 / SR
    pitch_jump_time *= SR
    repeat_time = int(repeat_time * SR)
    volume *= master

    length = int(attack + decay + sustain + release + delay)
    b = np.zeros(length)
    crush_every = int(bit_crush * 100) or 1
    for i in range(length):
        crush += 1
        if crush % crush_every == 0 or bit_crush == 0:
            if shape > 4:
                v = 1.0 if (t / PI2 % 1) < shape_curve / 2 else -1.0  # square with duty
            elif shape > 3:
                v = math.sin(t ** 3)  # noise
            elif shape > 2:
                v = max(min(math.tan(t), 1), -1)  # tan
            elif shape > 1:
                v = 1 - (2 * t / PI2 % 2 + 2) % 2  # saw
            elif shape > 0:
                v = 1 - 4 * abs(round(t / PI2) - t / PI2)  # triangle
            else:
                v = math.sin(t)
            if shape <= 4:
                v = sign(v) * abs(v) ** shape_curve
            trem = 1 - tremolo + tremolo * math.sin(PI2 * i / repeat_time) if repeat_time else 1
            if i < attack:
                e = i / attack
            elif i < attack + decay:
                e = 1 - ((i - attack) / decay) * (1 - sustain_volume)
            elif i < attack + decay + sustain:
                e = sustain_volume
            elif i < length - delay:
                e = (length - i - delay) / release * sustain_volume
            else:
                e = 0
            s = trem * v * e
            if delay:
                d = 0 if delay > i else ((1 if i < length - delay else (length - i) / delay) * b[int(i - delay)] / 2 / (volume or 1))
                s = s / 2 + d
            if filter:
                y = b2 * x2 + b1 * x1 + b0 * s - a2 * y2 - a1 * y1
                x2, x1 = x1, s
                y2, y1 = y1, y
                s = y
        b[i] = s * volume
        slide += delta_slide  # JS: frequency += slide += deltaSlide
        frequency += slide
        f = frequency * math.cos(modulation * mod_offset)
        mod_offset += 1
        t += f + f * noise * ((i * i * PI2) % 2 - 1)
        if jump:
            jump += 1
            if jump > pitch_jump_time:
                frequency += pitch_jump
                start_frequency += pitch_jump
                jump = 0
        if repeat_time:
            repeat += 1
            if repeat % repeat_time == 0:
                frequency = start_frequency
                slide = start_slide
                jump = jump or 1
    return b
