# E2E 测试

[中文](e2e.md) | [English](../e2e.md)

端到端（E2E）测试用插件安装真实的 Erlang/OTP 版本，并检查它能否运行。安装测试是最慢的检查，因为源码构建需要很长时间。它们在 `-short` 模式下会被跳过。

Linux 源码和预编译测试、macOS 预编译测试及 Windows x64 安装器测试还会编译并运行一个 [C 节点](../../assets/cnode.c)。测试从 `vfox include-path` 返回的目录读取 `ei.h` 和 `erl_nif.h`，直接链接 `vfox lib-path` 返回目录中的 `libei.a`（Windows 上为 `ei.lib`）。

## 套件

| 套件 | 定义位置 | 运行环境 | 覆盖内容 |
| --- | --- | --- | --- |
| Linux 源码构建 | `tests/e2e/linux` 中的 `TestLinuxSourceInstall` | `ubuntu-22.04`、`ubuntu-24.04` | 用 `MAKEFLAGS` 设为使用全部 CPU，从源码构建 `E2E_ERLANG_VERSION`，运行 `erl`，用 `erlc` 编译并运行 `assets/hello.erl`，并检查文档块 |
| Linux 预编译 | `tests/e2e/linux` 中的 `TestLinuxPrebuiltInstall` | `ubuntu-22.04`、`ubuntu-24.04` | 用 `USE_PREBUILT_OTP` 安装对应 Ubuntu 版本的 Bob 包，使用数字版本以覆盖 `OTP-` 前缀，并检查版本 |
| Linux 系统 SDK | `tests/e2e/linux` 中的 `TestLinuxSystemDetect` | `ubuntu-22.04`、`ubuntu-24.04` | 用 `vfox link --detect` 链接 `erlang-base` 软件包安装在 `/usr/lib/erlang` 中的 Erlang/OTP，运行它，并检查卸载链接后系统安装仍然保留 |
| Linux 链接检测 | `tests/e2e/linux` 中的 `TestLinuxDetectSkipsErlThatCannotRun` | `ubuntu-latest`（Test Plugin 工作流，`go test -short`） | 布置一个 `bin/erl` 不可执行的 mise 式安装，检查 `vfox link --detect` 不会列出它；然后设置可执行权限，检查它可以被链接 |
| Windows 安装器 | `tests/e2e/windows` 中的 `TestWindowsOfficialInstaller` | `windows-2022`、`windows-2025` | 检查 25.3.2.12 的 `erl.exe`、`erlc.exe` 和文档块，再安装 28.1。逐个卸载后检查注册表和快捷方式，卸载 25.3.2.12 后还会运行 28.1。 |
| Windows 系统 SDK | `tests/e2e/windows` 中的 `TestWindowsSystemDetect` | `windows-2022`、`windows-2025` | 把 26.2.3 安装到 `%ProgramFiles%`，用 `vfox link --detect` 链接它，检查移除链接后安装文件、注册表项和快捷方式仍然保留。 |
| Windows arm64 安装器 | `tests/e2e/windows` 中的 `TestArm64OfficialInstaller` 和 `TestArm64RefusesReleaseWithoutInstaller` | `windows-11-arm` | 通过插件安装 28.5.0.8；在 arm64 上，插件会下载 32 位安装器。然后检查 `erl` 作为 32 位构建运行（字长为 4），用 `erlc` 编译并运行 `hello.erl`，并检查文档块。还检查 29.1.2（没有 32 位安装器）会在下载前被拒绝 |
| Darwin 源码构建 | `.github/workflows/e2e_test_darwin.yaml` | `macos-latest` | 在 macOS 上从源码构建，运行 `erlc` 和 `erl`，并显示 `lists` 的文档 |
| Darwin 预编译 | `.github/workflows/e2e_test_darwin_prebuilt.yaml` | `macos-latest` | 用 `USE_PREBUILT_OTP=true` 安装 erlef/otp_builds 的包，然后运行 `erlc` 和 `erl` |
| macOS mise | `.github/workflows/e2e_test_darwin_mise.yaml` | `macos-latest` | 在 mise 中用本地插件从源码构建，再用 vfox 链接 mise 原生安装的版本 |
| Linux 和 Windows mise | `.github/workflows/e2e_test_linux_mise.yaml` | `ubuntu-24.04`、`windows-2025` | 在 mise 中运行本地插件（Linux 从源码构建，Windows 用官方安装器），再用 vfox 链接 mise 原生安装的版本 |

