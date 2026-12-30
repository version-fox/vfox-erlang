# Building from source

[中文](zh-CN/source-build.md) | [English](source-build.md)

On Linux and macOS, `vfox install` builds Erlang/OTP from source unless `USE_PREBUILT_OTP` is set (see [prebuilt.md](prebuilt.md)). This page lists the build dependencies and the environment variables that change the build.

## What the install does

1. Downloads the source from GitHub. For OTP 24 and earlier, the plugin first looks for `otp_src_<version>.tar.gz` on the release page. It uses the `OTP-<version>` tag archive as a fallback and for newer releases. `master`, `maint` and `maint-<number>` use branch archives. If the archive lacks `configure`, the plugin runs `./otp_build autoconf` to generate it.
2. Runs `./configure --prefix=<sdk>/release`, with the arguments from `OTP_CONFIGURE_ARGS`.
3. Runs `make` and `make install`.
4. Runs `make docs` and `make install-docs` with `DOC_TARGETS`, which defaults to `chunks`.

Before unpacking `otp_src_<version>.tar.gz`, vfox checks it against `SHA256.txt` from the same release. If the file is absent (HTTP 404), vfox warns and continues. Any other lookup failure, a missing, invalid or duplicate entry for the archive, or a checksum mismatch stops the install. The release checksum does not apply to tag or branch archives.

