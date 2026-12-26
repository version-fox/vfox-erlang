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

"""Build the bilingual documentation site using Python's standard library."""

import argparse
import hashlib
import html
import json
import re
import shutil
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit

ROOT = Path(__file__).resolve().parent
TOKEN = re.compile(r"\{\{([a-z0-9_]+)\}\}")


def render(template, messages):
    """Replace each {{key}} token in template with its HTML-escaped message."""
    return TOKEN.sub(lambda m: html.escape(messages[m[1]], quote=True), template)


def timestamp(seconds):
    return f"{seconds // 60:02}:{seconds % 60:02}"


def build_tour(tour, messages, track):
    """Use the same cue boundaries for captions and the seekable HTML transcript."""
    cues = ["WEBVTT\n"]
    rows = []
    steps = tour["steps"]
    if not steps or steps[0]["at"] != 0:
        raise ValueError("The first chapter must start at zero")
    for step, following in zip(steps, steps[1:] + [{"at": tour["duration"]}], strict=True):
        start, end = step["at"], following["at"]
        if type(start) is not int or type(end) is not int or not start < end:
            raise ValueError("Chapter times must increase and fit the video")
        caption = messages.pop("tour_" + step["id"])
        if not caption.strip() or len(caption.splitlines()) != 1 or "\r" in caption or "\n" in caption:
            raise ValueError("Each chapter needs a single non-empty caption")
        label = timestamp(start)
        cues.append(f"00:{label}.000 --> 00:{timestamp(end)}.000\n{html.escape(caption, quote=False)}\n")
        command = "\n".join(step["commands"])
        code = f"<pre><code>{html.escape(command)}</code></pre>" if command else ""
        output = "\n".join(step.get("output", []))
        result = f"<samp>{html.escape(output)}</samp>" if output else ""
        title = html.escape(step.get("title", step["id"]))
        rows.append(
            f'<li data-title="{title}"><time datetime="PT{start}S" data-seconds="{start}">{label}</time>'
            f"<div><span>{html.escape(caption)}</span>{code}{result}</div></li>"
        )
    track.write_text("\n".join(cues), encoding="utf-8")
    return "\n".join(rows)


def rendered_asset(name):
    path = ROOT / "assets" / name
    if not path.is_file() or not path.stat().st_size:
        raise ValueError(
            f"Missing {name}. Run npm ci --prefix website --ignore-scripts "
            "and then node website/render-tour.js from the repository root."
        )
    return path


def build(destination, base_url=None):
    config = json.loads((ROOT / "site.json").read_text(encoding="utf-8"))
    timeline = (ROOT / "tour.json").read_bytes()
    tour = json.loads(timeline)
    # The renderer embeds the timeline digest in both videos. Caption-only
    # edits live in locales/ and never require a video re-encode.
    marker = b"tour.json:" + hashlib.sha256(timeline).hexdigest().encode("ascii")
    marker += b" music.js:" + hashlib.sha256((ROOT / "music.js").read_bytes()).hexdigest().encode("ascii")
    for video in ("tour.mp4", "tour.webm"):
        if marker not in rendered_asset(video).read_bytes():
            raise ValueError(f"{video} is out of sync with tour.json or music.js. Run node website/render-tour.js")
    rendered_asset("tour.webp")
    default_url = config.pop("site_url")
    base_url = (base_url or default_url).rstrip("/")
    parts = urlsplit(base_url)
    if parts.scheme not in {"http", "https"} or not parts.netloc or parts.query or parts.fragment:
        raise ValueError("base URL must be an HTTP(S) URL without query or fragment")
    base_url = urlunsplit(parts._replace(scheme="https"))
    metadata = (ROOT.parent / "metadata.lua").read_text(encoding="utf-8")
    version = re.search(r'PLUGIN.version = "([0-9.]+)"', metadata).group(1)
    minimum = re.search(r'PLUGIN.minRuntimeVersion = "([0-9.]+)"', metadata).group(1)
    template = (ROOT / "template.html").read_text(encoding="utf-8")
    keys = set(TOKEN.findall(template))
    destination.mkdir(parents=True, exist_ok=True)
    shutil.copytree(ROOT / "assets", destination / "assets", dirs_exist_ok=True)
    locale_keys = []
    for locale, route, lang in [("zh", "", "zh-CN"), ("en", "en/", "en")]:
        messages = json.loads((ROOT / "locales" / f"{locale}.json").read_text(encoding="utf-8"))
        locale_keys.append(set(messages))
        messages = {key: value.format(min_version=minimum) for key, value in messages.items()}
        copy_data = json.dumps({key: messages[key] for key in ("copy", "copied", "copy_error")}, ensure_ascii=False)
        messages.pop("copied")
        messages.pop("copy_error")
        transcript = build_tour(tour, messages, destination / "assets" / f"tour-{locale}.vtt")
        messages.update(
            config,
            lang=lang,
            locale=locale,
            other_locale="zh" if route else "en",
            tour_seconds=str(tour["duration"]),
            tour_duration=timestamp(tour["duration"]),
            docs_url=config["repo_url"] + "/blob/main/docs/" + ("" if route else "zh-CN/"),
            version=version,
            copy_data=copy_data,
            asset_prefix="../" if route else "",
            language_href="../" if route else "en/",
            language_lang="zh-CN" if route else "en",
            canonical=base_url + "/" + route,
            site_url=base_url,
        )
        if set(messages) != keys:
            raise ValueError(f"{locale}: missing {keys - set(messages)}, unused {set(messages) - keys}")
        rendered = render(template, messages).replace("<!-- transcript -->", transcript)
        output = destination / route
        output.mkdir(parents=True, exist_ok=True)
        (output / "index.html").write_text(rendered, encoding="utf-8")
    if locale_keys[0] != locale_keys[1]:
        raise ValueError("Chinese and English translation keys differ")
    (destination / ".nojekyll").touch()
    (destination / "robots.txt").write_text(
        f"User-agent: *\nAllow: /\nSitemap: {base_url}/sitemap.xml\n", encoding="utf-8"
    )
    urls = "".join(f"<url><loc>{html.escape(base_url + '/' + route)}</loc></url>\n" for route in ("", "en/"))
    (destination / "sitemap.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' + urls + "</urlset>\n",
        encoding="utf-8",
    )
    print(f"Built Chinese and English pages for plugin {version}: {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT.parent / "_site")
    parser.add_argument("--base-url")
    args = parser.parse_args()
    build(args.output, args.base_url)
