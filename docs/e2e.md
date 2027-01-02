# End-to-end tests

[中文](zh-CN/e2e.md) | [English](e2e.md)

The end-to-end (E2E) tests install real Erlang/OTP versions with the plugin and check that they run. The install tests are the slowest checks, because a source build takes a long time. They are skipped in `-short` mode.

The Linux source and prebuilt tests, macOS prebuilt test and Windows x64 installer test also compile and run [a C node](../assets/cnode.c). They use `vfox include-path` for `ei.h` and `erl_nif.h` and link `libei.a` (`ei.lib` on Windows) directly from `vfox lib-path`.

## Suites

| Suite | Defined in | Runners | What it covers |
| --- | --- | --- | --- |
| Linux source build | `TestLinuxSourceInstall` in `tests/e2e/linux` | `ubuntu-22.04`, `ubuntu-24.04` | Builds `E2E_ERLANG_VERSION` from source with `MAKEFLAGS` set to all CPUs, runs `erl`, compiles and runs `assets/hello.erl` with `erlc`, and checks the documentation chunks |
| Linux prebuilt | `TestLinuxPrebuiltInstall` in `tests/e2e/linux` | `ubuntu-22.04`, `ubuntu-24.04` | Installs the Bob package for the Ubuntu release with `USE_PREBUILT_OTP`, using a numeric version so the `OTP-` prefix is covered, and checks the release |
| Linux system SDK | `TestLinuxSystemDetect` in `tests/e2e/linux` | `ubuntu-22.04`, `ubuntu-24.04` | Links the Erlang/OTP that the `erlang-base` package puts in `/usr/lib/erlang` with `vfox link --detect`, runs it, and checks that uninstalling the link keeps the system install |
| Linux link detection | `TestLinuxDetectSkipsErlThatCannotRun` in `tests/e2e/linux` | `ubuntu-latest`, in the Test Plugin workflow with `go test -short` | Lays out a mise-style install whose `bin/erl` is not executable, checks that `vfox link --detect` does not offer it, then sets the execute bit and checks that it is linked |
| Windows installer | `TestWindowsOfficialInstaller` in `tests/e2e/windows` | `windows-2022`, `windows-2025` | Checks `erl.exe`, `erlc.exe` and documentation for 25.3.2.12, then installs 28.1. Checks registrations and shortcuts after removing each version and runs 28.1 after removing 25.3.2.12. |
| Windows system SDK | `TestWindowsSystemDetect` in `tests/e2e/windows` | `windows-2022`, `windows-2025` | Installs 26.2.3 in `%ProgramFiles%`, links it with `vfox link --detect`, and checks that removing the link keeps the files, registrations and shortcut. |
| Windows arm64 installer | `TestArm64OfficialInstaller` and `TestArm64RefusesReleaseWithoutInstaller` in `tests/e2e/windows` | `windows-11-arm` | Installs 28.5.0.8 through the plugin, which downloads the 32-bit installer on arm64, then checks that `erl` runs as the 32-bit build (word size 4), compiles and runs `hello.erl`, and checks the documentation chunks. It also checks that 29.1.2, which has no 32-bit installer, is refused before the download |
| Darwin source build | `.github/workflows/e2e_test_darwin.yaml` | `macos-latest` | Builds from source on macOS, runs `erlc` and `erl`, and shows the documentation for `lists` |
| Darwin prebuilt | `.github/workflows/e2e_test_darwin_prebuilt.yaml` | `macos-latest` | Installs the erlef/otp_builds package with `USE_PREBUILT_OTP=true`, then runs `erlc` and `erl` |
| macOS mise | `.github/workflows/e2e_test_darwin_mise.yaml` | `macos-latest` | Builds from source through the checkout in mise, then links mise's own installation in vfox |
| Linux and Windows mise | `.github/workflows/e2e_test_linux_mise.yaml` | `ubuntu-24.04`, `windows-2025` | Runs the checkout in mise (Linux source build, Windows official installer), then links mise's own installation in vfox |

In `e2e.yml`, the Linux job runs the source and prebuilt tests first. It then installs `erlang-base` and runs the system test with `E2E_REQUIRE_SYSTEM_ERLANG=1`, so a missing system install fails the job instead of skipping the test. The Windows job runs `TestWindows`, which covers both Windows tests. The Windows arm64 job runs `TestArm64` on `windows-11-arm` with `E2E_REQUIRE_ARM64=1`, so a runner of another architecture fails the job instead of skipping the tests.

## mise interoperability

Both workflows pin mise 2026.12.22 and vfox 1.1.1. On all three systems they test [both directions](mise.md):

1. `mise plugins link erlang-checkout "$GITHUB_WORKSPACE"` makes mise use the checked-out code without replacing its built-in `erlang` backend. The job installs `erlang-checkout@26.2.3` and uses `mise exec` with that tool to run `erl`, compile and run `assets/hello.erl`, and check the documentation chunks for `lists`.
2. The job adds a ZIP of the same checkout to vfox, runs `mise install erlang@28.1` with the built-in backend, then runs `vfox link --detect erlang -y`. A successful exit alone is not enough: `vfox info` must report `linked` and the target must match the physical directory from `mise where erlang@28.1`. Only the expected path is resolved so that a link to `28` or `latest` fails the check.

