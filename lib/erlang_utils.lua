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

local http = require("http")

local erlang_utils = {}

function erlang_utils.peek_lua_table(o, indent)
    indent = indent or 0

    local function handle_table(t, currentIndent)
        local result = {}
        for k, v in pairs(t) do
            local key = type(k) ~= "number" and ("[" .. erlang_utils.peek_lua_table(k, currentIndent + 1) .. "]") or ""
            local value = type(v) == "table" and handle_table(v, currentIndent + 1)
                or erlang_utils.peek_lua_table(v, currentIndent + 1)
            table.insert(result, key .. (key ~= "" and " = " or "") .. value)
        end
        return "{\n" .. table.concat(result, ",\n") .. "\n" .. string.rep("  ", currentIndent) .. "}"
    end

    if type(o) == "table" then
        return handle_table(o, indent)
    else
        return tostring(o)
    end
end

--- Returns text without leading and trailing whitespace.
function erlang_utils.trim(value)
    return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", ""))
end

function erlang_utils.array_contains(array, value)
    for _, v in ipairs(array) do
        if v == value then
            return true
        end
    end
    return false
end

-- Loads a setting from an environment variable. An empty value counts as unset, so that
-- USE_PREBUILT_OTP= turns prebuilt mode off.
function erlang_utils.get_config_from_env(env_name, default_value)
    local value = os.getenv(env_name)
    if value == nil or value == "" then
        return default_value
    end
    return value
end

--- Ubuntu releases that have prebuilt Erlang/OTP builds on builds.hex.pm (Bob).
erlang_utils.PREBUILT_OS_RELEASES = {
    "ubuntu-14.04",
    "ubuntu-16.04",
    "ubuntu-18.04",
    "ubuntu-20.04",
    "ubuntu-22.04",
    "ubuntu-24.04",
    "ubuntu-26.04",
}

--- Returns the refusal for a USE_PREBUILT_OTP value that names no supported Ubuntu release: a message that lists
--- the supported values. Returns nil when the value is supported.
function erlang_utils.prebuilt_release_refusal(release)
    if erlang_utils.array_contains(erlang_utils.PREBUILT_OS_RELEASES, release) then
        return nil
    end
    return "USE_PREBUILT_OTP must be one of: "
        .. table.concat(erlang_utils.PREBUILT_OS_RELEASES, ", ")
        .. ". Got: "
        .. release
end

--- Returns the refusal for a USE_PREBUILT_OTP value that names no supported Linux release, or nil. An unset value,
--- and any value on another platform, has no refusal. Callers check the value before they read a list, so a bad
--- value is refused as such, and not reported as a list that could not be read.
function erlang_utils.prebuilt_config_refusal()
    local use_prebuilt = erlang_utils.get_config_from_env("USE_PREBUILT_OTP")
    if use_prebuilt ~= nil and RUNTIME.osType == "linux" then
        return erlang_utils.prebuilt_release_refusal(use_prebuilt)
    end
    return nil
end

--- The other spelling of a release name: 29.1.2 for OTP-29.1.2, and OTP-29.1.2 for 29.1.2. Other
--- names, such as branches, have none and give nil.
function erlang_utils.other_release_spelling(version)
    if type(version) ~= "string" then
        return nil
    end
    if string.match(version, "^OTP%-%d") then
        return string.sub(version, 5)
    end
    if string.match(version, "^%d") then
        return "OTP-" .. version
    end
    return nil
end

--- The name a release has in the Linux prebuilt list: the OTP- prefix dropped, as the other lists
--- show it. Branch names keep their names.
function erlang_utils.bare_release_name(name)
    return string.match(name, "^OTP%-(%d.*)$") or name
end

--- Returns the URL of the builds.hex.pm index that lists the builds of one Ubuntu release for the
--- architecture vfox runs on. The install downloads from the same host and architecture.
function erlang_utils.prebuilt_index_url(release)
    return "https://builds.hex.pm/builds/otp/" .. RUNTIME.archType .. "/" .. release .. "/builds.txt"
end