在 `e2e.yml` 中，Linux 任务先运行源码构建和预编译测试，然后安装 `erlang-base`，并以 `E2E_REQUIRE_SYSTEM_ERLANG=1` 运行系统测试。这样，系统安装缺失会让任务失败，而不是跳过测试。Windows 任务运行 `TestWindows`，它包含两个 Windows 测试。Windows arm64 任务在 `windows-11-arm` 上运行 `TestArm64`，并设置 `E2E_REQUIRE_ARM64=1`，因此非 arm64 的运行环境会让任务失败，而不是跳过测试。

## mise 互操作测试

两个工作流都固定使用 mise 2026.12.22 和 vfox 1.1.1，在三个系统上做[双向测试](mise.md)：

1. `mise plugins link erlang-checkout "$GITHUB_WORKSPACE"` 让 mise 运行本次检出的代码，同时保留其内置的 `erlang` 后端。任务安装 `erlang-checkout@26.2.3`，用 `mise exec` 指定这个工具来运行 `erl`、编译并运行 `assets/hello.erl`，以及检查 `lists` 的文档块。
2. 任务把同一份代码打成 ZIP 加入 vfox，通过内置后端执行 `mise install erlang@28.1`，再执行 `vfox link --detect erlang -y`。只检查退出码不足以证明链接成功：`vfox info` 必须报告 `linked`，并且目标路径必须等于 `mise where erlang@28.1` 所指的实际目录。比较时只解析预期路径，这样误链到 `28` 或 `latest` 就会让测试失败。

Windows 上的第一步还会卸载通过 `mise link` 添加的版本，检查是否只移除了链接。第二步会清除 `MISE_DATA_DIR` 和 `XDG_DATA_HOME`。即使 mise-action 选择了其他盘符，也能测试默认的 `%LOCALAPPDATA%\mise` 目录。

## Go 套件

这些套件是 `tests/e2e` 中的 Go 测试。`common` 包含共享的辅助代码，`linux` 和 `windows` 包含各平台的套件。辅助代码有自己的单元测试。`go test -short ./...` 在不安装 Erlang/OTP 的情况下运行这些测试，Test Plugin 工作流运行的就是它。

## 在 Docker 中运行 Linux 套件

需要 Docker。镜像由 `tests/e2e/linux/Dockerfile` 构建。镜像中有构建工具和 vfox 1.1.1，但没有 Erlang/OTP；运行容器时，仓库以只读方式挂载进去。在仓库根目录执行：

```shell
docker build -t vfox-erlang-e2e:22.04 --build-arg UBUNTU_VERSION=22.04 tests/e2e/linux
docker run --rm -v "$PWD:/src:ro" -e E2E_REQUIRE_SYSTEM_ERLANG=1 vfox-erlang-e2e:22.04 sh -c 'apt-get update && apt-get install -y erlang-base && cd /src/tests/e2e && go test -v -timeout 90m -run TestLinux ./linux'
```

命令会安装 `erlang-base`，让系统测试有一份可以找到的安装。命令结束后容器会被删除。`TestLinux` 也会运行源码构建，这需要很长时间。

要缩短运行时间，用 `-run` 选择单个测试，例如 `-run 'TestLinuxSourceInstall'`。测试名称位于 `tests/e2e/linux` 包中。

Dockerfile 会按 Ubuntu 版本选择 wxWidgets 软件包：22.04 使用 `libwxgtk3.0-*`，24.04 使用 `libwxgtk3.2-*`。构建 24.04 镜像时加上 `--build-arg UBUNTU_VERSION=24.04`，并使用标签 `vfox-erlang-e2e:24.04`；`docker run` 命令相同，只需换成这个标签。

