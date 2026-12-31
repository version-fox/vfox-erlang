# 版本

[中文](versions.md) | [English](../versions.md)

本页介绍版本名、搜索、安装、切换版本和分支版本。各平台的安装方式见 [源码构建](source-build.md)、[预编译](prebuilt.md) 和 [Windows](windows.md)。

## 版本名

版本名就是去掉 `OTP-` 前缀的 Erlang/OTP 版本号。下载时插件会给 GitHub 标签加上这个前缀：`erlang@26.2.3` 对应的标签是 `OTP-26.2.3`。

| 类型 | 示例 | 安装方式 |
| --- | --- | --- |
| 正式版本 | `26.2.3` | Linux 和 macOS（源码构建或预编译）、Windows |
| Windows 正式版本 | `25.3.2.12` | Windows，使用 Windows 安装器的四段版本号 |
| 分支或维护版本 | `master`、`maint-27` | Linux 和 macOS（源码构建或预编译），不支持 Windows |

- Linux 预编译列表中，正式版本和其他列表一样不带前缀，例如 `26.2.3`。两种写法下载的是同一个构建，安装名都是 `26.2.3`。由旧版插件以 `OTP-` 名字记录的安装，见 [troubleshooting.md](troubleshooting.md)。
- macOS 预编译的分支名以 `-latest` 结尾：`master-latest`、`maint-latest` 和 `maint-27-latest`。
- Windows 上，正式版本从 [Erlang/OTP releases](https://github.com/erlang/otp/releases) 页面上 `OTP-<版本号>` 标签下发布的安装器安装。

## 搜索

```shell
vfox search erlang
```

列表取决于当前模式：

- Windows 只列出提供当前架构所用的 [Windows 安装器](windows.md) 的版本。`USE_PREBUILT_OTP` 不影响搜索结果。
- Linux 和 macOS 默认通过 jsDelivr 读取 `assets/versions.txt` 中的版本列表。
- 设置 `USE_PREBUILT_OTP` 后，Linux 使用所选 Ubuntu 发行版的列表，macOS 使用 macOS 预编译列表。见 [预编译](prebuilt.md)。

`vfox install erlang@latest` 安装列表中的第一个名字。默认列表和预编译列表均按版本号将最新的正式版排在前面，其次是候选版，最后是分支（如果有）。

vfox 默认缓存搜索结果 12 小时。如果列表看起来过旧，见 [问题排查](troubleshooting.md)。

## 安装

```shell
vfox install erlang@26.2.3
vfox install erlang@25.3.2.12     # Windows
vfox install erlang@master        # 分支，在 Linux 或 macOS 上源码构建
```

设置了 `USE_PREBUILT_OTP` 时，分支名也可以作为预编译版本安装（见下文的分支和维护版本一节）。

安装过程取决于平台和 `USE_PREBUILT_OTP`。见 [源码构建](source-build.md)、[预编译](prebuilt.md) 和 [Windows](windows.md)。

安装时，如果版本名不在版本列表中，会在下载之前被拒绝。列表是 `vfox search erlang` 显示的列表；在 Linux 或 macOS 上设置了 `USE_PREBUILT_OTP` 时，列表是 `USE_PREBUILT_OTP=<取值> vfox search erlang` 显示的预编译列表。报错信息会指向对应列表的命令。`28` 这类不完整的名字会被拒绝。检查会跳过分支名：`master`、`maint` 和 `maint-<number>`；设置了 `USE_PREBUILT_OTP` 的 macOS 上，还会跳过 `master-latest`、`maint-latest` 和 `maint-<number>-latest`。正式版本列表没有分支，但预编译列表可能包含其中一些，例如 Linux 上的 `master`，或 macOS 上的 `maint-27-latest`。检查从不拒绝分支名，即使列表中没有它。其他以 `-latest` 结尾的名字（如 `foo-latest`，或 Linux 上的 `master-latest`）必须在列表中。正式版本列表和 macOS 列表每周生成一次，在上次更新之后发布的版本，列表包含它之前会被拒绝。见 [问题排查](troubleshooting.md)。

## 切换版本

```shell
eval "$(vfox activate bash)"
vfox use erlang@26.2.3          # 当前 Shell 会话
vfox use -g erlang@26.2.3       # 全局，对之后新开的 Shell 生效
vfox use -p erlang@26.2.3       # 当前项目
```

| 作用域 | 参数 | 效果 |
| --- | --- | --- |
| 会话 | `-s`（默认） | 仅当前 Shell |
| 全局 | `-g` | 所有 Shell，除非被更小的作用域覆盖 |
| 项目 | `-p` | 当前项目目录 |

项目作用域会把版本写入 `.vfox.toml` 的 `[tools]` 表，形如 `erlang = "26.2.3"`。vfox 还会在该目录下创建 `.vfox/` 目录；如果 `.gitignore` 存在，会在其中加入 `.vfox/`。

查看当前生效的版本：

```shell
vfox current erlang
erl -version
```

## 已安装的版本

```shell
vfox list erlang
vfox uninstall erlang@26.2.3
```

对链接的版本（见 [链接已安装的 Erlang/OTP](link.md)）执行 `vfox uninstall`，只会从列表中移除链接，链接指向的 Erlang/OTP 仍保留在机器上。

## 头文件和库

使用 vfox 1.1.1 或更高版本时，请让两条命令查询同一个已安装版本。省略 `@27.3.4` 可以查询当前生效的版本。

```shell
vfox include-path erlang@27.3.4
vfox lib-path erlang@27.3.4
```

第一条命令输出存放 `erl_nif.h` 和 `ei.h` 的 `usr/include` 目录，第二条输出存放 `libei.a`（Windows 上为 `ei.lib`）的 `usr/lib` 目录。源码构建、预编译包、Windows 安装器和[链接的版本](link.md)都支持查询。如果安装中缺少所查目录，对应命令会失败。有些系统把开发文件放在单独的软件包中。

同一前缀下存在多种安装布局时，两条命令只查找提供 `erl` 的那份 OTP 安装，不会从其他安装中补齐缺少的目录。

## 分支和维护版本

`master`、`maint-27` 这样的分支名，安装时得到的是该分支当时的内容。因此同一个名字在不同时间安装，得到的构建可能不同。

- 源码构建（Linux 和 macOS 的默认方式）从 Erlang/OTP 仓库下载该分支。可用的名字是 `master`、`maint` 和 `maint-<数字>`，例如 `maint-27`。
- 预编译从预编译服务器下载。Linux 上正式版本由插件加上 `OTP-` 前缀，分支名按原样使用；macOS 上名字以 `-latest` 结尾。

```shell
# Linux 或 macOS 上的源码构建
vfox install erlang@master
vfox install erlang@maint-27

# Linux 预编译
USE_PREBUILT_OTP=ubuntu-22.04 vfox install erlang@maint-27

# macOS 预编译
USE_PREBUILT_OTP=true vfox install erlang@maint-27-latest
```

Windows 不提供分支名。预编译搜索需要的 vfox 版本见 [预编译](prebuilt.md)。
