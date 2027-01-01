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

local plugin = require("vfox.test").load({ os = "linux", arch = "amd64" })
local utils = require("erlang_utils")
-- vfox 1.1.0 can run the Lua tests but does not know the Paths hook yet.
if not plugin.Paths then
    require("paths")
    plugin = PLUGIN
end

local entries = {}
utils.file_exists = function(path)
    return entries[path] == true
end

local function check(sdk, bin, include, lib, extra)
    local exe = RUNTIME.osType == "windows" and "\\erl.exe" or "/erl"
    entries = { [bin .. exe] = true }
    if include then
        entries[include] = true
    end
    if lib then
        entries[lib] = true
    end
    for _, path in ipairs(extra or {}) do
        entries[path] = true
    end
    local ctx = { path = sdk }
    assert(plugin:EnvKeys(ctx)[1].value == bin, sdk .. ": unexpected bin directory")
    local result = plugin:Paths(ctx)
    if not include and not lib then
        assert(result == nil, sdk .. ": no development directories")
        return
    end
    assert(result, sdk .. ": missing development paths")
    assert(result.paths.include == include, sdk .. ": unexpected include directory " .. tostring(result.paths.include))
    assert(result.paths.lib == lib, sdk .. ": unexpected library directory " .. tostring(result.paths.lib))
end

-- Only lib/erlang has an erl. An unrelated release/usr must not win, even if complete.
check("/prefix", "/prefix/lib/erlang/bin", "/prefix/lib/erlang/usr/include", "/prefix/lib/erlang/usr/lib", {
    "/prefix/release/usr/include",
    "/prefix/release/usr/lib",
})
check("/runtime", "/runtime/lib/erlang/bin", nil, nil, { "/runtime/release/usr/include", "/runtime/release/usr/lib" })

check("/src", "/src/release/bin", "/src/release/lib/erlang/usr/include", "/src/release/lib/erlang/usr/lib")
check("/src", "/src/release/bin", "/src/release/lib/erlang/usr/include", nil, {
    "/src/release/usr/lib",
    "/src/lib/erlang/bin/erl",
    "/src/lib/erlang/usr/lib",
})
check("/bob", "/bob/bin", "/bob/usr/include", "/bob/usr/lib", { "/bob/release/lib/erlang/usr/include" })
check("/usr/local", "/usr/local/lib/erlang/bin", "/usr/local/lib/erlang/usr/include", nil, {
    "/usr/local/bin/erl",
    "/usr/local/usr/lib",
})
RUNTIME.osType = "darwin"
check("/prebuilt", "/prebuilt/release/bin", "/prebuilt/release/usr/include", "/prebuilt/release/usr/lib")
RUNTIME.osType = "windows"
check([[C:\My SDK]], [[C:\My SDK\release\bin]], [[C:\My SDK\release\usr\include]], [[C:\My SDK\release\usr\lib]])
check([[D:\OTP]], [[D:\OTP\bin]], nil, [[D:\OTP\usr\lib]], { [[D:\OTP\release\usr\include]] })
