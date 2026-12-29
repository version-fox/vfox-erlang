-- Copyright 2026 vfox-erlang contributors
--
-- Licensed under the Apache License, Version 2.0 (the "License");
-- you may not use this file except in compliance with the License.
-- You may obtain a copy of the License at
--
--   http://www.apache.org/licenses/LICENSE-2.0
--
-- Unless required by applicable law or agreed to in writing, software
-- distributed under the License is distributed on an "AS IS" BASIS,
-- WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
-- See the License for the specific language governing permissions and
-- limitations under the License.

local erlangUtils = require("erlang_utils")

-- Many tags through OTP 24 lack generated configure scripts. The release source
-- distribution includes them. If a probe is inconclusive, keep the tag fallback.
local function source_archive(version)
    local github = "https://github.com/erlang/otp/"
    if erlangUtils.is_branch_name(version) then
        return github .. "archive/refs/heads/" .. version .. ".tar.gz"
    end
    local bare = erlangUtils.bare_release_name(version)
    local tag = version:match("^OTP%-") and version or "OTP-" .. bare
    local major = tonumber(bare:match("^(%d+)") or "")
    if major and major <= 24 then
        local release_url = github .. "releases/download/" .. tag .. "/"
        local filename = "otp_src_" .. bare .. ".tar.gz"
        local dist = release_url .. filename
        if erlangUtils.url_exists(dist) then
            local sha256, refusal = erlangUtils.source_sha256(release_url, filename)
            if refusal then
                print(refusal)
                return nil
            end
            return dist, sha256
        end
        -- Avoid another network request on a host that can generate configure.
        if os.execute("command -v autoconf >/dev/null 2>&1") ~= 0 then
            local configure = "https://raw.githubusercontent.com/erlang/otp/" .. tag .. "/configure"
            if erlangUtils.url_exists(configure) == false then
                print("Erlang/OTP " .. bare .. " needs autoconf to generate configure. Install autoconf and retry.")
                return nil
            end
        end
    end
    return github .. "archive/refs/tags/" .. tag .. ".tar.gz"
end