--- Returns true when vfox runs the plugin on Windows.
function erlang_utils.is_windows()
    return RUNTIME ~= nil and RUNTIME.osType == "windows"
end

-- Search and download must select the same installer. arm64 uses the 32-bit build under emulation.
local function windows_build(arch)
    return arch == "amd64" and "win64" or "win32"
end

--- Releases and branches must fit in one URL segment and one file name, even without a version list.
function erlang_utils.is_version_name(name)
    return type(name) == "string" and name:match("^%w[%w._+%-]*$") ~= nil
end

--- Returns the file name of the official Windows installer of a release, given its bare version.
function erlang_utils.windows_installer_name(version, arch)
    if not erlang_utils.is_version_name(version) then
        error("Invalid Erlang/OTP version for the Windows installer", 0)
    end
    return "otp_" .. windows_build(arch) .. "_" .. version .. ".exe"
end

--- Returns the path separator of the platform vfox runs on.
function erlang_utils.path_sep()
    if erlang_utils.is_windows() then
        return "\\"
    end
    return "/"
end

--- Joins a directory and one path segment with the platform separator.
function erlang_utils.join(left, right)
    local last = string.sub(left, -1)
    if last == "/" or last == "\\" then
        return left .. right
    end
    return left .. erlang_utils.path_sep() .. right
end

--- Quotes a value for the shell that runs os.execute: cmd.exe on Windows, sh elsewhere.
function erlang_utils.shell_quote(value)
    if erlang_utils.is_windows() then
        return '"' .. string.gsub(value, '"', '""') .. '"'
    end
    return "'" .. string.gsub(value, "'", "'\\''") .. "'"
end

--- cmd.exe can expand variables inside quotes. Rebuild a path from its UTF-8
--- bytes in PowerShell so neither shell interprets characters in the path.
function erlang_utils.powershell_path(path)
    local bytes = {}
    for i = 1, #path do
        bytes[i] = path:byte(i)
    end
    return "([Text.Encoding]::UTF8.GetString([byte[]](" .. table.concat(bytes, ",") .. ")))"
end

--- Returns true when the path can be opened for reading.
function erlang_utils.file_exists(path)
    local file = io.open(path, "r")
    if file then
        file:close()
        return true
    else
        return false
    end
end

function erlang_utils.directory_exists(path)
    return erlang_utils.file_exists(path)
end

--- Asks the server whether the file at url is there, with a HEAD request, so that nothing is downloaded. Redirects
--- are followed: GitHub's release downloads redirect to the storage of the file. Returns true when the file is there,
--- false when the server answers 404, and nil with the reason when the answer is neither, such as a failed request.
function erlang_utils.url_exists(url)
    local resp, err = http.head({
        url = url,
    })
    if err ~= nil or resp == nil then
        return nil, tostring(err)
    end
    if resp.status_code == 200 then
        return true
    end
    if resp.status_code == 404 then
        return false
    end
    return nil, "HTTP status " .. tostring(resp.status_code)
end

--- Returns the name builds.hex.pm uses for a version. Numeric releases such as 26.2.3 are
--- published as OTP-26.2.3; maint-27, master and names that already start with OTP- are
--- used unchanged.
function erlang_utils.bob_build_name(version)
    if string.match(version, "^%d") then
        return "OTP-" .. version
    end
    return version
end

-- A vfox install, a linked prefix and a standalone OTP tree, in lookup order.
function erlang_utils.install_roots(root)
    return {
        erlang_utils.join(root, "release"),
        erlang_utils.join(erlang_utils.join(root, "lib"), "erlang"),
        root,
    }
end

--- Returns the bin directory of an Erlang/OTP root. Source builds of this plugin keep bin
--- under release/, prebuilt and linked installs keep it at the root, and some prefixes keep
--- the root under lib/erlang. Prefer the dedicated directory to a shared
--- prefix's bin, which may also contain a link to erl and unrelated commands.
function erlang_utils.find_bin_dir(root)
    local exe = erlang_utils.is_windows() and "erl.exe" or "erl"
    local roots = erlang_utils.install_roots(root)
    for _, candidate in ipairs(roots) do
        local dir = erlang_utils.join(candidate, "bin")
        if erlang_utils.file_exists(erlang_utils.join(dir, exe)) then
            return dir
        end
    end
    return erlang_utils.join(roots[1], "bin")
