# 开发

[中文](development.md) | [English](../development.md)

本页面向修改插件的人：说明钩子的工作方式、代码的位置、需要运行的检查，以及发布流程。

## 插件的工作方式

vfox 会调用 `hooks/` 中的钩子：

| 钩子 | 文件 | 作用 |
| --- | --- | --- |
| `Available` | `hooks/available.lua` | 为 `vfox search` 返回[版本列表](#版本列表)。Windows 按当前架构筛选安装器。Linux 和 macOS 默认使用源码版本列表，设置 `USE_PREBUILT_OTP` 后使用预编译列表。无法读取列表或 Linux 配置不受支持时，钩子打印原因并返回 nil。 |
| `PreInstall` | `hooks/pre_install.lua` | 检查是否给出了版本号；除分支名（`master`、`maint`、`maint-<数字>`，以及在 macOS 上设置了 `USE_PREBUILT_OTP` 时的 `-latest` 分支名，如 `master-latest`）外，还检查版本列表中是否有该版本。返回下载地址和上游提供的 SHA-256：Linux 预编译包取自 `builds.txt`，发布的源码包取自 `SHA256.txt`。Windows 使用官方安装器：arm64 使用 32 位安装器（发布页面提供时），下载前先用 HEAD 请求检查。设置了 `USE_PREBUILT_OTP` 时，Linux 使用 Bob 的包，macOS 使用 erlef/otp_builds 的包。[源码构建](source-build.md)时，OTP 24 及更早版本优先使用发布的源码包。发布页的校验值不适用于标签或分支源码包。 |
| `PostInstall` | `hooks/post_install.lua` | 处理下载的内容。Windows 运行安装器；Linux 预编译包运行 OTP 自带的 `Install` 脚本；macOS 预编译包的文件被移入 `release/`；源码构建会先检查安装路径：路径中含有空格、制表符、换行符、单引号、双引号、美元符号或反引号时拒绝安装。PreInstall 已在下载前检查过该路径，这里是第二次检查。否则依次配置、构建、安装，并构建、安装文档块。 |
| `EnvKeys` | `hooks/env_keys.lua` | 把 `PATH` 设为 `release/bin`、`lib/erlang/bin` 和 `bin` 中第一个包含 `erl`（Windows 上为 `erl.exe`）的目录。目录是通过查找可执行文件找到的，所以源码构建、预编译安装和链接的安装都能工作。 |
| `Paths` | `hooks/paths.lua` | 返回同一份 OTP 安装中实际存在的 `usr/include` 和 `usr/lib` 目录。源码安装的这两个目录位于 `release/lib/erlang` 下。 |
| `PreUninstall` | `hooks/pre_uninstall.lua` | 在 Windows 上调用 `lib/uninstall.ps1` 核对归属并清理[安装器记录](windows.md#卸载)。`ctx.skipInstallerCleanup == true` 时跳过脚本。只有缺少该字段时才接受[控制台确认](windows.md#只为一份安装跳过清理)。取消或出错时停止卸载。vfox 会为链接的版本跳过此钩子。 |
| `PreUse` | `hooks/pre_use.lua` | 先匹配已安装的完整名称，再尝试带或不带 `OTP-` 的另一种写法。都未命中时返回 `nil`，由 vfox 处理前缀匹配和 `exec` 自动安装。 |
| `Detect` | `hooks/detect.lua` | 扫描 [链接已安装的 Erlang/OTP](link.md) 中列出的位置，为 `vfox link --detect` 找出已有的安装。扫描代码在 `lib/detect_erlang.lua` 中。 |

PreInstall 拒绝安装（例如版本名不在版本列表中，或源码构建的安装路径不能被 configure 处理）时，先打印原因，然后返回 nil。vfox 随后以「no installable runtime provided」停止安装，不打印堆栈回溯。版本列表无法读取，或 `USE_PREBUILT_OTP` 取值不受支持时，`Available` 也这样处理，`vfox search` 随后报告「plugin [Available] method error: no available version provided」。钩子抛出的错误之后会打印 Lua 堆栈回溯，因此拒绝只能以打印并返回 nil 的方式给出。PostInstall 仍然抛出路径拒绝，因为 vfox 会记录 PostInstall 正常返回的安装。

## 文件结构

```
.github/         CI 工作流和 Dependabot 设置，见其他工作流
hooks/           vfox 钩子，每个钩子一个文件
lib/             Lua 辅助代码、Windows 清理脚本和随插件发布的 Windows、macOS 校验值
tests/           离线 Lua 测试（tests/*_test.lua）和 Go 端到端套件（tests/e2e）
assets/          版本列表、hello.erl、cnode.c、get_all_otp_versions.py、图标和图片
website/         中英双语文档网站及其构建脚本
docs/            本文档；docs/zh-CN/ 存放中文页面
metadata.lua     插件名、版本、最低 vfox 版本（minRuntimeVersion）、canSkipInstallerCleanup 和 manifest 地址
Injection.lua    vfox 注入对象（如 RUNTIME）的类型提示，仅供编辑器使用，不要修改
.luarc.json      LuaLS 设置：Lua 5.1，以及全局变量 PLUGIN 和 RUNTIME
.licenserc.yaml  许可证头规则，许可证头文本定义在这里
stylua.toml      Lua 格式：120 列、4 个空格、LF 换行、优先使用双引号
ruff.toml        Python 检查和格式设置
```

## 检查

推送之前，先运行 CI 会运行的检查。除非命令中写了 `cd`，否则都在仓库根目录执行。

| 检查 | 命令 | 工作流 |
| --- | --- | --- |
| Lua 格式 | `stylua --check .` | Lint |
| Lua 类型 | `lua-language-server --check . --checklevel=Warning`（CI 通过 mise 运行 LuaLS 3.19.1） | Lint |
| 离线 Lua 测试 | 使用 vfox 1.1.0 运行 `vfox plugin test .`。每个 `tests/*_test.lua` 在各自的虚拟机中运行。 | Test Plugin |
| Go 格式 | `cd tests/e2e && gofmt -l .`（无输出表示所有文件格式正确） | Lint |
| Go vet | `cd tests/e2e && go vet ./... && GOOS=windows go vet ./...` | Lint |
| Go 单元测试 | `cd tests/e2e && go test -short ./...` | Test Plugin |
| Python | `ruff check .` 和 `ruff format --check .`（CI 固定 ruff 0.17.6） | Lint |
| 版本列表生成器 | 安装 `requests` 后，运行 `python3 -m unittest discover -s assets -v`。测试离线模拟 HTTP 响应。 | Test Plugin |
| 工作流文件 | `actionlint`（CI 固定 actionlint 1.7.12） | Lint |
| 许可证头 | `license-eye header check` | License |

CI 的离线测试继续使用 vfox 1.1.0。编译 `cnode.c` 的 [E2E 测试](e2e.md)使用 vfox 1.1.1 或更高版本提供的 `include-path` 和 `lib-path` 命令。macOS 预编译测试还会检查 `vfox exec erlang@26` 能否选中已安装的 `26.2.3`。

## 添加文件

源码文件需要 `.licenserc.yaml` 中定义的 Apache 许可证头。Markdown 和 JSON 文件不做检查。安装许可证工具：

```shell
go install github.com/apache/skywalking-eyes/cmd/license-eye@latest
```

然后运行 `license-eye header check` 找出缺少许可证头的文件，或运行 `license-eye header fix` 为它们添加许可证头。

## 在 vfox 中试用改动

`vfox plugin test .` 会针对工作区运行离线测试。要测试当前提交，可以像 macOS 上的 vfox 工作流一样使用本地压缩包。如果插件已经添加过，先移除：

```shell
git archive --format=zip --output=erlang.zip HEAD metadata.lua hooks lib
vfox remove erlang
vfox add --source "$PWD/erlang.zip" erlang
```

## 版本列表

每周运行的 `update_otp_versions` 工作流会执行 `assets/get_all_otp_versions.py` 并提交生成的列表。插件通过 jsDelivr 读取以下文件。

- `assets/versions.txt` 列出 erlang/otp 的源码标签。
- `assets/windows_versions.txt` 记录每个版本对应标签下的安装器。例如，`28.5.0.8 win32 win64` 表示该版本同时发布了 32 位和 64 位安装器。
- `assets/macos_prebuilt_versions.txt` 列出 erlef/otp_builds 发布的 macOS 预编译版本。

生成器会先读取所有发布页，再替换相应的 Windows 或 macOS 列表。任一页读取失败都会使工作流停止，避免发布残缺的列表。

生成器还会将 GitHub 提供的 Windows 安装器和 macOS 预编译包的 SHA-256 写入 `lib/otp_checksums.json`，只收录带版本号的文件。已有校验值发生变化时，工作流会停止更新，等待人工核对。`PreInstall` 从已安装的插件读取这个文件，因此用户更新插件后才能获得新增的校验值，在线列表无法覆盖已有值。

Linux 预编译搜索直接读取 Bob 为当前架构和所选 Ubuntu 发行版提供的 `builds.txt`。生成器仍会为旧版插件保留 ubuntu-20.04 的 `assets/prebuilt_versions.txt`。

## 网站

首次预览需要先生成视频和图片。[网站说明](../../website/README.md) 列出了 Node.js、FFmpeg 和字体依赖。后续只改翻译时可以直接运行 Python 构建。

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

中文页面在 `http://127.0.0.1:8080/`，英文页面在 `http://127.0.0.1:8080/en/`。构建时从 `metadata.lua` 读取插件版本和最低 vfox 版本。GitHub Pages 工作流会为 Pull Request 构建网站、部署 `main`，并在发布成功后刷新网站。预览服务器支持按字节范围请求视频，便于测试章节跳转。字幕编辑和视频生成步骤见 [website/README.md](../../website/README.md)。

## 发布

维护者从 Actions 页面发布：

1. 在默认分支上打开 **Actions → Plugin → Run workflow**。
2. 输入不带 `v` 前缀的稳定插件版本号，格式为 `X.Y.Z`。

共享工作流会更新 `metadata.lua`，创建版本提交和标签，并在本仓库中发布 ZIP 和 manifest。不需要本地标签，也不需要额外的发布令牌。

- Pull Request 只运行检查，PR 标题不会触发发布。
- 推送 `v*` 标签同样可以发布，前提是 `metadata.lua` 中的 `PLUGIN.version` 已经与标签一致。
- 发布失败时，重新运行原来失败的任务即可继续。
- 工作流使用 [version-fox/plugin-manifest-action](https://github.com/version-fox/plugin-manifest-action) 的共享 `@v1` 发布工具。更新该工具并不会发布本插件。包的约定和首次上线的要求记录在同一仓库中。

## 其他工作流

| 工作流 | 文件 | 作用 |
| --- | --- | --- |
| E2E | `e2e.yml` | Linux、Windows 与 Windows arm64 端到端套件，见 [E2E 测试](e2e.md) |
| E2E（macOS 与 mise） | `e2e_test_darwin.yaml`、`e2e_test_darwin_prebuilt.yaml`、`e2e_test_darwin_mise.yaml`、`e2e_test_linux_mise.yaml` | macOS 与 mise 套件，见 [E2E 测试](e2e.md) |
| Test Plugin | `test.yml` | 离线 Lua 钩子测试、Python 版本列表生成器测试和 Go 单元测试，见 [检查](#检查) |
| Lint | `lint.yml` | stylua、LuaLS、gofmt、go vet、ruff 和 actionlint，见 [检查](#检查) |
| License | `license.yml` | 许可证头检查，见 [添加文件](#添加文件) |
| Plugin | `publish.yaml` | 发布，见上文 |
| GitHub Pages | `pages.yaml` | 文档网站 |
| update_otp_versions | `update_otp_versions.yaml` | 每周更新版本列表 |
