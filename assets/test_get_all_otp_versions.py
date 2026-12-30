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

import json
import os
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch
from urllib.parse import parse_qs, urlparse

import requests

GENERATOR = Path(__file__).with_name("get_all_otp_versions.py").resolve()


def release(tag, *assets):
    return {"tag_name": tag, "assets": [{"name": name, "state": "uploaded"} for name in assets]}


class VersionListsTest(unittest.TestCase):
    def setUp(self):
        # Run the scheduled job's entry point against disposable files, including an older version.
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.addCleanup(os.chdir, Path.cwd())
        root = Path(directory.name)
        (root / "assets").mkdir()
        (root / "lib").mkdir()
        os.chdir(root / "assets")
        self.checksums = root / "lib/otp_checksums.json"
        self.checksums.write_text("{}")
        self.macos = Path("macos_prebuilt_versions.txt")
        self.previous = b"28.0\n24.3\n"
        self.macos.write_bytes(self.previous)
        self.macos_pages = [
            [release("OTP-29.0", "OTP-29.0-macos-arm64.tar.gz"), release("OTP-28.0", "otp_src_28.0.tar.gz")],
            [release("OTP-27.0", "otp-x86_64-apple-darwin.tar.gz")],
            [],
        ]
        self.windows = Path("windows_versions.txt")
        self.windows_pages = [
            [
                release("OTP-29.2.1", "otp_win64_29.2.1.exe", "otp_win32_29.2.1.exe.asc"),
                release("OTP-28.5.0.8", "otp_win32_28.5.0.8.exe", "otp_win64_28.5.0.8.exe"),
                release("OTP-25.1.2.1", "otp_win64_25.1.2.exe"),
                release("OTP-20.3", "otp_src_20.3.tar.gz"),
                release("17.0", "otp_win64_17.0.exe"),
                dict(release("OTP-30.0", "otp_win64_30.0.exe"), draft=True),
                {"tag_name": "OTP-26.0", "assets": [{"name": "otp_win64_26.0.exe", "state": "starter"}]},
            ],
            [release("OTP-21.0-rc1", "otp_win32_21.0-rc1.exe")],
            [],
        ]

    def get(self, url, **kwargs):
        parsed = urlparse(url)
        if parsed.path.endswith("/builds.txt"):
            return Mock(status_code=200, text="OTP-29.0 commit timestamp\n")
        page = int(parse_qs(parsed.query)["page"][0])
        if parsed.path == "/repos/erlang/otp/tags":
            return Mock(status_code=200, **{"json.return_value": []})
        pages = {
            "/repos/erlef/otp_builds/releases": self.macos_pages,
            "/repos/erlang/otp/releases": self.windows_pages,
        }
        data = pages[parsed.path][page - 1]
        if isinstance(data, int):
            return Mock(status_code=data)
        return Mock(status_code=200, **{"json.return_value": data})

    def generate(self):
        with patch.object(requests, "get", self.get):
            runpy.run_path(str(GENERATOR), run_name="__main__")

    def test_failed_second_page_keeps_the_previous_macos_file(self):
        self.macos_pages[1] = 502
        with self.assertRaisesRegex(RuntimeError, r"page=2.*HTTP 502"):
            self.generate()
        self.assertEqual(self.macos.read_bytes(), self.previous)

    def test_empty_page_finishes_after_all_macos_releases(self):
        self.generate()
        self.assertEqual(self.macos.read_text().splitlines(), ["29.0", "27.0"])

    def test_empty_object_is_not_a_successful_end_of_pagination(self):
        self.macos_pages[1] = {}
        with self.assertRaisesRegex(RuntimeError, r"Expected a release list.*page=2"):
            self.generate()
        self.assertEqual(self.macos.read_bytes(), self.previous)

    def test_windows_versions_require_exact_installer_names_under_the_matching_tag(self):
        self.generate()
        self.assertEqual(
            self.windows.read_text().splitlines(),
            ["29.2.1 win64", "28.5.0.8 win32 win64", "21.0-rc1 win32"],
        )

    def test_only_matching_release_assets_can_add_pins_and_never_replace_one(self):
        self.macos_pages[0].append(release("master-latest", "master-latest-macos-amd64.tar.gz"))
        for pages in (self.macos_pages, self.windows_pages):
            for item in pages[0]:
                for asset in item["assets"]:
                    asset["digest"] = "sha256:" + "AB" * 32
        self.windows_pages[0][1]["assets"][0]["digest"] = None
        self.generate()
        expected = {
            "OTP-29.0-macos-arm64.tar.gz": "ab" * 32,
            "otp_win64_28.5.0.8.exe": "ab" * 32,
            "otp_win64_29.2.1.exe": "ab" * 32,
        }
        self.assertEqual(json.loads(self.checksums.read_text()), expected)
        self.windows_pages[0][0]["assets"][0]["digest"] = "sha256:" + "cd" * 32
        with self.assertRaisesRegex(RuntimeError, "otp_win64_29.2.1.exe"):
            self.generate()
        self.assertEqual(json.loads(self.checksums.read_text()), expected)

    def test_failed_second_page_keeps_the_previous_windows_file(self):
        previous = b"27.3 win32 win64\n"
        self.windows.write_bytes(previous)
        self.windows_pages[1] = 503
        with self.assertRaisesRegex(RuntimeError, r"erlang/otp/releases.*page=2.*HTTP 503"):
            self.generate()
        self.assertEqual(self.windows.read_bytes(), previous)

    def test_upstream_without_installers_does_not_publish_an_empty_list(self):
        self.windows_pages = [[release("OTP-20.3", "otp_src_20.3.tar.gz")], []]
        with self.assertRaisesRegex(RuntimeError, "No Windows installers"):
            self.generate()
        self.assertFalse(self.windows.exists())
