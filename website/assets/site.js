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

const labels = JSON.parse(document.body.dataset.copy);
const query = new URLSearchParams(location.search);
const preferences = new URLSearchParams();
const tour = document.querySelector(".tour");
const video = tour.querySelector("video");
const play = tour.querySelector(".play");
const toolbar = tour.querySelector(".timeline");
const transcript = tour.querySelector(".transcript");
const chapters = [...transcript.querySelectorAll("li")];
const start = chapters.map(row => Number(row.querySelector("time").dataset.seconds));
const status = document.querySelector("#copy-status");
document.body.classList.add("enhanced");

// Keep the document paths independent. Only transfer settings this page knows.
function destination(path, time, hash) {
  const url = new URL(path, location.href);
  url.search = preferences.toString();
  if (time > 0) url.searchParams.set("t", String(Math.floor(time * 10) / 10));
  url.hash = hash;
  return url.href;
}

for (const link of document.querySelectorAll("[data-language]")) {
  const route = link.getAttribute("href");
  function localize() {
    const position = video.ended ? 0 : video.currentTime;
    const rect = tour.getBoundingClientRect();
    const watching = position > 0 && (!location.hash || (rect.top < innerHeight && rect.bottom > 0));
    link.href = destination(route, position, watching ? "tour" : location.hash);
  }
  link.addEventListener("click", localize);
  link.addEventListener("contextmenu", localize);
  link.addEventListener("focus", localize);
}

// Commands and chapter links share one live region and one feedback timer.
let latestCopy = 0;
let activeFeedback;
let resetTimer;

function resetCopy() {
  if (!activeFeedback) return;
  if (activeFeedback.tagName === "OUTPUT") activeFeedback.hidden = true;
  else activeFeedback.textContent = labels.copy;
  status.textContent = "";
  activeFeedback = null;
}

async function copy(text, feedback, done, selection) {
  const request = ++latestCopy;
  clearTimeout(resetTimer);
  resetCopy();
  let copied = false;
  try {
    await navigator.clipboard.writeText(text);
    copied = true;
  } catch {
    // Offer manual copying only if this is still the most recent click.
  }
  if (request !== latestCopy) return;
  if (!copied) {
    if (!selection) {
      window.prompt(feedback.title, text);
      return;
    }
    const range = document.createRange();
    range.selectNodeContents(selection);
    getSelection().removeAllRanges();
    getSelection().addRange(range);
  }
  activeFeedback = feedback;
  feedback.hidden = false;
  feedback.textContent = copied ? done : labels.copy_error;
  status.textContent = feedback.textContent;
  resetTimer = setTimeout(resetCopy, 2300);
}

function wireCopy(button, code) {
  button.addEventListener("click", () => copy(code.textContent, button, labels.copied, code));
}

for (const button of document.querySelectorAll(".copy-button")) {
  wireCopy(button, button.closest(".command-block").querySelector("code"));
}
for (const row of chapters) {
  const code = row.querySelector("code");
  if (!code) continue;
  const button = document.createElement("button");
  button.className = "copy-button";
  button.type = "button";
  button.textContent = labels.copy;
  button.setAttribute("aria-label", labels.copy + " · " + row.dataset.title);
  wireCopy(button, code);
  row.append(button);
}

function enableTour() {
  const back = toolbar.querySelector("[data-prev]");
  const next = toolbar.querySelector("[data-next]");
  const share = toolbar.querySelector("[data-share]");
  const feedback = tour.querySelector(".notice");
  const resume = Number(query.get("t"));
  let active = -1;
  let pending = resume > 0 && resume < Number(tour.dataset.duration) ? resume : 0;
  function highlight(t) {
    const i = start.reduce((last, s, index) => t >= s ? index : last, 0);
    if (i === active) return;
    active = i;
    for (const [index, row] of chapters.entries()) {
      if (index === i) row.setAttribute("aria-current", "step");
      else row.removeAttribute("aria-current");
    }
    back.disabled = i === 0;
    next.disabled = i === chapters.length - 1;
    toolbar.querySelector(".count").textContent = (i + 1) + " / " + chapters.length;
    toolbar.querySelector(".chapter b").textContent = chapters[i].dataset.title;
  }
  function seek() {
    // Seek just inside a cue to avoid overlapping captions at the boundary.
    video.currentTime = pending && start.includes(pending) ? pending + 0.04 : pending;
    pending = 0;
    highlight(video.currentTime);
  }
  function playChapter(index) {
    pending = start[index];
    play.hidden = true;
    video.controls = true;
    if (video.readyState >= 1) seek();
    else highlight(pending);
    video.play().catch(() => { /* Native controls remain available. */ });
    const rect = video.getBoundingClientRect();
    if (rect.top < 0 || rect.bottom > innerHeight) video.scrollIntoView({ block: "nearest" });
  }
  for (const [i, row] of chapters.entries()) {
    const time = row.querySelector("time");
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = time.textContent;
    button.setAttribute("aria-label", transcript.dataset.seekLabel + " " + time.textContent + " · " + row.dataset.title);
    button.addEventListener("click", () => playChapter(i));
    time.replaceChildren(button);
  }
  back.addEventListener("click", () => playChapter(Math.max(0, active - 1)));
  next.addEventListener("click", () => playChapter(Math.min(chapters.length - 1, active + 1)));
  share.addEventListener("click", () => {
    feedback.title = share.title;
    copy(destination(location.pathname, start[active], "tour"), feedback, share.dataset.done);
  });
  play.addEventListener("click", () => {
    playChapter(0);
    video.focus({ preventScroll: true });
  });
  video.addEventListener("timeupdate", () => highlight(video.currentTime));
  video.addEventListener("loadedmetadata", () => {
    // Show the page language even when WebKit leaves both tracks disabled.
    for (const track of video.querySelectorAll("track")) {
      track.track.mode = track.default ? "showing" : "disabled";
    }
    if (pending) seek();
  }, { once: true });
  toolbar.hidden = false;
  highlight(pending);
  if (pending) {
    video.preload = "metadata";
    video.load();
  } else {
    video.controls = false;
    play.hidden = false;
  }
}

