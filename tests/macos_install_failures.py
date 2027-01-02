# Copyright 2026 vfox-erlang contributors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Diagnostic for the verification branch. Check the injections, measure (don't assume) cleanup."""

import difflib
import fcntl
import hashlib
import http.server
import json
import os
import platform
import re
import stat
import subprocess
import sys
import threading
import time
import zipfile
from contextlib import ExitStack
from pathlib import Path

VERSIONS = {"erlang": "26.2.5.15", "elixir": "1.16.2-otp-26"}
PLUGINS = {
    "erlang": ("1.2.12", "78ed828b7156ed05baad59a35ad9b87a83dac1f7e625c723b4a4d79b905bc103"),
    "elixir": ("1.0.10", "6ab3a1eb52d98c3d7efa15e6313a42b4cce30df8e054f49267e0858a0b07070f"),
}
ARCHIVES = {
    "github.com/erlef/otp_builds/releases/download/OTP-26.2.5.15/OTP-26.2.5.15-macos-arm64.tar.gz": "3b8ae602d0499f1173938f27427a6d4431c90aa69b6670d591eaa8a53a8e28dc",
    "builds.hex.pm/builds/elixir/v1.16.2-otp-26.zip": "04ba8654bd3bfb63fb477af2eea32516792de80bd86822a823fa23d851350dc8",
    "github.com/erlang/otp/archive/refs/tags/OTP-26.2.5.15.tar.gz": "aa38b8b50873722929791d985716d47769a59232241f617b91580248670c52f9",
    "github.com/elixir-lang/elixir/archive/refs/tags/v1.16.2.tar.gz": "f53d06f3e4041c50e65b750e5d56fec9cc7c6a44510786937c6a5bb0666a7207",
}
HEADER = "host channel case sdk exit listed versionDir payloadFiles installing receipt archiveBytes globalLink currentExit runtimeExit"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def record(path, **fields):
    with path.open("a") as stream:
        print(json.dumps(fields, sort_keys=True), file=stream)


def download(url, path, expected):
    subprocess.run(
        [
            "curl",
            "-qfsSL",
            "--retry",
            "3",
            "--max-time",
            "180",
            "--proto",
            "=https",
            "--proto-redir",
            "=https",
            "https://" + url,
            "-o",
            str(path),
        ],
        check=True,
    )
    if digest(path) != expected:
        raise RuntimeError(f"Unexpected SHA-256: {url}")


def prepare(lab, server):
    original, loopback = lab / "original", lab / "loopback"
    original.mkdir()
    loopback.mkdir()
    report = lab / "report"
    base = f"http://127.0.0.1:{server.server_port}/"
    for name, (version, checksum) in PLUGINS.items():
        path = original / f"{name}.zip"
        url = f"github.com/version-fox/vfox-{name}/releases/download/v{version}/vfox-{name}-{version}.zip"
        download(url, path, checksum)
        copy = loopback / path.name
        # No certificate or DNS changes. Do not touch PostInstall, the checksum pins or runtime detection.
        with zipfile.ZipFile(path) as src, zipfile.ZipFile(copy, "w") as dest:
            for item in src.infolist():
                data = src.read(item)
                if item.filename in ("hooks/pre_install.lua", f"lib/{name}_utils.lua"):
                    old = data.decode()
                    new = re.sub(
                        r"https://(?=github\.com/(?:erlef|erlang|elixir-lang)/|fastly\.jsdelivr\.net/|builds\.hex\.pm/)",
                        base,
                        old,
                    )
                    with (report / "loopback.diff").open("a") as diff:
                        diff.writelines(
                            difflib.unified_diff(
                                old.splitlines(True),
                                new.splitlines(True),
                                name + "/" + item.filename,
                                str(item.filename),
                            )
                        )
                    data = new.encode()
                dest.writestr(item, data)
        record(report / "inputs.jsonl", url=url, sha256=digest(path), loopback_sha256=digest(copy))
    for url, checksum in ARCHIVES.items():
        path = lab / Path(url).name
        download(url, path, checksum)
        record(report / "inputs.jsonl", url=url, sha256=digest(path), size=path.stat().st_size)
    server.metadata = {
        "github.com/elixir-lang/elixir/releases/tag/v1.16.2": b"OK",
        "builds.hex.pm/builds/elixir/builds.txt": b"v1.16.2-otp-26 41f6ee3f2e605f7066b23d96362e3b0c620c565b 2024-03-10T11:08:31Z 04ba8654bd3bfb63fb477af2eea32516792de80bd86822a823fa23d851350dc8\n",
    }
    for filename in ("versions.txt", "macos_prebuilt_versions.txt"):
        server.metadata["fastly.jsdelivr.net/gh/version-fox/vfox-erlang@main/assets/" + filename] = (
            Path("assets") / filename
        ).read_bytes()


