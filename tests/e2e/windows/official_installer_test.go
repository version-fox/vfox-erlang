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
	"path/filepath"
	"strings"
	"testing"

	"github.com/version-fox/vfox-erlang/tests/e2e/common"
)

// TestWindowsOfficialInstaller installs Erlang/OTP through the plugin and checks the
// runtime and the shared Windows registrations across two installs and removals.
func TestWindowsOfficialInstaller(t *testing.T) {
	if testing.Short() {
		t.Skip("the installer download is large; run without -short")
	}
	const version, newer = "25.3.2.12", "28.1"
	sb := common.NewSandbox(t)
	common.AddPlugin(t, sb, common.PluginZip(t, t.TempDir()), "erlang")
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

	// The second install takes over the shared app key and file types. Removing
	// the first must still clear its own ERTS entry and Start menu shortcut.
	common.InstallErlang(t, sb, newer)
	checkRegistration(t, root(newer), newer, true)
	common.Vfox(t, sb, "uninstall", "erlang@"+version)
	checkRegistration(t, root(version), version, false)
	checkRegistration(t, root(newer), newer, true)
	common.AssertOTPRelease(t, sb, newer)
	common.Vfox(t, sb, "uninstall", "erlang@"+newer)
	checkRegistration(t, root(newer), newer, false)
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
	link := filepath.Join(os.Getenv("ProgramData"), `Microsoft\Windows\Start Menu\Programs`,
		"Erlang OTP "+common.OTPMajor(version)+" (x64)", "Erlang.lnk")
	if _, err := os.Stat(link); (present && err != nil) || (!present && !os.IsNotExist(err)) {
		t.Errorf("%s: expected shortcut present = %t, got %v", link, present, err)
	}
}
