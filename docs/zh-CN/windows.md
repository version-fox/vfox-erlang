# Windows

[中文](windows.md) | [English](../windows.md)

在 Windows 上，插件不会编译 Erlang/OTP。它会从 [Erlang/OTP releases](https://github.com/erlang/otp/releases) 页面下载官方安装器，并以静默方式把它安装到 vfox 为该版本管理的目录中。

## 安装过程

- 在 x86-64（`amd64`）机器上，`erlang@25.3.2.12` 会下载 `https://github.com/erlang/otp/releases/download/OTP-25.3.2.12/otp_win64_25.3.2.12.exe`。
- 在 Windows arm64 上，如果发布页面提供 32 位安装器 `otp_win32_<版本号>.exe`，就使用它。下载前，插件会用 HEAD 请求确认该文件存在。Erlang/OTP 29.x 只发布 64 位安装器，因此在 arm64 上，这些版本会在下载前停止，并提示 Erlang/OTP 没有适用于 Windows arm64 的构建。CI 在 `windows-11-arm` 运行环境上用 Erlang/OTP 28.5.0.8 检查过这条路径：32 位安装器可以安装，`erl.exe` 以 32 位构建运行，`hello.erl` 能编译和运行，文档块也存在。其他发布了 32 位安装器的版本尚未在 arm64 上测试。
- 其他架构（既不是 `amd64` 也不是 `arm64`）使用 32 位安装器 `otp_win32_<版本号>.exe`。
- 运行安装器前，vfox 会核对插件内置的 GitHub SHA-256，校验不符时停止安装。如果插件未收录该版本的校验值（如 `25.3.2.12`），vfox 会警告并跳过此项校验。
- 安装器以 `/S`（静默）和 `/D=<sdk>\release` 运行，因此 Erlang/OTP 被安装到 `<sdk>\release`。
- 插件把 `<sdk>\release\bin` 加入 `PATH`。

SDK 路径可以包含空格和圆括号，例如 `C:\tools (x86)`。安装器要求 `/D=` 后的路径不加引号，因此插件会在启动安装器前拒绝包含控制字符或 `" % ! ^ & | < >` 的路径。如果看到 `cmd.exe metacharacter` 错误，请把 `storage.sdkPath` 设为 `C:\vfox-sdks` 这样的目录。

## 在 PowerShell 中安装和激活

```pwsh
vfox install erlang@25.3.2.12
Invoke-Expression "$(vfox activate pwsh)"
vfox use -g erlang@25.3.2.12

# 检查安装结果
& erl.exe -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().' -noshell
```

`Invoke-Expression "$(vfox activate pwsh)"` 需要在每个 PowerShell 会话中执行。要让每个会话都生效，把它写入 profile：

```pwsh
if (-not (Test-Path -Path $PROFILE)) { New-Item -Type File -Path $PROFILE -Force }; Add-Content -Path $PROFILE -Value 'Invoke-Expression "$(vfox activate pwsh)"'
```

同时检查文档块：

```pwsh
& erl.exe -eval 'erlang:display(shell_docs:get_doc(lists)), halt().' -noshell
```

## 版本

运行 `vfox search erlang` 可查看有对应安装器的版本。在 `amd64` 上，只有 `OTP-<版本号>` 标签下提供 `otp_win64_<版本号>.exe` 的版本才会列出。在 `arm64` 等其他架构上，版本必须提供 `otp_win32_<版本号>.exe`。安装器列表每周更新一次。

例如，只有 `amd64` 的搜索结果会列出 `29.1.2`。在 `arm64` 上直接指定该版本安装时，插件仍会检查 32 位安装器，缺包时会说明原因。

Windows 不提供 `master`、`maint-27` 这样的分支名。

## 已有的安装

如果 Erlang/OTP 是在 vfox 之外用官方安装器装的，`vfox link --detect erlang` 可以直接使用那份安装，而不用再装一份。见 [链接已安装的 Erlang/OTP](link.md)。

## 卸载

对于由 vfox 安装的版本，`vfox uninstall erlang@25.3.2.12` 会通过 Windows PowerShell 检查注册表和开始菜单快捷方式。如果安装器记录属于这个版本，vfox 会静默运行它的 `release\Uninstall.exe` 并等待结束。如果多个版本共用记录，插件只清理能确认属于这份安装的注册表项、文件关联和快捷方式。插件不会执行注册表中的命令。

OTP 24 及更早版本的“已安装的应用”注册表项带有 OTP 和模拟器版本号，例如 `Erlang OTP 24 (12.3.2.6)`。无论新旧格式，只有卸载命令精确指向当前安装的 `Uninstall.exe` 时，插件才会移除该项。

官方卸载器可能删除整项文件关联。如果编辑器或另一份 OTP 安装修改过 `.erl`、`.hrl` 或 `.beam` 的关联，插件就不会运行该卸载器。对于共享的文件类型，插件只移除指向当前安装的图标和编译器路径，保留其他程序及其命令。

通过 `vfox link` 或 `mise link` 添加的版本，卸载时只移除链接。插件不会运行外部安装的卸载器，也不会修改它的注册记录。

对于由插件安装的版本，如果 `Uninstall.exe` 不存在，插件无需运行卸载器。如果文件无法读取，或者 SDK 目录、其父目录、`release` 目录或卸载器是符号链接或目录联接，正常卸载会停止，不会更改注册表或删除 SDK。

插件自带的清理脚本只对本次 PowerShell 进程使用 `RemoteSigned`，不会更改系统设置，也不会覆盖组策略。旧版插件装在含 `!` 或 `%` 的路径下的版本也可以卸载。

如果清理失败，请关闭正在运行的 Erlang 程序和占用该目录的终端，再用安装时的权限重试。如果卸载器已经删除了 `erts-*` 目录，重试时插件只检查并清理属于这份安装的残留记录，不会再次运行卸载器。

### 只为一份安装跳过清理

如果 Windows 仍然阻止清理，可以请求跳过清理脚本，直接删除 SDK 目录**及其中的卸载器**。Windows 可能留下失效的卸载记录、快捷方式和文件关联。请勿手动删除共享注册表项。

**vfox 原生选项。** 如果 `vfox uninstall --help` 列出了 `--skip-installer-cleanup`（[vfox 1.1.2 起支持](https://github.com/version-fox/vfox/pull/1362)），请从 `vfox list erlang` 中选取一个已安装版本，填写完整名称：

```pwsh
vfox uninstall --skip-installer-cleanup erlang@25.3.2.12
```

vfox 会显示目标目录和警告，随后直接删除目录，**不会再次要求确认**。用 `install --as workcopy` 安装的副本可以写成 `erlang@workcopy`。不接受版本别名、前缀、`latest` 或链接的版本。在这些 vfox 版本上，插件会忽略 `VFOX_ASK_SKIP_WINDOWS_CLEANUP`。不加该选项时仍会正常清理，清理失败就停止卸载。

**旧版 vfox 和 mise。** 控制台确认需要 vfox-erlang 1.2.12 或更高版本。更早的插件可能忽略变量，直接按原流程卸载。下例两处都要填写完整的 `名称@版本`。如果添加插件时用了 `--alias otp`，两处都填 `otp@25.3.2.12`；如果还用 `--as workcopy` 安装了副本，则填 `otp@workcopy`。在 mise 下，即使工具另有别名，变量仍填 `erlang@<版本>`。

一次只处理一个版本，在子进程中执行，让请求随命令结束而失效：

```bat
cmd.exe /d /c "set VFOX_ASK_SKIP_WINDOWS_CLEANUP=erlang@25.3.2.12&&vfox uninstall erlang@25.3.2.12"
```

核对控制台显示的目标和目录，在 20 秒内按大写 `S` 跳过清理，或按 `N` 取消。超时、名称不符、处于 CI 环境或没有控制台都会取消卸载。管道传入的 `S` 不能确认。若无法删除目录，vfox 仍会报错，重试时需重新确认。

## 出错时

如果安装器这一步失败，见 [问题排查](troubleshooting.md)。
