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
-- vfox add --alias otp leaves main.name unchanged. Older releases allowed
-- cmd metacharacters in the home directory.
local sdk = [[C:\Users\A B!%TEMP%\版本\cache\otp\v-27.3.4\erlang-27.3.4]]
RUNTIME.pluginDirPath = [[D:\O'Brien!%TEMP%\plugin\otp]]
local ctx = { main = { name = "erlang", path = sdk, version = "27.3.4" } }
local target = "otp@27.3.4"
local env = { VFOX_ASK_SKIP_WINDOWS_CLEANUP = target }
local state = { calls = 0, exit = 0, prompts = 0, choice = 2 }
os.getenv = function(name)
    return env[name]
end
io.open = function()
    return nil, "Access is denied"
end
os.execute = function(command)
    state.calls = state.calls + 1
    assert(not command:find("%TEMP%", 1, true) and not command:find("!"), "cmd.exe must not expand paths")
    for _, path in ipairs({ RUNTIME.pluginDirPath .. [[\lib\uninstall.ps1]], sdk }) do
        assert(command:find(table.concat({ path:byte(1, -1) }, ","), 1, true), "missing literal path: " .. path)
    end
    return state.exit
end

plugin:PreUninstall(ctx)
assert(state.calls == 0, "Unix has no Windows installer")
RUNTIME.osType = "windows"
env.VFOX_ASK_SKIP_WINDOWS_CLEANUP = nil
plugin:PreUninstall(ctx)
assert(state.calls == 1, "an unreadable uninstaller still needs an ownership check")

-- Even if a project requests the right version, only the console can approve.
io.open = function(path)
    if path == sdk .. [[\release\Uninstall.exe]] then
        return nil, "Access is denied"
    end
    assert(path:find("CONOUT$", 1, true))
    if state.noConsole then
        return nil
    end
    return {
        write = function(_, text)
            assert(text:find(target, 1, true) and text:find(sdk, 1, true))
            state.prompts = state.prompts + 1
            return not state.writeFailed
        end,
        close = function()
            return true
        end,
    }
end
io.popen = function(command)
    assert(command:find("timeout.exe /T 0", 1, true) and command:find("CONOUT$", 1, true))
    assert(command:find("/C NS /CS /T 20 /D N", 1, true) and not command:find("27.3", 1, true))
    return {
        close = function()
            return state.choice
        end,
    }
end
env.VFOX_ASK_SKIP_WINDOWS_CLEANUP = target
plugin:PreUninstall(ctx)
assert(state.prompts == 1 and state.calls == 1, "confirmed skip must not run PowerShell")

for _, request in ipairs({ "otp@27.3", "otp@*", "erlang@27.3.4" }) do
    env.VFOX_ASK_SKIP_WINDOWS_CLEANUP = request
    assert(not pcall(plugin.PreUninstall, plugin, ctx), request)
end
env.VFOX_ASK_SKIP_WINDOWS_CLEANUP = target
env.CI = "true"
assert(not pcall(plugin.PreUninstall, plugin, ctx), "CI must not prompt")
env.CI = nil
state.noConsole = true
assert(not pcall(plugin.PreUninstall, plugin, ctx), "no console")
state.noConsole = false
assert(state.prompts == 1, "invalid requests must stop before the prompt")
state.writeFailed = true
assert(not pcall(plugin.PreUninstall, plugin, ctx), "the warning must be visible")
state.writeFailed = false
for _, status in ipairs({ 0, 1, 255, true, "2" }) do
    state.choice = status
    assert(not pcall(plugin.PreUninstall, plugin, ctx), "unexpected approval: " .. tostring(status))
end
assert(state.calls == 1, "never fall back to cleanup on cancellation")

env.VFOX_ASK_SKIP_WINDOWS_CLEANUP = nil
state.exit = 1
assert(not pcall(plugin.PreUninstall, plugin, ctx), "do not remove the SDK after cleanup failed")
