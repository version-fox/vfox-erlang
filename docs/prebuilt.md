# Prebuilt releases

[中文](zh-CN/prebuilt.md) | [English](prebuilt.md)

Prebuilt releases skip compilation. Setting `USE_PREBUILT_OTP` selects the prebuilt package:

| Platform | `USE_PREBUILT_OTP` | Package source |
| --- | --- | --- |
| Linux | An Ubuntu release, such as `ubuntu-22.04` | [builds.hex.pm](https://builds.hex.pm) (Bob) |
| macOS | `true` | [erlef/otp_builds](https://github.com/erlef/otp_builds) |
| Windows | Ignored | The official installer, see [windows.md](windows.md) |

## Before you install

Use vfox 1.1.1 or later for prebuilt releases. Check your version with `vfox --version`, and upgrade with `vfox upgrade`.

vfox caches search results. Version 1.1.1 keeps a separate list for each value of `USE_PREBUILT_OTP`. Older versions keep one list for all values, so while the cache is warm, `vfox search` can show the release list when you ask for the prebuilt names, and it does not check the value.

## Linux (Bob)

```shell
USE_PREBUILT_OTP=ubuntu-22.04 vfox search erlang
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@26.2.3
```

`USE_PREBUILT_OTP` must be one of these values:

- `ubuntu-14.04`
- `ubuntu-16.04`
- `ubuntu-18.04`
- `ubuntu-20.04`
- `ubuntu-22.04`
- `ubuntu-24.04`
- `ubuntu-26.04`

Choose the value that matches your Ubuntu release. Only Ubuntu values are accepted; on other distributions, leave `USE_PREBUILT_OTP` unset to build from source. `vfox search` reads the `builds.txt` index that Bob publishes for the chosen release and for your architecture, so it lists the builds that the install can download.

The download URL has this form:

```
https://builds.hex.pm/builds/otp/<arch>/<USE_PREBUILT_OTP>/<name>.tar.gz
```

- `<arch>` is the architecture that vfox reports. On x86-64 it is `amd64`.
- A release version gets the `OTP-` prefix added. `26.2.3` downloads `OTP-26.2.3.tar.gz`. A name that already has the prefix, such as `OTP-26.2.3`, downloads the same file. Either name installs the release as `26.2.3`.
- A branch name is used as typed, for example `maint-27` or `master`.

The archive is checked before it is unpacked. Bob's `builds.txt` publishes the SHA-256 of most builds, and the plugin passes it to vfox. vfox prints `Verifying checksum <sha256>...`, and an archive that does not match stops the install with a checksum error.

- A build whose line in `builds.txt` has no SHA-256 is installed without this check. vfox prints `WARNING: Checksum is not provided, skip verify...` for it.
- If `builds.txt` cannot be read when the install starts, the plugin prints a note and installs without the check.
- A branch build, such as `master` or `maint-27`, is rebuilt under the same name, so its line in `builds.txt` changes with each rebuild. If the check fails right after a rebuild, the index and the archive may not match yet. Wait a few minutes, then install again.

After unpacking the archive, the plugin runs `./Install -cross -sasl <sdk>` inside the SDK directory. OTP 24 and earlier need this final path to start `erl`. If an older installation tries to start `/erts-…/bin/erlexec` and its `bin/erl` contains `ROOTDIR=""`, update the plugin and reinstall that version with the same `USE_PREBUILT_OTP` setting.

Branch versions:

```shell
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@maint-27
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@master
```

## macOS (erlef/otp_builds)

```shell
USE_PREBUILT_OTP=true vfox search erlang
USE_PREBUILT_OTP=true vfox install erlang@26.2.3
```

- On macOS the variable only needs to be set. The documented value is `true`.
- Supported architectures are `amd64` (Intel), `x86_64`, `arm64` (Apple silicon) and `aarch64`. Any other architecture stops the install with an unsupported architecture error. `uname -m` shows the architecture of your Mac.
- macOS has its own version list, so `vfox search` shows different names from the Linux list. Branch names end in `-latest`, see [versions.md](versions.md).
- Before unpacking a release, vfox checks the GitHub SHA-256 bundled for that archive. A mismatch stops the install. Branch builds and releases without a bundled digest, including `26.2.3`, install with a warning and no checksum check.
- After the archive is unpacked, its files are moved into `<sdk>/release`, the same place a source build uses.

Check the install:

```shell
eval "$(vfox activate bash)"
vfox use -g erlang@26.2.3
erl -version
```

## When it fails

Download errors, names that are not found and unsupported values are covered in [troubleshooting.md](troubleshooting.md).
