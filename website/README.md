# Erlang/OTP documentation site

[简体中文](https://version-fox.github.io/vfox-erlang/) · [English](https://version-fox.github.io/vfox-erlang/en/)

## Preview

Build with Python 3.10 or newer from the repository root. The Pages build uses only the standard library.

```sh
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

The silent animation shows a macOS prebuilt install with vfox 1.1.1 and OTP 26.2.3. The terminal output is abridged. The example checks the selected OTP release separately from the BEAM emulator version.

For translations, change the `tour_<id>` messages in both locales and run the normal build. It generates the two WebVTT files and both transcripts from the same timeline.

For changes to commands, outputs, chapter boundaries or artwork, edit `tour.json` or `render-tour.js`. Times are whole seconds from zero. Verify the example in a fresh project first. Regeneration alone needs Node.js 22+, FFmpeg with libx264 and libvpx-vp9 and the canvas package. Run from the repository root with the local dependency under the ignored .tour-tools directory.

```sh
npm install --prefix .tour-tools --no-save --no-package-lock @napi-rs/canvas@0.1.80
NODE_PATH="$PWD/.tour-tools/node_modules" node website/render-tour.js
python3 website/build.py
```

Commit the updated MP4, WebM and WebP in `website/assets/` with the source changes. Browsers without H.264 support can play the VP9 WebM. Both video files carry the SHA-256 of `tour.json` in their metadata. A stale recording fails the build. Check the poster, both caption choices, each chapter jump and the final frame at desktop and mobile widths. The original Erlang logo stays in `assets/logo.svg` with its source in `assets/LOGO-SOURCE.txt`.

The Pages workflow builds pull requests, deploys the default branch and refreshes from trusted main after a successful plugin publication, including tag releases.
