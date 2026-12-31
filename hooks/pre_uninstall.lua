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

local utils = require("erlang_utils")

-- Project settings can supply environment variables. The request selects an
-- installation, but only a fresh keypress on its console can authorize a skip.
local function confirm_skip(main, request)
    local target = main.name .. "@" .. main.version
    if request ~= target or target:find("[*?%c]") or main.path:find("%c") then
        error("VFOX_ASK_SKIP_WINDOWS_CLEANUP must match the exact installed erlang@version. Uninstall cancelled.", 0)
    end
    if os.getenv("CI") or os.getenv("GITHUB_ACTIONS") then
        error("Cannot skip Windows installer cleanup in CI. Uninstall cancelled.", 0)
    end

    local console = io.open([[\\.\CONOUT$]], "r+")
    if not console then
        error("Skipping Windows installer cleanup requires a console. Uninstall cancelled.", 0)
    end
    local warning = "Windows uninstall records, shortcuts and file associations may remain."
    local written = console:write(
        "\r\nRemove "
            .. target
            .. " and its uninstaller from:\r\n"
            .. main.path
            .. "\r\n"
            .. warning
            .. "\r\nPress uppercase S to skip cleanup and delete the directory, or N to cancel (default in 20 seconds).\r\n"
    )
    if not console:close() or not written then
        error("Could not display the cleanup warning. Uninstall cancelled.", 0)
    end

    -- Use the system device path, not PATH or a project-provided SystemRoot.
    -- cmd.exe cannot launch choice through the extended \\?\ prefix.
    local system = [[\\.\GLOBALROOT\SystemRoot\System32\]]
    -- Redirection from CONIN$ gives choice a read-only handle. Keep the
    -- console's read/write handle and reject redirected input with timeout.
    local choice = system
        .. [[timeout.exe /T 0 >nul 2>&1 || exit /b 1 & ]]
        .. system
        .. [[choice.exe /C NS /CS /T 20 /D N >\\.\CONOUT$ 2>&1]]
    local cmd = package.loaded["vfox.cmd"]
    local status
    if cmd and cmd.stream then
        status = cmd.stream(choice, { shell = { system .. "cmd.exe", "/d", "/c" } })
    else
        -- On Windows vfox's os.execute folds all nonzero exit codes into 1.
        local pipe = io.popen and io.popen(choice, "r")
        status = pipe and pipe:close()
    end
    if status ~= 2 then -- S is the second choice; Ctrl+C returns 0.
        error("Skipping Windows installer cleanup was not confirmed. Uninstall cancelled.", 0)
    end
    print("Skipping Windows installer cleanup for " .. target .. ". " .. warning)
end

-- vfox skips linked versions. Only an installer under this SDK's release
-- directory can own Windows registrations, never a program found on PATH.
function PLUGIN:PreUninstall(ctx)
    if not utils.is_windows() then
        return
    end
    local sdk = ctx.main.path
    if not utils.file_exists(utils.join(sdk, [[release\Uninstall.exe]])) then
        return
    end
    local request = os.getenv("VFOX_ASK_SKIP_WINDOWS_CLEANUP")
    if request then
        return confirm_skip(ctx.main, request)
    end
    local script = utils.join(RUNTIME.pluginDirPath, [[lib\uninstall.ps1]])
    -- Allow the bundled local script on Windows clients for this process only.
    -- Group Policy still takes precedence. Older installs can contain ! and %.
    local cmd = [[""%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive ]]
        .. [[-ExecutionPolicy RemoteSigned -Command "$ErrorActionPreference = 'Stop'; & ]]
        .. utils.powershell_path(script)
        .. " -Sdk "
        .. utils.powershell_path(sdk)
        .. '""'
    if os.execute(cmd) ~= 0 then
        error("Could not clean up the Erlang/OTP Windows installer. Check the error above and retry.", 0)
    end
end
