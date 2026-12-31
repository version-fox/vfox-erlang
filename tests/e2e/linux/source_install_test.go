//go:build linux

// Copyright 2026 vfox-erlang contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

package linux

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/version-fox/vfox-erlang/tests/e2e/common"
)

// TestLinuxSourceInstall builds Erlang/OTP from source through the plugin, then
// checks the runtime with erl, erlc and the EEP-48 doc chunks. The build takes a
// long time, so the test is skipped in -short mode.
func TestLinuxSourceInstall(t *testing.T) {
	if testing.Short() {
		t.Skip("source builds take a long time; run without -short")
	}
	t.Run("bootstrap and documentation targets", checkSourceCommands)
	t.Run("build and run OTP", buildSourceOTP)
}

func buildSourceOTP(t *testing.T) {
	version := erlangVersion()
	sb := common.NewSandbox(t)
	// Issue #64: a clean SDK override makes a space in VFOX_HOME irrelevant to
	// configure. A bad override must be refused before any download starts.
	sb.VfoxHome = filepath.Join(sb.Root, "vfox home")
	badSDK := filepath.Join(sb.Root, "sdk dir")
	cleanSDK := filepath.Join(sb.Root, "sdk")
	for _, dir := range []string{sb.VfoxHome, badSDK, cleanSDK} {
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	common.AddPlugin(t, sb, common.PluginZip(t, t.TempDir()), "erlang")
	common.Vfox(t, sb, "config", "storage.sdkPath", badSDK)
	out, err := common.VfoxOutput(sb, "install", "-y", "erlang@master")
	if err == nil || !strings.Contains(out, "Set storage.sdkPath") || strings.Contains(out, "Download Erlang/OTP from") {
		t.Fatalf("bad storage override must be refused before download: %v\n%s", err, out)
	}
	common.Vfox(t, sb, "config", "storage.sdkPath", cleanSDK)

	flags := common.MakeFlags()
	t.Logf("building erlang@%s from source with MAKEFLAGS=%s", version, flags)
	common.InstallErlang(t, sb, version, "MAKEFLAGS="+flags)
	common.UseGlobal(t, sb, version)

	common.AssertOTPRelease(t, sb, version)
	common.CompileAndRunCNode(t, sb, version)
	common.CompileAndRunHello(t, sb, version)
	common.AssertDocChunks(t, sb, version)
}

// A small source tree exercises the actual shell and make argument boundaries.
// OTP tag snapshots can require bootstrapping before configure is available.
func checkSourceCommands(t *testing.T) {
	sb := common.NewSandbox(t)
	write := func(name, contents string) {
		t.Helper()
		if err := os.WriteFile(filepath.Join(sb.Work, name), []byte(contents), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	write("otp_build", `#!/bin/sh
set -eu
test "$1" = autoconf
printf '%s\n' '#!/bin/sh' 'echo configure >> steps' > configure
chmod +x configure
`)
	write("Makefile", `all install:
	@echo "$@" >> steps
docs install-docs:
	@echo "$@ $(origin DOC_TARGETS): $(DOC_TARGETS)" >> steps
`)
	input := fmt.Sprintf(`{"sdkInfo":{"erlang":{"path":%q,"version":"23.3.4"}}}`, sb.Work)
	common.VfoxWith(t, sb.Env("DOC_TARGETS=html chunks", "OTP_CONFIGURE_ARGS="), sb.Work,
		"plugin", "run", "--offline", "--input", input, common.MustRepoRoot(t), "PostInstall")
	got, err := os.ReadFile(filepath.Join(sb.Work, "steps"))
	if err != nil {
		t.Fatal(err)
	}
	want := "configure\nall\ninstall\ndocs command line: html chunks\ninstall-docs command line: html chunks\n"
	if string(got) != want {
		t.Fatalf("source build steps = %q, want %q", got, want)
	}
}
