# 源码构建

[中文](source-build.md) | [English](../source-build.md)

在 Linux 和 macOS 上，除非设置了 `USE_PREBUILT_OTP`（见 [预编译](prebuilt.md)），`vfox install` 都会从源码构建 Erlang/OTP。本页列出构建依赖，以及会改变构建过程的环境变量。

## 安装时做了什么

1. 从 GitHub 下载源码。OTP 24 及更早版本优先使用对应发布页的 `otp_src_<版本号>.tar.gz`。如果未找到该包，或使用更新版本，则下载 `OTP-<版本号>` 标签源码。`master`、`maint` 和 `maint-<数字>` 取对应分支。源码中缺少 `configure` 时，插件先运行 `./otp_build autoconf` 生成脚本。
2. 执行 `./configure --prefix=<sdk>/release`，并附加 `OTP_CONFIGURE_ARGS` 中的参数。
3. 执行 `make` 和 `make install`。
4. 使用 `DOC_TARGETS` 执行 `make docs` 和 `make install-docs`，默认值为 `chunks`。

解压 `otp_src_<版本号>.tar.gz` 前，vfox 会用同一发布页的 `SHA256.txt` 校验源码包。如果该文件不存在（HTTP 404），vfox 会告警并继续安装。其他请求错误、源码包的校验值缺失、无效或重复，以及校验不通过，都会中止安装。这个校验值不适用于标签或分支源码包。

