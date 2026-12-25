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
const tabs = [...document.querySelectorAll("[data-tab]")];
const panels = [...document.querySelectorAll("[data-panel]")];
document.body.classList.add("enhanced");
document.querySelector(".manager-tabs").setAttribute("role", "tablist");

function selectManager(tab) {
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
selectManager(tabs[0]);

// Keep native playback and a readable transcript when JavaScript is disabled.
const video = document.querySelector(".tour video");
const play = document.querySelector(".play");
const transcript = document.querySelector(".transcript");
if ([...video.querySelectorAll("source")].some(source => video.canPlayType(source.type))) {
  video.controls = false;
  play.hidden = false;
  // WebKit may leave both tracks off despite the page-language default.
  video.addEventListener("loadedmetadata", () => {
    if (![...video.textTracks].some(track => track.mode === "showing")) {
      video.querySelector("track[default]").track.mode = "showing";
    }
  }, { once: true });

  function startAt(seconds) {
    play.hidden = true;
    video.controls = true;
    // Seeking exactly to a shared cue boundary can leave both cues active in Chrome.
    video.currentTime = seconds === 0 ? 0 : seconds + 0.04;
    // A browser can decline play(). Leave its native controls available.
    video.play().catch(() => {});
    video.focus({ preventScroll: true });
  }

  play.addEventListener("click", () => startAt(0));
  for (const time of transcript.querySelectorAll("time")) {
    const button = document.createElement("button");
    button.type = "button";
    button.setAttribute("aria-label", transcript.dataset.seekLabel + " " + time.textContent);
    button.textContent = time.textContent;
    button.addEventListener("click", () => {
      startAt(Number(time.dataset.seconds));
      video.scrollIntoView({ block: "nearest" });
    });
    time.replaceChildren(button);
  }
}

for (const button of document.querySelectorAll(".copy-button")) {
  button.addEventListener("click", async () => {
    const code = button.closest(".command-block").querySelector("code").textContent;
    const status = document.getElementById("copy-status");
    try {
      await navigator.clipboard.writeText(code);
      button.textContent = labels.copied;
      status.textContent = labels.copied;
      setTimeout(() => { button.textContent = labels.copy; }, 1800);
    } catch {
      status.textContent = labels.copy_error;
    }
  });
}

// Preserve the section when switching between the fully rendered locale routes.
for (const link of document.querySelectorAll("[data-language]")) {
  link.addEventListener("click", () => {
    const target = new URL(link.getAttribute("href"), location.href);
    target.hash = location.hash;
    link.href = target.href;
  });
}
