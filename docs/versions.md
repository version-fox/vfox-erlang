# Versions

[中文](zh-CN/versions.md) | [English](versions.md)

This page covers version names, searching, installing, switching between versions and branch versions. For how each platform installs, see [source-build.md](source-build.md), [prebuilt.md](prebuilt.md) and [windows.md](windows.md).

## Version names

A version name is the Erlang/OTP version without the `OTP-` prefix. When it downloads, the plugin adds the prefix to the GitHub tag: `erlang@26.2.3` is the tag `OTP-26.2.3`.

| Kind | Example | Where it installs |
| --- | --- | --- |
| Release | `26.2.3` | Linux and macOS (source or prebuilt), Windows |
| Windows release | `25.3.2.12` | Windows, the four-part numbers of the Windows installers |
| Branch or maintenance | `master`, `maint-27` | Linux and macOS (source or prebuilt), not Windows |

- On Linux, the prebuilt list shows releases without the prefix, as `26.2.3`, like the other lists. Both spellings download the same build and are installed as `26.2.3`. An install that an older plugin recorded under the `OTP-` name is covered in [troubleshooting.md](troubleshooting.md).
- Prebuilt branch names on macOS end in `-latest`: `master-latest`, `maint-latest` and `maint-27-latest`.
- On Windows, a release installs from the installer that is published under its `OTP-<version>` tag on the [Erlang/OTP releases](https://github.com/erlang/otp/releases) page.

## Search

```shell
vfox search erlang
```

The list depends on the mode:

- On Windows, search shows only releases with a [Windows installer](windows.md) for the current architecture. `USE_PREBUILT_OTP` has no effect.
- On Linux and macOS, the default list comes from `assets/versions.txt` through jsDelivr.
- With `USE_PREBUILT_OTP` set, Linux uses the list for the selected Ubuntu release and macOS uses its prebuilt list. See [prebuilt.md](prebuilt.md).

`vfox install erlang@latest` installs the first name in the list. Both the default and prebuilt lists put final releases first (newest by version number), followed by release candidates and then any branch names.

vfox caches search results for 12 hours by default. If the list looks outdated, see [troubleshooting.md](troubleshooting.md).

## Install

```shell
vfox install erlang@26.2.3
vfox install erlang@25.3.2.12     # Windows
vfox install erlang@master        # branch, source build on Linux or macOS
```

Branch names can also be installed as prebuilt builds, with `USE_PREBUILT_OTP` set (see the branch section below).

How the install happens depends on the platform and on `USE_PREBUILT_OTP`. See [source-build.md](source-build.md), [prebuilt.md](prebuilt.md) and [windows.md](windows.md).

A name that is not in the version list is refused before the download. The list is the one from `vfox search erlang`, or, with `USE_PREBUILT_OTP` set on Linux or macOS, the one from `USE_PREBUILT_OTP=<value> vfox search erlang`. The message names the command for the list that applies. Partial names such as `28` are refused. The check skips branch names: `master`, `maint` and `maint-<number>`, and, with `USE_PREBUILT_OTP` set on macOS, `master-latest`, `maint-latest` and `maint-<number>-latest`. The release list has no branches, but the prebuilt lists can show some of them, such as `master` on Linux or `maint-27-latest` on macOS. The check never refuses a branch name, even when the list does not show it. Any other name that ends in `-latest`, such as `foo-latest` or `master-latest` on Linux, must be listed. For the release and macOS lists, which are generated weekly, a release that came out after the last refresh is refused until the list includes it. See [troubleshooting.md](troubleshooting.md).

## Switch versions

```shell
eval "$(vfox activate bash)"
vfox use erlang@26.2.3          # the current shell session
vfox use -g erlang@26.2.3       # global, for new shells
vfox use -p erlang@26.2.3       # the current project
```

| Scope | Flag | Effect |
| --- | --- | --- |
| Session | `-s` (default) | The current shell only |
| Global | `-g` | Every shell, unless a narrower scope overrides it |
| Project | `-p` | The current project directory |

A project scope writes the version to `.vfox.toml`, under `[tools]`, as `erlang = "26.2.3"`. vfox also creates a `.vfox/` directory there, and adds `.vfox/` to `.gitignore` if that file exists.

Check what is active:

```shell
vfox current erlang
erl -version
```

## Installed versions

```shell
vfox list erlang
vfox uninstall erlang@26.2.3
```

A linked version, see [link.md](link.md), is removed from the list by `vfox uninstall`, but the Erlang/OTP that it points to stays on the machine.

## Headers and libraries

With vfox 1.1.1 or later, use the same installed version for both commands. Omit `@27.3.4` to query the active version.

```shell
vfox include-path erlang@27.3.4
vfox lib-path erlang@27.3.4
```

The commands print the `usr/include` directory for `erl_nif.h` and `ei.h`, and the `usr/lib` directory for `libei.a` (`ei.lib` on Windows). They work with source builds, prebuilt packages, Windows installers and [linked versions](link.md). If the installation lacks a requested directory, the command fails. Some system packages ship development files separately.

When multiple layouts share a prefix, both commands use the installation that supplies `erl`. They never fill in a missing directory from another OTP installation.

## Branch and maintenance versions

A branch name such as `master` or `maint-27` installs what the branch contains at install time, so two installs with the same name can get different builds.

- A source build (Linux and macOS, the default) downloads the branch from the Erlang/OTP repository. The accepted names are `master`, `maint` and `maint-<number>`, such as `maint-27`.
- A prebuilt build downloads the package from the prebuilt server. On Linux a release gets the `OTP-` prefix, which the plugin adds, and a branch name is used as typed. On macOS the name ends in `-latest`.

```shell
# Source build on Linux or macOS
vfox install erlang@master
vfox install erlang@maint-27

# Prebuilt on Linux
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@maint-27

# Prebuilt on macOS
USE_PREBUILT_OTP=true vfox install erlang@maint-27-latest
```

Branches are not available on Windows. For the vfox version that prebuilt searches need, see [prebuilt.md](prebuilt.md).
