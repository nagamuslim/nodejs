# nodejs-wasm

Experiment: Node.js (V8) + npm running inside the tombl/linux wasm32 guest (`nagamuslim/distro` toolchain, `nagamuslim/web` runtime).
Everything here is driven from GitHub Actions: verbose logs, all cores, GitHub cache, and a build that **resumes** across the 6-hour job limit.

## The approach (and why it is "simulated")
A wasm process cannot execute machine code it generates, and V8 has no wasm code generator, so V8 is built for a **32-bit target (ARM) and
runs it with V8's own ARM simulator**, compiled to wasm. Everything else (runtime, GC, parser, libuv, Node's C++) is ordinary wasm.
`--v8-lite-mode` (no optimising compilers, WebAssembly off) keeps the simulated surface small. The only non-ARM 32-bit target V8 still has is
riscv32, which V8 marks *deprecated*; it is wired in as an experiment (`archs=arm,riscv32`), nothing more. `docs/BRINGUP-NOTES.md` has the history.

## Job graph
```mermaid
flowchart LR
  plan --> kit
  kit --> preflight["preflight (arch)\nconfigure + ~30 objects"] --> gen["gen (arch)\ntorque + generated headers"] --> compile["compile (arch x N shards)\n3 time-boxed phases each"] --> link["link (arch)\nninja node, 3 phases"] --> guest["guest-test\nreal wasm guest"] --> report --> resume(("auto-resume\nre-dispatch"))
  kit --> qjs["fallback-quickjs\nPLAN C"] --> guest
  qjs --> report
```
Run it: **Actions -> nodejs-wasm -> Run workflow** (defaults are fine: `arm`, 8 shards, 270 min budget).

