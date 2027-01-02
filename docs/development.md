# Development

[中文](zh-CN/development.md) | [English](development.md)

This page is for people who change the plugin: how the hooks work, where the code lives, which checks to run, and how a release is published.

## How the plugin works

vfox calls the hooks in `hooks/`:

| Hook | File | What it does |
| --- | --- | --- |
| `Available` | `hooks/available.lua` | Returns the [version list](#version-lists) for `vfox search`. Windows selects the installer for the current architecture. Linux and macOS default to source releases unless `USE_PREBUILT_OTP` selects a prebuilt list. If the list cannot be read or the Linux setting names an unsupported release, the hook prints the reason and returns nil. |
| `PreInstall` | `hooks/pre_install.lua` | Checks that a version was given and, unless it is a branch name (`master`, `maint`, `maint-<number>`, or, with `USE_PREBUILT_OTP` set on macOS, a `-latest` branch name such as `master-latest`), that the version list shows it. Returns the download URL and any published SHA-256 from `builds.txt` for Linux prebuilts or `SHA256.txt` for release source distributions. Windows uses the official installer: on arm64, the 32-bit one when the release publishes it, checked with a HEAD request before the download. With `USE_PREBUILT_OTP` set, Linux uses the Bob package and macOS the erlef/otp_builds package. For [source builds](source-build.md), OTP 24 and earlier prefer the release distribution. Tag and branch archives have no release checksum. |
| `PostInstall` | `hooks/post_install.lua` | Installs what was downloaded. Windows runs the installer. A Linux prebuilt package runs OTP's `Install` script. A macOS prebuilt package is moved into `release/`. A source build is refused first if its install path holds a space, a tab, a newline, an apostrophe, a double quote, a dollar sign or a backtick. PreInstall refuses that path before the download, so this is a second check. Otherwise it is configured, built and installed, and its documentation chunks are built and installed. |
| `EnvKeys` | `hooks/env_keys.lua` | Sets `PATH` to the first of `release/bin`, `lib/erlang/bin` and `bin` that contains `erl` (`erl.exe` on Windows). The directory is found by looking for the executable, so source builds, prebuilt installs and linked installs all work. |
| `Paths` | `hooks/paths.lua` | Reports existing `usr/include` and `usr/lib` directories from one OTP tree. Source installs keep that tree under `release/lib/erlang`. |
| `PreUninstall` | `hooks/pre_uninstall.lua` | On Windows, calls `lib/uninstall.ps1` to check ownership and clean up [installer registrations](windows.md#uninstalling). `ctx.skipInstallerCleanup == true` skips the script. Only a missing field enables the [console fallback](windows.md#skip-cleanup-for-one-installation). Cancellation or an error stops removal. vfox skips this hook for links. |
| `PreUse` | `hooks/pre_use.lua` | Tries the exact installed name, then the other spelling with or without `OTP-`. Returns `nil` on a miss so vfox can resolve a prefix or install a missing release for `exec`. |
| `Detect` | `hooks/detect.lua` | Scans the locations listed in [link.md](link.md) for existing Erlang/OTP installations, for `vfox link --detect`. The scanning code is in `lib/detect_erlang.lua`. |

A refusal, such as a version name that the version list does not show, or a source install path that OTP's `configure` cannot take, is printed by PreInstall, which then returns nil. vfox stops the install with "no installable runtime provided" and prints no traceback. `Available` does the same when the version list cannot be read or `USE_PREBUILT_OTP` names no supported release; `vfox search` then reports "plugin [Available] method error: no available version provided". An error that a hook raises is followed by a Lua stack traceback, so a refusal is printed and returned as nil instead. PostInstall still raises its path refusal, because vfox records an install whose PostInstall returns normally.

## File layout

```
.github/         CI workflows and Dependabot settings, see Other workflows below
hooks/           vfox hooks, one file per hook
lib/             Lua helpers, Windows cleanup script and bundled Windows and macOS checksums
tests/           offline Lua tests (tests/*_test.lua) and the Go end-to-end suites (tests/e2e)
assets/          version lists, hello.erl, cnode.c, get_all_otp_versions.py, logo and images
website/         the bilingual documentation site and its build script
docs/            this documentation; docs/zh-CN/ holds the Chinese pages
metadata.lua     plugin name, version, minRuntimeVersion, canSkipInstallerCleanup and manifest URL
Injection.lua    type hints for the objects vfox injects, such as RUNTIME; for editors only, do not change it
.luarc.json      LuaLS settings: Lua 5.1, and the globals PLUGIN and RUNTIME
.licenserc.yaml  license header rule; the header text is defined here
stylua.toml      Lua formatting: 120 columns, 4 spaces, LF line endings, double quotes preferred
ruff.toml        Python lint and format settings
```

## Checks

Run the checks that CI runs before you push. The commands run from the repository root unless a `cd` is shown.

| Check | Command | Workflow |
| --- | --- | --- |
| Lua format | `stylua --check .` | Lint |
| Lua types | `lua-language-server --check . --checklevel=Warning` (CI runs LuaLS 3.19.1 through mise) | Lint |
| Offline Lua tests | `vfox plugin test .` with vfox 1.1.0. Each `tests/*_test.lua` runs in its own VM. | Test Plugin |
| Go format | `cd tests/e2e && gofmt -l .` (no output means every file is formatted) | Lint |
| Go vet | `cd tests/e2e && go vet ./... && GOOS=windows go vet ./...` | Lint |
| Go unit tests | `cd tests/e2e && go test -short ./...` | Test Plugin |
| Python | `ruff check .` and `ruff format --check .` (CI pins ruff 0.17.6) | Lint |
| Version generator | With `requests` installed, run `python3 -m unittest discover -s assets -v`. The tests use offline HTTP fixtures. | Test Plugin |
| Workflow files | `actionlint` (CI pins actionlint 1.7.12) | Lint |
| License headers | `license-eye header check` | License |

CI keeps the offline tests on vfox 1.1.0. The [E2E suites](e2e.md) that compile `cnode.c` use vfox 1.1.1 or later for `include-path` and `lib-path`. The macOS prebuilt test also checks that `vfox exec erlang@26` selects an installed `26.2.3`.

## Adding files

Source files need the Apache license header that `.licenserc.yaml` defines. Markdown and JSON files are not checked. Install the license tool with:

```shell
go install github.com/apache/skywalking-eyes/cmd/license-eye@latest
```

Then run `license-eye header check` to find files without a header, or `license-eye header fix` to add the header to them.

## Trying a change in vfox

`vfox plugin test .` runs the offline tests against the working tree. To test the current commit, use a local archive as the macOS vfox workflows do. Remove the plugin first if it is already added:

```shell
git archive --format=zip --output=erlang.zip HEAD metadata.lua hooks lib
vfox remove erlang
vfox add --source "$PWD/erlang.zip" erlang
```

## Version lists

The weekly `update_otp_versions` workflow runs `assets/get_all_otp_versions.py` and commits the generated lists. The plugin reads the following files through jsDelivr.

- `assets/versions.txt` lists source tags from erlang/otp.
- `assets/windows_versions.txt` lists each release with the installers published under its tag. A row such as `28.5.0.8 win32 win64` means both installers exist.
- `assets/macos_prebuilt_versions.txt` lists macOS builds from erlef/otp_builds.

The generator reads all release pages before replacing the corresponding Windows or macOS list. A failed page stops the workflow before it can publish a partial list.

The generator also adds GitHub's SHA-256 digests for versioned Windows installers and macOS archives to `lib/otp_checksums.json`. A changed digest stops the update for review. `PreInstall` reads this file from the installed plugin, so new pins reach users when they update the plugin. The live lists cannot override a pin.

Linux prebuilt searches read Bob's `builds.txt` for the selected architecture and Ubuntu release directly. The generator keeps `assets/prebuilt_versions.txt` for older plugins that read the ubuntu-20.04 list.

## Website

Render the video and artwork before the first preview. See the [site guide](../website/README.md) for the Node.js, FFmpeg and font requirements. For translation-only edits, rerun the Python build.

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

The Chinese pages are at `http://127.0.0.1:8080/` and the English pages at `http://127.0.0.1:8080/en/`. The build reads the plugin version and the minimum vfox version from `metadata.lua`. The GitHub Pages workflow builds pull requests, deploys `main`, and refreshes the site after a successful release. The preview server supports byte ranges for seeking. See [website/README.md](../website/README.md) for caption edits and video regeneration.

## Releasing

Maintainers publish a release from the Actions tab:

1. Open **Actions → Plugin → Run workflow** on the default branch.
2. Enter a stable plugin version without the `v` prefix, in the form `X.Y.Z`.

The shared workflow updates `metadata.lua`, creates the version commit and the tag, and publishes the ZIP and the manifest in this repository. No local tag or extra release token is needed.

- Pull requests run checks only. The title of a pull request does not trigger a release.
- Pushing a `v*` tag also publishes, as long as `PLUGIN.version` in `metadata.lua` already matches the tag.
- If publication fails, re-run the failed job of the original run to resume it.
- The workflow follows the shared `@v1` release tool of [version-fox/plugin-manifest-action](https://github.com/version-fox/plugin-manifest-action). Updating that tool does not release this plugin. The package contract and the first-rollout requirements are documented in the same repository.

## Other workflows

| Workflow | File | Purpose |
| --- | --- | --- |
| E2E | `e2e.yml` | End-to-end suites for Linux, Windows and Windows arm64, see [e2e.md](e2e.md) |
| E2E (macOS and mise) | `e2e_test_darwin.yaml`, `e2e_test_darwin_prebuilt.yaml`, `e2e_test_darwin_mise.yaml`, `e2e_test_linux_mise.yaml` | macOS and mise suites, see [e2e.md](e2e.md) |
| Test Plugin | `test.yml` | Offline Lua hook tests, Python version generator tests and Go unit tests. See [Checks](#checks). |
| Lint | `lint.yml` | stylua, LuaLS, gofmt, go vet, ruff and actionlint, see [Checks](#checks) |
| License | `license.yml` | License headers, see [Adding files](#adding-files) |
| Plugin | `publish.yaml` | Releases, see above |
| GitHub Pages | `pages.yaml` | The documentation site |
| update_otp_versions | `update_otp_versions.yaml` | The weekly update of the version lists |
