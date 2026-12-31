//go:build windows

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

package windows

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"testing"

	"github.com/version-fox/vfox-erlang/tests/e2e/common"
)

// TestWindowsOfficialInstaller installs Erlang/OTP through the plugin and checks
// the runtime and shared Windows registrations across installs and removals.
func TestWindowsOfficialInstaller(t *testing.T) {
	if testing.Short() {
		t.Skip("the installer download is large; run without -short")
	}
	const version, newer = "25.3.2.12", "28.1"
	const restricted = "PSExecutionPolicyPreference=Restricted"
	plugin := common.PluginZip(t, t.TempDir())
	sb := common.NewSandbox(t)
	common.AddPlugin(t, sb, plugin, "erlang")
	root := func(v string) string {
		return filepath.Join(sb.VfoxHome, "cache", "erlang", "v-"+v, "erlang-"+v, "release")
	}

	common.InstallErlang(t, sb, version)
	common.UseGlobal(t, sb, version)

	common.AssertOTPRelease(t, sb, version)
	common.CompileAndRunCNode(t, sb, version)
	common.CompileAndRunHello(t, sb, version)
	common.AssertDocChunks(t, sb, version)
	checkRegistration(t, root(version), version, true)

	// This copy owns the app key, but NSIS would also delete another install's
	// shortcut by name. Only the two targets under the Unicode SDK should go.
	t.Run("shared menu", func(t *testing.T) {
		other := common.NewSandbox(t)
		other.VfoxHome = filepath.Join(other.Root, "uni-版本")
		common.AddPlugin(t, other, plugin, "erlang")
		common.InstallErlang(t, other, newer)
		menu := startMenuDir(newer)
		owned := []string{"Erlang.lnk", "Erlang Documentation.lnk"}
		for _, name := range owned {
			if _, err := os.Stat(filepath.Join(menu, name)); err != nil {
				t.Fatal(err)
			}
		}
		foreign := filepath.Join(menu, "Uninstall.lnk")
		if err := os.Link(filepath.Join(startMenuDir(version), "Erlang.lnk"), foreign); err != nil {
			t.Fatal(err)
		}
		defer os.Remove(foreign)
		common.VfoxWith(t, other.Env(restricted), other.Work, "uninstall", "erlang@"+newer)
		if _, err := os.Stat(foreign); err != nil {
			t.Errorf("another installation's shortcut disappeared: %v", err)
		}
		for _, name := range owned {
			if _, err := os.Stat(filepath.Join(menu, name)); !os.IsNotExist(err) {
				t.Errorf("expected %s to be removed, got %v", name, err)
			}
		}
	})

	// The newer install takes over the shared app key and file types. Removing
	// the first must still clear its own ERTS entry and Start menu shortcut.
	common.InstallErlang(t, sb, newer)
	checkRegistration(t, root(newer), newer, true)

	// Give each attempt its own console. Even after an explicit skip, vfox
	// must report a locked version directory and require fresh confirmation.
	bin, err := common.VfoxBinary()
	if err != nil {
		t.Fatal(err)
	}
	versionDir := filepath.Dir(filepath.Dir(root(newer)))
	ask := func(key, lockPath string) {
		t.Helper()
		if lockPath != "" {
			lock, err := os.Open(lockPath)
			if err != nil {
				t.Fatal(err)
			}
			defer lock.Close()
		}
		cmd := exec.CommandContext(t.Context(), os.Args[0], "-test.run=^TestConsoleUninstall$", "--",
			bin, "erlang@"+newer, key)
		cmd.Dir, cmd.Env = sb.Work, sb.Env(restricted)
		cmd.SysProcAttr = &syscall.SysProcAttr{CreationFlags: 0x10, HideWindow: true} // CREATE_NEW_CONSOLE
		out, err := cmd.CombinedOutput()
		t.Logf("console %s: %s", key, out)
		want := "was not confirmed"
		if key == "S" {
			want = "Skipping Windows installer cleanup for erlang@" + newer
		}
		if (err == nil) != (key == "S" && lockPath == "") || !strings.Contains(string(out), want) {
			t.Fatalf("unexpected uninstall result for %q with lock %q: %v", key, lockPath, err)
		}
		checkRegistration(t, root(newer), newer, true)
	}
	ask("N", "")
	ask("s", "") // Invalid key: let choice time out.
	ask("S", versionDir)
	ask("S", "")
	if _, err := os.Stat(versionDir); !os.IsNotExist(err) {
		t.Fatalf("version directory survived confirmed skip: %v", err)
	}
	common.AssertOTPRelease(t, sb, version)
	// Reinstall so the ordinary uninstall below cleans the records left behind.
	common.InstallErlang(t, sb, newer)
	common.VfoxWith(t, sb.Env(restricted), sb.Work, "uninstall", "erlang@"+version)
	checkRegistration(t, root(version), version, false)
	checkRegistration(t, root(newer), newer, true)
	common.AssertOTPRelease(t, sb, newer)

	// Hold the version directory open so NSIS can finish but vfox cannot
	// rename it. A retry must work even though erts-* is now gone.
	locked, err := os.Open(filepath.Dir(filepath.Dir(root(newer))))
	if err != nil {
		t.Fatal(err)
	}
	out, err := common.VfoxOutput(sb, "uninstall", "erlang@"+newer)
	locked.Close()
	if err == nil {
		t.Fatalf("expected the open directory to block removal:\n%s", out)
	}
	if dirs, err := filepath.Glob(filepath.Join(root(newer), "erts-*")); err != nil || len(dirs) != 0 {
		t.Fatalf("NSIS did not remove ERTS: %v %v\n%s", dirs, err, out)
	}
	if _, err := os.Stat(filepath.Join(root(newer), "Uninstall.exe")); err != nil {
		t.Fatal(err)
	}
	common.VfoxWith(t, sb.Env(restricted), sb.Work, "uninstall", "erlang@"+newer)
	checkRegistration(t, root(newer), newer, false)
}

func startMenuDir(version string) string {
	return filepath.Join(os.Getenv("ProgramData"), `Microsoft\Windows\Start Menu\Programs`,
		"Erlang OTP "+common.OTPMajor(version)+" (x64)")
}

func checkRegistration(t *testing.T, root, version string, present bool) {
	t.Helper()
	for _, key := range []string{
		`HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\Erlang OTP`,
		`HKLM\Software\Ericsson\Erlang`,
		`HKCR\ErlangSource\DefaultIcon`,
		`HKCR\ErlangHeader\DefaultIcon`,
		`HKCR\ErlangBeam\DefaultIcon`,
	} {
		out, err := commandOutput("reg.exe", "query", key, "/s", "/reg:32")
		found := strings.Contains(strings.ToLower(string(out)), strings.ToLower(root))
		if found != present || (present && err != nil) {
			t.Errorf("%s: expected reference to %s = %t, got %v\n%s", key, root, present, err, out)
		}
	}
	link := filepath.Join(startMenuDir(version), "Erlang.lnk")
	if _, err := os.Stat(link); (present && err != nil) || (!present && !os.IsNotExist(err)) {
		t.Errorf("%s: expected shortcut present = %t, got %v", link, present, err)
	}
}