## How it keeps going after the time limit
1. Every ninja phase is time-boxed (`timeout -s INT`), budgets split 40/35/25 % of `budget_min` (default 270 min, i.e. ~4h30 of ninja per job, ~1h of margin before GitHub's 6h kill).
2. After **every** phase, even after a failure or timeout, the ccache is saved with `actions/cache/save` (key `ccache-<arch>-<stage>-<run>-<attempt>-<phase>`), old copies are pruned (`gh cache delete`, keep 2).
3. A new phase / job / run restores with `restore-keys` prefixes (same shard -> same arch), so finished objects come back as cache hits. Measured locally: a fresh tree with only the restored ccache rebuilt a 290-step set in **9 s with 100 % direct hits** (cold: ~7 min).
4. A stage that ended in `timeout` makes the `report` job re-dispatch the workflow (`generation+1`, up to `max_generations`). `workflow_dispatch` from `GITHUB_TOKEN` is the one event GitHub allows to trigger runs.
5. If caches were evicted (7 days unused / 10 GB repo cap), nothing breaks: the kit and the patched node tree are rebuilt/re-fetched by idempotent scripts, only time is lost.

## Backup plans (what runs if the primary path fails)
| Plan | What | When it helps |
|---|---|---|
| A | V8 lite + ARM simulator + embedded builtins as C arrays (patch 0005) | the main goal |
| gate | `preflight` compiles the files that needed patches before 8 shards are burned | fail in ~15 min instead of hours; `skip_gate=true` ignores it to harvest more errors per run |
| `force_link` | run `link` although a shard failed | see link-time errors (undefined symbols) early |
| B | `archs=arm,riscv32` (+`riscv_full=true` to continue past preflight) | tests "does it work without ARM"; V8 deprecated riscv32, expect failures |
| C | `fallback-quickjs`: QuickJS-ng built to wasm, tested in the guest, every run | always yields a working wasm-native JS engine + speed baseline (no Node APIs, no npm) |
| infra | retries on clone/curl/apt, cache fallbacks, idempotent kit/source scripts, `if: always()` log+cache upload | transient failures, evictions |
| ideas, not implemented | SpiderMonkey interpreter-only; ICU/OpenSSL builds; a JIT that emits wasm (needs a runtime import + kernel work) | if A stalls on V8 itself |

## What to paste back
Open the **report** job: step **"FAILURE DIGEST (copy this block back)"** (also in the run summary and the `digest` artifact). It lists job results,
stage states, guest-test results, and every distinct ninja error grouped with counts (plus undefined symbols from a failed link).
Raw logs: artifacts `logs-*` (full `ninja -v` logs, `.ninja_log`, configure logs, ccache statistics per phase).

## Layout
`VERSIONS.env` all pins (Node commit, distro/web commits, apk-tools commit, libcxx fingerprint, QuickJS commit) · `patches/node/*` (5) ·
`patches/distro/0001-softmmap...` (your softmmap + sysroot/wasmcc hooks) · `scripts/` · `bin/wasm-cc|cxx` (strip ARM flags, ccache) ·
`.github/workflows/build.yml`, `.github/actions/{setup,phase}` · `tests/` (smoke, bench, QuickJS runner, selenium driver helper).

## Verified in the sandbox before handing over
- All 5 node patches apply in order to the pristine v26.15.0 tree and reproduce the tested tree byte for byte; the distro patch applies cleanly at the pinned commit.
- `10-fetch-node.sh` (pinned SHA check, patches, idempotent stamp), `20-configure.sh` (arm: host ia32 / target arm / lite mode), `00-kit.sh` (apk-tools pin, sysroot, libcxx fingerprint, C/C++/mmap smoke) run unattended from a clean copy.
- `shard.py`: partitions exactly the 3802 objects `node` depends on, no overlap, no gaps (432-490 per shard of 8).
- `30-build.sh`: a forced 3-minute budget stopped at 3m00s with status `timeout`, the next phase resumed and finished the 32 preflight targets with 0 failures (incl. the previously failing objects and the host-side embedded-writer patch); ccache 100 % direct hits on rebuild.
- `60-quickjs.sh` + `50-guest-test.sh` against the real guest (QuickJS bench passes; the replacement selenium helper works with the kit's `wasm_test.py`).
- `actionlint` (with shellcheck) is clean on the workflow and actions.

## Found by the first CI runs (fixed)
- `kit` died with `E: Could not open lock file /var/lib/dpkg/lock-frontend (13: Permission denied)`: the distro's `rebuild-sysroot.sh` runs `apt-get` itself and the runner user is not root. `00-kit.sh` now replaces that line with a tool check. (My sandbox runs as root, which hid it; the kit script and the whole preflight chain are now tested as an unprivileged sudo user.)
- `force_link=true` made `link` run after a failed `kit` and fail on "Artifact not found: kit". `link` now also requires `kit` to have succeeded.
- The digest's "kit problems" section did not match "Permission denied"; it now shows error lines plus the last lines of each log.

## CI run 3 (arm, first run that got past `kit`): what it showed
Measured on GitHub (4 vCPU): `kit` OK, `preflight` OK, `gen` compiled 1204/1206 steps in 26 min. With `compile` skipped (gen failed) and `force_link`
on, `link` built the rest cold: **phase 1 hit its 108 min budget at 2869/3897 steps (status `timeout`, cache saved), phase 2 resumed and did the
remaining 1033 steps in 34 min** - so the time-box/cache-resume path works on real runners, and a cold full build on one runner is ~2.4 h
(sharding is what brings that down; untested). The whole graph then had exactly **6 failing targets, 4 causes**, all fixed and re-verified by
compiling those exact objects (host and target variants):

| failing target | cause | fix |
|---|---|---|
| host `json-stringifier`, `string-hasher` (+2 repeats) | `g++ -m32` has no SSE, Highway only gets its 1-lane scalar target ("Too many lanes") | host `-DHWY_COMPILE_ONLY_EMU128 -DHWY_BROKEN_EMU128=0` (not `-msse2`: `string-hasher.cc` then uses a 64-bit-only intrinsic) |
| `debug-support.cc` (host+target) | V8 14.6 references `Map::kImmediateSupertypeOffset`, which only exists with WebAssembly on | patch 0006 defines the constant unconditionally |
| `maglev-ir.cc` | Maglev compiled even in lite mode; `intptr_t` is `long` on wasm32 so `Move(reg, intptr_t)` is ambiguous | `--v8-disable-maglev` |
| `ffi/jit_memory.cc` | `__builtin___clear_cache` unsupported on wasm; Node FFI needs executable memory anyway | `--without-ffi` |

Also fixed: `report` crashed in the digest step (a `grep` with no match under `-e -o pipefail`), `guest-test` aborted silently on the first failing
`wasm-test` (same `set -e` cause; it now prints the log), `summarize.py` mislabelled targets for newer ninja (`FAILED: [code=1] path`), and the
riscv32 probe left `V8_TARGET_ARCH_RISCV64` / `__riscv_xlen=64` in place (now retargeted; it still may fail further down). The preflight list now
includes the objects that failed here, so the gate would have caught them.

## NOT verified (the CI run is the experiment)
- Anything that needs the whole graph on GitHub: cache restore/save semantics, artifact merging, matrix output wiring, `gh cache list/delete` flags (best-effort, `|| true`), the auto-resume dispatch.
- The full build: measured ~2.4 h cold on one 4-vCPU runner (CI run 3). Whether 8 shards bring that to well under an hour is untested; host `mksnapshot`, compiling the multi-MB `embedded.cc`/`snapshot.cc`, and the final wasm link have not been reached yet.
- Patch 0005 (builtins as C arrays) only compile-checked for the 32-bit host; whether the generated blobs load is unknown. Patch 0004 (cppgc stack scan) is unsound where cppgc relies on conservative scanning.
- Whether the linked `node` starts in the guest at all (memory ceiling `WASM_MAX_MEMORY=1.5 GiB`, thread stacks, uv_spawn via posix_spawn at runtime). Lite mode means no `WebAssembly` global (undici `fetch`), and `--without-ssl/intl/inspector` so no HTTPS/crypto for npm yet.
- Runner size: free public repos get 4 vCPU / 16 GB; a private repo gets 2 vCPU: raise `shards`. Artifacts of ccache are kept 1 day; the 10 GB cache cap is shared with everything else in the repo.
- No CA overlay is needed here (CI never talks to the sandbox gateway); the guest tests use no network.