`<sdk>` 是 vfox 为该版本管理的目录。若已配置 `storage.sdkPath`，则为 `<storage.sdkPath>/erlang/v-<版本号>/erlang-<版本号>`；否则为 `<VFOX_HOME>/cache/erlang/v-<版本号>/erlang-<版本号>`。`VFOX_HOME` 是 vfox 的主目录。未设置时，若存在 `~/.version-fox` 目录则使用它，否则使用 `~/.vfox`。见 [vfox 配置文档](https://vfox.dev/zh-hans/guides/configuration.html)。构建产物位于 `<sdk>/release`，插件会把 `<sdk>/release/bin` 加入 `PATH`。

安装路径（即 `<sdk>`）不能包含空格、制表符、换行符、单引号（`'`）、双引号（`"`）、美元符号（`$`）或反引号。OTP 的 `configure` 无法处理这些字符：单引号会破坏它的引号，其他字符会被展开，空格、制表符和换行符则会让 `configure` 中一条未加引号的 `cd` 把路径切开。如果能确定实际使用的 SDK 存储路径，插件会在下载之前拒绝安装；否则在运行 `configure` 前检查实际安装路径。若已配置 `storage.sdkPath`，请将其设为不含这些字符的路径；否则修改 `VFOX_HOME`。见 [问题排查](troubleshooting.md)。

## 依赖

Ubuntu 22.04：

```shell
sudo apt-get -y install build-essential autoconf m4 libncurses5-dev libwxgtk3.0-gtk3-dev libwxgtk-webview3.0-gtk3-dev libgl1-mesa-dev libglu1-mesa-dev libpng-dev libssh-dev unixodbc-dev xsltproc fop libxml2-utils libncurses-dev openjdk-11-jdk
```

Ubuntu 24.04 的列表与 22.04 基本相同，有两处不同：`libwxgtk3.2-dev libwxgtk-webview3.2-dev` 替换 wxWidgets 3.0 软件包，并且去掉 `libncurses5-dev`，因为 Ubuntu 24.04 上没有它的安装候选。

```shell
sudo apt-get -y install build-essential autoconf m4 libwxgtk3.2-dev libwxgtk-webview3.2-dev libgl1-mesa-dev libglu1-mesa-dev libpng-dev libssh-dev unixodbc-dev xsltproc fop libxml2-utils libncurses-dev openjdk-11-jdk
```

macOS，使用 Homebrew：

```shell
brew install autoconf libxslt fop wxwidgets openssl
```

这些软件包提供的工具和库：

- `autoconf`（及 `m4`）用于生成 configure 脚本。
- ncurses 以及其他 `-dev` 包提供编译时需要的头文件和库。OpenSSL 的头文件来自 `libssl-dev`，`libssh-dev` 依赖它。如果 `configure` 报告找不到 OpenSSL，安装 `libssl-dev`。
- `xsltproc` 供文档步骤使用；`fop` 和 OpenJDK 用于生成 PDF 文档。

## 环境变量

| 变量 | 默认值 | 作用 |
| --- | --- | --- |
| `MAKEFLAGS` | 未设置 | 传给 `make`，例如 `-j8` 表示并行执行 |
| `OTP_CONFIGURE_ARGS` | 空 | 传给 `./configure` 的额外参数 |
| `DOC_TARGETS` | `chunks` | `make docs` 和 `make install-docs` 使用的目标 |

在执行 `vfox install` 之前设置它们。

### MAKEFLAGS

在较快的电脑上，一次构建大约需要 5 分钟。要并行执行 `make`，把 `MAKEFLAGS` 设为 `-j` 加上任务数：

```shell
export MAKEFLAGS=-j8
```

### OTP_CONFIGURE_ARGS

用空格分隔传给 `./configure` 的选项。插件只接受普通参数，不接受 Shell 表达式。请在运行 vfox 之前用 Shell 展开变量或命令，并使用不含空格的路径。可用的选项见 [OTP 安装指南](https://github.com/erlang/otp/blob/master/HOWTO/INSTALL.md#configuring-1)。

```shell
export OTP_CONFIGURE_ARGS="--enable-jit --enable-kernel-poll"
```

在 macOS 上，如果 `configure` 找不到 OpenSSL，可以指定 Homebrew 中的版本：

```shell
export OTP_CONFIGURE_ARGS="--with-ssl=$(brew --prefix openssl@3)"
```

#### 旧版 OTP 与 OpenSSL

如果编译 OTP 23.3.4 时在 `lib/crypto` 遇到 `FIPS_mode` 未声明的错误，请检查 `openssl version` 和 configure 输出中的 OpenSSL 路径。[OpenSSL 3 移除了这个接口](https://docs.openssl.org/3.0/man7/migration_guide/)。优先选用支持系统库的新版 OTP。

如果需要在 Linux 上复现旧版构建，请准备一份独立且与该版本兼容的 OpenSSL。把示例路径替换为包含 `include` 和 `lib` 的绝对路径，运行时也要保留这个目录。通过 [OTP 的 SSL 构建选项](https://www.erlang.org/docs/23/installation_guide/install.html) 可以为这次安装指定依赖，系统库保持不变。

```shell
ssl_root=/opt/otp-build/openssl
OTP_CONFIGURE_ARGS="--with-ssl=$ssl_root --with-ssl-rpath=yes" vfox install -y erlang@23.3.4
vfox exec erlang@23.3.4 -- erl -noshell -eval '{ok, _} = application:ensure_all_started(ssl), io:format("~p~n", [crypto:info_lib()]), halt().'
```

#### 不使用 wx 的无图形界面构建

构建旧版标签源码时，如果已禁用 wx，`lib/debugger` 仍报 `behaviour wx_object undefined`，说明还有应用依赖 wx。可安装对应的 wxWidgets 开发包。无图形界面的构建可以使用 `--without-wx --without-debugger --without-observer --without-et` 同时排除这些应用。

### DOC_TARGETS

可以把多个目标放在一对引号里。例如，`export DOC_TARGETS="html chunks"` 会把这两个目标一起传给 `make docs` 和 `make install-docs`。这里只能填写目标名，插件会拒绝 `make` 选项和表达式。请先确认所选 OTP 版本支持这些文档格式并安装相应依赖。

默认值 `chunks` 会构建 EEP-48 文档块。有了它们，Erlang Shell 中的 `h(lists).` 和 `shell_docs` 才能显示文档，编辑器的语言服务器也能显示文档提示。设为其他值会改变 `make docs` 构建的内容，`h(lists).` 可能因此不可用。安装后请按下面的方法检查。

![erl 获取文档](../../assets/get_docs_in_repl.png)

## 示例

```shell
export MAKEFLAGS=-j8
export OTP_CONFIGURE_ARGS="--enable-jit"
vfox install erlang@26.2.3
```

然后检查安装结果：

```shell
eval "$(vfox activate bash)"
vfox use -g erlang@26.2.3
erl -noshell -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().'
erl -noshell -eval 'erlang:display(shell_docs:get_doc(lists)), halt().' | grep "functions for list processing"
```

如果安装了文档块，第二条命令会输出包含 `functions for list processing` 的一行。

## 修改构建参数

vfox 在安装该版本时读取这些变量。要用其他参数重新构建已安装的版本，先卸载它：

```shell
vfox uninstall erlang@26.2.3
vfox install erlang@26.2.3
```

## 构建失败时

把完整输出保存到文件，然后查看第一个错误：

```shell
vfox install erlang@26.2.3 2>&1 | tee ./otp-build.log
grep -n -i "error" ./otp-build.log | head -n 20
```

vfox 会清理失败的安装。要查 `OTP_CONFIGURE_ARGS` 可用的选项，请从日志的 `Download Erlang/OTP from` 行复制你实际下载的源码地址，替换下面的示例地址。在自己可写、路径不含空格的目录执行以下命令。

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

如果生成脚本失败，请检查 `autoconf` 和 `m4` 是否可用，并对照对应版本的 OTP 构建说明。其他常见原因见[问题排查](troubleshooting.md)。
