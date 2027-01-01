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

-- Finds Erlang/OTP installations that vfox did not install. Each function that touches
-- the file system is a field of this table, so the offline tests can replace it with a
-- fake file system.
local detect = {}

local function under(base, ...)
    local result = base
    for _, part in ipairs({ ... }) do
        result = erlangUtils.join(result, part)
    end
    return result
end

local function basename(path)
    return string.match(path, "([^/\\]+)$") or path
end

--- Returns the text of a file, or nil when it cannot be read.
function detect.read_file(path)
    local file = io.open(path, "r")
    if file == nil then
        return nil
    end
    local content = file:read("*a")
    file:close()
    return content
end

--- Returns true when the path can be opened for reading.
function detect.file_exists(path)
    return erlangUtils.file_exists(path)
end

--- Returns true when the file can run. On Windows that is the file itself. Elsewhere the execute bit
--- must be set for the user vfox runs as, which `test -x` checks. vfox links an installation only when
--- one of the PATH directories holds a command, so a file that cannot run would fail to link.
function detect.is_runnable(path)
    if erlangUtils.is_windows() then
        return detect.file_exists(path)
    end
    return os.execute("test -x " .. erlangUtils.shell_quote(path)) == 0
end

-- Pass paths as data and read UTF-8 back, regardless of the console code page.
local function windows_command(path, script)
    return [[""%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "]]
        .. "$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); $p = "
        .. erlangUtils.powershell_path(path)
        .. "; "
        .. script:gsub("\n", " ")
        .. '" 2>nul"'
end

--- Lists the immediate children of dir as full paths, or {} when dir cannot be listed.
function detect.list_children(dir)
    if dir == nil or dir == "" or io.popen == nil then
        return {}
    end
    local command
    if erlangUtils.is_windows() then
        command = windows_command(dir, "Get-ChildItem -LiteralPath $p -Directory -Force -Name")
    else
        command = "ls -1 " .. erlangUtils.shell_quote(dir) .. " 2>/dev/null"
    end
    local handle = io.popen(command, "r")
    if handle == nil then
        return {}
    end
    -- vfox replaces io.popen on Windows with a handle that has read, write and close, but no
    -- lines method. Read line by line with read("*l"), which returns nil at the end, so the
    -- same code works on every platform.
    local result = {}
    while true do
        local line = handle:read("*l")
        if line == nil then
            break
        end
        local name = erlangUtils.trim(line)
        if name ~= "" then
            table.insert(result, erlangUtils.join(dir, name))
        end
    end
    handle:close()
    return result
end

--- Lists the children of dir whose lower-cased names start with one of prefixes.
function detect.list_matching(dir, prefixes)
    local result = {}
    for _, child in ipairs(detect.list_children(dir)) do
        local name = string.lower(basename(child))
        for _, prefix in ipairs(prefixes) do
            if string.sub(name, 1, #prefix) == prefix then
                table.insert(result, child)
                break
            end
        end
    end
    return result
end

--- Returns true for paths that vfox manages itself, which must never be detected.
local function is_vfox_managed(path)
    local p = string.lower(path or ""):gsub("\\", "/") .. "/"
    return string.find(p, "/.vfox/", 1, true) ~= nil
end

-- Resolve-Path alone leaves junctions in place. Follow both junctions and symlinks, including
-- in a parent (e.g. a linked prefix above lib/erlang). Windows PowerShell 5.1 has Target but
-- not ResolveLinkTarget. Resolve relative targets against their parent and bound link chains.
local windows_root = [[
    $p = [IO.Path]::GetFullPath($p);
    for ($i = 0; $i -lt 64; $i++) {
        $dir = Get-Item -LiteralPath $p -Force;
        while ($dir -and -not ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $dir = $dir.Parent };
        if (-not $dir) { [Console]::WriteLine($p); exit 0 };
        $target = [string](Get-Item -LiteralPath $dir.FullName -Force).Target;
        if (-not $target) { exit 1 };
        $next = [IO.Path]::Combine($dir.Parent.FullName, $target);
        $p = [IO.Path]::GetFullPath($next + $p.Substring($dir.FullName.Length))
    };
    exit 1
]]

--- A moving alias such as mise's "28" must not change an already linked 28.1.
function detect.physical_root(path)
    if io.popen == nil then
        return nil
    end
    local windows = erlangUtils.is_windows()
    local command = windows and windows_command(path, windows_root)
        or "cd -P " .. erlangUtils.shell_quote(path) .. " 2>/dev/null && pwd -P"
    local pipe = io.popen(command, "r")
    if pipe == nil then
        return nil
    end
    local root = pipe:read("*l")
    local status = pipe:close()
    if not root or (status ~= 0 and status ~= true) then
        return nil
    end
    if windows then
        if root:match("^%a:[/\\]") or root:match("^\\\\[^\\]+\\[^\\]+") then
            return (root:gsub("\r$", ""))
        end
    elseif root:sub(1, 1) == "/" then
        return root
    end
    return nil
end

--- Prefer the release selected by start_erl.data. Match its name against
--- actual children so an invalid marker can never name a path outside releases/.
local function release_version(root)
    local releases = under(root, "releases")
    local start = detect.read_file(under(releases, "start_erl.data")) or ""
    local active = start:match("^%s*%S+%s+(%S+)%s*$")
    local versions = {}
    for _, dir in ipairs(detect.list_children(releases)) do
        local text = detect.read_file(under(dir, "OTP_VERSION"))
        if text ~= nil then
            local version = erlangUtils.trim(text)
            if version ~= "" then
                if basename(dir) == active then
                    return version
                end
                table.insert(versions, version)
            end
        end
    end
    -- Some packages omit the marker. Avoid choosing a stale directory by
    -- lexical order and use the same release ordering as vfox search.
    erlangUtils.sort_version_names(versions)
    return versions[1]
end

--- Returns the Erlang/OTP root under dir and its version, or nil. dir is either the root
--- itself (it holds bin and releases) or a prefix whose lib/erlang is the root.
local function otp_root(dir)
    local exe = erlangUtils.is_windows() and "erl.exe" or "erl"
    for _, root in ipairs({ dir, under(dir, "lib", "erlang") }) do
        if detect.is_runnable(under(root, "bin", exe)) then
            local physical = detect.physical_root(root)
            local version = physical and not is_vfox_managed(physical) and release_version(physical)
            if version then
                return physical, version
            end
        end
    end
    return nil, nil
end

--- Like mise's var_path, expand only a leading ~ path component, never shell syntax.
local function mise_path(name)
    local value = erlangUtils.get_config_from_env(name)
    local windows = erlangUtils.is_windows()
    if not value or (value ~= "~" and not value:match(windows and "^~[/\\]" or "^~/")) then
        return value
    end

    -- Only an absolute MISE_TILDE_HOME overrides the user's home. mise folds
    -- .. in that override, but keeps it in the path following the tilde.
    local override = erlangUtils.get_config_from_env("MISE_TILDE_HOME") or ""
    local base
    if windows then
        override = override:gsub("/", "\\")
        base = override:match("^%a:\\") or override:match("^\\\\[^\\]+\\[^\\]+")
    else
        base = override:match("^/")
    end
    local component = windows and "[^/\\]+" or "[^/]+"
    local parts = {}
    if base then
        for part in override:sub(#base + 1):gmatch(component) do
            if part == ".." then
                parts[#parts] = nil
            elseif part ~= "." then
                table.insert(parts, part)
            end
        end
    else
        base = erlangUtils.get_config_from_env(windows and "USERPROFILE" or "HOME")
    end
    for part in value:sub(2):gmatch(component) do
        if part ~= "." then
            table.insert(parts, part)
        end
    end
    if not base or #parts == 0 then
        return base
    end
    return erlangUtils.join(base, table.concat(parts, erlangUtils.path_sep()))
end

--- Candidate locations, each with mode: "self" (the path is one root or prefix), "children"
--- (every child is one) or "matching" (children whose names start with one of prefixes).
function detect.candidate_roots()
    local roots = {}
    local function add(path, note, mode, prefixes)
        if type(path) == "string" and path ~= "" then
            table.insert(roots, { path = path, note = note, mode = mode, prefixes = prefixes })
        end
    end

    local data_home = mise_path("XDG_DATA_HOME")
    if erlangUtils.is_windows() then
        local profile = erlangUtils.get_config_from_env("USERPROFILE")
        data_home = data_home or mise_path("LOCALAPPDATA") or (profile and under(profile, "AppData", "Local"))
        local programfiles = os.getenv("ProgramFiles") or "C:\\Program Files"
        local programfiles_x86 = os.getenv("ProgramFiles(x86)")
        local prefixes = { "erlang otp", "erl" }
        add(programfiles, "installed in Program Files", "matching", prefixes)
        add(programfiles_x86, "installed in Program Files (x86)", "matching", prefixes)
    else
        add("/usr/lib/erlang", "installed by a system package", "self")
        add("/usr/local/lib/erlang", "installed under /usr/local", "self")
        add("/opt/erlang", "installed under /opt/erlang", "children")
        add("/opt/homebrew/opt/erlang", "installed by Homebrew", "self")
        add("/usr/local/opt/erlang", "installed by Homebrew", "self")
        add("/home/linuxbrew/.linuxbrew/opt/erlang", "installed by Homebrew", "self")
        add("/opt/homebrew/Cellar/erlang", "installed by Homebrew", "children")
        add("/usr/local/Cellar/erlang", "installed by Homebrew", "children")
        add("/home/linuxbrew/.linuxbrew/Cellar/erlang", "installed by Homebrew", "children")
        local home = erlangUtils.get_config_from_env("HOME")
        if home then
            data_home = data_home or under(home, ".local", "share")
            add(under(home, ".asdf", "installs", "erlang"), "installed by asdf", "children")
        end
    end

    local data = mise_path("MISE_DATA_DIR") or (data_home and under(data_home, "mise"))
    local installs = mise_path("MISE_INSTALLS_DIR") or (data and under(data, "installs"))
    if installs then
        add(under(installs, "erlang"), "installed by mise", "children")
    end
    return roots
end

--- Finds every Erlang/OTP installation on the machine. Results are sorted by version and
--- path, with one entry per version: vfox links the first entry for a version and skips the
--- rest as already linked, so the order decides which copy is offered.
function detect.find_all()
    local found = {}
    local seen_dirs = {}
    local seen_roots = {}
    for _, candidate in ipairs(detect.candidate_roots()) do
        local dirs
        if candidate.mode == "children" then
            dirs = detect.list_children(candidate.path)
        elseif candidate.mode == "matching" then
            dirs = detect.list_matching(candidate.path, candidate.prefixes)
        else
            dirs = { candidate.path }
        end
        for _, dir in ipairs(dirs) do
            if not seen_dirs[dir] and not is_vfox_managed(dir) then
                seen_dirs[dir] = true
                local root, version = otp_root(dir)
                if root ~= nil and not seen_roots[root] then
                    seen_roots[root] = true
                    table.insert(found, { version = version, path = root, note = candidate.note })
                end
            end
        end
    end

    table.sort(found, function(a, b)
        if a.version ~= b.version then
            return a.version < b.version
        end
        return a.path < b.path
    end)

    local result = {}
    local seen_versions = {}
    for _, item in ipairs(found) do
        if not seen_versions[item.version] then
            seen_versions[item.version] = true
            table.insert(result, item)
        end
    end
    return result
end

return detect
