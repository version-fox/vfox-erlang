# Windows

[中文](zh-CN/windows.md) | [English](windows.md)

On Windows the plugin does not compile Erlang/OTP. It downloads the official installer from the [Erlang/OTP releases](https://github.com/erlang/otp/releases) page and runs it silently into the directory vfox manages for the version.

## What the install does

- On an x86-64 (`amd64`) machine, `erlang@25.3.2.12` downloads `https://github.com/erlang/otp/releases/download/OTP-25.3.2.12/otp_win64_25.3.2.12.exe`.
- On Windows arm64, the 32-bit installer, `otp_win32_<version>.exe`, is used when the release publishes it. The plugin asks for that file with a HEAD request before the download. Erlang/OTP 29.x publishes only the 64-bit installer, so on arm64 those versions stop before the download with a message that Erlang/OTP has no build for Windows arm64. CI checks this path on a `windows-11-arm` runner with Erlang/OTP 28.5.0.8: the 32-bit installer installs, `erl.exe` runs as a 32-bit build, `hello.erl` compiles and runs, and the documentation chunks are present. Other releases that publish the 32-bit installer have not been tested on arm64.
- On other architectures (neither `amd64` nor `arm64`) the 32-bit installer, `otp_win32_<version>.exe`, is used.
- Before running the installer, vfox checks it against the GitHub SHA-256 bundled with the plugin. A mismatch stops the install. For releases without a bundled digest, including `25.3.2.12`, vfox warns and skips this check.
- The installer runs with `/S` (silent) and `/D=<sdk>\release`, so Erlang/OTP is installed in `<sdk>\release`.
- The plugin adds `<sdk>\release\bin` to `PATH`.

The SDK path can include spaces and parentheses, as in `C:\tools (x86)`. The installer requires an unquoted `/D=` path, so the plugin refuses control characters and `" % ! ^ & | < >` before starting it. If you see the `cmd.exe metacharacter` error, choose a directory such as `C:\vfox-sdks` for `storage.sdkPath`.

## Install and activate in PowerShell

```pwsh
vfox install erlang@25.3.2.12
Invoke-Expression "$(vfox activate pwsh)"
vfox use -g erlang@25.3.2.12

# Check the installation
& erl.exe -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().' -noshell
```

`Invoke-Expression "$(vfox activate pwsh)"` has to run in each PowerShell session. To run it in every session, add it to your profile:

```pwsh
if (-not (Test-Path -Path $PROFILE)) { New-Item -Type File -Path $PROFILE -Force }; Add-Content -Path $PROFILE -Value 'Invoke-Expression "$(vfox activate pwsh)"'
```

To check the documentation chunks as well:

```pwsh
& erl.exe -eval 'erlang:display(shell_docs:get_doc(lists)), halt().' -noshell
```

## Versions

Run `vfox search erlang` to find releases with an installer for your machine. On `amd64` the list includes releases with `otp_win64_<version>.exe` under the matching `OTP-<version>` tag. On other architectures, including `arm64`, it requires `otp_win32_<version>.exe`. The installer list is refreshed weekly.

For example, `29.1.2` appears on `amd64` only. On `arm64`, asking for that version directly still checks for the 32-bit installer and reports when it is missing.

Branch names such as `master` and `maint-27` are not available on Windows.

## Existing installations

If Erlang/OTP was installed with the official installer outside vfox, `vfox link --detect erlang` can use that installation instead of a second copy. See [link.md](link.md).

## Uninstalling

For an installation managed by vfox, `vfox uninstall erlang@25.3.2.12` uses Windows PowerShell to check the registry and Start menu shortcuts. If this copy owns the installer entries, vfox runs its `release\Uninstall.exe` silently and waits for it to finish. If another copy shares the entries, the plugin removes only the registry entries, file associations and shortcuts it can match to this installation. It never runs a command from the registry.

OTP 24 and earlier include the release and emulator version in the Installed apps key, for example `Erlang OTP 24 (12.3.2.6)`. For both the old and new key names, the uninstall command must point to this exact copy's `Uninstall.exe`.

The official uninstaller can delete an entire file association. If an editor or another OTP installation has modified `.erl`, `.hrl` or `.beam` associations, the plugin skips that uninstaller. For a shared file type it removes only icon and compiler paths that point to this copy, preserving other programs and their commands.

For a version added with `vfox link` or `mise link`, uninstall removes only the link. The plugin does not run the external installation's uninstaller or change its registrations.

For a managed installation, a missing `Uninstall.exe` means there is no installer to run. If the file is unreadable, or the SDK, its parent, `release` or the uninstaller is a symbolic link or junction, normal removal stops before changing the registry or deleting the SDK.

The bundled cleanup script uses `RemoteSigned` for that PowerShell process only. It does not change system settings or override Group Policy. The script also handles older installations whose paths contain `!` or `%`.

If cleanup fails, close running Erlang programs and terminals using the directory, then retry with the permissions used to install. If the uninstaller already removed `erts-*`, the retry checks for matching leftovers without running the uninstaller again.

### Skip cleanup for one installation

If Windows still blocks cleanup, you can ask to remove the SDK directory **including its uninstaller** without running the cleanup script. Windows may keep broken uninstall entries, shortcuts and file associations. Do not delete shared registry keys by hand.

**Native vfox option.** If `vfox uninstall --help` lists `--skip-installer-cleanup` ([vfox 1.1.2+](https://github.com/version-fox/vfox/pull/1362)), use one exact installed name from `vfox list erlang`:

```pwsh
vfox uninstall --skip-installer-cleanup erlang@25.3.2.12
```

vfox warns you about the target directory and removes it **without a confirmation prompt**. An exact copy name such as `erlang@workcopy` from `install --as workcopy` works. Version aliases, prefixes, `latest` and linked versions do not. On these builds the plugin ignores `VFOX_ASK_SKIP_WINDOWS_CLEANUP`. Without the flag, cleanup runs normally and a failure still stops removal.

**Older vfox and mise.** The console prompt requires vfox-erlang 1.2.12 or later. Earlier plugins can ignore the variable and uninstall normally. Use the exact `name@version` in both places. With `vfox add --alias otp`, use `otp@25.3.2.12`, or `otp@workcopy` for a copy installed with `--as workcopy`. Under mise the variable uses `erlang@<version>` even if the tool has a different name.

Run one target at a time in a child process so the request expires with the command:

```bat
cmd.exe /d /c "set VFOX_ASK_SKIP_WINDOWS_CLEANUP=erlang@25.3.2.12&&vfox uninstall erlang@25.3.2.12"
```

Check the target and directory shown in the console. Press uppercase `S` within 20 seconds to skip cleanup, or `N` to cancel. A timeout, a mismatched name, CI or no console cancels the uninstall. Piping `S` cannot confirm it. If vfox cannot remove the directory, it still reports the error. A retry needs fresh confirmation.

## When it fails

If the installer step fails, see [troubleshooting.md](troubleshooting.md).
