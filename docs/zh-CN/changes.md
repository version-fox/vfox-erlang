# 变更记录

[中文](changes.md) | [English](../changes.md)

本文件按发布版本记录用户能察觉到的变化。已发布版本的发布说明以 [GitHub Releases](https://github.com/version-fox/vfox-erlang/releases) 为准。版本号后的日期是对应 GitHub Release 的发布日期（UTC）。

## 未发布

### 新增

- 在 Windows 上，`vfox uninstall --skip-installer-cleanup` 可以[按完整名称删除一份 OTP 安装](windows.md#只为一份安装跳过清理)，跳过安装器清理。使用支持此选项的 vfox 时，插件会忽略 `VFOX_ASK_SKIP_WINDOWS_CLEANUP`。旧版 vfox 和 mise 仍保留控制台确认。

## 1.2.12（2027-01-01）

### 修复

- Windows 安装器支持含圆括号的 SDK 路径，例如 `C:\tools (x86)`。
- 在 Windows 上，vfox 和 mise 会清理待卸载 OTP 的注册表项和快捷方式，包括 OTP 24 及更早版本带版本号的卸载项。第三方文件关联会保留。无法读取卸载器时停止卸载。卸载链接的版本只移除链接。（#101）
- 在 Windows 上，`vfox link --detect erlang` 默认从 `%LOCALAPPDATA%\mise` 查找 mise 安装的版本，链接指向实际版本目录，不随别名变化。（#102）
- 检测时会使用 mise 自定义安装目录，支持以 `~` 开头的路径。

### 新增

- 可以用 `VFOX_ASK_SKIP_WINDOWS_CLEANUP` 请求[在控制台确认](windows.md#只为一份安装跳过清理)，删除指定的 OTP 安装并跳过 Windows 记录清理。
- 使用 vfox 1.1.1 或更高版本时，`vfox include-path` 和 `vfox lib-path` 会从 `erl` 所在的同一份 OTP 安装中查找[头文件和库目录](versions.md#头文件和库)。（#100）
- Linux、macOS 和 Windows 的 CI 现在用 mise 2026.12.22 测试本次检出的插件，并核对 vfox 链接到的 mise 原生 OTP 安装目录。（#103）

## 1.2.11（2026-12-30）

### 安全修复

- 插件内置了 130 个 Windows 安装器和 146 个 macOS 预编译包的 SHA-256 校验值。校验不匹配时，vfox 会停止安装。对于没有内置校验值的二进制包（包括 macOS 分支构建），vfox 仍会发出警告并跳过校验，继续安装。
- 插件会拒绝不安全的版本名，并在启动 Windows 安装器前检查 SDK 路径。Windows 路径仍可包含空格。
- 从源码构建时，`OTP_CONFIGURE_ARGS` 只接受用空格分隔的普通参数，`DOC_TARGETS` 只接受目标名。请在调用 vfox 前展开变量。两个设置都不接受 Shell 表达式，`DOC_TARGETS` 也不接受 `make` 选项。（#99）

## 1.2.10（2026-12-30）

### 修复

- 从源码安装 OTP 24 及更早版本时，插件优先使用发布页提供的源码包。如果标签源码缺少 `configure`，插件会先运行 `./otp_build autoconf`。（#68）
- 解压 `otp_src_<版本号>.tar.gz` 之前，vfox 会用同一发布页的 `SHA256.txt` 校验源码包。该文件返回 HTTP 404 时，vfox 会警告并继续安装。其他读取错误、校验条目缺失、格式有误、条目重复或校验值不匹配都会使安装停止。（#96）
- Linux 预编译安装会把最终目录传给 OTP 安装脚本，使 OTP 24 及更早版本的启动器能找到运行时。（#69）
- Windows 搜索只列出提供了对应架构安装器的版本。（#70）
- 在 Windows 上，`vfox install erlang@28.0 --as myotp` 会在 `myotp` 的安装目录中运行 28.0 的安装器。（#95）
- `vfox use` 支持通过前缀选择已安装的版本。vfox 1.1.1 的 `exec` 也能匹配前缀，并且可以自动安装缺少的版本。（#71）
- 在 Linux 和 macOS 上，mise 更新别名后，自动检测建立的链接仍指向原来的 OTP 目录。（#72）
- 多个发行版共用同一目录时，自动检测按 `start_erl.data` 识别正在使用的发行版。（#73）
- 链接共享前缀时优先将 Erlang 专用目录加入 `PATH`，不改变无关命令的查找顺序。（#74）
- 支持把多个 `DOC_TARGETS` 目标完整传给文档构建与安装步骤。（#75）
- 排障指南适用于 vfox 已清理失败安装目录的情况。（#76）
- GitHub API 分页请求失败时停止更新，防止不完整的列表覆盖原有 macOS 版本清单。（#77）
- [链接指南](link.md)说明了 `vfox link --detect erlang` 只会询问一次是否链接整个列表，并介绍了如何只链接其中一个版本。（#86）
- 在网站上连续复制命令时，复制提示只显示最后一次点击的结果。（#85）

### 新增

- [双语安装指南](https://version-fox.github.io/vfox-erlang/)介绍了五种安装方式，并提供带字幕和可选配乐的演示视频，可按章节分享链接。

## 1.2.9（2026-12-24）

### 修复

- 默认版本列表也按数字排序并优先显示正式版，确保有正式版时 `erlang@latest` 不会选中候选版。（#63）
- 源码构建的安装路径检查考虑 `storage.sdkPath`，拒绝时提示应修改的配置项。如果无法获取实际配置，则在 PostInstall 中检查真实安装路径。（#64）

## 1.2.8（2026-11-25）

### 修复

- 安装路径含空格，或含 OTP 的 configure 无法处理的其他字符的源码构建，会在下载之前被拒绝，拒绝原因之后不再打印 Lua 堆栈回溯。之前该拒绝来自 PostInstall，在压缩包下载并解压之后才发生，其后仍有堆栈回溯。安装路径为 `<VFOX_HOME>/cache/erlang/v-<版本号>/erlang-<版本号>`；未设置 VFOX_HOME 时，路径位于用户主目录下的 vfox 目录中，即存在 `~/.version-fox` 时为它，否则为 `~/.vfox`。（#56）
- 当 `USE_PREBUILT_OTP` 取值不是受支持的 Ubuntu 版本，或版本列表无法读取时，`vfox search erlang` 只打印一次原因，之后不再打印 Lua 堆栈回溯。原因前不再多出第二个 `plugin [Available] method error:` 前缀。之后搜索报告 `plugin [Available] method error: no available version provided`，并以状态码 1 退出。（#55）

## 1.2.7（2026-11-24）

### 修复

- 被拒绝的安装只打印拒绝原因，之后不再打印 Lua 堆栈回溯。这涵盖 PreInstall 做出的拒绝：缺少版本号、`USE_PREBUILT_OTP` 取值不是受支持的 Ubuntu 版本、版本名不在版本列表中、Windows arm64 上没有对应的构建，以及不支持的 macOS 架构。安装路径含空格，或含 OTP 的 configure 无法处理的其他字符的源码构建，仍会在拒绝原因之后打印堆栈回溯。（#53）

### 变更

- 在 Windows 上，`erlang@OTP-<版本号>` 和 `erlang@<版本号>` 是同一个正式版。两者都记为 `<版本号>`，与 Linux 预编译安装一致，因此安装另一种写法会提示已安装。这一改动随 1.2.6 发布（#50），但 1.2.6 的记录没有列出它。参见 [troubleshooting.md](troubleshooting.md)。

## 1.2.6（2026-11-24）

### 修复

- Linux 预编译安装会在解压前，用 Bob 的 `builds.txt` 为该构建发布的 SHA-256 校验压缩包（`Verifying checksum ...`）。之前插件只读取索引的名字列，没有把校验和交给 vfox，因此即使索引中有值，安装也会打印 `Checksum is not provided`。索引行没有 SHA-256 的构建仍然会安装，并打印该警告。参见 [prebuilt.md](prebuilt.md)。
- 在 Windows arm64 上，安装会使用 32 位安装器 `otp_win32_<版本号>.exe`（发布页面提供它时）。Erlang/OTP 29.x 只发布 64 位安装器：对这些版本，安装现在会在下载前停止，并提示 Erlang/OTP 没有适用于 Windows arm64 的构建。之前它会请求 32 位安装器，并在下载时失败，报 `source file not found`。CI 在 Windows arm64 上用 Erlang/OTP 28.5.0.8 检查过 32 位安装器，其他版本尚未在 arm64 上测试。参见 [windows.md](windows.md)。（#48、#49）
- 在 Windows 上，`erlang@OTP-<版本号>` 会安装该版本。之前下载地址的标签是 `OTP-OTP-<版本号>`，安装在下载时失败。

## 1.2.5（2026-11-23）

### 修复

- 版本列表中没有某个版本名时，拒绝提示之前总是给出 `vfox search erlang`，它列出的是源码版本。现在如果设置了 `USE_PREBUILT_OTP`（Linux 或 macOS），提示会给出 `USE_PREBUILT_OTP=<取值> vfox search erlang`，即列出预编译版本的命令。源码版本列表中有预编译安装会拒绝的名字，例如 Ubuntu 24.04 上的 `17.0`。

## 1.2.4（2026-11-22）

### 修复

- 名字以 `latest` 结尾、且版本列表中没有的版本，会在下载之前被拒绝，与其他不在列表中的名字相同。只有 macOS 预编译的分支名 `master-latest`、`maint-latest` 和 `maint-<number>-latest` 会跳过列表检查，且需要设置 `USE_PREBUILT_OTP`。之前在 Linux 上以及 macOS 源码构建中，`erlang@master-latest` 和 `erlang@maint-<number>-latest` 也会跳过检查，然后在下载时失败。
- 源码构建在安装路径包含制表符或换行符时，也会在 `configure` 启动之前停止。与空格一样，`configure` 中未加引号的 `cd ${PWD}` 会在制表符或换行符处把路径切开。之前路径中的制表符会让 `configure` 报 `cannot find sources` 并失败。请把 `VFOX_HOME` 设为不含制表符或换行符的路径。

## 1.2.3（2026-11-22）

### 修复

- 在 Linux 上把 `USE_PREBUILT_OTP` 设为不支持的值（例如 `ubuntu-99.04`）时，`vfox install` 只报告该值的错误。之前它先报告「无法读取版本列表」，然后 `PreInstall` 又报告一次相同的错误。
- 名字以 `latest` 结尾、且版本列表中没有的版本，会在下载之前被拒绝，与其他不在列表中的名字相同。只有 macOS 分支名 `master-latest`、`maint-latest` 和 `maint-<number>-latest` 会跳过列表检查。之前 `erlang@foo-latest` 会先从 GitHub 下载，然后才失败。
- 源码构建在安装路径包含空格时，会在 `configure` 启动之前停止。OTP 的 `configure` 会执行一条未加引号的 `cd ${PWD}`，空格会让它的时间戳检查失败。1.2.1 中「路径含空格时也能正常工作」的记录只对预编译安装成立。请把 `VFOX_HOME` 设为不含空格的路径。
- 安装失败时的提示写作「required utilities」，之前拼写为「required utilties」。

### 变更

- 搜索缓存有效时，`vfox search` 会显示缓存的列表，无论 `USE_PREBUILT_OTP` 是什么值。缓存有效期间 vfox 不会调用插件，因此插件无法检查该值。在 Linux 上，`vfox install` 仍会检查它。见 [prebuilt.md](prebuilt.md)。

## 1.2.2（2026-11-22）

### 修复

- `vfox install` 在下载之前拒绝版本列表中没有的版本名，例如 `erlang@28` 或 `erlang@OTP-99.9`。报错信息会指向 `vfox search erlang`。分支（`master`、`maint-27` 以及以 `-latest` 结尾的名字）不在列表中，不做检查。无法读取列表时，安装会在没有检查的情况下继续。正式版本列表和 macOS 列表每周更新一次，在上次更新之后发布的版本，列表包含它之前会被拒绝。
- `vfox link --detect erlang` 只列出 `bin/erl` 能够运行的安装。之前 `erl` 不可执行的安装会被列出，然后链接失败。
- 源码构建在安装路径包含单引号、双引号、美元符号或反引号时，会在 `configure` 之前停止。OTP 的 `configure` 无法处理这些字符；单引号会让构建在约半分钟后失败。请把 `VFOX_HOME` 设为其他路径。

## 1.2.1（2026-11-22）

### 新增

- 双语文档网站，源文件位于 `website/`，通过 GitHub Pages 发布。见 [website/README.md](../../website/README.md)。
- 面向 mise 用户的端到端工作流（Linux 和 macOS），通过 mise 的 vfox 后端安装。见 [mise](mise.md)。
- 通过 `Detect` 钩子和 `vfox link --detect` 扫描系统中已安装的 Erlang/OTP，需要 vfox 1.1.0 或更高版本。见 [链接已安装的 Erlang/OTP](link.md)。
- 用 Go 编写的 Ubuntu 与 Windows 端到端套件，以及 Linux 测试容器（`tests/e2e/linux/Dockerfile`）。见 [E2E 测试](e2e.md)。
- Lua 离线单元测试（`tests/*_test.lua`）。
- lint 与格式检查工作流（stylua、LuaLS、gofmt、go vet、ruff、actionlint）、离线测试工作流，以及许可证头检查工作流（SkyWalking Eyes）。
- Dependabot 对 GitHub Actions 版本的自动更新，以及 stylua、ruff、LuaLS 的配置（`stylua.toml`、`ruff.toml`、`.luarc.json`）。
- `docs/` 与 `docs/zh-CN/` 下的双语文档。
- `opencode.jsonc` 中的权限放行。
- `.gitattributes`（统一使用 LF 换行）。
- Linux 的 `USE_PREBUILT_OTP` 接受 `ubuntu-26.04`。Bob 为 amd64 和 arm64 发布了它的 OTP 构建。

### 变更

- 发布使用共享的插件工作流：在默认分支上打开 **Actions → Plugin → Run workflow**，或推送版本号与 `metadata.lua` 一致的 `v*` 标签。Pull Request 的标题不再触发发布。见 [发布](development.md#发布)。
- Windows 安装器调用去掉了只属于 PowerShell 的 `-Wait -PassThru` 参数。
- README 与文档重写为中英双语。
- `metadata.lua` 插件描述中的拼写错误 `Uinx` 改为 `Unix`。
- 设置 `USE_PREBUILT_OTP` 后，Windows 的版本列表不再变化；Windows 始终使用官方安装器。
- Linux 上设置 `USE_PREBUILT_OTP` 后，`vfox search` 在搜索时读取 Bob 为所选发行版和本机架构发布的 `builds.txt` 索引，不再使用每周生成的列表，因此 arm64 机器看到的是 arm64 的构建。
- Linux 上设置 `USE_PREBUILT_OTP` 后，`vfox search` 像其他列表一样显示不带 `OTP-` 前缀的正式版，例如 `29.1.2`。两种写法安装的是同一个构建。
- Linux 上设置 `USE_PREBUILT_OTP` 后，无论输入哪种写法，安装名都是 `29.1.2`，因此安装另一种写法时会提示已安装。以 1.2.0 或更早版本安装的 `OTP-29.1.2` 保留原名；`vfox install` 不认得它，会重新安装同一版本。

### 修复

- Linux 预编译安装数字版本（如 `26.2.3`）时，向 builds.hex.pm 请求的地址缺少 `OTP-` 前缀，返回 404。
- `pre_install` 在版本为空时先拼接字符串，报出的错误不友好。
- `post_install` 的 `print` 把 `%s` 原样输出，并去掉了无意义的 `sleep 3`。
- 源码构建与预编译安装会给安装路径加引号，路径含空格时也能正常工作；Windows 安装器路径同样加了引号。
- `pre_use` 对未安装的版本不做检查，直接崩溃，而不是给出提示。
- 下载版本列表失败时没有错误处理。
- Windows 上 `EnvKeys` 总是把 `release\bin` 放进 `PATH`。链接的系统安装把 `bin` 放在根目录，因此找不到 `erl`。
- `update_otp_versions` 工作流的提交作者名拼接错误，`github-actions[bot]` 重复出现。
- `get_all_otp_versions.py` 只检查了最后一次 GitHub API 响应的状态码。
- 源码构建的 `master` 与 `maint-<N>` 之前从 `refs/tags/` 下载归档，返回 404；现在改为 `refs/heads/`。
- 源码构建时若输入已带 `OTP-` 前缀（如 `OTP-26.2.3`），之前会变成 `OTP-OTP-26.2.3` 并返回 404；现在不再重复添加。
- Linux 上设置 `USE_PREBUILT_OTP` 后，`vfox search` 对每个 Ubuntu 版本都列出 ubuntu-20.04 的构建，因此只存在于较新版本的构建（如 ubuntu-24.04 上的 `OTP-29.1.2`）缺失。现在列表来自所选版本的构建。
- `vfox search` 遇到不支持的 `USE_PREBUILT_OTP` 值（如 `ubuntu-99.04`）时仍会列出构建，而不是报错。现在与 `vfox install` 一样，给出支持的取值。
- 空的 `USE_PREBUILT_OTP` 视为未设置，会从源码构建。
- 设置 `USE_PREBUILT_OTP` 后，在 macOS 或 Linux 上 `vfox install erlang@latest` 会安装一个分支（`master`，macOS 上是 `master-latest`），因为分支名排在列表最前。现在最新的正式版排在最前，其次是候选版，最后是分支。
- `vfox use` 接受已安装版本的另一种写法：以 `OTP-29.1.2` 安装的版本可以用 `29.1.2` 使用，反之亦然，不再报告“未安装”。

### 移除

- 根目录的 `DEVELOPMENT.md`，内容已并入 [开发](development.md)。
- `e2e_test_linux.yaml`、`e2e_test_linux_prebuilt.yaml` 和 `e2e_test_windows.yaml`，由 `e2e.yml` 取代。

## 1.2.0（2025-07-14）

### 新增

- macOS 预编译安装。在 macOS 上设置 `USE_PREBUILT_OTP` 时，插件安装 [erlef/otp_builds](https://github.com/erlef/otp_builds) 为本机架构发布的构建（#13）。`vfox search erlang` 列出 macOS 预编译版本。见 [预编译](prebuilt.md)。
- README 增加了 macOS 预编译安装的说明，并显示预编译工作流的 CI 徽章。

### 移除

- `.tool-versions` 文件。它把本插件开发用的 Erlang/OTP 固定为 25.3.2.10。

## 1.1.0（2025-01-26）

### 新增

- Linux 预编译安装。把 `USE_PREBUILT_OTP` 设为 Ubuntu 版本（从 `ubuntu-14.04` 到 `ubuntu-24.04`）时，插件下载 [Bob](https://builds.hex.pm) 为该版本发布的构建，并运行 OTP 自带的 `Install` 脚本，而不再编译（#8）。`vfox search erlang` 列出预编译版本。1.2.1 之前，数字版本（如 `26.2.3`）的下载返回 404，1.2.1 修复了这个问题。
- README 增加了预编译安装的说明，以及加快源码构建的提示（如 `MAKEFLAGS=-j8`）。

## 1.0.1（2024-05-14）

### 修复

- 构建并安装 Erlang/OTP 的文档块，因此 Erlang Shell 中的 `h(list).` 能显示文档（问题 #4）。

## 1.0.0（2024-05-12）

### 新增

- Windows 安装。`vfox install erlang@25.3.2.12` 会从 [Erlang/OTP 发布页](https://github.com/erlang/otp/releases)下载官方安装器（`otp_win64_<版本号>.exe` 或 `otp_win32_<版本号>.exe`），静默安装到该版本的 `release` 目录（#3）。
- 版本列表包含 `25.3.2.12` 这类四段式 Windows 版本。`vfox search erlang` 按降序列出 438 个名字；之前为 98 个。

### 变更

- README 增加了 logo 和 Windows 安装步骤。

## 0.4.1（2024-04-25）

### 修复

- `metadata.lua` 中的版本号为 0.4.1。0.4.0 仍记录为 0.3.0。

## 0.4.0（2024-04-25）

### 新增

- `DOC_TARGETS` 选择要构建的文档目标。默认仍为 `chunks`，因此默认构建不变。
- README 说明了默认的文档构建，以及如何用 `OTP_CONFIGURE_ARGS` 传入 configure 参数。

### 变更

- 环境变量 `OTP_COMPILE_ARGS` 改名为 `OTP_CONFIGURE_ARGS`，旧名不再读取。
- `vfox search erlang` 列出 98 个名字，之前为 28 个。
- 仓库迁移到 `version-fox` 组织（#1）。安装命令、版本列表和更新清单都指向 `version-fox/vfox-erlang`。

## 0.3.0（2024-04-03）

### 变更

- `metadata.lua` 中的版本号为 0.3.0；0.1 和 0.2 记录为 0.0.1。
- 更新清单指向本插件的发布清单，不再指向插件模板的清单。

## 0.2（2024-04-03）

插件代码与 0.1 相同，标签指向同一个提交。

## 0.1（2024-04-01）

### 新增

- 首个版本。在 Linux 和 macOS 上，插件从 `OTP-<版本号>` 标签的源码压缩包安装 Erlang/OTP，命令为 `vfox install erlang@<版本号>`，并构建文档块。
- `vfox search erlang` 列出 `assets/versions.txt` 中的版本。
- `OTP_COMPILE_ARGS` 把参数传给 `./configure`。