end

--- Splits a release name such as OTP-29.1.2, 29.1.2 or OTP-29.0-rc3 into its numbers. A release
--- candidate also gives its number. Branch names such as master or maint-28 give nil.
local function release_of(name)
    local bare = string.gsub(name, "^OTP%-", "")
    local base, candidate = string.match(bare, "^([%d%.]+)%-rc(%d+)$")
    if base == nil then
        base = string.match(bare, "^[%d%.]+$")
        if base == nil then
            return nil
        end
    end
    local numbers = {}
    for number in string.gmatch(base, "%d+") do
        table.insert(numbers, tonumber(number))
    end
    return { numbers = numbers, candidate = candidate and tonumber(candidate) }
end

--- True when release a is newer than release b. Final releases come before release candidates;
--- between releases of the same kind, the higher numbers come first.
local function newer_release(a, b)
    if (a.candidate == nil) ~= (b.candidate == nil) then
        return a.candidate == nil
    end
    for i = 1, math.max(#a.numbers, #b.numbers) do
        local x, y = a.numbers[i] or 0, b.numbers[i] or 0
        if x ~= y then
            return x > y
        end
    end
    return (a.candidate or 0) > (b.candidate or 0)
end

--- Orders version names for `vfox install erlang@latest`, which installs the first
--- name: the newest final release, then the release candidates, then the branches (master,
--- maint-*) in descending string order.
function erlang_utils.sort_version_names(names)
    local releases = {}
    for _, name in ipairs(names) do
        releases[name] = release_of(name)
    end
    table.sort(names, function(a, b)
        local ra, rb = releases[a], releases[b]
        if ra and rb then
            if newer_release(ra, rb) then
                return true
            end
            if newer_release(rb, ra) then
                return false
            end
        elseif ra or rb then
            return ra ~= nil
        end
        return a > b
    end)
end

--- vfox compares SHA-256 values as lowercase hexadecimal strings.
local function checksum_of(value)
    if type(value) == "string" and #value == 64 and string.match(value, "^%x+$") then
        return string.lower(value)
    end
    return nil
end

--- The plugin bundles GitHub asset digests separately from the live version lists.
function erlang_utils.binary_sha256(filename)
    local file = RUNTIME.pluginDirPath and io.open(RUNTIME.pluginDirPath .. "/lib/otp_checksums.json", "r")
    if not file then
        return nil, "Could not read the plugin's OTP checksums. Reinstall the Erlang plugin."
    end
    local body = file:read("*a")
    file:close()
    local ok, pins = pcall(require("json").decode, body)
    if not ok or type(pins) ~= "table" or next(pins) == nil then
        return nil, "Invalid OTP checksum file. Reinstall the Erlang plugin."
    end
    local digest = checksum_of(pins[filename])
    if pins[filename] ~= nil and not digest then
        return nil, "Invalid SHA-256 for " .. filename
    end
    return digest
end

--- Old releases may have no SHA256.txt. Only a 404 means verification can be skipped.
function erlang_utils.source_sha256(release_url, filename)
    local url = release_url .. "SHA256.txt"
    local resp, err = http.get({ url = url })
    if err ~= nil or resp == nil then
        return nil, "Could not read " .. url .. ": " .. tostring(err)
    end
    if resp.status_code == 404 then
        return nil
    end
    if resp.status_code ~= 200 then
        return nil, "Could not read " .. url .. ": HTTP status " .. tostring(resp.status_code)
    end

    local checksum
    for line in string.gmatch(resp.body, "[^\r\n]+") do
        local value, name = line:match("^(%S+)%s+%*?(%S+)%s*$")
        if name == filename then
            if checksum then
                return nil, "Duplicate entries for " .. filename .. " in " .. url
            end
            checksum = value
        end
    end
    local digest = checksum_of(checksum)
    if not digest then
        return nil, "Missing or invalid SHA-256 for " .. filename .. " in " .. url
    end
    return digest
end

--- Returns the versions that `vfox search` lists, with the SHA-256 that builds.txt publishes for each build when there
--- is one. When the list cannot be read, or USE_PREBUILT_OTP names no supported Ubuntu release, returns nil and the
--- reason. Nothing is raised: the caller prints the reason, so that vfox prints no Lua stack traceback.
function erlang_utils.get_erlang_release_versions(for_install)
    local search_url = "https://fastly.jsdelivr.net/gh/version-fox/vfox-erlang@main/assets/versions.txt"

    -- USE_PREBUILT_OTP selects the prebuilt list of the platform. Windows always uses the official
    -- installer, so its list does not change.
    local refusal = erlang_utils.prebuilt_config_refusal()
    if refusal ~= nil then
        return nil, refusal
    end
    local use_prebuilt = erlang_utils.get_config_from_env("USE_PREBUILT_OTP")
    -- Bob's names carry the OTP- prefix; the Linux list shows release names without it.
    local bob_names = use_prebuilt ~= nil and RUNTIME.osType == "linux"
    local installer
    if erlang_utils.is_windows() then
        search_url = "https://fastly.jsdelivr.net/gh/version-fox/vfox-erlang@main/assets/windows_versions.txt"
        -- An explicit arm64 install probes for win32 with HEAD. Let a win64-only release reach that
        -- check so the user gets the specific "no build for Windows arm64" message.
        if not (for_install and RUNTIME.archType == "arm64") then
            installer = windows_build(RUNTIME.archType)
        end
    elseif use_prebuilt and RUNTIME.osType == "darwin" then
        search_url = "https://fastly.jsdelivr.net/gh/version-fox/vfox-erlang@main/assets/macos_prebuilt_versions.txt"
    elseif use_prebuilt and RUNTIME.osType == "linux" then
        -- Bob lists the builds of each Ubuntu release in its own index. Read that index, so the list
        -- is the one the install downloads from. The value was checked above.
        search_url = erlang_utils.prebuilt_index_url(use_prebuilt)
    end

    local resp, err = http.get({
        url = search_url,
    })
    if err ~= nil or resp == nil then
        return nil, "Failed to download the Erlang/OTP version list from " .. search_url .. ": " .. tostring(err)
    end
    if resp.status_code ~= 200 then
        local status = tostring(resp.status_code)
        return nil, "Failed to download the Erlang/OTP version list from " .. search_url .. ", HTTP status " .. status
    end

    -- The first column is the name. Windows adds the published installer types. builds.txt adds the commit and
    -- the build time, and for most builds the SHA-256 of the archive, which PreInstall passes to vfox.
    local names = {}
    local checksums = {}
    for line in string.gmatch(resp.body, "[^\r\n]+") do
        local fields = {}
        for field in string.gmatch(line, "%S+") do
            table.insert(fields, field)
        end
        local name = fields[1]
        if
            erlang_utils.is_version_name(name) and (installer == nil or erlang_utils.array_contains(fields, installer))
        then
            if bob_names then
                name = erlang_utils.bare_release_name(name)
                checksums[name] = checksum_of(fields[4])
            end
            table.insert(names, name)
        end
    end
    -- Apply the same ordering to all lists, including the generated default list.
    erlang_utils.sort_version_names(names)
    local result = {}
    for _, name in ipairs(names) do
        table.insert(result, {
            version = name,
            sha256 = checksums[name],
        })
    end
    return result
end

--- Returns true for the names of the Erlang/OTP branches master, maint and maint-<number>. A branch is fetched by
--- its name, so it is not looked up in a version list.
function erlang_utils.is_branch_name(name)
    return name == "master" or name == "maint" or string.match(name, "^maint%-%d+$") ~= nil
end

--- Returns true for the macOS prebuilt branches, whose names end in latest: master-latest, maint-latest and
--- maint-<number>-latest. They are branches only when USE_PREBUILT_OTP is set on macOS, where erlef/otp_builds
--- provides them. Elsewhere such a name is a release, and it must be listed.
function erlang_utils.is_macos_prebuilt_branch(name)
    return name == "master-latest" or name == "maint-latest" or string.match(name, "^maint%-%d+%-latest$") ~= nil
end

--- Returns true when name is one of the versions of a list from get_erlang_release_versions. Both
--- spellings match: OTP-29.1.2 is the release that the list shows as 29.1.2.
function erlang_utils.is_listed(name, versions)
    local bare = erlang_utils.bare_release_name(name)
    for _, item in ipairs(versions) do
        if erlang_utils.bare_release_name(item.version) == bare then
            return true
        end
    end
    return false
end

--- Returns the SHA-256 that builds.txt publishes for the build called name, from a list that
--- get_erlang_release_versions read. Both spellings match, as in is_listed. nil when the index has no value for
--- the build, or when there is no list.
function erlang_utils.published_sha256(versions, name)
    if versions == nil then
        return nil
    end
    local bare = erlang_utils.bare_release_name(name)
    for _, item in ipairs(versions) do
        if item.sha256 ~= nil and erlang_utils.bare_release_name(item.version) == bare then
            return item.sha256
        end
    end
    return nil
end

--- Returns the command that lists the names this plugin can install with the current settings. With
--- USE_PREBUILT_OTP set on Linux or macOS, get_erlang_release_versions reads the prebuilt list, so the command
--- carries the variable. Otherwise it is the plain command: Windows always uses its official installers, so its
--- list does not change with the variable.
function erlang_utils.search_command()
    local use_prebuilt = erlang_utils.get_config_from_env("USE_PREBUILT_OTP")
    if use_prebuilt ~= nil and (RUNTIME.osType == "darwin" or RUNTIME.osType == "linux") then
        local value = use_prebuilt
        if not string.match(value, "^[%w%._%-]+$") then
            value = erlang_utils.shell_quote(value)
        end
        return "USE_PREBUILT_OTP=" .. value .. " vfox search erlang"
    end
    return "vfox search erlang"
end

--- Checks that the version list shows a version name, before anything is downloaded. Such a name would fail in
--- the download with a generic message. Returns the list it checked. When the list cannot be read, the check is
--- skipped with a note, the download decides as it did before the check existed, and nil is returned. A name that
--- is refused, because USE_PREBUILT_OTP has a bad value or because the list does not show the name, returns nil and
--- the refusal message. The caller prints the message and stops the install.
function erlang_utils.check_version_listed(name)
    local config_refusal = erlang_utils.prebuilt_config_refusal()
    if config_refusal ~= nil then
        return nil, config_refusal
    end
    local versions, reason = erlang_utils.get_erlang_release_versions(true)
    if versions == nil then
        print("Could not read the version list, so " .. name .. " is not checked against it: " .. reason)
        return nil
    end
    if not erlang_utils.is_listed(name, versions) then
        local refusal = "Erlang/OTP "
            .. name
            .. " is not in the version list, so it cannot be installed. Run `"
            .. erlang_utils.search_command()
            .. "` to see the names that can be installed. A partial name, such as 28, is not one of them."
        return nil, refusal
    end
    return versions
end

-- The characters that OTP's configure cannot take in the install path, with their names for the error.
-- configure runs the prefix, which is single-quoted, and the source directory, which is double-quoted,
-- through eval. An apostrophe ends the single quotes; a double quote, a dollar sign or a backtick ends or
-- changes the double quotes. configure also runs `cd ${PWD}` without quotes, so the shell splits the path at a
-- space, a tab or a newline there, and the timestamp check fails.
local CONFIGURE_PATH_PROBLEMS = {
    { "'", "an apostrophe" },
    { '"', "a double quote" },
    { "$", "a dollar sign" },
    { "`", "a backtick" },
    { " ", "a space" },
    { "\t", "a tab" },
    { "\n", "a newline" },
}

--- Reads the effective SDK storage override through vfox itself, rather than duplicating its YAML
--- parsing or shared/user configuration precedence. Empty means unset; nil means unknown (for
--- example, an older vfox or a different plugin host without the CLI on PATH).
function erlang_utils.storage_sdk_path()
    if io.popen == nil then
        return nil
    end
    local ok, value = pcall(function()
        local handle = io.popen("vfox config storage.sdkPath 2>/dev/null", "r")
        if handle == nil then
            return nil
        end
        local output = handle:read("*a")
        local status = handle:close()
        if (status ~= 0 and status ~= true) or type(output) ~= "string" or string.sub(output, -1) ~= "\n" then
            return nil
        end
        -- Strip only the CLI's final newline; spaces, tabs and newlines in the path itself matter.
        return string.sub(output, 1, -2)
    end)
    if ok then
        return value
    end
    return nil
end

--- Returns the refusal for a source build whose install path holds one of the characters above, or nil. Without the
--- check the build fails part way through, or it configures a different directory.
function erlang_utils.configure_path_refusal(path, setting)
    local found = {}
    for _, problem in ipairs(CONFIGURE_PATH_PROBLEMS) do
        if string.find(path, problem[1], 1, true) ~= nil then
            table.insert(found, problem[2])
        end
    end
    if #found == 0 then
        return nil
    end
    if setting == nil then
        local storage = erlang_utils.storage_sdk_path()
        if storage == nil then
            setting = "storage.sdkPath (if configured), otherwise VFOX_HOME"
        else
            setting = storage == "" and "VFOX_HOME" or "storage.sdkPath"
        end
    end
    return "The Erlang/OTP install path "
        .. path
        .. " contains "
        .. table.concat(found, " and ")
        .. ", which OTP's configure cannot take. Set "
        .. setting
        .. " to a path without spaces, tabs, newlines,"
        .. " apostrophes, double quotes, dollar signs or backticks, then install again."
end

--- Returns the value without its trailing slashes, as vfox joins paths: "/opt/vfox/" becomes "/opt/vfox".
local function without_trailing_slashes(value)
    return (string.gsub(value, "/+$", ""))
end

--- Returns the directory that vfox keeps its SDKs in, as vfox computes it: VFOX_HOME when it is set. Otherwise it is
--- the vfox directory of HOME, which is ~/.version-fox when that exists and ~/.vfox when it does not. Returns nil when
--- neither VFOX_HOME nor HOME is set.
function erlang_utils.vfox_root()
    local vfox_home = erlang_utils.get_config_from_env("VFOX_HOME")
    if vfox_home ~= nil then
        return without_trailing_slashes(vfox_home)
    end
    local home = erlang_utils.get_config_from_env("HOME")
    if home == nil then
        return nil
    end
    home = without_trailing_slashes(home)
    if erlang_utils.directory_exists(home .. "/.version-fox") then
        return home .. "/.version-fox"
    end
    return home .. "/.vfox"
end

--- Predicts the source install path and the setting controlling it. Do not guess when the effective
--- config is unknown or a configured relative/non-normalized path could differ from the actual path.
--- PostInstall checks the real path supplied by the host regardless of this prediction.
function erlang_utils.source_install_path(version)
    local storage = erlang_utils.storage_sdk_path()
    if storage == nil then
        return nil
    end
    local root, setting
    if storage == "" then
        root = erlang_utils.vfox_root()
        if root == nil then
            return nil
        end
        root = root .. "/cache"
        setting = "VFOX_HOME"
    else
        if string.sub(storage, 1, 1) ~= "/" or string.find(storage .. "/", "/../", 1, true) then
            return nil
        end
        root = without_trailing_slashes(storage)
        setting = "storage.sdkPath"
    end
    return root .. "/erlang/v-" .. version .. "/erlang-" .. version, setting
end

--- Returns the refusal for a source build of version whose install path holds a character that configure cannot
--- take, or nil. PreInstall calls it before the download. When the path cannot be computed there is no refusal, and
--- PostInstall checks the path that vfox gives the install.
function erlang_utils.source_path_refusal(version)
    local path, setting = erlang_utils.source_install_path(version)
    if path == nil then
        return nil
    end
    return erlang_utils.configure_path_refusal(path, setting)
end

return erlang_utils
