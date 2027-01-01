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
	"os"
	"path/filepath"
	"runtime"
	"testing"

	"github.com/version-fox/vfox-erlang/tests/e2e/common"
)

// TestLinuxPrebuiltInstall installs a prebuilt Erlang/OTP from builds.hex.pm
// with USE_PREBUILT_OTP. It uses a numeric version, so it also covers the
// OTP- prefix that the download URL needs. The download is large, so the test
// is skipped in -short mode.
func TestLinuxPrebuiltInstall(t *testing.T) {
	if testing.Short() {
		t.Skip("prebuilt download is large; run without -short")
	}
	osRelease := prebuiltOSRelease(t)
	versions := []string{erlangVersion()}
	// OTP 25+ can infer its root and masks a missing final directory in Install.
	// Bob has this older build for both amd64 CI images, but not Ubuntu 26.04.
	const legacy = "24.3.4.17"
	if runtime.GOARCH == "amd64" && (osRelease == "ubuntu-22.04" || osRelease == "ubuntu-24.04") && versions[0] != legacy {
		versions = append(versions, legacy)
	}
	for _, version := range versions {
		t.Run(version, func(t *testing.T) {
			sb := common.NewSandbox(t)
			common.AddPlugin(t, sb, common.PluginZip(t, t.TempDir()), "erlang")
			if version == legacy {
				// The directory passes through both sh and the Install script's sed replacement.
				root := filepath.Join(sb.Root, "OTP &; packages")
				if err := os.Mkdir(root, 0o755); err != nil {
					t.Fatal(err)
				}
				common.Vfox(t, sb, "config", "storage.sdkPath", root)
			}

			t.Logf("installing prebuilt erlang@%s for %s", version, osRelease)
			common.InstallErlang(t, sb, version, "USE_PREBUILT_OTP="+osRelease)
			common.UseGlobal(t, sb, version)
			common.AssertOTPRelease(t, sb, version)
			common.CompileAndRunCNode(t, sb, version)
		})
	}
}
