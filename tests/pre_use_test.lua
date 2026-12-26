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

local test = require("vfox.test")

local plugin = test.load({ os = "linux", arch = "amd64", env = {} })

local counter = { checks = 0 }
local function check(condition, message)
    assert(condition, message)
    counter.checks = counter.checks + 1
end

local installed = {
    ["26.2.3"] = { path = "/sdk/erlang/26.2.3", name = "erlang", version = "26.2.3" },
}
local result = plugin:PreUse({ version = "26.2.3", installedSdks = installed })
check(result.version == "26.2.3", "installed version is returned")

-- A nil result lets vfox select the newest installed patch or install a missing release for exec.
check(plugin:PreUse({ version = "26", installedSdks = installed }) == nil, "major prefix goes to vfox")
check(plugin:PreUse({ version = "26.2", installedSdks = installed }) == nil, "minor prefix goes to vfox")
check(plugin:PreUse({ version = "24.1", installedSdks = installed }) == nil, "missing release goes to vfox")
check(plugin:PreUse({ version = "24.1" }) == nil, "no installedSdks on first use")

-- A release can be installed with or without the OTP- prefix. Either spelling finds it, and an
-- exact match wins when both are installed.
local prefixed = { ["OTP-29.1.2"] = { path = "/sdk/erlang/OTP-29.1.2", name = "erlang", version = "OTP-29.1.2" } }
check(
    plugin:PreUse({ version = "29.1.2", installedSdks = prefixed }).version == "OTP-29.1.2",
    "a bare name finds the prefixed install"
)
local bare_only = { ["29.1.1"] = { path = "/sdk/erlang/29.1.1", name = "erlang", version = "29.1.1" } }
check(
    plugin:PreUse({ version = "OTP-29.1.1", installedSdks = bare_only }).version == "29.1.1",
    "a prefixed name finds the bare install"
)
local both = {
    ["29.1.2"] = { path = "/sdk/erlang/29.1.2", name = "erlang", version = "29.1.2" },
    ["OTP-29.1.2"] = { path = "/sdk/erlang/OTP-29.1.2", name = "erlang", version = "OTP-29.1.2" },
}
check(plugin:PreUse({ version = "29.1.2", installedSdks = both }).version == "29.1.2", "an exact match wins")
result = plugin:PreUse({ version = "master", installedSdks = { ["OTP-master"] = { version = "OTP-master" } } })
check(result == nil, "branches have no other spelling")

print("pre_use_test: " .. counter.checks .. " checks passed")
