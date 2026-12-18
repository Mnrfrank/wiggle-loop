"""V-1b: the store trailer's edit and sound — called by tools/playtest/trailer.mjs.

Input (RAW dir): the Playwright recording (*.webm), cuts.json ([start s, end s,
speed] per cut, raw time) and events.json (what happened when: taps, route
chimes, the route sealing, each tile the snake enters, stars, escapes; section
marks). Output: a 1080x1920 H.264 + AAC MP4 with
  - a title card, the cut gameplay, an end card;
  - the game's OWN sounds (app/assets/audio) on the exact frames they happened
    (time-mapped through the cuts' speeds, dense taps thinned), its music per
    world with crossfades, each world's ambience accents;
  - a narrator (Piper TTS, voice en_US-ljspeech-high: public-domain LJ Speech
    data), lightly compressed with a short room, the music ducked under it;
  - loudness normalised for streaming (-16 LUFS, -1.5 dBTP).
Usage: python3 trailer_make.py RAW OUT.mp4
Env: PIPER (the piper binary), PIPER_VOICE (the .onnx), both required.
"""
import json
import os
import subprocess
import sys
import wave

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
AUDIO = os.path.join(ROOT, 'app', 'assets', 'audio')
FONT = os.path.join(ROOT, 'app', 'assets', 'fonts', 'Fredoka.ttf')
SR = 44100
INTRO, OUTRO = 4.0, 5.0

# the narrator's lines, one per section (all true: 25,000 levels, five worlds, not yet on the store)
VO = {
    'intro': 'Turn the tiles. Build the path. Lead the snake home.',
    'map': 'Twenty-five thousand levels, from gentle to tricky.',
    'worlds': 'Pick a world. The whole game follows.',
    'day': 'Sunny days.',
    'night': 'Quiet nights.',
    'mono': 'Black and white.',
    'desert': 'Desert heat.',
    'rain': 'And soft rain.',
    'outro': 'Wiggle Loop. Calm, clever puzzles. Coming soon to Google Play.',
}
MUSIC = {'map': 'music_still', 'day': 'music_meadow', 'night': 'music_night', 'mono': 'music_still',
         'desert': 'music_breeze', 'rain': 'music_still'}


def run(*a):
    subprocess.run(a, check=True)


def ff(*a):
    run('ffmpeg', '-y', '-loglevel', 'error', *a)


def read_wav(path):
    """Any audio file → float32 mono at SR (through ffmpeg)."""
    tmp = path + '.f32'
    ff('-i', path, '-ac', '1', '-ar', str(SR), '-f', 'f32le', tmp)
    x = np.fromfile(tmp, dtype='<f4').astype(np.float64)
    os.remove(tmp)
    return x


