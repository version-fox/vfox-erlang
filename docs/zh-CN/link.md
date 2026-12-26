# 链接已安装的 Erlang/OTP

[中文](link.md) | [English](../link.md)

如果 Erlang/OTP 已经装在机器上，vfox 可以直接使用它，而不必再下载或构建一份。这种把已有安装纳入 vfox 的做法称为链接。插件的 `Detect` 钩子负责找到这些安装，`vfox link` 负责记录它们。

链接需要 vfox 1.1.0 或更高版本。用 `vfox --version` 检查版本。

## 查找并链接安装

在交互式终端中，vfox 会列出可链接的安装，只问一次是否全部链接。输入 `y` 会链接列表中的所有安装，输入 `n` 则一个也不链接。

```shell
vfox link --detect erlang
```

在脚本中或需要跳过确认时，可用 `vfox link --detect -y erlang` 链接整个列表。如果只想链接其中一个版本，请直接[指定版本号和路径](#手动链接)。

链接之后，像使用已安装的版本一样使用它：

```shell
eval "$(vfox activate bash)"
vfox use erlang@26.2.3
vfox list erlang               # 链接的版本会被标记，并显示路径
```

- 某个位置被视为一个安装，需要它包含 `bin/erl`（Windows 上为 `bin\erl.exe`）和 `releases/<release>/OTP_VERSION` 文件。检查的位置包括它本身，以及它下面的 `lib/erlang` 子目录。在 Linux 和 macOS 上，`bin/erl` 还必须有可执行权限：不能运行的文件不会被列出。
- 版本名取自 `OTP_VERSION` 文件，例如 `26.2.3`。不加任何前缀。
- 同一目录中有多个版本时，插件会按 `releases/start_erl.data` 的第二个字段查找正在使用的发行版，再读取对应的 `OTP_VERSION`。如果找不到这条记录，插件按搜索列表的规则从可读的版本号中选取最新正式版，只有候选版时选最新候选版。
- 在 Linux 和 macOS 上，插件记录符号链接指向的实际目录。即使 mise 的 `26` 和 `latest` 以后指向 26.2.5，已链接的 `erlang@26.2.3` 仍会使用原目录。若已删除原目录，需要重新链接可用的版本。
- 多个安装报告了同一个版本时，只提供一个：按版本和路径排序后的第一个。
- vfox 已经安装或链接过的版本会被跳过。
- 路径中含有 `.vfox` 目录的不会被扫描，因为这些是 vfox 自己管理的。

## 扫描的位置

Linux 和 macOS：

| 位置 | 说明 |
| --- | --- |
| `/usr/lib/erlang` | Debian 和 Ubuntu 的 `erlang-base` 软件包 |
| `/usr/local/lib/erlang` | 源码 `make install` 的默认前缀 |
| `/opt/erlang/*` | 其中的每个子目录 |
| `/opt/homebrew/opt/erlang`、`/usr/local/opt/erlang`、`/home/linuxbrew/.linuxbrew/opt/erlang` | Homebrew 的链接；OTP 根目录是其下的 `lib/erlang` |
| `/opt/homebrew/Cellar/erlang/*`、`/usr/local/Cellar/erlang/*`、`/home/linuxbrew/.linuxbrew/Cellar/erlang/*` | Homebrew 中每个版本的目录 |
| `~/.asdf/installs/erlang/*` | asdf |
| `~/.local/share/mise/installs/erlang/*` | mise |

Windows：

| 位置 | 说明 |
| --- | --- |
| `%ProgramFiles%` 和 `%ProgramFiles(x86)%` | 名字以 `Erlang OTP`（含空格）或 `erl` 开头的目录，大小写不敏感 |
| `%USERPROFILE%\.local\share\mise\installs\erlang\*` | mise |

不在这些位置的安装不会被找到，需要按下面的方法手动链接。

## 手动链接

```shell
vfox link erlang@26.2.3 /opt/erlang/otp26
```

路径必须是以下两种之一：

- Erlang/OTP 根目录，即包含 `bin` 和 `releases` 的目录；
- 包含 `lib/erlang` 的前缀目录，例如 `/usr/local`。

链接共享前缀时，如果 `bin/erl` 和 `lib/erlang/bin/erl` 同时存在，插件只把 `lib/erlang/bin` 加到 `PATH`。这样 `python3` 等无关命令仍使用原来的路径。

`erlang@` 后面的名字由你自己决定。像上面这样用 OTP 版本号命名，`vfox use erlang@26.2.3` 就能像平常一样工作。

## 移除链接

```shell
vfox uninstall erlang@26.2.3
```

对链接的版本，这条命令只删除链接，机器上的 Erlang/OTP 不会被删除。

如果没有找到任何安装，或命令无法识别，见 [问题排查](troubleshooting.md)。
