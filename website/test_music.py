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

"""Check both encoded scores, including the last chapter."""

import json
import math
import subprocess
import unittest
from array import array
from pathlib import Path

ROOT = Path(__file__).resolve().parent


class WalkthroughMusic(unittest.TestCase):
    def test_each_chapter_contains_music_in_both_formats(self):
        tour = json.loads((ROOT / "tour.json").read_bytes())
        starts = [step["at"] for step in tour["steps"]]
        ends = starts[1:] + [tour["duration"]]
        for ext, codec in (("mp4", "aac"), ("webm", "opus")):
            with self.subTest(container=ext):
                path = ROOT / "assets" / f"tour.{ext}"
                probe = json.loads(
                    subprocess.check_output(
                        [
                            "ffprobe",
                            "-v",
                            "error",
                            "-select_streams",
                            "a",
                            "-of",
                            "json",
                            "-show_entries",
                            "stream=codec_name,channels,sample_rate:format=duration",
                            path,
                        ]
                    )
                )
                self.assertEqual(probe["streams"], [{"codec_name": codec, "channels": 2, "sample_rate": "48000"}])
                self.assertAlmostEqual(float(probe["format"]["duration"]), tour["duration"], places=3)
                samples = array(
                    "h",
                    subprocess.check_output(
                        [
                            "ffmpeg",
                            "-nostdin",
                            "-v",
                            "error",
                            "-xerror",
                            "-i",
                            path,
                            "-map",
                            "0:a:0",
                            "-ac",
                            "1",
                            "-ar",
                            "8000",
                            "-f",
                            "s16le",
                            "-",
                        ]
                    ),
                )
                # Allow one codec packet at the very end of the fade.
                self.assertLess(abs(len(samples) / 8000 - tour["duration"]), 0.03)
                for start, end in zip(starts, ends, strict=True):
                    chapter = samples[start * 8000 : end * 8000]
                    rms = math.sqrt(sum(x * x for x in chapter) / len(chapter)) / 32768
                    self.assertGreater(rms, 0.008, f"No music at {start}s")
                    self.assertLess(rms, 0.2, f"Unexpectedly loud music at {start}s")
