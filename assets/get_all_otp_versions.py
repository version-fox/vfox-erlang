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
import re
from pathlib import Path

import requests

# GitHub API calls are rate limited per client; the scheduled workflow passes its token so the
# runner gets the higher authenticated limit.
GITHUB_HEADERS = {}
if os.environ.get("GITHUB_TOKEN"):
    GITHUB_HEADERS["Authorization"] = f"Bearer {os.environ['GITHUB_TOKEN']}"
REQUEST_TIMEOUT = 30


# fetch version: -> https://api.github.com/repos/erlang/otp/tags?per_page=100&sort=pushed
# github api has rate limt: https://docs.github.com/en/rest/repos/repos?apiVersion=2022-11-28#list-repository-tags
# prefer use local version file
def update_all_version_from_github_api():
    all_version = []
    for page in range(1, 10):
        url = f"https://api.github.com/repos/erlang/otp/tags?per_page=100&sort=pushed&page={page}"
        response = requests.get(url, headers=GITHUB_HEADERS, timeout=REQUEST_TIMEOUT)
        # Check every page: a failed page is an error body, not a list of tags.
        if response.status_code != 200:
            print(f"Failed to fetch tags from github api (page {page}): HTTP {response.status_code}")
            return
        all_version.extend(response.json())

    with open("erlang_otp_versions_from_gtihub_api.json", "w", encoding="utf-8") as file:
        json.dump(all_version, file, indent=4)


def get_prebuilt_versions_from_bob(release):
    """Returns the build names listed in the builds.txt index of one Ubuntu release."""
    url = f"https://builds.hex.pm/builds/otp/{release}/builds.txt"
    response = requests.get(url, timeout=REQUEST_TIMEOUT)
    # An error page is not an index: fail instead of writing its text as build names.
    if response.status_code != 200:
        raise RuntimeError(f"Failed to fetch {url}: HTTP {response.status_code}")
    names = [line.split(" ")[0] for line in response.text.split("\n")]
    return [name for name in names if name]


def write_version_list(path, versions):
    with open(path, "w") as file:
        for version in sorted(versions, reverse=True):
            file.write(version + "\n")


def write_legacy_prebuilt_versions():
    """Writes prebuilt_versions.txt, the ubuntu-20.04 index, for plugin copies that predate the live index.

    Linux prebuilt searches read the builds.txt index of the chosen release directly (erlang_utils.lua).
    """
    write_version_list("prebuilt_versions.txt", get_prebuilt_versions_from_bob("ubuntu-20.04"))


def github_releases(repository):
    """Only a successful empty page ends a release list. Any other failure must stop the update."""
    api_url = f"https://api.github.com/repos/{repository}/releases"
    for page in range(1, 21):
        url = f"{api_url}?page={page}&per_page=100"
        print(f"Fetching {url}...")
        response = requests.get(url, headers=GITHUB_HEADERS, timeout=REQUEST_TIMEOUT)
        if response.status_code != 200:
            raise RuntimeError(f"Failed to fetch {url}: HTTP {response.status_code}")

        releases = response.json()
        if not isinstance(releases, list):
            raise RuntimeError(f"Expected a release list from {url}")
        if not releases:
            return
        yield from releases

    raise RuntimeError(f"Exceeded the 20-page limit for {api_url}")


def pin_assets(checksums, release, names):
    """Record GitHub SHA-256 digests for the exact installers, never moving branch builds."""
    if release.get("draft") or not re.fullmatch(r"OTP-[0-9]+(?:\.[0-9]+)+(?:-rc[0-9]+)?", release["tag_name"]):
        return
    for asset in release["assets"]:
        name = asset["name"]
        if name not in names or asset["state"] != "uploaded" or asset.get("digest") is None:
            continue
        match = re.fullmatch(r"sha256:([0-9a-fA-F]{64})", asset["digest"])
        if not match:
            raise RuntimeError(f"Invalid GitHub digest for {name}")
        digest = match[1].lower()
        if checksums.setdefault(name, digest) != digest:
            raise RuntimeError(f"SHA-256 changed for {name}; check the release before updating its pin")


def get_macos_prebuilt_versions(checksums):
    """Fetch all available macOS prebuilt versions from erlef/otp_builds."""
    patterns = ("macos", "darwin", "osx", "aarch64-apple", "x86_64-apple", "arm64.tar.gz", "amd64.tar.gz")
    versions = []
    for release in github_releases("erlef/otp_builds"):
        if any(pattern in asset["name"].lower() for asset in release["assets"] for pattern in patterns):
            # Keep branch names such as master-latest.
            tag = release["tag_name"]
            versions.append(tag.removeprefix("OTP-"))
            pin_assets(checksums, release, {f"{tag}-macos-{arch}.tar.gz" for arch in ("arm64", "amd64")})
    return versions


def get_windows_versions(checksums):
    """List each OTP release with the Windows installers published under its own tag."""
    versions = set()
    for release in github_releases("erlang/otp"):
        tag = release["tag_name"]
        if release.get("draft") or not tag.startswith("OTP-"):
            continue
        version = tag.removeprefix("OTP-")
        assets = {asset["name"] for asset in release["assets"] if asset["state"] == "uploaded"}
        builds = [arch for arch in ("win32", "win64") if f"otp_{arch}_{version}.exe" in assets]
        if builds:
            versions.add(" ".join([version, *builds]))
            pin_assets(checksums, release, {f"otp_{arch}_{version}.exe" for arch in builds})
    if not versions:
        raise RuntimeError("No Windows installers found in erlang/otp releases")
    return versions


def get_all_version():
    version_set = set()
    with open("erlang_otp_versions_from_gtihub_api.json", "r", encoding="utf-8") as file:
        data = json.load(file)
        for item in data:
            if "OTP-" not in item["tarball_url"]:
                continue
            version = item["tarball_url"].split("OTP-")[1]
            version_set.add(version)
    return version_set


if __name__ == "__main__":
    update_all_version_from_github_api()
    versions = list(get_all_version())
    versions.sort(reverse=True)
    # print(versions)
    with open("versions.txt", "w") as file:
        for version in versions:
            file.write(version + "\n")

    # Generate the Linux list that plugin copies from before the live index read
    write_legacy_prebuilt_versions()

    # Keep pins even if an upstream release disappears or stops providing its digest.
    pins = Path("../lib/otp_checksums.json")
    checksums = json.loads(pins.read_text(encoding="utf-8"))

    # Generate prebuilt versions for macOS
    print("\nFetching macOS prebuilt versions...")
    macos_versions = get_macos_prebuilt_versions(checksums)
    if macos_versions:
        write_version_list("macos_prebuilt_versions.txt", macos_versions)
        print(f"Found {len(macos_versions)} macOS prebuilt versions, saved to macos_prebuilt_versions.txt")
    else:
        print("No macOS prebuilt versions found.")

    write_version_list("windows_versions.txt", get_windows_versions(checksums))
    pins.write_text(json.dumps(checksums, indent=2, sort_keys=True) + "\n", encoding="utf-8")