`<sdk>` is the directory that vfox manages for the version. With `storage.sdkPath` configured, it is `<storage.sdkPath>/erlang/v-<version>/erlang-<version>`; otherwise it is `<VFOX_HOME>/cache/erlang/v-<version>/erlang-<version>`. `VFOX_HOME` is the vfox home directory. When it is unset, the home is `~/.version-fox` if that directory exists, and `~/.vfox` otherwise. See the [vfox configuration guide](https://vfox.dev/guides/configuration.html). The build output goes to `<sdk>/release`, and the plugin adds `<sdk>/release/bin` to `PATH`.

The install path, which is `<sdk>`, must not contain a space, a tab, a newline, an apostrophe (`'`), a double quote (`"`), a dollar sign (`$`) or a backtick. OTP's `configure` cannot take these characters: an apostrophe breaks its quoting, the others are expanded, and a space, a tab or a newline splits the path in a `cd` that `configure` runs without quotes. The plugin refuses the install before the download if the effective storage path can be determined. Otherwise it checks the actual path before running `configure`. Set `storage.sdkPath` to a path without these characters if configured; otherwise set `VFOX_HOME`. See [troubleshooting.md](troubleshooting.md).

## Dependencies

Ubuntu 22.04:

```shell
sudo apt-get -y install build-essential autoconf m4 libncurses5-dev libwxgtk3.0-gtk3-dev libwxgtk-webview3.0-gtk3-dev libgl1-mesa-dev libglu1-mesa-dev libpng-dev libssh-dev unixodbc-dev xsltproc fop libxml2-utils libncurses-dev openjdk-11-jdk
```

Ubuntu 24.04 uses the same list with two changes: `libwxgtk3.2-dev libwxgtk-webview3.2-dev` replace the 3.0 wxWidgets packages, and `libncurses5-dev` is left out, because Ubuntu 24.04 has no installation candidate for it:

```shell
sudo apt-get -y install build-essential autoconf m4 libwxgtk3.2-dev libwxgtk-webview3.2-dev libgl1-mesa-dev libglu1-mesa-dev libpng-dev libssh-dev unixodbc-dev xsltproc fop libxml2-utils libncurses-dev openjdk-11-jdk
```

macOS, with Homebrew:

```shell
brew install autoconf libxslt fop wxwidgets openssl
```

The utilities and libraries these packages provide:

- `autoconf` (with `m4`) generates the configure script.
- ncurses and the other `-dev` packages provide the headers and libraries that the build compiles against. The OpenSSL headers come from `libssl-dev`, which `libssh-dev` depends on. If `configure` reports that OpenSSL is missing, install `libssl-dev`.
- `xsltproc` is needed by the documentation step; `fop` and OpenJDK are needed for PDF documentation.

## Environment variables

| Variable | Default | Effect |
| --- | --- | --- |
| `MAKEFLAGS` | unset | Passed to `make`, for example `-j8` for parallel jobs |
| `OTP_CONFIGURE_ARGS` | empty | Extra arguments for `./configure` |
| `DOC_TARGETS` | `chunks` | Target for `make docs` and `make install-docs` |

Set them before `vfox install`.

### MAKEFLAGS

A build takes about five minutes on a fast computer. To run `make` in parallel, set `MAKEFLAGS` to `-j` and a number of jobs:

```shell
export MAKEFLAGS=-j8
```

### OTP_CONFIGURE_ARGS

Separate `./configure` options with spaces. The plugin accepts plain arguments, not shell expressions. Expand variables and commands in your shell before running vfox, and use paths without spaces. For the available options, see the [OTP installation guide](https://github.com/erlang/otp/blob/master/HOWTO/INSTALL.md#configuring-1).

```shell
export OTP_CONFIGURE_ARGS="--enable-jit --enable-kernel-poll"
```

On macOS, if `configure` cannot find OpenSSL, point it at the Homebrew copy:

```shell
export OTP_CONFIGURE_ARGS="--with-ssl=$(brew --prefix openssl@3)"
```

#### Older OTP releases and OpenSSL

If OTP 23.3.4 stops in `lib/crypto` with an undeclared `FIPS_mode`, check `openssl version` and the OpenSSL path in the configure output. [OpenSSL 3 removed that API](https://docs.openssl.org/3.0/man7/migration_guide/). Prefer a current OTP release that supports your system libraries.

To reproduce an older build on Linux, use a separate, compatible OpenSSL installation. Replace the example path with its absolute prefix containing `include` and `lib`. Keep that directory available at runtime. [OTP's SSL options](https://www.erlang.org/docs/23/installation_guide/install.html) let you select it for this build without replacing the system libraries.

```shell
ssl_root=/opt/otp-build/openssl
OTP_CONFIGURE_ARGS="--with-ssl=$ssl_root --with-ssl-rpath=yes" vfox install -y erlang@23.3.4
vfox exec erlang@23.3.4 -- erl -noshell -eval '{ok, _} = application:ensure_all_started(ssl), io:format("~p~n", [crypto:info_lib()]), halt().'
```

#### Headless builds without wx

When building an older tag without wx, a `behaviour wx_object undefined` error in `lib/debugger` means a remaining application needs wx. Either install the matching wxWidgets development files or, for a headless build, exclude the dependent applications together with wx using `--without-wx --without-debugger --without-observer --without-et`.

### DOC_TARGETS

To build more than one format, use a space-separated list such as `export DOC_TARGETS="html chunks"`. Both `make docs` and `make install-docs` receive the whole list. Use target names only. The plugin rejects `make` options and expressions. Check which formats and tools your OTP release supports.

The default `chunks` builds EEP-48 documentation chunks. They let `h(lists).` and `shell_docs` show documentation in the Erlang shell, and let editor language servers show documentation hints. Setting another value changes what `make docs` builds, and `h(lists).` may stop working. Check it after an install, as described below.

![erl get docs](../assets/get_docs_in_repl.png)

## Example

```shell
export MAKEFLAGS=-j8
export OTP_CONFIGURE_ARGS="--enable-jit"
vfox install erlang@26.2.3
```

Then check the install:

```shell
eval "$(vfox activate bash)"
vfox use -g erlang@26.2.3
erl -noshell -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().'
erl -noshell -eval 'erlang:display(shell_docs:get_doc(lists)), halt().' | grep "functions for list processing"
```

The second command prints a line containing `functions for list processing` when the documentation chunks are installed.

## Changing the build

The variables are read when vfox installs the version. To rebuild an installed version with other settings, uninstall it first:

```shell
vfox uninstall erlang@26.2.3
vfox install erlang@26.2.3
```

## When the build fails

Save the whole output to a file, then read the first error:

```shell
vfox install erlang@26.2.3 2>&1 | tee ./otp-build.log
grep -n -i "error" ./otp-build.log | head -n 20
```

vfox removes a failed installation. To check the options for `OTP_CONFIGURE_ARGS`, copy the source URL from the `Download Erlang/OTP from` line in the log. Replace the example URL below and run these commands in a writable directory without spaces in its path.

```shell
(
  set -e
  url=https://github.com/erlang/otp/archive/refs/tags/OTP-26.2.3.tar.gz
  src=$(mktemp -d ./otp-source.XXXXXX)
  cd "$src"
  curl -fL "$url" -o source.tar.gz
  tar -xzf source.tar.gz --strip-components=1
  test -f ./configure || ./otp_build autoconf
  ./configure --help
)
```

If script generation fails, check `autoconf` and `m4` against the build instructions for that OTP version. See [troubleshooting.md](troubleshooting.md) for other common failures.
