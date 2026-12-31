# mise

[中文](zh-CN/mise.md) | [English](mise.md)

[mise](https://mise.jdx.dev/) can install tools through vfox plugins, using its `vfox` backend. This plugin works with that backend, so mise can install and select Erlang/OTP for you.

## Install and select a version

To fetch the plugin from GitHub and select a global version:

```shell
mise use -g vfox:version-fox/vfox-erlang@26.2.3
```

Run commands with the selected version:

```shell
mise exec -- erl -version
mise exec -- erl -noshell -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().'
```

To compile and run the sample module from this repository, copy `assets/hello.erl` into your working directory and run:

```shell
mise exec -- erlc hello.erl
mise exec -- erl -noshell -s hello hello_world -s init stop
```

## Run this checkout in mise

From the repository root, link the local plugin under a different name. `erlang` already names mise's built-in backend. These commands test your working tree without changing the global selection:

```shell
mise plugins link erlang-checkout "$PWD"
mise install erlang-checkout@26.2.3
mise exec erlang-checkout@26.2.3 -- erl -version
```

## Use a native mise installation in vfox

With the Erlang plugin added to vfox, install through mise's **built-in** `erlang` backend, then let vfox [detect the installation](link.md). Omit `-y` to review the list first: it accepts **all** detected installations.

```shell
mise install erlang@28.1
mise where erlang@28.1
vfox link --detect erlang -y
vfox info --json erlang@28.1
```

Check that `origin` is `linked` and `target` is the physical directory reported by `mise where`, not `28` or `latest`. If you [customize mise's installation directory](link.md#where-it-looks), keep the same environment variables when running vfox.

## Build options

The plugin reads the build variables when it installs a version, so set them in the shell that runs `mise install` or `mise use`:

```shell
export MAKEFLAGS=-j4
mise use -g vfox:version-fox/vfox-erlang@26.2.3
```

The variables are described in [source-build.md](source-build.md).

## Notes

- [CI](e2e.md) tests both directions with mise 2026.12.22 and vfox 1.1.1. The checkout builds from source on Linux and macOS and runs the official installer on Windows.
- For how mise runs vfox plugins, see the [mise documentation for the vfox backend](https://mise.jdx.dev/dev-tools/backends/vfox.html).
