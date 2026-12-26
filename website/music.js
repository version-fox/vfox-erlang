/*
 * Copyright 2026 vfox-erlang contributors
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *   http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

"use strict";

// Original mallet phrase from Sound, arranged here for the walkthrough.
// Each step is an eighth note. Each bar is a bass note followed by the keys.
const theme = "D4 - F#4 - A4 - - - B4 - B4 A4 D4 - - -".split(" ");
const bars = [
  "D2 A3 C#4 E4 F#4",
  "G2 B3 D4 F#4 A4",
  "E2 G3 B3 D4 F#4",
  "A2 G3 C#4 E4 A4",
  "B2 A3 D4 F#4 A4",
  "G2 B3 D4 E4 A4",
  "E2 G3 B3 D4 F#4",
  "A2 G3 B3 D4 E4",
  "D2 A3 B3 D4 F#4",
  "B2 A3 D4 F#4 A4",
  "G2 B3 D4 F#4 A4",
  "D2 A3 B3 D4 F#4"
];
const color = 0.71;
const swing = 0.025;

const { mkdtempSync, rmSync, writeFileSync } = require("node:fs");
const { tmpdir } = require("node:os");
const { join } = require("node:path");
const rate = 48000;
const tau = 2 * Math.PI;
const { exp, sin } = Math;

function hz(pitch) {
  const [, key, sharp, octave] = /^([A-G])(#?)([1-6])$/.exec(pitch);
  const steps = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
  return 440 * 2 ** ((steps[key] + sharp.length - 9) / 12 + Number(octave) - 4);
}

function score(duration, chapters) {
  const frames = Math.round(duration * rate);
  const left = new Float32Array(frames);
  const right = new Float32Array(frames);
  const beat = duration / (4 * bars.length);
  let seed = 717;
  function note(start, length, gain, pan, voice) {
    const from = Math.round((start + 0.035) * rate);
    const count = Math.min(frames - from, Math.round(length * rate));
    for (let i = 0; i < count; i++) {
      const t = i / rate;
      const taper = Math.min(1, i / 96, (count - i) / 1100);
      const sample = voice(t) * gain * taper;
      left[from + i] += sample * (1 - pan);
      right[from + i] += sample * (1 + pan);
    }
  }
  function mallet(start, pitch, gain, pan) {
    const w = tau * hz(pitch);
    note(start, 1.45, gain, pan, t =>
      sin(w * t + color * exp(-17 * t) * sin(2 * w * t)) * exp(-5 * t)
      + 0.15 * sin(w * t * 4.01) * exp(-23 * t));
  }
  function keys(start, pitch, gain, pan) {
    const w = tau * hz(pitch);
    note(start, 3.6 * beat, gain, pan, t =>
      (1 - exp(-38 * t)) * exp(-1.85 * t) *
      (sin(w * t + 0.42 * exp(-5 * t) * sin(2 * w * t)) + 0.45 * sin(w * t * 1.0035)));
  }
  function brush(start, volume, pan) {
    let last = 0;
    note(start, 0.12, volume, pan, t => {
      seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
      const noise = seed / 2147483648 - 1;
      const high = noise - last;
      last = noise;
      return high * exp(-52 * t);
    });
  }

  for (const [i, bar] of bars.entries()) {
    const [root, ...chord] = bar.split(" ");
    const start = 4 * i * beat;
    const final = i === bars.length - 1;
    const middle = i === Math.floor(bars.length / 2);
    const w = tau * hz(root);
    note(start, 3.8 * beat, 0.32, 0, t =>
      (1 - exp(-42 * t)) * exp(-1.5 * t) * (sin(w * t) + 0.21 * sin(2 * w * t)));
    chord.forEach((pitch, j) => keys(start + j * 0.019, pitch, 0.114, (j - 1.5) * 0.21));
    if (final) {
      mallet(start + beat * 0.5, "D5", 0.16, 0);
      continue;
    }
    // Leave space for the commands between statements of the theme.
    const closing = i - (bars.length - 3);
    if (closing >= 0 || (closing < -1 && i % 4 < 2)) {
      for (let j = 0; j < 8; j++) {
        const pitch = theme[8 * (closing >= 0 ? closing : i % 2) + j];
        if (pitch !== "-") mallet(start + (j / 2 + (j % 2) * swing) * beat,
          pitch, (j % 2 ? 0.16 : 0.2) * (i === 0 ? 0.85 : 1), 0.18 * sin(i + j));
      }
    } else {
      keys(start + 1.5 * beat, chord[2], 0.105, -0.36);
      mallet(start + (2.5 + swing) * beat, chord[3], 0.125, 0.27);
    }
    if (i > 0 && !middle) {
      for (const at of [0, 2.5]) {
        note(start + at * beat, 0.32, at ? 0.115 : 0.17, 0, t =>
          sin(tau * (56 * t + 1.15 * (1 - exp(-55 * t)))) * exp(-14 * t));
      }
      for (let j = 0; j < 4; j++) {
        brush(start + (j + 0.5 + swing) * beat, j % 2 ? 0.027 : 0.018, j % 2 ? 0.26 : -0.26);
      }
    }
  }
  for (const { at } of chapters.slice(1)) {
    const chord = bars[Math.floor(at / (4 * beat))].split(" ");
    mallet(at, chord[3], 0.105, -0.32);
  }
  // Cross-feed a quiet stereo echo, then fade before the last frame.
  const delay = Math.round(beat * 0.75 * rate);
  let peak = 0, power = 0;
  for (let i = 0; i < frames; i++) {
    if (i >= delay) {
      left[i] += right[i - delay] * 0.18;
      right[i] += left[i - delay] * 0.21;
    }
    const fade = Math.min(1, (frames - i - 0.05 * rate) / (1.25 * rate));
    const envelope = Math.max(0, fade) ** 2;
    left[i] *= envelope;
    right[i] *= envelope;
    peak = Math.max(peak, Math.abs(left[i]), Math.abs(right[i]));
    power += left[i] ** 2 + right[i] ** 2;
  }
  if (!(power > 0 && Number.isFinite(power))) throw Error("Invalid music mix");
  const gain = Math.min(0.72 / peak, 0.085 / Math.sqrt(power / (2 * frames)));
  const pcm = Buffer.alloc(frames * 4);
  for (let i = 0; i < frames; i++) {
    pcm.writeInt16LE(Math.round(left[i] * gain * 32767), i * 4);
    pcm.writeInt16LE(Math.round(right[i] * gain * 32767), i * 4 + 2);
  }
  return pcm;
}

function music(duration, steps) {
  const pcm = score(duration, steps);
  const dir = mkdtempSync(join(tmpdir(), "vfox-tour-"));
  const path = join(dir, "music.pcm");
  const remove = () => rmSync(dir, { recursive: true, force: true });
  try {
    writeFileSync(path, pcm);
    return {
      input: ["-f", "s16le", "-ar", String(rate), "-ac", "2", "-i", path],
      mp4: ["-c:a", "aac", "-b:a", "64k"],
      // Drop one silent packet so Opus padding cannot extend the last chapter.
      webm: ["-c:a", "libopus", "-b:a", "48k", "-vbr", "constrained",
        "-af", "atrim=end_sample=" + (pcm.length / 4 - 960), "-avoid_negative_ts", "disabled"],
      remove
    };
  } catch (error) {
    remove();
    throw error;
  }
}

module.exports = { music, score };
