// ===== W-1: WORLD FANFARES (Tone.js, MIT — Yotam Mann) =====
// Each world gets its own short victory fanfare for the escape, composed here
// and rendered OFFLINE by Tone.js inside headless Chromium (Playwright), then
// written as 16-bit mono WAVs to app/assets/audio/sfx_<world>_win.wav:
//   day    — bright marimba-like FM arpeggio up a C major chord, a sparkle on top
//   night  — soft bells over a warm pad (A minor add9), slow shimmer
//   mono   — clean piano-like plucks in octaves (black & white, no frills)
//   desert — a plucked oud-like line in a Hijaz colour over a frame drum
//   rain   — Rhodes-like electric piano chord + a gentle patter of drops
// Usage: node tools/audio/fanfares.mjs <path to tone/build/Tone.js>
// (npm i tone@15.1.22 anywhere; Playwright's Chromium renders it, no network).
import { createRequire } from 'module';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');
const TONE = process.argv[2];
const OUT = fileURLToPath(new URL('../../app/assets/audio/', import.meta.url));

const b = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
const p = await b.newPage();
await p.setContent('<html><body></body></html>');
await p.addScriptTag({ content: readFileSync(TONE, 'utf8') });

const worlds = ['day', 'night', 'mono', 'desert', 'rain'];
for (const w of worlds) {
  const b64 = await p.evaluate(async (w) => {
    const T = window.Tone;
    const dur = { day: 2.2, night: 3.0, mono: 2.0, desert: 2.6, rain: 2.8 }[w];
    const buf = await T.Offline(({ transport }) => {
      const out = new T.Gain(0.8).toDestination();
      const verb = new T.Reverb({ decay: w === 'night' || w === 'rain' ? 2.6 : 1.4, wet: 0.28 }).connect(out);
      const dry = new T.Gain(1).connect(verb);
      const at = (s) => s; // seconds from the start
      if (w === 'day') {
        const mar = new T.PolySynth(T.FMSynth, { harmonicity: 3.01, modulationIndex: 6, envelope: { attack: 0.002, decay: 0.35, sustain: 0, release: 0.4 }, modulationEnvelope: { attack: 0.002, decay: 0.2, sustain: 0, release: 0.2 } }).connect(dry);
        ['C5', 'E5', 'G5', 'C6', 'E6'].forEach((n, i) => mar.triggerAttackRelease(n, 0.3, at(i * 0.1), 0.7));
        mar.triggerAttackRelease(['C5', 'G5', 'E6'], 0.9, at(0.6), 0.6);
        const sp = new T.Synth({ oscillator: { type: 'sine' }, envelope: { attack: 0.002, decay: 0.3, sustain: 0, release: 0.3 } }).connect(dry);
        ['G6', 'C7', 'E7'].forEach((n, i) => sp.triggerAttackRelease(n, 0.12, at(0.75 + i * 0.07), 0.25));
      } else if (w === 'night') {
        const pad = new T.PolySynth(T.Synth, { oscillator: { type: 'triangle' }, envelope: { attack: 0.4, decay: 0.5, sustain: 0.6, release: 1.4 } }).connect(dry);
        pad.triggerAttackRelease(['A3', 'E4', 'B4', 'C5'], 1.4, at(0), 0.25);
        const bell = new T.PolySynth(T.FMSynth, { harmonicity: 5.07, modulationIndex: 12, envelope: { attack: 0.001, decay: 1.4, sustain: 0, release: 1.2 }, modulationEnvelope: { attack: 0.001, decay: 0.9, sustain: 0, release: 0.5 } }).connect(dry);
        ['E5', 'A5', 'B5', 'E6'].forEach((n, i) => bell.triggerAttackRelease(n, 0.8, at(0.15 + i * 0.22), 0.35));
      } else if (w === 'mono') {
        const pno = new T.PolySynth(T.AMSynth, { harmonicity: 2, envelope: { attack: 0.002, decay: 0.6, sustain: 0.05, release: 0.6 } }).connect(dry);
        [['C4', 'C5'], ['G4', 'G5'], ['C5', 'C6']].forEach((c, i) => pno.triggerAttackRelease(c, 0.5, at(i * 0.16), 0.6));
        pno.triggerAttackRelease(['C4', 'G4', 'E5', 'C6'], 1.0, at(0.6), 0.5);
      } else if (w === 'desert') {
        const oud = new T.PluckSynth({ attackNoise: 1.2, dampening: 3200, resonance: 0.93 }).connect(dry);
        ['D4', 'Eb4', 'F#4', 'G4', 'A4', 'D5'].forEach((n, i) => oud.triggerAttack(n, at(i * 0.12)));
        const oud2 = new T.PluckSynth({ attackNoise: 1, dampening: 2600, resonance: 0.95 }).connect(dry);
        oud2.triggerAttack('D3', at(0.72));
        const drum = new T.MembraneSynth({ pitchDecay: 0.05, octaves: 4, envelope: { attack: 0.001, decay: 0.35, sustain: 0, release: 0.2 } }).connect(dry);
        [0, 0.36, 0.48, 0.72].forEach((t, i) => drum.triggerAttackRelease(i % 2 ? 'A1' : 'D2', 0.2, at(t), i === 3 ? 0.9 : 0.6));
      } else {
        const ep = new T.PolySynth(T.FMSynth, { harmonicity: 1.0, modulationIndex: 3.5, envelope: { attack: 0.003, decay: 1.2, sustain: 0.2, release: 1.0 }, modulationEnvelope: { attack: 0.002, decay: 0.6, sustain: 0.1, release: 0.6 } }).connect(dry);
        ep.triggerAttackRelease(['F3', 'A3', 'C4', 'E4'], 1.2, at(0), 0.45);
        ep.triggerAttackRelease(['G3', 'B3', 'D4', 'G4'], 1.4, at(0.5), 0.45);
        const drop = new T.Synth({ oscillator: { type: 'sine' }, envelope: { attack: 0.001, decay: 0.08, sustain: 0, release: 0.05 } }).connect(dry);
        [0.1, 0.27, 0.41, 0.62, 0.8, 0.95].forEach((t, i) => drop.triggerAttackRelease(['C6', 'E6', 'G6', 'A6', 'E6', 'C7'][i], 0.05, at(t), 0.2));
      }
    }, dur);
    // 16-bit mono WAV, peak-normalised to the game's effect level (0.6)
    const ch = buf.getChannelData(0);
    let peak = 0; for (const v of ch) peak = Math.max(peak, Math.abs(v));
    const k = peak ? 0.6 / peak : 1, n = ch.length, sr = buf.sampleRate;
    const fade = Math.floor(0.05 * sr);
    const data = new DataView(new ArrayBuffer(44 + n * 2));
    const str = (o, s) => [...s].forEach((c, i) => data.setUint8(o + i, c.charCodeAt(0)));
    str(0, 'RIFF'); data.setUint32(4, 36 + n * 2, true); str(8, 'WAVEfmt '); data.setUint32(16, 16, true);
    data.setUint16(20, 1, true); data.setUint16(22, 1, true); data.setUint32(24, sr, true); data.setUint32(28, sr * 2, true);
    data.setUint16(32, 2, true); data.setUint16(34, 16, true); str(36, 'data'); data.setUint32(40, n * 2, true);
    for (let i = 0; i < n; i++) {
      const f = i > n - fade ? (n - i) / fade : 1;
      data.setInt16(44 + i * 2, Math.max(-1, Math.min(1, ch[i] * k * f)) * 32767, true);
    }
    let bin = ''; const bytes = new Uint8Array(data.buffer);
    for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    return btoa(bin);
  }, w);
  writeFileSync(`${OUT}sfx_${w}_win.wav`, Buffer.from(b64, 'base64'));
  console.log(`sfx_${w}_win.wav`);
}
await b.close();