On Windows, the first step also uninstalls a version added with `mise link` and checks that only the link disappears. The second step clears `MISE_DATA_DIR` and `XDG_DATA_HOME` to test the `%LOCALAPPDATA%\mise` default, even when mise-action selected a different drive.

## Go suites

The suites are Go tests in `tests/e2e`. `common` holds the shared helpers, and `linux` and `windows` hold the platform suites. The helpers have unit tests of their own. `go test -short ./...` runs those tests without installing Erlang/OTP, and it is what the Test Plugin workflow runs.

## Run the Linux suite in Docker

Docker is required. The image is built from `tests/e2e/linux/Dockerfile`. It holds the build tools and vfox 1.1.1, but no Erlang/OTP, and the repository is mounted read-only when the container runs. Run these commands from the repository root:

```shell
docker build -t vfox-erlang-e2e:22.04 --build-arg UBUNTU_VERSION=22.04 tests/e2e/linux
docker run --rm -v "$PWD:/src:ro" -e E2E_REQUIRE_SYSTEM_ERLANG=1 vfox-erlang-e2e:22.04 sh -c 'apt-get update && apt-get install -y erlang-base && cd /src/tests/e2e && go test -v -timeout 90m -run TestLinux ./linux'
```

The command installs `erlang-base`, so that the system test has an installation to find. The container is removed when the command ends. `TestLinux` also runs the source build, which takes a long time.

For a shorter run, select one test with `-run`, for example `-run 'TestLinuxSourceInstall'`. The test names are in the `tests/e2e/linux` package.

The Dockerfile picks the wxWidgets packages for the Ubuntu release: `libwxgtk3.0-*` on 22.04 and `libwxgtk3.2-*` on 24.04. To build the 24.04 image, pass `--build-arg UBUNTU_VERSION=24.04` and tag it `vfox-erlang-e2e:24.04`. The `docker run` command is the same, with that tag.

## Windows

Run these tests only on a disposable Windows machine. The official installer changes shared registry keys, file associations and Start menu shortcuts even with a temporary `VFOX_HOME`. For Windows x64, use vfox 1.1.1 or later and an x64 Visual Studio Developer PowerShell with `cl.exe` on `PATH`:

```pwsh
cd tests/e2e
go test -v -timeout 90m -run TestWindows ./windows
```

The x64 suite also installs and removes OTP under `版本 (x86)` with a shared Start menu folder. It sets `Restricted` only in the child process and checks that another copy's shortcut survives. A separate check holds the version directory open until the installer has removed `erts-*`, then closes it and retries the uninstall.

The suite installs OTP 24.3.4.6 with `--alias otp` and checks its versioned Installed apps entry before and after removal. In CI, `VFOX_ASK_SKIP_WINDOWS_CLEANUP=otp@24.3.4.6` must cancel removal on vfox 1.1.1. A host with the native option must ignore the variable and clean up normally.

The suite denies reads of `Uninstall.exe` while allowing deletion and checks that vfox keeps the SDK. It also adds another editor's `OpenWithProgids` entry, an external compiler and a custom open command. All three must survive removal of the SDK and its icons.

The [skip-cleanup test](windows.md#skip-cleanup-for-one-installation) uses `--skip-installer-cleanup` on `windows-2025` with the pinned build from [vfox #1362](https://github.com/version-fox/vfox/pull/1362). On `windows-2022`, vfox 1.1.1 exercises the console prompt: a piped `S` fails, `N` cancels, lowercase `s` times out and uppercase `S` confirms with and without a directory lock. Both runs check that only the requested directory disappears, the registrations and shortcuts remain and the other OTP installation runs. They then reinstall the removed version for normal cleanup.

On a Windows arm64 machine, run the arm64 tests with `E2E_REQUIRE_ARM64=1`:

```pwsh
cd tests/e2e
$env:E2E_REQUIRE_ARM64 = "1"
go test -v -timeout 50m -run TestArm64 ./windows
```

vfox is found on `PATH` unless `VFOX_BIN` names another binary. The system test installs Erlang/OTP into `%ProgramFiles%`. The test is skipped when Erlang/OTP directories already exist there, so it never installs over an existing installation.

## Environment variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `E2E_ERLANG_VERSION` | `26.2.3` | The version the Linux suites install. Windows x64 uses 25.3.2.12, 28.1 and 26.2.3. Windows arm64 uses 28.5.0.8 |
| `E2E_PREBUILT_OS` | The `VERSION_ID` from `/etc/os-release`; the test is skipped on releases other than 22.04, 24.04 and 26.04 | The Ubuntu release for the prebuilt suite, such as `ubuntu-22.04` |
| `E2E_REQUIRE_SYSTEM_ERLANG` | unset | Set to `1` to fail the Linux system test when no system Erlang/OTP is found. Otherwise the test is skipped |
| `E2E_REQUIRE_ARM64` | unset | Set to `1` to fail the Windows arm64 tests on a host that is not arm64. Otherwise they are skipped |
| `E2E_REPO` | The plugin root, found by walking up from the current directory | The plugin root, which holds `metadata.lua` and `hooks/`. CI and the Docker image set it |
| `VFOX_BIN` | `vfox` on `PATH` | The vfox binary under test |
