// Copyright 2026 vfox-erlang contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

#include <ei.h>
#include <erl_nif.h>

/* Initialize an unpublished C node without contacting epmd or relying on DNS. */
int main(void) {
    ei_cnode node;
    if (ei_init() < 0) return 1;
    return ei_connect_xinit(&node, "localhost", "vfox", "vfox@localhost",
                            NULL, "test", 0) < 0;
}
