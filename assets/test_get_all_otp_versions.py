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
    return {"tag_name": tag, "assets": [{"name": name} for name in assets]}


class VersionListsTest(unittest.TestCase):
    def setUp(self):
        # Run the scheduled job's entry point against disposable files, including an older version.
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(directory.name)
        self.macos = Path("macos_prebuilt_versions.txt")
        self.previous = b"28.0\n24.3\n"
        self.macos.write_bytes(self.previous)
        self.macos_pages = [
            [release("OTP-29.0", "OTP-29.0-macos-arm64.tar.gz"), release("OTP-28.0", "otp_src_28.0.tar.gz")],
            [release("OTP-27.0", "otp-x86_64-apple-darwin.tar.gz")],
            [],
        ]

    def get(self, url, **kwargs):
        parsed = urlparse(url)
        if parsed.path.endswith("/builds.txt"):
            return Mock(status_code=200, text="OTP-29.0 commit timestamp\n")
        page = int(parse_qs(parsed.query)["page"][0])
        if parsed.path == "/repos/erlang/otp/tags":
            return Mock(status_code=200, **{"json.return_value": []})
        self.assertEqual(parsed.path, "/repos/erlef/otp_builds/releases")
        data = self.macos_pages[page - 1]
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
