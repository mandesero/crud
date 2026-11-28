# Local VECTOR verification

Run on Ubuntu 24.04 x86_64 on 2026-11-28.

| Source | Commit |
| --- | --- |
| CRUD base | `13523e3719e4d49945197b35b884e6d65dd4ed92` |
| CRUD RFC | `1065bd56de3a9eff59a7f7bb18a60e092c2ae26e` |
| `mandesero/tarantool` | `64cf68c825fc481c472e8e565c82335eb7695dc2` |
| Tarantool USearch submodule | `ea0c158fdcf295ad03a39e39b320e74180c25602` |
| `mandesero/vshard` | `674cda708d957cc145aa4f0622804bb5c2f8007a` |
| vshard `test-run` submodule | `aaba736747cf2acf77eba41ec38878c9dbe1fea0` |
| Stock `tarantool/vshard` 0.1.42 | `523c3e172a8239a66d896fc3dd7b42140709cba5` |

## VECTOR correctness

The local executable reported `3.10.0-entrypoint-114-g64cf68c82`, Debug,
GCC 13.3. The Tarantool checkout matched the full SHA above. The disposable
vshard checkout used `git submodule update --init --recursive`. The test Lua
path used the source tags for Luatest 1.0.1, checks 3.3.0 and errors 2.2.1.
The Python environment used `tarantool==0.12` with system site packages.

```bash
review=/tmp/crud-vector-review.Ef1Has
export TARANTOOL_BIN=/tmp/tnt-vector-build/src/tarantool
export VSHARD_ROOT="$review/vshard-vector"
export VARDIR=/tmp/t-crud-vector-collation
export PATH="$(dirname "$TARANTOOL_BIN"):$PATH"
export LUA_PATH=';;'
for dir in "$PWD" "$VSHARD_ROOT" "$review"/src/{checks,errors,luatest}; do
    LUA_PATH="$dir/?.lua;$dir/?/init.lua;$LUA_PATH"
done
tarantool "$review/src/luatest/bin/luatest" -v test/vector \
    test/unit/vector_unavailable_test.lua test/unit/privileges_test.lua

export PATH="$review/python/bin:$PATH"
export LUA_PATH="$review/src/checks/?.lua;$review/src/checks/?/init.lua;$review/src/errors/?.lua;$review/src/errors/?/init.lua;;"
CRUD_VECTOR_VARDIR="$review/cluster-collation" test/vshard-vector/run.sh
```

- Luatest passed all 12 cases. The three-replicaset fixture passed, including
  migration during a protected search, the remaining budget after refs,
  timeout, schema mismatch, and revoking the effective caller's read privilege
  on one master.
- The same focused suites and the cluster fixture also passed on a local
  `tarantool/testing:ubuntu-jammy` build with GCC 11.4. The build used a
  recursive Tarantool checkout and the following commands inside the image.

```sh
git fetch --no-tags https://github.com/tarantool/tarantool.git \
    refs/tags/3.10.0-entrypoint:refs/tags/3.10.0-entrypoint
cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug
cmake --build build --target tarantool -j 8
build/src/tarantool --version
```

## Stock CRUD and lint

The stock worktree used vshard 0.1.42, ddl 1.7.1, and the same Luatest,
checks and errors versions under `.rocks/share/tarantool`. The old-core
run used Docker's `tarantool/tarantool:2.11` image, which reported
`2.11.5-0-g12a9ceb870`.

```sh
docker run --rm --pull=never --network none --user "$(id -u):$(id -g)" \
    --mount "type=bind,source=$review,target=$review" \
    -w "$review/stock-checkout" --entrypoint sh tarantool/tarantool:2.11 -ec '
    export LUA_PATH="$PWD/?.lua;$PWD/?/init.lua;$PWD/.rocks/share/tarantool/?.lua;$PWD/.rocks/share/tarantool/?/init.lua;;"
    export VARDIR=/tmp/t-crud-stock211
    tarantool .rocks/bin/luatest -v
'
```

The full 2.11 run passed 4,271 tests, with 2,163 skips and zero failures.
The focused 2.11 run passed compatibility and the three privilege cases
and skipped all eight VECTOR-only cases. On stock
`3.9.0-entrypoint-63-g0bf19dcc6`, the roles, compatibility and privileges run
passed seven cases and skipped eight VECTOR-only cases. The full CMake run
passed 20,611 tests, with 8,003 skips and zero failures. The host CMake run
used a higher soft descriptor limit after Luatest exhausted the default 1,024.
The full stock runs used the revision before the VECTOR-only collation fix.

```sh
cd "$review/stock-checkout"
export LUA_PATH="$PWD/?.lua;$PWD/?/init.lua;$PWD/.rocks/share/tarantool/?.lua;$PWD/.rocks/share/tarantool/?/init.lua;;"
VARDIR=/tmp/t-crud-roles39 /usr/local/bin/tarantool .rocks/bin/luatest -v \
    test/integration/role_test.lua test/vector \
    test/unit/vector_unavailable_test.lua test/unit/privileges_test.lua
cmake -S . -B "$review/stock-build" -DLUATEST="$PWD/.rocks/bin/luatest"
ulimit -Sn 65536
VARDIR=/tmp/t-crud-stock39-limit cmake --build "$review/stock-build" --target luatest-no-coverage
```

From the CRUD checkout, `/home/ubuntu/luatest/.rocks/bin/luacheck .`
reported zero warnings and errors across 195 files using Tarantool's
Luacheck 0.23.0. The syntax and workflow checks also passed.

```sh
sh -n test/vshard-vector/run.sh
docker run --rm --pull=never --mount type=bind,source="$PWD",target=/repo,readonly \
    -w /repo rhysd/actionlint:latest .github/workflows/vector_search.yml
```

## Changes from the RFC and limits

- The series uses `embedding` and the final tuple/distance-array API on
  storage. Missing native facilities and mismatched result arrays produce
  explicit errors. Bucket IDs in range are normalized before routing and
  coverage checks so Lua numbers and `uint64` IDs have the same identity.
- Collation fingerprints use the read-accessible system view `_vcollation`.
  The two-replicaset Luatest cluster verifies the effective caller's read
  privileges with a composite, collated primary key.
- The compatibility test initializes CRUD with the stock vshard API, and the
  three-replicaset fixture exercises a read privilege revocation on one
  master. The ordinary CI workflow files match the CRUD base.
- The dedicated workflow uses Jammy, fetches the upstream version tag for
  CMake, and loads the Lua test dependencies from versioned source tags.
  The benchmark, historical reports, and RFC JSON results are on
  `mandesero/vector-index-benchmarks`. The runnable benchmark completed
  five profiles of 30 requests with three participants in an isolated Jammy
  smoke run. The fixture uses loopback ports 3301 through 3305.
- Verification covered local CE with stock vshard. Hosted GitHub Actions,
  Cartridge and Enterprise matrix entries remain outside these runs.