## Windows

请只在用完即可丢弃的 Windows 测试机上运行。即使使用临时 `VFOX_HOME`，官方安装器也会修改共享注册表项、文件关联和开始菜单快捷方式。Windows x64 测试需要 vfox 1.1.1 或更高版本，请在能从 `PATH` 找到 `cl.exe` 的 x64 Visual Studio 开发者 PowerShell 中运行：

```pwsh
cd tests/e2e
go test -v -timeout 90m -run TestWindows ./windows
```

x64 套件还会在 `版本 (x86)` 目录下安装并卸载与其他版本共用开始菜单文件夹的 OTP。测试只在子进程中设置 `Restricted`，并检查另一个版本的快捷方式仍然存在。另一个用例会占用版本目录，等卸载器删除 `erts-*` 后再释放目录并重试卸载。

测试会用 `--alias otp` 添加插件并安装 OTP 24.3.4.6，在卸载前后检查“已安装的应用”中带版本号的注册表项。在 CI 中设置 `VFOX_ASK_SKIP_WINDOWS_CLEANUP=otp@24.3.4.6` 时，vfox 1.1.1 必须取消卸载，支持原生选项的 vfox 则必须忽略该变量并正常清理。

测试还会禁止读取 `Uninstall.exe`，同时允许删除，检查 vfox 是否保留 SDK。另一个用例会写入其他编辑器的 `OpenWithProgids` 记录、另一份 OTP 的编译命令和自定义打开命令。卸载 SDK 并移除其图标后，这三项都必须保留。

[跳过清理的测试](windows.md#只为一份安装跳过清理)在 `windows-2025` 上使用 [vfox #1362](https://github.com/version-fox/vfox/pull/1362) 的固定构建，运行 `--skip-installer-cleanup`。`windows-2022` 使用 vfox 1.1.1 测试控制台确认：管道传入的 `S` 无效，`N` 取消，小写 `s` 等待超时，目录被占用和释放后分别按大写 `S` 确认。两次测试都检查是否只删除了目标目录、注册表项和快捷方式是否保留、另一份 OTP 能否运行，随后重新安装刚删除的版本，以便正常清理。

在 Windows arm64 机器上，设置 `E2E_REQUIRE_ARM64=1` 后运行 arm64 测试：

```pwsh
cd tests/e2e
$env:E2E_REQUIRE_ARM64 = "1"
go test -v -timeout 50m -run TestArm64 ./windows
```

除非 `VFOX_BIN` 指定了另一个可执行文件，否则 vfox 从 `PATH` 中查找。系统测试会把 Erlang/OTP 安装到 `%ProgramFiles%`。如果那里已经存在 Erlang/OTP 目录，测试会被跳过，因此不会覆盖已有的安装。

## 环境变量

| 变量 | 默认值 | 含义 |
| --- | --- | --- |
| `E2E_ERLANG_VERSION` | `26.2.3` | Linux 套件安装的版本。Windows x64 使用 25.3.2.12、28.1 和 26.2.3，Windows arm64 使用 28.5.0.8 |
| `E2E_PREBUILT_OS` | `/etc/os-release` 中的 `VERSION_ID`；在 22.04、24.04 和 26.04 以外的版本上，测试会被跳过 | 预编译套件使用的 Ubuntu 版本，例如 `ubuntu-22.04` |
| `E2E_REQUIRE_SYSTEM_ERLANG` | 未设置 | 设为 `1` 时，找不到系统 Erlang/OTP 会让 Linux 系统测试失败；否则测试被跳过 |
| `E2E_REQUIRE_ARM64` | 未设置 | 设为 `1` 时，Windows arm64 测试在非 arm64 的主机上失败；否则测试被跳过 |
| `E2E_REPO` | 从当前目录向上查找得到的插件根目录 | 插件根目录，其中包含 `metadata.lua` 和 `hooks/`。CI 和 Docker 镜像会设置它 |
| `VFOX_BIN` | `PATH` 中的 `vfox` | 被测试的 vfox 可执行文件 |
