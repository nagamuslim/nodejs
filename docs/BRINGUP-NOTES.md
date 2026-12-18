> Historical bring-up notes from the sandbox sessions. README.md is the current description; some statements here are superseded.

# Node.js + npm on the tombl/linux wasm guest: status (2026-12-17)

Target: Node v26.15.0 (newest stable tag seen; LTS status not checked), V8 14.6.202.34. npm is vendored in deps/npm.
Route chosen: **V8 built for target ARM (32-bit) and run by V8's own ARM simulator on a wasm32 host.** The "JIT" is emulated; no native codegen is possible in a wasm process.

## Verified (run in this sandbox; guest tests ran in the real guest, Linux 7.1.5, headless Thorium, 1-2 vCPU)
- Toolchain: native apk-tools v3.0.5 (pinned commit matched), musl sysroot via rebuild-sysroot.sh, libcxx-22.1.8-r0.apk (payload fingerprint matched repo/state.json; compiles C++23 + wasm exceptions).
- Guest: aligned_alloc up to 1536 MB succeeds, 2000 MB fails (link max-memory was 2 GiB); 8/8 pthreads; 8 MB-stack thread OK.
- musl here has NO mmap: src/mman/mmap.c is `#ifndef __wasm__`, sys/mman.h is hidden under `#ifndef __wasm__`, bits/mman.h is empty.
  -> wasm-mman-compat.h (constants+prototypes) and wasm-vm-shim.c (malloc-backed mmap/mprotect/madvise/munmap, page-state tracking).
  vmtest.c passes in the guest on 2 vCPUs (zero-fill on first commit, DONTNEED zeroing, MAP_FIXED inside a reservation, partial munmap, 1 GiB untouched PROT_NONE reservation, 4 threads).
  Not enforced: page protections (single linear memory). Not done: file-backed shared mappings, mremap.
- V8 sources: patches/0001-v8-wasm32-host.patch (new V8_HOST_ARCH_WASM32, allow ARM target on it, DebugBreak = __builtin_trap).
  With it, all of src/base (43 files, minus Windows/z/OS/UBSan-only ones), libsampler/sampler.cc, execution/clobber-registers.cc compile for wasm32.