class Replay(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        url = self.path[1:]
        case = self.server.case
        status = 200
        if url in self.server.metadata:
            body = self.server.metadata[url]
            length = len(body)
        elif url in ARCHIVES:
            body = (case.lab / Path(url).name).read_bytes()
            length = len(body)
            if case.mode == "reinstall-404":
                status, body, length = 404, b"", 0
            elif case.mode.startswith("short"):
                body = body[:1048576]
            elif case.mode == "checksum":
                body = bytes([body[0] ^ 1]) + body[1:]
            elif case.mode == "read-only":
                case.version.chmod(0o555)
            elif case.mode == "flock":
                handle = case.stack.enter_context(case.marker.open("rb"))
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            elif case.mode == "immutable":
                flags = case.marker.stat().st_flags
                os.chflags(case.marker, flags | stat.UF_IMMUTABLE)
                case.stack.callback(os.chflags, case.marker, flags)
            case.responses.append(hashlib.sha256(body).hexdigest())
        else:
            self.send_error(400)
            return
        record(
            case.out / "requests.jsonl",
            case=case.label,
            url=url,
            status=status,
            length=length,
            sent=len(body),
            sha256=hashlib.sha256(body).hexdigest(),
        )
        self.send_response(status)
        self.send_header("Content-Length", str(length))
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(body)


# Let the real macOS mv fail on bin, then restore write permission for the remaining moves.
MV = """#!/bin/sh
if [ "$1" = bin ] && [ "$2" = release/ ] && [ "$(pwd -P)" = "$PROBE_PAYLOAD" ]; then
    exec >>"$PROBE_LOG" 2>&1
    chmod 0555 release || exit 2
    /bin/mv "$@"
    rc=$?
    chmod 0755 release || exit 2
    echo "/bin/mv $* -> $rc"
    exit "$rc"
fi
exec /bin/mv "$@"
"""


class Home:
    def __init__(self, lab, host, channel, group, server):
        self.lab, self.host, self.channel, self.group, self.server = lab, host, channel, group, server
        self.out, self.cli = lab / "report" / host, lab / host / "vfox"
        self.root = lab / host / group
        self.home, self.shared = self.root / "home", self.root / "vfox"
        for path in (self.home / "project", self.shared, self.root / "tmp"):
            path.mkdir(parents=True)
        self.env = dict(
            HOME=str(self.home),
            VFOX_HOME=str(self.shared),
            TMPDIR=str(self.root / "tmp"),
            PATH=f"{self.cli.parent}:/usr/bin:/bin:/usr/sbin:/sbin",
            LANG="en_US.UTF-8",
            ERL_FLAGS="+S 2:2 +A 2",
            SHELL="/bin/bash",
            TERM="dumb",
            NO_COLOR="1",
        )
        self.label = group + "-setup"
        self.run("--version", check=True)
        for name in PLUGINS:
            self.run("add", "--source", str(lab / channel / f"{name}.zip"), name, check=True)
        self.run("list", check=True)

    def run(self, *args, check=False, env=None, stop=None):
        cmd = [str(self.cli), *args]
        if args[0] == "use":
            cmd = [
                "/bin/bash",
                "--norc",
                "--noprofile",
                "-c",
                'set -e; eval "$(vfox activate bash)"; vfox "$@"',
                "bash",
                *args,
            ]
        path = self.out / (self.label + ".log")
        with path.open("ab") as log:
            log.write(("\n$ " + " ".join(cmd) + "\n").encode())
            log.flush()
            start = log.tell()
            with subprocess.Popen(
                cmd,
                cwd=self.home / "project",
                env=env or self.env,
                stdin=subprocess.DEVNULL,
                stdout=log,
                stderr=subprocess.STDOUT,
            ) as child:
                try:
                    until = time.monotonic() + 150
                    while stop and child.poll() is None and time.monotonic() < until:
                        if self.marker.is_file() and stop.is_file() and stop.stat().st_size:
                            child.kill()
                            break
                        time.sleep(0.0005)
                    code = child.wait(timeout=max(1, until - time.monotonic()))
                finally:
                    if child.poll() is None:
                        child.kill()
            text = re.sub(r"\x1b\[[0-9;]*m", "", path.read_bytes()[start:].decode(errors="replace"))
            log.write(f"\nexit: {code}\n".encode())
        if check and code:
            raise RuntimeError((self.label, args, code, text[-600:]))
        return code, text

    def outside(self):
        files = {}
        for parent, dirs, names in os.walk(self.root):
            folder = Path(parent)
            for name in dirs[:]:
                path = folder / name
                if path.is_symlink():
                    dirs.remove(name)
                    names.append(name)
                elif folder.parent == self.shared / "cache" and name.startswith("v-"):
                    dirs.remove(name)
            for name in names:
                path = folder / name
                key = str(path.relative_to(self.root))
                if path.is_symlink():
                    files[key] = [os.readlink(path), "live" if path.exists() else "dangling"]
                elif path.is_file():
                    files[key] = [path.stat().st_size, digest(path)]
        return files

    def probe(self, plugin, mode):
        self.mode, self.label = mode, f"{self.group}-{plugin}-{mode}"
        self.responses = []
        self.server.case = self
        source = mode in ("hook-error", "short-source", "read-only")
        ver = "1.16.2" if source and plugin == "elixir" else VERSIONS[plugin]
        spec = f"{plugin}@{ver}"
        cache = self.shared / "cache" / plugin
        self.version, self.marker = cache / f"v-{ver}", cache / f".v-{ver}.installing"
        payload, receipt = self.version / f"{plugin}-{ver}", self.version / ".vfox-receipt.json"
        env = self.env.copy()
        if not source:
            if plugin == "erlang":
                env["USE_PREBUILT_OTP"] = "true"
            else:
                env["VFOX_ELIXIR_MIRROR"] = "hex"
        elif plugin == "erlang":
            env["OTP_CONFIGURE_ARGS"] = "--enable-option-checking"
        if mode == "move-error":
            shim = self.root / "bin"
            shim.mkdir()
            (shim / "mv").write_text(MV)
            (shim / "mv").chmod(0o755)
            env.update(
                PATH=str(shim) + ":" + env["PATH"], PROBE_PAYLOAD=str(payload), PROBE_LOG=str(self.out / "mv.log")
            )
        first = "lib/ftp-1.2.1.1/src/ftp_sup.erl" if plugin == "erlang" else "bin/elixir"
        args = ["install", "-y"]
        if mode in ("reinstall-404", "replace", "age-23", "age-25"):
            args.append("--reinstall")
        if mode == "activate":
            args = ["use", "-g"]
        before = self.outside()
        previous = digest(receipt) if receipt.is_file() else None
        with ExitStack() as self.stack:
            code, text = self.run(*args, spec, env=env, stop=payload / first if mode == "kill" else None)
            # Capture the disk before issuing ANY subsequent vfox command or releasing an injected fault.
            after = self.outside()
            marker = self.marker.exists()
            immutable = mode == "immutable" and marker and bool(self.marker.stat().st_flags & stat.UF_IMMUTABLE)
            version = self.version.is_dir()
            children = sorted(p.name for p in self.version.iterdir()) if version else []
            files = [str((Path(d) / f).relative_to(payload)) for d, _, fs in os.walk(payload) for f in fs]
            installed = digest(receipt) if receipt.is_file() else None
            layout = {
                name: (payload / name).is_file()
                for name in (
                    "bin/erl",
                    "bin/elixir",
                    "release/bin/erl",
                    "release/erts-14.2.5.11/bin/erlexec",
                    "erts-14.2.5.11/bin/erlexec",
                )
            }
            link = after.get(f"home/.vfox/sdks/{plugin}", [None, "none"])[1]
            archives = {
                k: v
                for k, v in after.items()
                if k.startswith(f"vfox/cache/{plugin}/") and k.endswith((".zip", ".tar.gz"))
            }
        if mode == "read-only" and version:
            self.version.chmod(0o755)
        listed = ver in self.run("list", check=True)[1]
        current = self.run("current", plugin)[0] if link != "none" else "-"
        runtime = "-"
        if listed and installed and not source:
            # exec may auto-install missing SDKs. Only test pairs when we already installed both.
            if plugin == "erlang":
                runtime, output = self.run(
                    "exec",
                    spec,
                    "--",
                    "erl",
                    "-noshell",
                    "-eval",
                    'io:format("OTP ~s~n", [erlang:system_info(otp_release)]), halt().',
                )
                if not runtime:
                    assert "OTP 26" in output, output
            elif self.group in ("healthy", "interrupted", "global"):
                runtime, output = self.run("exec", "erlang@26.2.5.15", spec, "--", "elixir", "--version")
                if not runtime:
                    assert "Elixir 1.16.2" in output and "Erlang/OTP 26" in output, output
        row = [
            self.host,
            self.channel,
            self.label,
            spec,
            code,
            int(listed),
            int(version),
            len(files),
            int(marker),
            int(bool(installed)),
            sum(v[0] for v in archives.values()),
            link,
            current,
            runtime,
        ]
        with (self.out / "results.tsv").open("a") as table:
            print(*row, sep="\t", file=table)
        print(*row)
        record(
            self.out / "states.jsonl",
            **{key: row[i] for i, key in enumerate(HEADER.split())},
            previousReceipt=previous,
            receiptHash=installed,
            children=children,
            firstFiles=sorted(files)[:10],
            layout=layout,
            immutable=immutable,
            archives=archives,
            env={k: v for k, v in env.items() if self.env.get(k) != v},
            changes={
                k: [before.get(k), after.get(k)] for k in before.keys() | after.keys() if before.get(k) != after.get(k)
            },
        )
        error = (self.label, code, text[-650:])
        if self.channel == "loopback" and mode != "activate":
            assert self.responses, error
        if mode in ("hook-error", "read-only"):
            reason = "Cannot enable option checking" if plugin == "erlang" else "Erlang/OTP was not found"
            assert code == 1 and "PostInstall" in text and reason in text, error
        elif mode.startswith("short"):
            assert code == 1 and "unexpected EOF" in text, error
            assert all(size == 1048576 and sha == self.responses[-1] for size, sha in archives.values()), archives
        elif mode == "checksum":
            assert code == 1 and "checksum" in text.lower(), error
        elif mode == "immutable":
            assert code == 1 and immutable and "finish installation" in text, error
        elif mode == "kill":
            assert code == -9 and (payload / first).is_file() and marker and not installed, error
        elif mode == "reinstall-404":
            assert previous and code == 1 and "not found" in text.lower(), error
        elif mode == "move-error":
            assert re.search(r"/bin/mv bin release/ -> [1-9]", (self.out / "mv.log").read_text()), error
        elif mode != "plain-retry":
            assert code == 0 and installed and listed and not marker and runtime in (0, "-"), error
            assert layout["release/bin/erl" if plugin == "erlang" else "bin/elixir"], layout
            if self.group == "global" and mode != "install":
                assert link == "live" and current == 0, row


def exercise(lab, host, server):
    out = lab / "report" / host
    out.mkdir()
    (out / "results.tsv").write_text(HEADER.replace(" ", "\t") + "\n")
    record(
        out / "system.jsonl",
        host=host,
        vfox=digest(lab / host / "vfox"),
        os=platform.mac_ver()[0],
        machine=platform.machine(),
        uid=os.getuid(),
        python=platform.python_version(),
        commit=os.getenv("GITHUB_SHA"),
    )
    control = Home(lab, host, "original", "healthy", server)
    for plugin in PLUGINS:
        control.probe(plugin, "install")
    broken = Home(lab, host, "original", "organize", server)
    for mode in ("move-error", "plain-retry", "replace"):
        broken.probe("erlang", mode)
    interrupted = Home(lab, host, "original", "interrupted", server)
    for plugin in PLUGINS:
        interrupted.probe(plugin, "kill")
        interrupted.probe(plugin, "retry")
        for path in (interrupted.shared / "cache" / plugin).glob(".download-*"):
            (archive,) = path.iterdir()
            for hours in (23, 25):
                if not archive.exists():
                    break
                past = time.time() - hours * 3600
                os.utime(path, (past, past))
                interrupted.run("list", check=True)
                after_list = archive.exists()
                interrupted.probe(plugin, f"age-{hours}")
                record(
                    out / "age.jsonl",
                    plugin=plugin,
                    simulatedAgeHours=hours,
                    archive=str(archive),
                    afterList=after_list,
                    afterReinstall=archive.exists(),
                )
    active = Home(lab, host, "loopback", "global", server)
    for plugin in PLUGINS:
        active.probe(plugin, "install")
        active.probe(plugin, "activate")
    for plugin in reversed(PLUGINS):
        active.probe(plugin, "reinstall-404")
        active.probe(plugin, "replace")
    for plugin in PLUGINS:
        for mode in ("hook-error", "read-only", "checksum", "short-source", "short", "flock", "immutable"):
            isolated = Home(lab, host, "loopback", f"{plugin}-{mode}", server)
            isolated.probe(plugin, mode)
            if mode in ("short", "immutable"):
                isolated.probe(plugin, "retry")


if __name__ == "__main__":
    assert platform.system() == "Darwin" and platform.machine() == "arm64" and os.geteuid()
    lab = Path(sys.argv[1]).resolve()
    with http.server.HTTPServer(("127.0.0.1", 0), Replay) as server:
        prepare(lab, server)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            for host in ("release", "main"):
                exercise(lab, host, server)
        finally:
            server.shutdown()
