#!/bin/bash
# Builds the wasm32 toolchain kit in ./kit : nagamuslim/distro @ pinned SHA + softmmap patch + apk-tools + musl sysroot + libcxx.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"; source VERSIONS.env
R="$NW/scripts/retry.sh 4 20"; SUDO=$(command -v sudo || true)
export KIT="$NW/kit"; rm -rf kit sr apk-tools kit.tar.zst
grp "apt packages"
run $R $SUDO apt-get update -qq
run $R $SUDO apt-get install -y -qq --no-install-recommends clang-19 lld-19 llvm-19 libclang-rt-19-dev-wasm32 make perl fakeroot cpio \
  libssl-dev zlib1g-dev libzstd-dev python3 file xxd git ca-certificates meson ninja-build pkg-config rsync flex bison bc zstd xz-utils gcc-multilib g++-multilib ccache
endgrp
grp "distro kit @ $DISTRO_SHA"
run $R git clone --quiet "$DISTRO_REPO" kit
run git -C kit checkout -q "$DISTRO_SHA"
test "$(git -C kit rev-parse HEAD)" = "$DISTRO_SHA"
for p in patches/distro/*.patch; do run git -C kit apply "$NW/$p"; done
chmod +x kit/bin/* kit/*.sh kit/tools/* 2>/dev/null || true
# rebuild-sysroot.sh runs `apt-get install` itself, which fails on hosted runners (non-root user; found in the first CI run).
# The same packages were installed above through sudo, so replace that line by a check that they are present.
python3 - kit/rebuild-sysroot.sh <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "apt-get install -y -qq rsync flex bison bc >/dev/null"
new = 'for t in rsync flex bison bc; do command -v "$t" >/dev/null || { echo "missing build tool: $t" >&2; exit 1; }; done'
assert old in s, "apt line not found in rebuild-sysroot.sh (distro commit changed?)"
open(p, "w").write(s.replace(old, new))
PY
endgrp
grp "apk-tools $APK_TOOLS_TAG"
run $R git clone --quiet --depth 1 --branch "$APK_TOOLS_TAG" https://github.com/alpinelinux/apk-tools apk-tools
test "$(git -C apk-tools rev-parse HEAD)" = "$APK_TOOLS_SHA" && log "apk-tools commit matches pin"
( cd apk-tools && run meson setup build -Dlua=disabled -Dpython=disabled -Ddocs=disabled -Dhelp=disabled -Dtests=disabled && run ninja -C build )
mkdir -p kit/bin kit/lib; cp apk-tools/build/src/apk kit/bin/; cp -a apk-tools/build/src/libapk.so* kit/lib/
endgrp
export LD_LIBRARY_PATH="$KIT/lib" PATH="$KIT/bin:$PATH"
export SYSROOT="$KIT/sysroot" DEPS="$KIT/deps"   # wasm-dep needs DEPS; the compilers default to <kit>/sysroot and <kit>/deps
grp "musl sysroot (+softmmap)"
run env W="$NW/sr" KIT="$KIT" bash kit/rebuild-sysroot.sh
mkdir -p kit/sysroot && cp -a sr/sysroot/. kit/sysroot/
test -f kit/sysroot/lib/libsoftmmap.a && ls -l kit/sysroot/lib/libsoftmmap.a
endgrp
grp "libcxx apk (+fingerprint check)"
mkdir -p kit/deps kit/lib-apks
run $R curl -fsSL --retry 3 -o "kit/lib-apks/$LIBCXX_APK_FILE" "$LIBCXX_APK_URL"
run env KIT="$KIT" python3 - <<PY
import sys, os, pathlib
sys.path.insert(0, "$KIT/scripts")
import ci_lib
fp = ci_lib.fingerprint_apk(pathlib.Path("$KIT/lib-apks/$LIBCXX_APK_FILE"), pathlib.Path("$KIT/bin/apk"), dict(os.environ))
print("fingerprint:", fp); print("expected   :", "$LIBCXX_APK_PAYLOAD")
sys.exit(0 if fp == "$LIBCXX_APK_PAYLOAD" else 1)
PY
( cd kit && run wasm-dep install "lib-apks/$LIBCXX_APK_FILE" )
endgrp
grp "toolchain smoke (compile only): C, C++ exceptions+threads, mmap via softmmap"
mkdir -p smoke && cd smoke
printf '#include <sys/mman.h>\n#include <stdio.h>\nint main(){void*p=mmap(0,1<<20,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);printf("%%p\\n",p);return p==MAP_FAILED;}\n' > m.c
printf '#include <thread>\n#include <stdexcept>\n#include <cstdio>\nint main(){try{throw std::runtime_error("x");}catch(std::exception&e){std::puts(e.what());}std::thread t([]{std::puts("t");});t.join();}\n' > c.cc
run wasmcc -Os m.c -o m.wasm; run wasmc++ -std=c++20 -Os c.cc -o c.wasm; ls -l m.wasm c.wasm
cd "$NW"; rm -rf smoke sr apk-tools
endgrp
grp "pack"; run tar --zstd --exclude=.git -cf kit.tar.zst kit; ls -l kit.tar.zst; du -sh kit; endgrp
log "kit OK"
