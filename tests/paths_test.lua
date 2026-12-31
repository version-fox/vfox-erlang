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

local dirs = {}
utils.directory_exists = function(path)
    return dirs[path] == true
end

local function check(sdk, include, lib)
    dirs = {}
    if include then
        dirs[include] = true
    end
    if lib then
        dirs[lib] = true
    end
    local result = plugin:Paths({ path = sdk })
    if not include and not lib then
        assert(result == nil, "no development directories")
        return
    end
    assert(result, sdk .. ": missing development paths")
    assert(result.paths.include == include, sdk .. ": unexpected include directory")
    assert(result.paths.lib == lib, sdk .. ": unexpected library directory")
end

check("/src", "/src/release/lib/erlang/usr/include", "/src/release/lib/erlang/usr/lib")
check("/bob", "/bob/usr/include", "/bob/usr/lib")
check("/usr/local", "/usr/local/lib/erlang/usr/include", nil)
check("/runtime", nil, nil)
RUNTIME.osType = "darwin"
check("/prebuilt", "/prebuilt/release/usr/include", "/prebuilt/release/usr/lib")
RUNTIME.osType = "windows"
check([[C:\My SDK]], [[C:\My SDK\release\usr\include]], [[C:\My SDK\release\usr\lib]])
check([[D:\OTP]], nil, [[D:\OTP\usr\lib]])
