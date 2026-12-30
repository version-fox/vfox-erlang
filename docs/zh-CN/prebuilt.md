# 预编译

[中文](prebuilt.md) | [English](../prebuilt.md)

预编译版本不需要编译。设置 `USE_PREBUILT_OTP` 即可选择预编译包：

| 平台 | `USE_PREBUILT_OTP` | 包的来源 |
| --- | --- | --- |
| Linux | Ubuntu 版本号，例如 `ubuntu-22.04` | [builds.hex.pm](https://builds.hex.pm)（Bob） |
| macOS | `true` | [erlef/otp_builds](https://github.com/erlef/otp_builds) |
| Windows | 忽略 | 官方安装器，见 [Windows](windows.md) |

## 安装之前

使用预编译版本需要 vfox 1.1.1 或更高版本。用 `vfox --version` 查看版本，用 `vfox upgrade` 升级。

vfox 会缓存搜索结果。1.1.1 按 `USE_PREBUILT_OTP` 的值分别保存列表。更早的版本所有值共用一份列表，因此缓存有效时，`vfox search` 可能在你查预编译名字时显示正式版本列表，也不会检查这个值。

## Linux（Bob）

```shell
USE_PREBUILT_OTP=ubuntu-22.04 vfox search erlang
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@26.2.3
```

`USE_PREBUILT_OTP` 只能取以下值之一：

- `ubuntu-14.04`
- `ubuntu-16.04`
- `ubuntu-18.04`
- `ubuntu-20.04`
- `ubuntu-22.04`
- `ubuntu-24.04`
- `ubuntu-26.04`

选择与你的 Ubuntu 版本一致的值。只接受 Ubuntu 的取值；其他发行版请不要设置 `USE_PREBUILT_OTP`，直接源码构建。`vfox search` 会读取 Bob 为所选发行版和本机架构发布的 `builds.txt` 索引，列出安装时可以下载的构建。

下载地址的格式如下：

```
https://builds.hex.pm/builds/otp/<arch>/<USE_PREBUILT_OTP>/<name>.tar.gz
```

- `<arch>` 是 vfox 报告的架构，x86-64 上为 `amd64`。
- 正式版本会自动加上 `OTP-` 前缀：`26.2.3` 下载的是 `OTP-26.2.3.tar.gz`。已经带前缀的名字，例如 `OTP-26.2.3`，下载的是同一个文件。两种名字安装的都是 `26.2.3`。
- 分支名按原样使用，例如 `maint-27` 和 `master`。

压缩包解压之前会先核对校验和。Bob 的 `builds.txt` 为大多数构建发布了 SHA-256，插件把它交给 vfox。vfox 会打印 `Verifying checksum <sha256>...`；压缩包与之不符时，安装以校验错误停止。

- `builds.txt` 中该构建那一行没有 SHA-256 时，安装不做这项校验，vfox 会打印 `WARNING: Checksum is not provided, skip verify...`。
- 如果安装开始时读不到 `builds.txt`，插件会打印一条说明，然后不做校验继续安装。
- 分支构建（如 `maint-27`、`master`）会以同一个名字反复重新构建，因此它在 `builds.txt` 中的那一行会随每次重建而变化。刚重新构建后校验失败，可能是索引和压缩包还没有对齐，等几分钟再安装即可。

解压后，插件会在 SDK 安装目录中执行 `./Install -cross -sasl <sdk>`。OTP 24 及更早版本需要这个完整路径才能启动 `erl`。如果旧安装尝试从 `/erts-…/bin/erlexec` 启动，且 `bin/erl` 中写着 `ROOTDIR=""`，请更新插件，再用原来的 `USE_PREBUILT_OTP` 设置重新安装该版本。

分支版本：

```shell
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@maint-27
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@master
```

## macOS（erlef/otp_builds）

```shell
USE_PREBUILT_OTP=true vfox search erlang
USE_PREBUILT_OTP=true vfox install erlang@26.2.3
```

- 在 macOS 上只需要设置这个变量，文档中统一使用 `true`。
- 支持的架构为 `amd64`（Intel）、`x86_64`、`arm64`（Apple 芯片）和 `aarch64`。其他架构会在安装时报不支持该架构的错误。`uname -m` 可以查看你的 Mac 是哪种架构。
- macOS 使用独立的版本列表，所以 `vfox search` 显示的名字与 Linux 不同。分支名以 `-latest` 结尾，见 [版本](versions.md)。
- 解压发布包前，vfox 会核对插件内置的 GitHub SHA-256，校验不符时停止安装。对于分支构建和插件未收录校验值的版本（如 `26.2.3`），vfox 会警告并跳过此项校验。
- 压缩包解压后，文件会被移入 `<sdk>/release`，与源码构建的位置相同。

检查安装结果：

```shell
eval "$(vfox activate bash)"
vfox use -g erlang@26.2.3
erl -version
```

## 出错时

下载失败、找不到版本名和取值不合法等问题，见 [问题排查](troubleshooting.md)。