function fallback() {
  music.hidden = true;
  video.controls = true;
  toolbar.hidden = true;
  play.hidden = true;
  transcript.open = true;
  tour.querySelector(".media-error").hidden = false;
  for (const button of transcript.querySelectorAll("time button")) button.replaceWith(button.textContent);
}
const music = document.querySelector(".music");
function syncMusic() {
  const on = !video.muted && video.volume > 0;
  music.setAttribute("aria-pressed", String(on));
  music.querySelector("span").textContent = on ? music.dataset.on : music.dataset.off;
}

const sources = [...video.querySelectorAll("source")];
if (sources.some(source => video.canPlayType(source.type))) {
  music.addEventListener("click", () => {
    if (video.volume === 0) {
      video.volume = 0.5;
      video.muted = false;
    } else {
      video.muted = !video.muted;
    }
    syncMusic();
  });
  video.addEventListener("volumechange", syncMusic);
  syncMusic();
  music.hidden = false;
  video.addEventListener("error", fallback, { once: true });
  sources.at(-1).addEventListener("error", fallback, { once: true });
  enableTour();
} else fallback();

const tabs = [...document.querySelectorAll("[data-tab]")];
const panels = [...document.querySelectorAll("[data-panel]")];
document.querySelector(".manager-tabs").setAttribute("role", "tablist");

function selectManager(tab) {
  if (tab === tabs[0]) preferences.delete("manager");
  else preferences.set("manager", tab.dataset.tab);
  for (const item of tabs) {
    const selected = item === tab;
    item.setAttribute("role", "tab");
    item.setAttribute("aria-selected", String(selected));
    item.tabIndex = selected ? 0 : -1;
  }
  for (const panel of panels) {
    panel.setAttribute("role", "tabpanel");
    panel.hidden = panel.dataset.panel !== tab.dataset.tab;
    panel.tabIndex = 0;
  }
}

for (const tab of tabs) {
  tab.addEventListener("click", () => selectManager(tab));
  tab.addEventListener("keydown", (event) => {
    let target;
    if (event.key === "ArrowRight") target = tabs[(tabs.indexOf(tab) + 1) % tabs.length];
    if (event.key === "ArrowLeft") target = tabs[(tabs.indexOf(tab) + tabs.length - 1) % tabs.length];
    if (event.key === "Home") target = tabs[0];
    if (event.key === "End") target = tabs[tabs.length - 1];
    if (target) {
      event.preventDefault();
      selectManager(target);
      target.focus();
    }
  });
}
selectManager(tabs.find(tab => tab.dataset.tab === query.get("manager")) || tabs[0]);

// Keep all recipes readable until both the selector and its panels are ready.
function choose(name) {
  const menu = document.querySelector("[data-picker='" + name + "']");
  const options = [...menu.querySelectorAll("button")];
  const panels = [...document.querySelectorAll("[data-choice='" + name + "']")];
  function select(option) {
    for (const button of options) {
      button.setAttribute("aria-pressed", String(option === button));
    }
    for (const panel of panels) panel.hidden = panel.dataset.value !== option.value;
    document.body.dataset[name] = option.value;
    if (option === options[0]) preferences.delete(name);
    else preferences.set(name, option.value);
  }
  for (const option of options) {
    option.addEventListener("click", () => select(option));
  }
  select(options.find(option => option.value === query.get(name)) || options[0]);
  menu.hidden = false;
}

choose("method");

// Firefox can jump to a fragment before the extra no-script recipes collapse.
// Correct that initial jump without disturbing reload or history restoration.
if (location.hash && performance.getEntriesByType("navigation")[0]?.type === "navigate") {
  const target = document.getElementById(location.hash.slice(1));
  if (target && target.getBoundingClientRect().top < 0) {
    target.scrollIntoView({ behavior: "instant" });
  }
}
