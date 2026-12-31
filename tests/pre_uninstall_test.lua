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
local sdk = [[C:\Users\A B\cache\erlang\v-27.3.4\erlang-27.3.4]]
local ctx = { main = { path = sdk, version = "27.3.4" } }
local state = { calls = 0, exit = 0 }
local files = {}
utils.file_exists = function(path)
    return files[path] == true
end
os.execute = function(command)
    state.calls = state.calls + 1
    assert(command:find('"' .. sdk .. '"', 1, true), "SDK must be one literal argument: " .. command)
    return state.exit
end

files[sdk .. [[\release\Uninstall.exe]]] = true
plugin:PreUninstall(ctx)
RUNTIME.osType = "windows"
files[sdk .. [[\release\Uninstall.exe]]] = nil
plugin:PreUninstall(ctx)
assert(state.calls == 0, "no installer to clean up")
files[sdk .. [[\release\Uninstall.exe]]] = true
plugin:PreUninstall(ctx)
assert(state.calls == 1, "check Windows installer ownership")

state.exit = 1
assert(not pcall(plugin.PreUninstall, plugin, ctx), "do not remove the SDK after cleanup failed")
local unsafe = [[C:\%TEMP%\v-27.3.4\erlang-27.3.4]]
files[unsafe .. [[\release\Uninstall.exe]]] = true
ctx.main.path = unsafe
assert(not pcall(plugin.PreUninstall, plugin, ctx) and state.calls == 2, "cmd.exe must not expand a path")
