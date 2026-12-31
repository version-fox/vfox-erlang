# mise

[中文](mise.md) | [English](../mise.md)

[mise](https://mise.jdx.dev/) 可以通过 vfox 插件安装工具，使用它的 `vfox` 后端。本插件支持这个后端，因此可以用 mise 安装并选择 Erlang/OTP。

## 安装并选择版本

从 GitHub 获取插件并选择全局版本：

```shell
mise use -g vfox:version-fox/vfox-erlang@26.2.3
```

用选定的版本运行命令：

```shell
mise exec -- erl -version
mise exec -- erl -noshell -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().'
```

要编译并运行本仓库中的示例模块，把 `assets/hello.erl` 复制到工作目录，然后执行：

```shell
mise exec -- erlc hello.erl
mise exec -- erl -noshell -s hello hello_world -s init stop
```

## 在 mise 中运行本地插件

`erlang` 是 mise 内置后端的名称，因此要用另一个名字链接本地插件。在仓库根目录执行以下命令即可测试工作区中的代码，不会更改全局选用的版本：

```shell
mise plugins link erlang-checkout "$PWD"
mise install erlang-checkout@26.2.3
mise exec erlang-checkout@26.2.3 -- erl -version
```

## 在 vfox 中使用 mise 原生安装的版本

先在 vfox 中添加 Erlang 插件，再通过 mise 的**内置** `erlang` 后端安装，让 vfox [检测并链接该安装](link.md)。`-y` 会接受所有检测到的安装，想先查看列表请去掉它。

```shell
mise install erlang@28.1
mise where erlang@28.1
vfox link --detect erlang -y
vfox info --json erlang@28.1
```

检查 `origin` 是否为 `linked`，以及 `target` 是否为 `mise where` 所指的实际目录，而不是 `28` 或 `latest`。如果设置了 `MISE_DATA_DIR` 或 `XDG_DATA_HOME`，运行 vfox 时请保留相同的设置。

## 构建参数

插件在安装版本时读取构建相关的环境变量，所以要在执行 `mise install` 或 `mise use` 的同一个 Shell 中设置它们：

```shell
export MAKEFLAGS=-j4
mise use -g vfox:version-fox/vfox-erlang@26.2.3
```

各个变量的含义见 [源码构建](source-build.md)。

## 说明

- [CI](e2e.md) 使用 mise 2026.12.22 和 vfox 1.1.1 做双向测试。本地插件在 Linux 和 macOS 上从源码构建，在 Windows 上运行官方安装器。
- mise 如何运行 vfox 插件，见 [mise 的 vfox 后端文档](https://mise.jdx.dev/dev-tools/backends/vfox.html)。