## Added in round 2 (verified in sandbox)
- 32-bit host toolchain (gcc-multilib) works; `configure.py --dest-os=linux --dest-cpu=arm --cross-compiling --ninja --without-intl --without-node-snapshot --without-inspector --without-ssl --with-arm-fpu=vfpv3` completes.
  (--with-arm-fpu=vfpv3 is required: default `vfp` defines neither CAN_USE_ARMV7 nor CAN_USE_VFP3 and assembler-arm.cc #errors.)
- gyp passes ARM-only flags (-mfpu, -mno-thumb...) -> bin/wasm-cc, bin/wasm-cxx strip them and force-include wasm-mman-compat.h (edit cc/cxx in out/Release/build.ninja).
- Host tools built as 32-bit ELF: torque, bytecode_builtins_list_generator; torque-generated/* produced.
- Compile OK for wasm32 target: simulator-arm, simulator-base, assembler-arm, macro-assembler-arm, constants-arm, cpu-arm, frame-constants-arm, maglev-assembler-arm, regexp-macro-assembler-arm, deoptimizer, isolate, objects, heap (13 files).
- `ninja -n node`: 3883 steps (1968 target C++, 377 C, 1409 host C++ incl. 32-bit mksnapshot). Full build NOT attempted.
- CORRECTION (round 3): gen-regexp-special-case does not build with --without-intl, but it is NOT in the `ninja -n node` graph (0 matches for special-case), so it is not a blocker for this configuration.

## Native (non-simulated) JIT: analysis from reading runtime/dist/worker.js (NOT tested)
- Machine-code JIT: impossible (wasm cannot execute bytes written to its memory).
- A JIT that emits *WebAssembly* is possible in principle but needs: (1) a new V8 backend (V8 has none; only wasm *frontends*), (2) a new runtime/kernel import that compiles+instantiates a module importing env.memory and the function table.
  Obstacles seen in worker.js: user modules are exec'd via compile_begin/write/end, must import shared env.memory; every thread is its own Worker with its own instance and its own __indirect_function_table, tables are not shared between agents,
  and a Worker busy in wasm cannot receive postMessage -> new code must be installed in every thread's table at a safepoint (Atomics-based). Static musl: no dlopen.
- So: research-grade, not a drop-in. The simulator route reuses V8 unchanged.

## Not done / open
- V8 files that include generated headers (torque-generated/*, builtins-generated/*) do not compile yet: those come from V8 host tools
  (torque, bytecode_builtins_list_generator, mksnapshot...) which must be built **32-bit x86** (-m32) so struct layouts/pointer size match the ARM-32 target.
  Needs gcc-multilib / libstdc++ i386 from Ubuntu; not yet installed or tried.
- Not tried: running node's configure.py/gyp for this cross build; libuv (epoll, no fork), OpenSSL, zlib etc. (all vendored); --without-intl; --v8-lite-mode / jitless interplay with the simulator.
- Unknown: ARM simulator speed under wasm (my guess: very slow, not measured); whether simulator-arm.cc compiles on a wasm32 host (blocked on generated headers).
- Build time: not measured. On this 1-core/4 GB sandbox a full V8 build is very likely many hours; plan to run it in GitHub Actions.
- Open issue inherited from the kit: x264 multi-thread deadlock in the guest (cause unknown). V8 and libuv use thread pools, so test them early.

## Network / CA (guest side)
extra-egress-ca-TESTONLY.cpio = /etc/ssl/cert.pem (119 Mozilla roots from initramfs-systemd3) + the sandbox "Egress Gateway CA (production)" (+ hashed cert, ca-certificates.crt).
TEST ONLY, load last (`?with=./extra-egress-ca-TESTONLY.cpio`). Never ship it. Built, NOT exercised: this sandbox cannot reach Tor/Snowflake from the guest.
Verification stays ON everywhere; the guest trusts the gateway CA only in this overlay.

## Sources outside GitHub
Policy: use Ubuntu devel orig tarballs (pool/main, sha256/sha512 checked against the signed Sources index), as distro's recipes already do (libcxx, x264...). Nothing needed so far: Node vendors V8/libuv/openssl/zlib/npm.

## Round 3 (verified in sandbox / real guest)
- softmmap (user-provided, softmmap_tar.gz) replaces my shim (kept in superseded/): 25/25 in the real guest. Added to the kit as distro-softmmap.patch
  (softmmap/ dir, rebuild-sysroot.sh installs header + libsoftmmap.a, bin/wasmcc links it before libc.a). The cloned nagamuslim/distro repo (1 commit) did NOT contain softmmap; the kit tarball did.
  A plain `mmap` program now compiles/links with bare wasmcc. V8 platform-posix/platform-linux rebuilt OK against the new header.
- v8config.h patch extended: embedders on wasm32 get V8_TARGET_ARCH_ARM (V8 itself gets it from gyp defines). Without it every node src/*.cc fails.
- Compile OK for wasm32: node.cc, environment.cc, node_buffer, node_file, node_main_instance, node_os, node_platform, node_process_methods, node_worker; libuv: every object ninja lists except unix/process.c.
- Open: libuv process.c needs fork -> reimplement uv_spawn on posix_spawn (libc has it; libuv has a posix_spawn path for macOS). Only ~9 of 137 node_base files and 13 of the V8 files were compiled so far.
- WASM-NATIVE DATA POINT (QuickJS-ng master, pure C interpreter, no simulator; mini.c + bench.js), same bench.js everywhere:
    host x64 node 22.23.5 (JIT):  fib(27) 14 ms | loop 5M 6 ms   | sort 100k 28 ms  | string 100k 7 ms
    host x64 quickjs-ng native:   fib(27) 17 ms | loop 5M 127 ms | sort 100k 52 ms  | string 100k 12 ms
    guest wasm32 quickjs-ng:      fib(27) 115 ms| loop 5M 412 ms | sort 100k 105 ms | string 100k 36 ms
  The V8-on-simulator number does not exist yet (needs a built node/d8); no claim is made about it.
- kwemu (user-provided notes): aarch64 interpreter in Zig, 100.7 MIPS in the guest, no JIT because the runtime has no instantiate import - consistent with the worker.js analysis above.