def main(raw, out):
    cuts = json.load(open(os.path.join(raw, 'cuts.json')))
    info = json.load(open(os.path.join(raw, 'events.json')))
    webm = os.path.join(raw, info['webm'])
    events, marks, worlds = info['events'], info['marks'], info['worlds']

    # ---- time: raw recording seconds → trailer seconds --------------------------
    starts, acc = [], INTRO
    for a, b, sp in cuts:
        starts.append(acc)
        acc += (b - a) / sp
    body_end = acc
    total = body_end + OUTRO

    def out_t(t):
        for (a, b, sp), o in zip(cuts, starts):
            if a <= t <= b:
                return o + (t - a) / sp
        return None  # cut away

    def speed_at(t):
        for a, b, sp in cuts:
            if a <= t <= b:
                return sp
        return 1

    # ---- picture -------------------------------------------------------------
    segs = []

    def card(name, still_t, title, sub, dur):
        path = os.path.join(raw, f'{name}.mp4')
        txt = (f"drawtext=fontfile={FONT}:text='{title}':fontsize=150:fontcolor=white:x=(w-text_w)/2:y=h*0.40:"
               f"shadowcolor=black@0.45:shadowx=0:shadowy=8,"
               f"drawtext=fontfile={FONT}:text='{sub}':fontsize=54:fontcolor=white@0.92:x=(w-text_w)/2:y=h*0.40+190")
        ff('-ss', f'{still_t:.2f}', '-i', webm, '-frames:v', '1', os.path.join(raw, f'{name}.png'))
        # ONE input frame: zoompan expands it to the card's frames (a looped
        # input would be expanded frame by frame — a 400 s card)
        ff('-i', os.path.join(raw, f'{name}.png'), '-frames:v', str(int(dur * 30)),
           '-vf', (f"scale=1080:1920:flags=lanczos,boxblur=24:2,eq=brightness=-0.12:saturation=1.15,"
                   f"zoompan=z='1+0.04*on/({dur}*30)':d={int(dur * 30)}:s=1080x1920:fps=30,{txt},"
                   f"fade=t=in:st=0:d=0.6,fade=t=out:st={dur - 0.6}:d=0.6"),
           '-c:v', 'libx264', '-preset', 'medium', '-crf', '20', '-pix_fmt', 'yuv420p', '-r', '30', path)
        return path

    segs.append(card('intro', marks['map'] + 1.0, 'Wiggle Loop', 'A calm puzzle with a live snake', INTRO))
    for i, (a, b, sp) in enumerate(cuts):
        path = os.path.join(raw, f'seg{i}.mp4')
        ff('-ss', f'{a:.2f}', '-to', f'{b:.2f}', '-i', webm,
           '-vf', f'setpts=PTS/{sp},fps=30,scale=1080:1920:flags=lanczos', '-an',
           '-c:v', 'libx264', '-preset', 'medium', '-crf', '20', '-pix_fmt', 'yuv420p', path)
        segs.append(path)
    last_world = worlds[-1]
    segs.append(card('outro', cuts[-2][1] - 0.5, 'Wiggle Loop', 'Coming soon to Google Play', OUTRO))
    with open(os.path.join(raw, 'list.txt'), 'w') as f:
        f.write('\n'.join(f"file '{os.path.basename(s)}'" for s in segs))
    silent = os.path.join(raw, 'silent.mp4')
    ff('-f', 'concat', '-safe', '0', '-i', os.path.join(raw, 'list.txt'), '-c', 'copy', silent)

    # ---- sound -----------------------------------------------------------------
    n = int((total + 1) * SR)
    music, sfx, vo = np.zeros(n), np.zeros(n), np.zeros(n)
    cache = {}

    def snd(name):
        if name not in cache:
            cache[name] = read_wav(os.path.join(AUDIO, name + ('.wav' if name.startswith('sfx_') else '.m4a')))
        return cache[name]

    def put(track, x, at, gain=1.0):
        i = int(at * SR)
        if i < 0 or i >= n:
            return
        j = min(n, i + len(x))
        track[i:j] += x[:j - i] * gain

    # sections in trailer time: (key, start, end)
    order = ['map'] + worlds
    sec = []
    for k in order:
        s0 = out_t(marks[k]) if out_t(marks[k]) is not None else None
        if s0 is None:  # the mark fell between cuts: the next cut's start
            s0 = next(o for (a, b, sp), o in zip(cuts, starts) if a >= marks[k])
        sec.append([k, s0])
    sec[0][1] = INTRO
    bounds = [(k, s0, sec[i + 1][1] if i + 1 < len(sec) else total) for i, (k, s0) in enumerate(sec)]

    # music: each section's track, 1.2 s crossfades, the outro keeps the last
    xf = int(1.2 * SR)
    for i, (k, s0, s1) in enumerate(bounds):
        m = snd(MUSIC[k])
        a0 = max(0, s0 - (1.2 if i else 0))
        length = int((s1 - a0) * SR) + xf
        loop = np.tile(m, length // len(m) + 1)[:length]
        env = np.ones(length)
        if i:
            env[:xf] = np.linspace(0, 1, xf)
        env[-xf:] = np.linspace(1, 0, xf)
        put(music, loop * env, a0, 0.55)
    music[:int(INTRO * SR)] *= np.linspace(0, 1, int(INTRO * SR)) ** 0.5  # fades in under the title

    # the game's own sounds, where they happened
    world_of = lambda t: next((k for k, s0, s1 in bounds if s0 <= t < s1), worlds[0])
    last_tap = -1.0
    for e in events:
        t = out_t(e['t'])
        if t is None:
            continue
        w = world_of(t)
        w = w if w in worlds else worlds[0]
        k = e['kind']
        if k == 'tap':
            if t - last_tap < 0.075:  # a 5x build: never a buzz of clicks
                continue
            last_tap = t
            put(sfx, snd('sfx_rot_corner_ccw' if e.get('ccw') else 'sfx_rot_corner'), t, 0.55)
        elif k == 'chime':
            put(sfx, snd(f"sfx_chime{min(14, max(0, e['n'] - 2))}"), t, 0.5 / max(1, speed_at(e['t']) ** 0.5))
        elif k == 'sealed':
            put(sfx, snd('sfx_sealed'), t, 0.8)
        elif k == 'tile':
            put(sfx, snd(f"sfx_note{e['n'] % 10}"), t, 0.45)
            put(sfx, snd(f'sfx_{w}_hop'), t + 0.04, 0.35)
            if e['n'] % 4 == 0:
                put(sfx, snd(f"sfx_sparkle{(e['n'] // 4) % 4}"), t, 0.32)
        elif k == 'star':
            put(sfx, snd('sfx_star'), t, 0.8)
        elif k == 'escape':
            put(sfx, snd(f'sfx_{w}_win'), t, 0.85)  # W-1: the world's own fanfare (Tone.js)
            put(sfx, snd('sfx_wave'), t + 0.25, 0.5)
    # each world's ambience, early in its section
    for k, s0, s1 in bounds:
        if k in worlds:
            put(sfx, snd(f'sfx_{k}_amb0'), s0 + 1.6, 0.6)
            if s1 - s0 > 7:
                put(sfx, snd(f'sfx_{k}_amb1'), s0 + 6.0, 0.6)
    put(sfx, snd('sfx_chapter'), 0.15, 0.6)  # the title's chime
    put(sfx, snd('sfx_chapter'), body_end + 0.1, 0.55)

    # the narrator
    piper, voice = os.environ['PIPER'], os.environ['PIPER_VOICE']
    vo_at = {'intro': 0.7, 'outro': body_end + 0.8}
    for k, s0, s1 in bounds:
        vo_at[k] = s0 + 0.35
    if 'worlds' in marks and out_t(marks['worlds']) is not None:
        vo_at['worlds'] = out_t(marks['worlds']) + 0.3
    duck = np.ones(n)
    for k, line in VO.items():
        if k not in vo_at:
            continue
        raw_wav = os.path.join(raw, f'vo_{k}.raw.wav')
        wav = os.path.join(raw, f'vo_{k}.wav')
        subprocess.run([piper, '-m', voice, '-f', raw_wav, '--length_scale', '1.12', '--sentence_silence', '0.25'],
                       input=line.encode(), check=True, capture_output=True)
        # broadcast-style voice: rumble cut, gentle compression, a touch of presence, a short room
        ff('-i', raw_wav, '-af', ('highpass=f=90,acompressor=threshold=-20dB:ratio=3:attack=5:release=90:makeup=2,'
                                  'equalizer=f=3000:t=q:w=1:g=2.5,aecho=0.85:0.35:38:0.10'), '-ar', str(SR), '-ac', '1', wav)
        x = read_wav(wav)
        # every line at the same clear level (Piper + the chain come out quiet, ~-29 dB rms)
        x *= 0.16 / max(1e-6, np.sqrt(np.mean(x ** 2)))
        x = np.clip(x, -0.95, 0.95)
        at = vo_at[k]
        put(vo, x, at, 1.0)
        i0, i1 = int((at - 0.25) * SR), min(n, int((at + len(x) / SR + 0.35) * SR))
        duck[max(0, i0):i1] = 0.32  # the music steps back under the voice
    k = int(0.25 * SR)
    duck = np.convolve(duck, np.ones(k) / k, mode='same')  # smooth ducking, no pumping
    sfx_duck = 0.55 + 0.45 * (duck - 0.32) / 0.68  # the game's sounds step back a little too
    mix = music * duck + sfx * 0.9 * sfx_duck + vo * 1.15
    fade = int(1.5 * SR)
    mix[int(total * SR) - fade:int(total * SR)] *= np.linspace(1, 0, fade)
    mix = np.tanh(mix * 0.9) / np.tanh(0.9)  # a soft limiter before loudness normalising
    pcm = (np.clip(mix[:int(total * SR)], -1, 1) * 32767).astype('<i2')
    wav = os.path.join(raw, 'mix.wav')
    with wave.open(wav, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    ff('-i', silent, '-i', wav, '-map', '0:v', '-map', '1:a', '-c:v', 'copy',
       '-af', 'loudnorm=I=-16:TP=-1.5:LRA=11,aformat=channel_layouts=stereo', '-c:a', 'aac', '-b:a', '192k',
       '-shortest', '-movflags', '+faststart', out)
    print(f'trailer: {out} ({total:.1f} s, {len(events)} sound events, last world {last_world})')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
