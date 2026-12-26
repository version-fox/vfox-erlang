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

// Optional authoring tool. Pages serves the checked-in media without Node or FFmpeg.
const { createCanvas, loadImage } = require("@napi-rs/canvas");
const { spawn } = require("node:child_process");
const { music } = require("./music");
const { createHash } = require("node:crypto");
const { once } = require("node:events");
const { readFileSync, renameSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");
const { duration, steps } = require("./tour.json");

const assets = join(__dirname, "assets");
const source = createHash("sha256").update(readFileSync(join(__dirname, "tour.json"))).digest("hex");
const canvas = createCanvas(1280, 720);
const ctx = canvas.getContext("2d");
const fps = 24;
const paper = "#fff8f2";
const pink = "#ffadc0";
const mono = '"Menlo", "DejaVu Sans Mono", monospace';
const sans = '"Helvetica Neue", "DejaVu Sans", sans-serif';
const clamp = x => Math.max(0, Math.min(1, x));
const ease = x => 1 - (1 - clamp(x)) ** 3;

function text(value, x, y, size, color = paper, font = mono, weight = 500) {
  ctx.font = weight + " " + size + "px " + font;
  ctx.fillStyle = color;
  ctx.fillText(value, x, y);
}

function rect(x, y, w, h, r, color) {
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, r);
  ctx.fillStyle = color;
  ctx.fill();
}

// Three separately moving, beveled plates form an isometric stack of releases.
function stack(logo, x, y, scale, t = 2.25) {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(scale, scale);
  const colors = [["#771435", "#ee3458"], ["#b7284e", "#ff8a9b"], ["#e88a98", paper]];
  for (let i = 0; i < colors.length; i++) {
    const lift = 1 - ease((t - i * 0.14) / 0.8);
    // Let the plates settle before the first command appears.
    const bob = 8 * Math.sin(2 * t - i * 0.55) * (1 - ease((t - 1) / 1.25));
    ctx.save();
    ctx.globalAlpha = 1 - lift;
    ctx.translate(0, (1 - i) * 96 + bob - lift * 170);
    ctx.transform(0.84, 0.43, -0.84, 0.43, 0, 0);
    for (let depth = 22; depth >= 0; depth -= 2) {
      rect(depth - 148, depth - 148, 296, 296, 32, colors[i][depth ? 0 : 1]);
    }
    if (i === 2) ctx.drawImage(logo, -103, -65, 206, 130);
    ctx.restore();
  }
  ctx.restore();
}

function cover(logo, time) {
  const light = ctx.createRadialGradient(930, 230, 20, 930, 230, 820);
  light.addColorStop(0, "#dc204b");
  light.addColorStop(1, "#70052c");
  rect(0, 0, 1280, 720, 0, light);
  for (let y = 32; y < 700; y += 32) {
    for (let x = 640; x < 1280; x += 32) rect(x, y, 2, 2, 1, "#ffffff40");
  }
  for (const radius of [280, 340, 400]) {
    ctx.beginPath();
    ctx.ellipse(943, 381, radius, radius / 2, -0.39, 0, 2 * Math.PI);
    ctx.strokeStyle = "#ffbbc655";
    ctx.lineWidth = 2;
    ctx.stroke();
  }
  stack(logo, 944, 323, 1.08, time);
  ctx.save();
  ctx.translate(0, 65 * (1 - ease(time / 0.7)));
  text("vfox-erlang", 78, 140, 34);
  text("Erlang", 66, 320, 163, paper, sans, 700);
  text("/OTP", 70, 465, 155, pink, sans, 700);
  text("macOS  /  Bash", 82, 558, 33);
  ctx.restore();
}

