# 问题排查

[中文](troubleshooting.md) | [English](../troubleshooting.md)

每一条都给出症状、用来检查的命令和修复方法。请在出问题的那个 Shell 中执行这些命令。

## 源码构建在 configure、make 或文档步骤失败

症状：`vfox install` 在 `./configure`、`make` 或 `make docs` 处停止，并报错，例如缺少 curses 或 OpenSSL 库。

检查：

```shell
# 保存完整输出，找到第一个错误
vfox install erlang@26.2.3 2>&1 | tee ./otp-build.log
grep -n -i "error" ./otp-build.log | head -n 20

# Linux：构建需要的工具和头文件
command -v gcc make autoconf m4 xsltproc
ls /usr/include/ncurses.h /usr/include/openssl/ssl.h

# macOS：Homebrew 软件包
brew list --versions autoconf libxslt fop wxwidgets openssl@3
```

修复：

- 安装 [源码构建](source-build.md) 中列出的软件包，然后重新安装。如果 vfox 仍然列出该版本，先用 `vfox uninstall erlang@26.2.3` 卸载它。
- 在 macOS 上，如果 `configure` 找不到 OpenSSL，把它指向 Homebrew 中的版本：`export OTP_CONFIGURE_ARGS="--with-ssl=$(brew --prefix openssl@3)"`。
- 如果怀疑是 `OTP_CONFIGURE_ARGS` 的问题，请按[构建失败时](source-build.md#构建失败时)的步骤重新下载源码并运行 `./configure --help`。vfox 会清理失败的安装目录。

## 源码构建在 configure 之前停止，并指出安装路径中的字符

症状：`vfox install` 在运行 `configure` 前停止（通常在下载之前），并报告 `The Erlang/OTP install path ... contains an apostrophe, which OTP's configure cannot take.`。空格、制表符、换行符、双引号、美元符号或反引号也会以同样的方式报告。如果下载前无法确定实际 SDK 路径，则在 PostInstall 中检查，可能仍会打印 Lua 堆栈回溯。

检查：

```shell
vfox config storage.sdkPath             # 非空时覆盖 VFOX_HOME/cache
echo "$VFOX_HOME"                      # 未设置 storage.sdkPath 时的默认根目录
ls -d ~/.version-fox ~/.vfox 2>/dev/null   # 未设置 VFOX_HOME 时，若存在 ~/.version-fox 则使用它，否则使用 ~/.vfox
```

修复：

- 若已配置 `storage.sdkPath`，将其设为不含这些字符的可写目录（例如 `vfox config storage.sdkPath /opt/vfox-sdks`）；否则设置 `VFOX_HOME`（例如 `export VFOX_HOME=/opt/vfox`），然后重新安装。
- 这项检查只针对源码构建。Windows 安装器和预编译包不运行 `configure`，不受影响。

## 预编译安装返回 404，或找不到版本

症状：下载返回 HTTP 404，或者你输入的版本不在 `vfox search` 的列表中。

检查：

```shell
# Linux：安装包是否存在？amd64 是 vfox 对 x86-64 使用的架构名
curl -sI https://builds.hex.pm/builds/otp/amd64/ubuntu-22.04/OTP-26.2.3.tar.gz | head -n 1

# Linux：Bob 为这个 Ubuntu 版本提供了哪些版本？在 arm64 机器上，把 amd64 换成 arm64
curl -s https://builds.hex.pm/builds/otp/amd64/ubuntu-22.04/builds.txt | grep 26.2.3

# 插件列出的是哪些名字？
USE_PREBUILT_OTP=ubuntu-22.04 vfox search erlang | grep 26.2.3
```

安装包存在时，返回的状态码是 200。

修复：

- 使用与当前 `USE_PREBUILT_OTP` 取值一致的 `vfox search` 中的名字。正式版本不带 `OTP-`，插件下载时会自动加上。
- 如果 `builds.txt` 中没有该版本，说明 Bob 没有为这个 Ubuntu 版本构建它。换一个版本，或取消设置 `USE_PREBUILT_OTP`，改用源码构建。
- 在 macOS 上，分支名以 `-latest` 结尾，例如 `maint-27-latest`。
- 如果列表中有该名字但仍然下载失败，搜索列表可能已过期，见 [搜索列表过旧](#搜索列表过旧)。

## 压缩包校验和不符

症状：安装打印 `Verifying checksum <sha256>...` 之后报校验错误，并在解压之前停止。

检查：

```shell
# Linux：Bob 为该构建发布的 SHA-256，即第四列
curl -s https://builds.hex.pm/builds/otp/amd64/ubuntu-24.04/builds.txt | grep '^OTP-29.1.2 '

# 压缩包本身的哈希，两者应当相同。这是一个大文件下载
curl -s https://builds.hex.pm/builds/otp/amd64/ubuntu-24.04/OTP-29.1.2.tar.gz | sha256sum
```

修复：

- 对于正式版本 `OTP-<version>`，发布的值不会变化。校验不符说明下载过程中文件损坏或被改动。重新安装；仍然失败时，附上输出提交问题。
- 对于分支，如 `master` 或 `maint-27`，多半是在读取索引之后压缩包被重新构建了，或者索引过旧。等几分钟后重新安装。

## 版本名不在版本列表中

症状：`vfox install` 在下载之前停止，并报告 `Erlang/OTP 28 is not in the version list, so it cannot be installed.`。

检查：

```shell
vfox search erlang              # 插件可以从源码安装的版本名
USE_PREBUILT_OTP=ubuntu-24.04 vfox search erlang   # 在 Linux 或 macOS 上设置了 USE_PREBUILT_OTP 时，插件可以预编译安装的版本名
```

修复：

- 报错信息会给出要运行的命令。在 Linux 或 macOS 上设置了 `USE_PREBUILT_OTP` 时，命令是 `USE_PREBUILT_OTP=<取值> vfox search erlang`，因为安装检查的是预编译列表。请运行这条命令，而不是不带变量的那条。
- 使用该命令列出的完整版本名，例如 `26.2.3`。`28` 这类不完整的名字不在列表中，会被拒绝。`master`、`maint-27` 这类分支名不做列表检查，仍按原来的方式安装。
- 正式版本列表和 macOS 列表每周生成一次。在上次更新之后发布的版本，列表包含它之前会被拒绝。
- Linux 预编译列表在搜索时从 Bob 的索引读取，不受每周更新的影响。见 [预编译安装](prebuilt.md)。

## USE_PREBUILT_OTP 取值不合法

症状：在 Linux 上，安装或 `vfox search erlang` 在报错后停止，错误信息为 `USE_PREBUILT_OTP must be one of: ubuntu-14.04, ubuntu-16.04, ubuntu-18.04, ubuntu-20.04, ubuntu-22.04, ubuntu-24.04, ubuntu-26.04. Got: ...`。

检查：

```shell
echo "$USE_PREBUILT_OTP"
uname -m     # macOS 上，x86_64（Intel）和 arm64（Apple 芯片）都受支持
```

修复：

- Linux：使用 `ubuntu-14.04`、`ubuntu-16.04`、`ubuntu-18.04`、`ubuntu-20.04`、`ubuntu-22.04`、`ubuntu-24.04` 或 `ubuntu-26.04` 之一。`true` 在 Linux 上不合法。
- macOS：设置 `USE_PREBUILT_OTP=true`。如果安装报告不支持该架构，说明这台 Mac 的架构不是 `amd64`、`x86_64`、`arm64` 或 `aarch64`。
- Windows 会忽略这个变量。

## Windows 安装器失败

症状：下载完成后，`vfox install` 报告 Erlang/OTP 安装失败。

检查（PowerShell）：

vfox 会清理失败的安装。请打开一个新的工作目录，从安装输出的 `Download Erlang/OTP from` 行复制地址，替换示例中的 `$url`。请核对版本号与文件名中的 `win64` 或 `win32`。

```pwsh
$url = 'https://github.com/erlang/otp/releases/download/OTP-25.3.2.12/otp_win64_25.3.2.12.exe'
$installer = Join-Path $PWD (Split-Path $url -Leaf)
Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $installer
Get-Item $installer
```

修复：

- 双击刚下载的 `.exe`，查看安装器自己的提示。静默安装会隐藏这些信息。
- 如果下载失败，检查对应版本是否提供了这个安装器。网络问题见 [下载失败或超时](#下载失败或超时)，或者选择发布页面上有安装器的版本。
- 如果 `vfox list erlang` 仍然显示失败的版本，重试前用 `vfox uninstall erlang@25.3.2.12` 删除它。

## Windows arm64 上版本没有构建

症状：`vfox install` 在下载前停止，并报告 `Erlang/OTP <版本号> has no build for Windows arm64`。

原因：在 arm64 上，插件使用 32 位安装器 `otp_win32_<版本号>.exe`。该版本的发布页面没有这个文件。Erlang/OTP 29.x 只发布 64 位安装器。

列出某个发布的安装器：

```sh
gh api repos/erlang/otp/releases/tags/OTP-<版本号> --jq '.assets[].name'
```

修复：

- 选择发布页面列出 `otp_win32_<版本号>.exe` 的版本，例如 28.5.0.8，它同时列出两种安装器。
- CI 只在 Windows arm64 上用 Erlang/OTP 28.5.0.8 检查过 32 位安装器。安装这类版本后，请按 [windows.md](windows.md) 检查 `erl.exe` 能否运行。

## link --detect 找不到安装，或命令无法识别

症状：`vfox link --detect erlang` 没有列出任何安装，或者 vfox 不认识 `--detect` 参数。

检查：

```shell
vfox --version                                  # 必须是 1.1.0 或更高
ls /usr/lib/erlang/releases/*/OTP_VERSION       # Debian 和 Ubuntu 软件包的位置
vfox list erlang                                # 已安装和已链接的版本会被跳过
```

修复：

- 用 `vfox upgrade` 把 vfox 升级到 1.1.0 或更高版本。其他安装方法见 [vfox 快速入门](https://vfox.dev/zh-hans/guides/quick-start.html)。
- 如果安装位于扫描范围之外，手动链接：`vfox link erlang@26.2.3 /path/to/otp`。见 [链接已安装的 Erlang/OTP](link.md)。
- 路径中含有 `.vfox` 目录的，永远不会被扫描。
- 如果 `bin/erl` 不可执行，这个安装不会被列出。用 `chmod +x <安装目录>/bin/erl` 设置可执行权限，然后重新运行命令。
- 如果上面的 `OTP_VERSION` 检查没有输出，说明该目录不是 Erlang/OTP 安装。

## 搜索列表过旧

症状：`vfox search erlang` 没有显示已经发布的版本，或者仍然显示你修改 `USE_PREBUILT_OTP` 之前的列表。

检查：

```shell
vfox --version                              # 1.1.1 之前，所有 USE_PREBUILT_OTP 值共用一份缓存列表
vfox config cache.availableHookDuration     # 缓存时间，默认 12h
ls -l ~/.version-fox/plugin/erlang/.available.cache ~/.vfox/plugin/erlang/.available.cache 2>/dev/null   # 设置了 VFOX_HOME 时，改为查看 $VFOX_HOME/plugin/erlang/.available.cache
```

修复：

如果显示的是另一个 `USE_PREBUILT_OTP` 值对应的列表，用 `vfox upgrade` 把 vfox 升级到 1.1.1 或更高版本。旧缓存不用删除。

如果列表里缺少某个版本，删除缓存的列表后重新搜索：

```shell
rm -f ~/.version-fox/plugin/erlang/.available.cache ~/.vfox/plugin/erlang/.available.cache   # 设置了 VFOX_HOME 时，改为删除 $VFOX_HOME/plugin/erlang/.available.cache
vfox search erlang
```

- 正式版本列表和 macOS 列表由工作流每周更新，并通过 jsDelivr 提供，jsDelivr 自己也有缓存。刚刚发布的版本可能要等到下一次更新才会出现。Linux 预编译列表直接读取 Bob 的 `builds.txt` 索引，只会被 vfox 自身的搜索缓存挡住。

## 下载失败或超时

症状：`vfox install` 或 `vfox search` 无法访问 github.com、builds.hex.pm 或 jsDelivr。

检查：

```shell
curl -sI https://github.com | head -n 1
curl -sI https://builds.hex.pm | head -n 1
curl -sI https://fastly.jsdelivr.net | head -n 1
```

修复：如果你的网络需要代理，在 vfox 中设置：

```shell
vfox config proxy.enable true
vfox config proxy.url http://host:port
```

把 `host:port` 换成你的代理地址。格式说明见 [vfox 配置文档](https://vfox.dev/zh-hans/guides/configuration.html)。

## vfox use 提示版本未安装

症状：vfox 已激活时，`vfox use erlang@26.2.3` 停止并报 `erlang@26.2.3 is not installed`。

检查：

```shell
vfox list erlang
```

修复：

- 用 `vfox install erlang@26.2.3` 安装该版本，或用 `vfox link --detect erlang` 链接机器上已有的安装。见 [链接已安装的 Erlang/OTP](link.md)。

安装了 `28.0.2` 和 `28.1` 时，`vfox use erlang@28` 会选中 `28.1`。vfox 1.1.1 起，`vfox exec erlang@28 -- erl -version` 也会匹配已安装的版本前缀。若没有匹配的版本，`use` 会提示未安装，`exec` 会尝试安装所请求的版本。此时请指定搜索列表中的完整版本号，例如 `vfox exec erlang@26.2.3 -- erl -version`。

## 同一个版本装了两份

症状：`vfox list erlang` 里同一个正式版出现两项，例如 `OTP-29.1.2` 和 `29.1.2`。或者用 `erlang@OTP-29.1.2` 装过之后，`vfox install erlang@29.1.2` 又下载了一次。

原因：vfox 按插件记录的安装名识别已安装的版本，它不知道两个名字是同一个正式版。安装名取决于平台和安装方式：

- 在 Linux 上设置 `USE_PREBUILT_OTP` 时（从 1.2.1 起），以及在 Windows 上（从 1.2.6 起），两种写法都记为 `29.1.2`，因此安装另一种写法会提示已安装。在 Linux 上，以 1.2.0 或更早版本安装的 `OTP-29.1.2` 保留原名，`vfox install erlang@29.1.2` 会再装一次。
- 源码构建和 macOS 按你输入的名字记录，所以 `OTP-29.1.2` 和 `29.1.2` 是两份安装。

处理：

- 保留你在用的那一份。`vfox use` 两种名字都能找到这个版本。
- 要删除另一份，运行 `vfox uninstall erlang@OTP-29.1.2`（或 `erlang@29.1.2`）。如果删的是当前版本，vfox 会切换到另一份。
- 安装时使用 `vfox search erlang` 显示的名字（如 `29.1.2`），这样同一个正式版只有一个名字。

## 找不到 erl，或运行的是另一个 erl

症状：`vfox use` 之后找不到 `erl`，或者运行的是另一套 Erlang/OTP。

检查：

```shell
vfox current erlang
command -v erl
vfox doctor erlang
```

修复：

- 先确认已在当前 Shell 中执行 `vfox activate`。没有激活时，`vfox use` 会失败并报 `vfox requires hook support`，`erl` 也不在 `PATH` 中。
- 确认 vfox 已挂载到 Shell：在 `~/.bashrc` 中写入 `eval "$(vfox activate bash)"`，zsh 则在 `~/.zshrc` 中写入对应的一行。见 [vfox 快速入门](https://vfox.dev/zh-hans/guides/quick-start.html)。
- 如果 `command -v erl` 显示的路径不在 vfox 目录下，说明有另一个安装排在 `PATH` 的前面。`vfox doctor erlang` 会报告这类问题，`path` 相关的设置见 [vfox 配置文档](https://vfox.dev/zh-hans/guides/configuration.html)。

## 构建成功，但 h(lists). 没有文档

症状：`erl` 能运行，但 `h(lists).` 或 `shell_docs:get_doc(lists)` 没有任何输出。

检查：

```shell
erl -noshell -eval 'erlang:display(shell_docs:get_doc(lists)), halt().' | grep "functions for list processing"
```

没有输出说明文档块缺失。

修复：使用默认的 `DOC_TARGETS` 重新安装：

```shell
unset DOC_TARGETS
vfox uninstall erlang@26.2.3
vfox install erlang@26.2.3
```

`DOC_TARGETS` 控制的内容见 [源码构建](source-build.md)。
