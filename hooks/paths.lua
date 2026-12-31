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

-- Source builds put the launchers in release/bin but the development files
-- in release/lib/erlang/usr. Never combine headers and libraries from two roots.
function PLUGIN:Paths(ctx)
    local roots = utils.install_roots(ctx.path)
    table.insert(roots, 1, utils.join(utils.join(roots[1], "lib"), "erlang"))
    for _, root in ipairs(roots) do
        local usr = utils.join(root, "usr")
        local paths = {}
        for _, name in ipairs({ "include", "lib" }) do
            local dir = utils.join(usr, name)
            if utils.directory_exists(dir) then
                paths[name] = dir
            end
        end
        if next(paths) then
            return { paths = paths }
        end
    end
    return nil
end
