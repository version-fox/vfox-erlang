# Copyright 2026 vfox-erlang contributors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Exercise the generated pages in Chrome without writing to the system clipboard."""

import os
import shutil
import subprocess
import tempfile
from pathlib import Path

SITE = Path(__file__).resolve().parents[1] / "_site"
PROBE = r"""
<script>
function checkMusic() {
  const video = document.querySelector("video");
  const music = document.querySelector(".music");
  if (music.hidden || music.getAttribute("aria-pressed") !== "false" || !video.muted)
    throw Error("music must start muted");
  music.click();
  if (music.getAttribute("aria-pressed") !== "true" || video.muted || !video.paused)
    throw Error("enabling music should only change the sound");
  music.click();
  if (music.getAttribute("aria-pressed") !== "false" || !video.muted || !video.paused)
    throw Error("music did not turn off");
}

async function checkCopy() {
  const labels = JSON.parse(document.body.dataset.copy);
  const status = document.getElementById("copy-status");
  const notice = document.querySelector(".notice");
  const share = document.querySelector("[data-share]");
  const first = document.querySelector(".command-block .copy-button");
  const transcript = document.querySelector(".transcript");
  transcript.open = true;
  const second = transcript.querySelector("li .copy-button");
  const code = button => button.closest(".command-block,li").querySelector("code");
  const prompts = [];
  const writes = [];
  window.prompt = (_, text) => prompts.push(text);
  Object.defineProperty(navigator, "clipboard", { value: {
    writeText: text => new Promise((resolve, reject) => writes.push({ text, resolve, reject }))
  }});

  // Control expiry separately from the order in which clipboard writes finish.
  const timers = new Map();
  let serial = 0;
  window.setTimeout = callback => { timers.set(++serial, callback); return serial; };
  window.clearTimeout = id => timers.delete(id);
  function expect(condition, message) {
    if (!condition) throw new Error(message);
  }
  function start(button) {
    button.click();
    expect(writes.length === 1, "expected one clipboard write");
    const write = writes.pop();
    if (button === share) {
      expect(new URL(write.text).hash === "#tour", "wrong chapter link");
    } else {
      expect(write.text && write.text === code(button).textContent, "wrong command");
    }
    return write;
  }
  function current(button, message) {
    expect(button.textContent === message, "wrong button label");
    expect(status.textContent === message, "wrong announcement");
    expect(notice.hidden && timers.size === 1, "unexpected notice or timer");
  }
  function expire() {
    expect(timers.size === 1, "missing or duplicate reset timer");
    const [callback] = timers.values();
    timers.clear();
    callback();
    expect(first.textContent === labels.copy && second.textContent === labels.copy, "label not reset");
    expect(!status.textContent && notice.hidden, "feedback did not expire");
  }

  start(first).resolve();
  await Promise.resolve();
  current(first, labels.copied);
  const older = start(first);
  expect(first.textContent === labels.copy && !status.textContent && !timers.size, "stale success while pending");
  start(first).reject();
  await Promise.resolve();
  current(first, labels.copy_error);
  expect(getSelection().toString() === code(first).textContent, "missing manual selection");
  older.resolve();
  await Promise.resolve();
  current(first, labels.copy_error);
  expire();

  getSelection().removeAllRanges();
  const previous = start(first);
  start(first).resolve();
  await Promise.resolve();
  previous.reject();
  await Promise.resolve();
  current(first, labels.copied);
  expect(!getSelection().toString(), "stale refusal changed selection");
  expire();

  const denied = start(first);
  start(second).resolve();
  await Promise.resolve();
  current(second, labels.copied);
  denied.reject();
  await Promise.resolve();
  current(second, labels.copied);
  expect(!getSelection().toString() && first.textContent === labels.copy, "late denial selected another command");

  const link = start(share);
  expect(second.textContent === labels.copy && !status.textContent && !timers.size, "old command feedback");
  start(first).resolve();
  await Promise.resolve();
  link.reject();
  await Promise.resolve();
  expect(!prompts.length, "late permission denial opened a prompt");
  current(first, labels.copied);

  const stale = start(second);
  start(share).resolve();
  await Promise.resolve();
  stale.reject();
  await Promise.resolve();
  expect(!notice.hidden && notice.textContent === share.dataset.done, "missing chapter confirmation");
  expect(status.textContent === share.dataset.done && !getSelection().toString(), "chapter confirmation overwritten");
  expire();
  // Ignore an older completion even before the latest write finishes.
  const early = start(first);
  const pending = start(second);
  early.resolve();
  await Promise.resolve();
  expect(first.textContent === labels.copy && second.textContent === labels.copy,
    "older success changed a label while the latest write is pending");
  expect(!status.textContent && notice.hidden && !timers.size,
    "older success announced feedback while the latest write is pending");
  pending.resolve();
  await Promise.resolve();
  current(second, labels.copied);
  expire();

  const refused = start(share);
  refused.reject();
  await Promise.resolve();
  expect(prompts.length === 1 && prompts[0] === refused.text, "missing manual link");
  expect(notice.hidden && !status.textContent && !timers.size, "unexpected success for refused link");
}
document.addEventListener("DOMContentLoaded", async () => {
  try {
    checkMusic();
    await checkCopy();
    document.title = "copy checks passed";
  } catch (error) {
    document.title = "copy checks failed - " + error.message;
  }
});
</script>
"""


def check():
    chrome = os.environ.get("CHROME_BIN", "google-chrome")
    with tempfile.TemporaryDirectory(dir=SITE.parent) as tmp:
        site = shutil.copytree(SITE, Path(tmp) / "site")
        for route in ("index.html", "en/index.html"):
            page = site / route
            body = page.read_text(encoding="utf-8")
            page.write_text(body.replace("</body>", PROBE + "</body>"), encoding="utf-8")
            dom = subprocess.check_output(
                [
                    chrome,
                    "--headless",
                    "--disable-background-networking",
                    "--no-first-run",
                    f"--user-data-dir={tmp}/profile",
                    "--dump-dom",
                    page.as_uri(),
                ],
                encoding="utf-8",
                timeout=40,
            )
            title = dom.partition("<title>")[2].partition("</title>")[0]
            if title != "copy checks passed":
                raise RuntimeError(f"{route} - {title}")
            print(f"{route} - {title}")


if __name__ == "__main__":
    check()
