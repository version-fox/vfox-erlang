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
	"strings"
	"testing"

	"github.com/version-fox/vfox-erlang/tests/e2e/common"
)

// TestLinuxDetectSkipsErlThatCannotRun lays out a mise-style install whose bin/erl is not executable.
// `vfox link --detect` must not offer it, because vfox cannot link an installation whose erl cannot run.
// Once erl has the execute bit, the same install is offered and linked.
func TestLinuxDetectSkipsErlThatCannotRun(t *testing.T) {
	sb := common.NewSandbox(t)
	common.AddPlugin(t, sb, common.PluginZip(t, t.TempDir()), "erlang")

	root := filepath.Join(sb.Home, ".local", "share", "mise", "installs", "erlang", "29.1.2")
	erl := writeLinkedOTP(t, root, "29", 0o644)

	out, err := common.VfoxOutput(sb, "link", "--detect", "-y", "erlang")
	if strings.Contains(out, root) {
		t.Fatalf("vfox link --detect offered an install whose erl cannot run (exit %v):\n%s", err, out)
	}

	if err := os.Chmod(erl, 0o755); err != nil {
		t.Fatalf("chmod %s: %v", erl, err)
	}
	detected := common.Vfox(t, sb, "link", "--detect", "-y", "erlang")
	if !strings.Contains(detected, root) {
		t.Fatalf("vfox link --detect did not offer the install once erl can run:\n%s", detected)
	}
	listed := common.Vfox(t, sb, "list", "erlang")
	if !hasLinkedLine(listed, "29") {
		t.Fatalf("vfox list erlang does not show 29 as linked:\n%s", listed)
	}
}

// The linked version must continue to run the original binary when mise
// repoints its major-version alias to a newer installation.
func TestLinuxDetectPinsMiseRelease(t *testing.T) {
	sb := common.NewSandbox(t)
	common.AddPlugin(t, sb, common.PluginZip(t, t.TempDir()), "erlang")
	installs := filepath.Join(sb.Home, ".local", "share", "mise", "installs", "erlang")
	alias := filepath.Join(installs, "26")
	writeLinkedOTP(t, filepath.Join(installs, "26.2.3"), "26.2.3", 0o755)
	if err := os.Symlink("26.2.3", alias); err != nil {
		t.Fatal(err)
	}
	common.Vfox(t, sb, "link", "--detect", "-y", "erlang")
	if listing := common.Vfox(t, sb, "list", "erlang"); !hasLinkedLine(listing, "26.2.3") {
		t.Fatalf("expected 26.2.3 to be linked before the upgrade:\n%s", listing)
	}
	writeLinkedOTP(t, filepath.Join(installs, "26.2.5"), "26.2.5", 0o755)
	if err := os.Remove(alias); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("26.2.5", alias); err != nil {
		t.Fatal(err)
	}
	got := common.ErlangTool(t, sb, sb.Work, "26.2.3", "erl")
	if strings.TrimSpace(got) != "26.2.3" {
		t.Fatalf("linked OTP changed after the upgrade: %q", got)
	}
}

// A prefix's public bin directory also exposes commands outside Erlang.
func TestLinuxLinkKeepsOtherCommandsOffPath(t *testing.T) {
	sb := common.NewSandbox(t)
	common.AddPlugin(t, sb, common.PluginZip(t, t.TempDir()), "erlang")
	prefix := filepath.Join(sb.Work, "shared prefix")
	root := filepath.Join(prefix, "lib", "erlang")
	writeLinkedOTP(t, root, "26.2.3", 0o755)
	bin := filepath.Join(prefix, "bin")
	if err := os.MkdirAll(bin, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("../lib/erlang/bin/erl", filepath.Join(bin, "erl")); err != nil {
		t.Fatal(err)
	}
	original := t.TempDir()
	for dir, marker := range map[string]string{bin: "prefix", original: "original"} {
		tool := filepath.Join(dir, "other-tool")
		if err := os.WriteFile(tool, []byte("#!/bin/sh\necho "+marker+"\n"), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.Chmod(tool, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	common.Vfox(t, sb, "link", "erlang@26.2.3", prefix)
	env := sb.Env("PATH=" + original + ":" + os.Getenv("PATH"))
	got := common.VfoxWith(t, env, sb.Work, "exec", "erlang@26.2.3", "--", "sh", "-c", "erl && other-tool")
	if strings.TrimSpace(got) != "26.2.3\noriginal" {
		t.Fatalf("linking Erlang changed the selected commands: %q", got)
	}
}

// writeLinkedOTP writes an install in the layout the detector reads: bin/erl, a shell script with the
// given mode, and releases/<major>/OTP_VERSION. It returns the path of erl.
func writeLinkedOTP(t *testing.T, root, version string, mode os.FileMode) string {
	t.Helper()
	bin := filepath.Join(root, "bin")
	release := filepath.Join(root, "releases", common.OTPMajor(version))
	if err := os.MkdirAll(bin, 0o755); err != nil {
		t.Fatalf("create %s: %v", bin, err)
	}
	if err := os.MkdirAll(release, 0o755); err != nil {
		t.Fatalf("create %s: %v", release, err)
	}
	erl := filepath.Join(bin, "erl")
	if err := os.WriteFile(erl, []byte("#!/bin/sh\necho "+version+"\n"), mode); err != nil {
		t.Fatalf("write %s: %v", erl, err)
	}
	// The umask can clear bits from the mode that WriteFile sets, so the mode is set again.
	if err := os.Chmod(erl, mode); err != nil {
		t.Fatalf("chmod %s: %v", erl, err)
	}
	if err := os.WriteFile(filepath.Join(release, "OTP_VERSION"), []byte(version+"\n"), 0o644); err != nil {
		t.Fatalf("write OTP_VERSION: %v", err)
	}
	return erl
}