--- Returns some pre-installed information, such as version number, download address, local files, etc.
--- If checksum is provided, vfox will automatically check it for you.
--- ctx.version is the version the user typed.
--- A refusal prints its message and returns nil. vfox prints a stack traceback below an error that a hook raises, but
--- for a nil result it stops the install with "no installable runtime provided" and no traceback.
--- @param ctx table
--- @return table|nil Version information, or nil when the install is refused, after the reason is printed
function PLUGIN:PreInstall(ctx)
    local erlang_version = ctx.version
    if erlang_version == nil or erlang_version == "" then
        print("You must provide a version number for Erlang/OTP, eg: vfox install erlang@26.2.3")
        return nil
    end
    print("You will install the Erlang/OTP version is: " .. erlang_version)
    local PRE_BUILT_OS_RELEASE = erlangUtils.get_config_from_env("USE_PREBUILT_OTP")
    -- A USE_PREBUILT_OTP value that names no supported Ubuntu release is refused before any list is read.
    local config_refusal = erlangUtils.prebuilt_config_refusal()
    if config_refusal ~= nil then
        print(config_refusal)
        return nil
    end
    -- Branches are not looked up in a version list. Any other name must be listed before the download starts: a name
    -- that is not listed would fail in the download, with a generic message.
    local macos_prebuilt_branch = RUNTIME.osType == "darwin"
        and PRE_BUILT_OS_RELEASE ~= nil
        and erlangUtils.is_macos_prebuilt_branch(erlang_version)
    -- The version list, read once. A listed name is checked against it. On Linux, a prebuilt branch is not
    -- checked against it, but the same index publishes its SHA-256, so it is read for that.
    local versions = nil
    if not (erlangUtils.is_branch_name(erlang_version) or macos_prebuilt_branch) then
        local refusal
        versions, refusal = erlangUtils.check_version_listed(erlang_version)
        if refusal ~= nil then
            print(refusal)
            return nil
        end
    elseif RUNTIME.osType == "linux" and PRE_BUILT_OS_RELEASE ~= nil then
        local reason
        versions, reason = erlangUtils.get_erlang_release_versions()
        if versions == nil then
            print(
                "Could not read the version list, so the SHA-256 of " .. erlang_version .. " is not checked: " .. reason
            )
        end
    end

    local download_url
    -- The name the install is recorded under. Linux prebuilt installs use the bare version (below).
    local installed_version = erlang_version
    -- Source distributions and Linux prebuilts may publish a SHA-256. With nil, vfox warns and skips the check.
    local sha256 = nil
    if RUNTIME.osType == "windows" then
        -- The installers are published under the OTP-<version> tag and named by the bare version, so OTP-29.1.2
        -- and 29.1.2 are the same release. Branches are not published on Windows.
        local release = erlangUtils.bare_release_name(erlang_version)
        local win_tag = release
        if not (string.match(release, "latest$") or string.match(release, "^maint%-")) then
            win_tag = "OTP-" .. release
        end
        local installer = erlangUtils.windows_installer_name(release, RUNTIME.archType)
        download_url = "https://github.com/erlang/otp/releases/download/" .. win_tag .. "/" .. installer
        installed_version = release

        -- Erlang/OTP publishes no arm64 installer. arm64 takes the 32-bit one when the release publishes it, so the
        -- release is asked for it with a HEAD request before the download starts. Branches are not asked.
        if RUNTIME.archType == "arm64" and not erlangUtils.is_branch_name(erlang_version) then
            local exists, reason = erlangUtils.url_exists(download_url)
            if exists == false then
                print(
                    "Erlang/OTP "
                        .. release
                        .. " has no build for Windows arm64: its release publishes no "
                        .. installer
                        .. ". The installers of each release are listed at https://github.com/erlang/otp/releases"
                )
                return nil
            elseif exists == nil then
                print("Could not check for " .. installer .. ", so the download decides: " .. tostring(reason))
            end
        end
    elseif RUNTIME.osType == "linux" and PRE_BUILT_OS_RELEASE then
        -- The value was checked above, so it names a supported release.
        local release = PRE_BUILT_OS_RELEASE
        -- builds.hex.pm names numeric releases with the OTP- prefix, e.g. OTP-26.2.3.tar.gz
        download_url = "https://builds.hex.pm/builds/otp/"
            .. RUNTIME.archType
            .. "/"
            .. release
            .. "/"
            .. erlangUtils.bob_build_name(erlang_version)
            .. ".tar.gz"
        -- The install is recorded under the bare version, the name the lists show, whichever spelling was
        -- typed. vfox checks the returned name again before it downloads, so OTP-26.2.3 and 26.2.3 are one install.
        installed_version = erlangUtils.bare_release_name(erlang_version)
        sha256 = erlangUtils.published_sha256(versions, erlang_version)
    elseif RUNTIME.osType == "darwin" and PRE_BUILT_OS_RELEASE then
        -- Use @erlef/otp_builds for MacOS prebuilt binaries
        local arch_mapping = {
            amd64 = "amd64",
            x86_64 = "x86_64",
            arm64 = "arm64",
            aarch64 = "aarch64",
        }

        local mapped_arch = arch_mapping[RUNTIME.archType]
        if not mapped_arch then
            print(
                "Unsupported architecture for prebuilt MacOS binaries: "
                    .. RUNTIME.archType
                    .. ". Supported architectures: amd64, x86_64, arm64, aarch64"
            )
            return nil
        end

        -- Prepare tag name and file prefix for download URL
        -- Special versions like master-latest, maint-latest etc. don't need OTP- prefix
        -- Regular versions like 28.0.1 need OTP- prefix for GitHub tag but not for filename
        local tag_name = erlang_version
        local file_prefix = erlang_version

        if not (string.match(erlang_version, "latest$") or string.match(erlang_version, "^maint%-")) then
            -- Regular version like "28.0.1" -> tag should be "OTP-28.0.1"
            tag_name = "OTP-" .. erlang_version
            file_prefix = "OTP-" .. erlang_version
        end

        -- Use different URL patterns based on architecture
        if mapped_arch == "aarch64" then
            -- https://github.com/erlef/otp_builds/releases/download/maint-25-latest/otp-aarch64-apple-darwin.tar.gz
            download_url = "https://github.com/erlef/otp_builds/releases/download/"
                .. tag_name
                .. "/otp-aarch64-apple-darwin.tar.gz"
        elseif mapped_arch == "arm64" then
            if string.match(erlang_version, "latest$") or string.match(erlang_version, "^maint%-") then
                -- For latest versions: use aarch64 naming for arm64
                download_url = "https://github.com/erlef/otp_builds/releases/download/"
                    .. tag_name
                    .. "/otp-aarch64-apple-darwin.tar.gz"
            else
                -- For regular versions: https://github.com/erlef/otp_builds/releases/download/OTP-28.0.1/OTP-28.0.1-macos-arm64.tar.gz
                download_url = "https://github.com/erlef/otp_builds/releases/download/"
                    .. tag_name
                    .. "/"
                    .. file_prefix
                    .. "-macos-arm64.tar.gz"
            end
        elseif mapped_arch == "amd64" then
            if string.match(erlang_version, "latest$") or string.match(erlang_version, "^maint%-") then
                -- For latest versions: use x86_64 naming for amd64
                download_url = "https://github.com/erlef/otp_builds/releases/download/"
                    .. tag_name
                    .. "/otp-x86_64-apple-darwin.tar.gz"
            else
                -- For regular versions: https://github.com/erlef/otp_builds/releases/download/OTP-28.0.1/OTP-28.0.1-macos-amd64.tar.gz
                download_url = "https://github.com/erlef/otp_builds/releases/download/"
                    .. tag_name
                    .. "/"
                    .. file_prefix
                    .. "-macos-amd64.tar.gz"
            end
        elseif mapped_arch == "x86_64" then
            -- For x86_64, always use the same naming pattern as aarch64
            download_url = "https://github.com/erlef/otp_builds/releases/download/"
                .. tag_name
                .. "/otp-x86_64-apple-darwin.tar.gz"
        end
    else
        -- A source build runs configure in its install path, so a path that configure cannot take is refused here,
        -- before the download. PostInstall checks the path that vfox gives the install as well.
        if PRE_BUILT_OS_RELEASE == nil then
            local path_refusal = erlangUtils.source_path_refusal(erlang_version)
            if path_refusal ~= nil then
                print(path_refusal)
                return nil
            end
        end
        download_url, sha256 = source_archive(erlang_version)
        if download_url == nil then
            return nil
        end
    end

    print("Download Erlang/OTP from " .. download_url)

    return {
        version = installed_version,
        -- Under --as, PostInstall gets the copy name as version. The Windows installer keeps the bare release.
        note = erlangUtils.is_windows() and installed_version or nil,
        url = download_url,
        sha256 = sha256,
    }
end
