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

--- Extension point, called after PreInstall, can perform additional operations,
--- such as file operations for the SDK installation directory or compile source code
--- Currently can be left unimplemented!
function PLUGIN:PostInstall(ctx)
    --- ctx.rootPath SDK installation directory
    local sdkInfo = ctx.sdkInfo["erlang"]
    local path = sdkInfo.path

    local PRE_BUILT_OS_RELEASE = erlangUtils.get_config_from_env("USE_PREBUILT_OTP")

    if RUNTIME.osType == "windows" then
        local release = sdkInfo.note
        if release == nil or release == "" then
            release = sdkInfo.version
        end
        local installer = path .. "\\" .. erlangUtils.windows_installer_name(release, RUNTIME.archType)

        -- The OTP installer is an NSIS program: /S installs silently, and /D= must be the last
        -- argument and is not quoted. A leading @ keeps cmd /c from stripping the executable's
        -- quotes when its path contains parentheses. Only the unquoted /D= needs carets.
        if path:find('[%c"%%!^&|<>]') then
            error("The Windows install path contains a cmd.exe metacharacter. Choose a different SDK path.", 0)
        end
        local install_cmd = "@"
            .. erlangUtils.shell_quote(installer)
            .. " /S /D="
            .. path:gsub("[()]", "^%0")
            .. "\\release"
        print("install cmd: " .. install_cmd)
        local status = os.execute(install_cmd)
        if status ~= 0 then
            error("Erlang/OTP install failed, please check the stdout for details.")
        end
    elseif PRE_BUILT_OS_RELEASE then
        print("Erlang/OTP install from prebuilt release: " .. PRE_BUILT_OS_RELEASE)
        local install_path = erlangUtils.shell_quote(sdkInfo.path)

        if RUNTIME.osType == "darwin" then
            -- For MacOS prebuilts from @erlef/otp_builds, the tarball contains a ready-to-use installation
            -- We need to move the contents to a 'release' subdirectory to match expected structure
            local setup_cmd = "cd "
                .. install_path
                .. ' && mkdir -p release && for item in *; do if [ "$item" != "release" ]; then mv "$item" release/; fi; done 2>/dev/null || true'
            local status = os.execute(setup_cmd)
            if status ~= 0 then
                error("Erlang/OTP install failed during file organization, please check the stdout for details.")
            end
        else
            -- With -cross, Install reads the files in cwd but writes the final root from its
            -- last argument. OTP before 25 cannot recover from an empty root. Escape for the
            -- double-quoted assignment in bin/erl, then for Install's sed replacement.
            local root = path:gsub('([\\"$`])', "\\%1"):gsub("([\\&;\n])", "\\%1")
            local install_cmd = "cd " .. install_path .. " && ./Install -cross -sasl " .. erlangUtils.shell_quote(root)
            local status = os.execute(install_cmd)
            if status ~= 0 then
                error(
                    "Erlang/OTP install failed, please check the stdout for details. Make sure you have the required utilities: https://www.erlang.org/doc/installation_guide/install#required-utilities"
                )
            end
        end
    else
        -- OTP's configure takes the install path through eval, so some characters in it break the build.
        -- PreInstall refuses such a path before the download. This check repeats it for the path that vfox gives
        -- the install, before configure starts. It raises an error, not a nil result: vfox records an install whose
        -- PostInstall returns normally, so only an error stops the install here.
        local path_refusal = erlangUtils.configure_path_refusal(path)
        if path_refusal ~= nil then
            error(path_refusal, 0)
        end

        -- Only plain, space-separated arguments are safe to pass through the shell and OTP's configure.
        local configure_args = os.getenv("OTP_CONFIGURE_ARGS") or ""
        if configure_args:find("[^%w_+.,:/@=%% \t%-]") then
            error("OTP_CONFIGURE_ARGS must contain plain options separated by spaces, without shell syntax.", 0)
        end
        print("Erlang/OTP compile configure args: " .. configure_args)

        -- Shell quoting alone cannot stop make from expanding a variable or function in DOC_TARGETS.
        local targets = os.getenv("DOC_TARGETS") or "chunks"
        if targets:find("[^%w_ \t%-]") or targets:find("^%-") or targets:find("%s%-") then
            error("DOC_TARGETS must contain target names separated by spaces, for example html chunks.", 0)
        end
        local docs_target = erlangUtils.shell_quote(targets)

        print(
            "If you enable some Erlang/OTP features, maybe you can reference this guide: https://github.com/erlang/otp/blob/master/HOWTO/INSTALL.md#configuring-1"
        )
        local source_dir = erlangUtils.shell_quote(path)
        -- A tag or a branch can be a checkout without generated scripts.
        if not erlangUtils.file_exists(path .. "/configure") then
            print("Generating configure with ./otp_build autoconf")
            if os.execute("cd " .. source_dir .. " && ./otp_build autoconf && test -x ./configure") ~= 0 then
                error("Could not generate configure. Check ./otp_build autoconf output and your autoconf version.", 0)
            end
        end
        local prefix = erlangUtils.shell_quote(path .. "/release")
        local configure_cmd = "cd " .. source_dir .. " && ./configure --prefix=" .. prefix .. " " .. configure_args

        local install_erlang_cmd = "cd " .. source_dir .. " && make && make install"
        -- install with docs chunk for IDE/REPL docs hits & type hits
        local install_erlang_docs_cmd = "cd "
            .. source_dir
            .. " && make docs DOC_TARGETS="
            .. docs_target
            .. " && make install-docs DOC_TARGETS="
            .. docs_target

        local status = os.execute(configure_cmd .. " && " .. install_erlang_cmd .. " && " .. install_erlang_docs_cmd)
        if status ~= 0 then
            error(
                "Erlang/OTP install failed, please check the stdout for details. Make sure you have the required utilities: https://www.erlang.org/doc/installation_guide/install#required-utilities"
            )
        end
    end
end
