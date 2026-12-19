#!/bin/bash
# Cross-configure Node: target "arm" => V8 builds for ARM-32 and executes it with its own simulator on the wasm32 host.
# TARGET_ARCH=riscv32 is an EXPERIMENTAL probe (V8 marks riscv32 deprecated); expect it to fail somewhere, the log says where.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"
: "${KIT:?}"; TARGET_ARCH=${TARGET_ARCH:-arm}; SRC=$NW/node-src
export PATH="$KIT/bin:$PATH" LD_LIBRARY_PATH="$KIT/lib"
cd "$SRC"
if [ "$TARGET_ARCH" = riscv32 ] && [ ! -f .nw-riscv32 ]; then
  grp "EXPERIMENT: retarget the tree from arm to riscv32"
  python3 - <<'PY'
import re
def sub(p, f):
    s = open(p).read(); n = f(s)
    assert n != s, "no change in " + p
    open(p, "w").write(n)
sub("deps/v8/include/v8config.h", lambda s: s
    .replace("#define V8_TARGET_ARCH_ARM 1\n#else\n#error Target architecture was not detected",
             "#define V8_TARGET_ARCH_RISCV32 1\n#else\n#error Target architecture was not detected")
    .replace("(V8_TARGET_ARCH_RISCV32 && !(V8_HOST_ARCH_IA32 || V8_HOST_ARCH_RISCV32))",
             "(V8_TARGET_ARCH_RISCV32 && !(V8_HOST_ARCH_IA32 || V8_HOST_ARCH_RISCV32 || V8_HOST_ARCH_WASM32))"))
sub("configure.py", lambda s: s.replace("'riscv64', 'loong64')", "'riscv64', 'riscv32', 'loong64')", 1)
                              .replace("  'riscv64': ('riscv64',),", "  'riscv64': ('riscv64',),\n  'riscv32': ('riscv32',),", 1))
for p in ("tools/v8_gypfiles/v8.gyp", "tools/v8_gypfiles/toolchain.gypi"):
    # lower-case (conditions, GN-scraper regexes), the V8_TARGET_ARCH_RISCV64 define and the 64-bit xlen
    sub(p, lambda s: s.replace("riscv64", "riscv32").replace("RISCV64", "RISCV32").replace("__riscv_xlen=64", "__riscv_xlen=32"))
PY
  touch .nw-riscv32; endgrp
fi
case "$TARGET_ARCH" in arm) EXTRA="--with-arm-fpu=vfpv3";; *) EXTRA="";; esac
AB="$SRC/deps/v8/third_party/abseil-cpp"
grp "configure.py ($TARGET_ARCH)"
# host = 32-bit x86 built without SSE: Highway needs its portable EMU128 target there. No -msse2: it defines __SSE2__ and
# string-hasher.cc then uses a 64-bit-only intrinsic. FFI is off (needs executable memory), Maglev is off (not needed with the simulator).
run env CC="$NW/bin/wasm-cc" CXX="$NW/bin/wasm-cxx" AR=llvm-ar-19 RANLIB=llvm-ranlib-19 \
  CC_host="ccache gcc -m32" CXX_host="ccache g++ -m32" AR_host=ar LINK_host="g++ -m32" \
  CXXFLAGS="-I$AB" CXXFLAGS_host="-I$AB -DHWY_BROKEN_EMU128=0 -DHWY_COMPILE_ONLY_EMU128" \
  python3 configure.py --dest-os=linux --dest-cpu="$TARGET_ARCH" --cross-compiling --ninja \
    --without-intl --without-node-snapshot --without-inspector --without-ssl --without-ffi --v8-lite-mode --v8-disable-maglev $EXTRA
endgrp
grp "generated configuration"
grep -nE '"(v8_enable_lite_mode|v8_enable_webassembly|arm_fpu|target_arch|host_arch|v8_target_arch)"' config.gypi || true
echo "ninja steps for 'node': $(ninja -C out/Release -n node 2>/dev/null | tail -1)"
endgrp