function chapter(logo, index, elapsed) {
  const { title, commands, output } = steps[index];
  rect(0, 0, 1280, 720, 0, "#290f1b");
  text("vfox-erlang", 66, 76, 29, pink);
  const counter = [index, steps.length - 1].map(n => String(n).padStart(2, "0")).join(" / ");
  text(counter, 940, 76, 26, pink);
  stack(logo, 1150, 111, 0.32);
  text(title, 62, 181 + (1 - ease(elapsed / 0.45)) * 30, 82, paper, sans, 700);
  rect(60, 222, 1160, 315, 19, "#49192d");
  rect(60, 222, 1160, 63, 19, "#61223a");
  rect(60, 265, 1160, 20, 0, "#61223a");
  for (let i = 0; i < 3; i++) rect(91 + i * 28, 246, 15, 15, 8, ["#ff7596", "#ffc696", "#ffc9d5"][i]);
  text("macOS  /  Bash", 960, 263, 26);
  let letters = Math.floor(Math.max(0, elapsed - 0.32) * 19);
  let y = 354;
  for (const [line, command] of commands.entries()) {
    if (letters < 0) break;
    const value = command.slice(0, letters);
    if (!commands[line - 1]?.endsWith("\\")) text("$", 94, y, 43, pink);
    text(value, 147, y, 43);
    if (letters < command.length) rect(151 + ctx.measureText(value).width, y - 35, 7, 43, 1, pink);
    letters -= command.length + 5;
    y += 62;
  }
  if (letters >= 2) {
    ctx.globalAlpha = ease((letters - 2) / 6);
    for (const line of output) {
      text(line, 100, y + 15, 38, "#a6ecd4");
      y += 54;
    }
    ctx.globalAlpha = 1;
  }
}

async function render() {
  const logo = await loadImage(join(assets, "logo.svg"));
  cover(logo, 2);
  const poster = canvas.toBuffer("image/webp", 92);
  const temporary = ext => join(__dirname, "tour.partial." + ext);
  // Give every chapter a keyframe. A short first group helps the player start
  // while the rest of the video is still downloading.
  const keyframes = [0, 1, ...steps.slice(1).map(step => step.at)];
  const scoreHash = createHash("sha256").update(readFileSync(join(__dirname, "music.js"))).digest("hex");
  const track = music(duration, steps);
  const shared = [
    "-map", "0:v:0", "-map", "1:a:0",
    "-fflags", "+bitexact", "-pix_fmt", "yuv420p", "-g", String(5 * fps),
    "-force_key_frames", keyframes.join(","), "-metadata", "comment=tour.json:" + source + " music.js:" + scoreHash
  ];
  const encoder = spawn("ffmpeg", [
    "-loglevel", "error", "-y", "-f", "rawvideo", "-pixel_format", "rgba",
    "-video_size", "1280x720", "-framerate", String(fps), "-i", "-", ...track.input,
    ...shared, ...track.mp4, "-c:v", "libx264", "-threads", "4", "-profile:v", "high", "-level:v", "3.1",
    "-preset", "slow", "-crf", "19", "-movflags", "+faststart", temporary("mp4"),
    ...shared, ...track.webm, "-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0", "-row-mt", "1",
    "-threads", "4", "-cpu-used", "1",
    // Let browsers seek to a chapter before the full WebM has downloaded.
    "-cues_to_front", "1", temporary("webm")
  ], { stdio: ["pipe", "inherit", "inherit"] });
  encoder.once("close", track.remove);
  const done = once(encoder, "close");
  for (let frame = 0; frame < duration * fps; frame++) {
    const time = frame / fps;
    const index = steps.findLastIndex(step => step.at <= time);
    if (index === 0) cover(logo, time);
    else chapter(logo, index, time - steps[index].at);
    if (!encoder.stdin.write(canvas.data())) await once(encoder.stdin, "drain");
  }
  encoder.stdin.end();
  const [status] = await done;
  if (status !== 0) throw new Error("FFmpeg failed");
  for (const ext of ["mp4", "webm"]) renameSync(temporary(ext), join(assets, "tour." + ext));
  writeFileSync(join(assets, "tour.webp"), poster);
}

render().catch(error => { console.error(error); process.exitCode = 1; });
