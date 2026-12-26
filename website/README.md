# Erlang/OTP documentation site

[简体中文](https://version-fox.github.io/vfox-erlang/) · [English](https://version-fox.github.io/vfox-erlang/en/)

## Preview

Run these commands from the repository root. Use Python 3.10+, Node.js 24 with npm, ffprobe, FFmpeg with libx264, libvpx-vp9, AAC, libopus and `cues_to_front` support, and the DejaVu Sans and DejaVu Sans Mono fonts (or Helvetica Neue and Menlo on macOS). On Ubuntu 24.04, install `ffmpeg` and `fonts-dejavu-core`.

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 website/build.py
python3 -m unittest discover -s website
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

After building, run `python3 website/check_copy.py` to check both languages in headless Chrome. Set `CHROME_BIN` to your Chrome executable if `google-chrome` is unavailable. The check controls clipboard responses in a temporary copy of the site. It exercises delayed permissions, manual selection and chapter links without changing the system clipboard.

Open [Chinese](http://127.0.0.1:8080/) and [English](http://127.0.0.1:8080/en/). Use a server that supports byte ranges when testing video seeking. Python's basic HTTP server can serve the HTML, but some browsers cannot seek on it.

## Edit the guides

- Keep shared examples and the default URL in `site.json`. The builder reads the plugin version and minimum vfox version from `metadata.lua`. Use `--base-url` for another deployment.
- Change both files in `locales/`. The builder rejects missing or unused messages. Each route has its own canonical URL, title and default caption language.
- Native playback, five install paths, both managers, the transcript, language links and FAQs work without scripts. Keep interactive search and detection at the end of each copyable block so the prompt cannot consume later lines.
- The poster and the player both use a stack of release plates. Keep the controls still when reduced motion is enabled. Verify keyboard navigation, copy a chapter link, then change language. The other route should retain the install path, manager and paused playback position. Test [chapter four](https://version-fox.github.io/vfox-erlang/en/?method=linux&t=16#tour) at narrow widths.

## Update the 36-second walkthrough

The animation shows a macOS prebuilt install with vfox 1.1.1 and OTP 26.2.3. The terminal output is abridged. The example checks the selected OTP release separately from the BEAM emulator version.

For translations, change the `tour_<id>` messages in both locales and run the normal build. It generates the two WebVTT files and both transcripts from the same timeline.

For changes to commands, outputs, chapter boundaries or artwork, edit `tour.json` or `render-tour.js`. Times are whole seconds from zero. Verify the example in a fresh project first.

Commit the source files and the npm lockfile when dependencies change. Pages generates `tour.mp4`, `tour.webm` and `tour.webp` under `website/assets/` before running the tests. Git ignores these outputs. Run `node website/render-tour.js` again after changing the film, music or artwork. Caption-only edits need just the Python build once the media exists. Browsers without H.264 support can play the VP9 WebM. Both video files carry the SHA-256 digests of `tour.json` and `music.js` in their metadata. A stale recording fails the build. Check the poster, both caption choices, each chapter jump and the final frame at desktop and mobile widths. The original Erlang logo stays in `assets/logo.svg` with its source in `assets/LOGO-SOURCE.txt`.

At 568 × 320 and 844 × 390, open each language at `#tour`. Tap Play, then jump to 00:16 to pin OTP. After each tap, check that the full picture, captions and seek bar fit without scrolling by hand.

The Pages workflow builds pull requests, deploys the default branch and refreshes from trusted main after a successful plugin publication, including tag releases.

## Optional background music

The Erlang demo starts paused and muted. Toggle **Music** or **音乐** to hear the instrumental track. The switch follows the native volume controls. Both downloads include the music. The captions and transcript cover every step with the sound off.

Edit the two-bar theme and chord voicings in `website/music.js`. The renderer fits the score to `tour.json`, cues the chapter changes and fades out before the last frame. Run `node website/render-tour.js` again after an edit. The local build needs no music service or audio download. Keep generated media out of Git.

Before publishing, check that the music stays on across a chapter jump and that muting the player updates the switch. The tests check for stereo AAC in MP4, stereo Opus in WebM and audible music in every chapter.
