#!/bin/bash
# Resolve the preflight object list (the files that failed or needed patches during bring-up) into logs/preflight-targets.txt.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"; : "${KIT:?}"
export PATH="$KIT/bin:$PATH" LD_LIBRARY_PATH="$KIT/lib"; mkdir -p logs; cd node-src/out/Release
ninja -t targets all 2>/dev/null | cut -d: -f1 | grep -E '\.o$' | sort -u > "$NW/logs/all-objects.txt"
{ grep -E '^obj/.*(v8_base_without_compiler\.(simulator-arm|simulator-base|assembler-arm|macro-assembler-arm|constants-arm|cpu-arm|isolate|objects|heap|deoptimizer|push_registers_asm)|v8_libsampler\.sampler|abseil\.(low_level_alloc|examine_stack|poison)|libuv\.(process|core|fs|thread)|node_base\.(node|node_file|node_platform|node_os|node_buffer|node_process_methods|environment|node_main_instance|node_worker))\.o$' "$NW/logs/all-objects.txt"
  grep -E '^obj\.host/.*mksnapshot\.embedded-file-writer\.o$' "$NW/logs/all-objects.txt"
  grep -E '^obj(\.host)?/.*v8_base_without_compiler\.(json-stringifier|string-hasher|debug-support)\.o$' "$NW/logs/all-objects.txt"   # failed in CI run 3 (Highway host, Map offset)
  grep -E '^obj/.*v8_compiler\.maglev-ir\.o$' "$NW/logs/all-objects.txt"                                                       # failed in CI run 3 (intptr_t=long)
  echo torque; echo bytecode_builtins_list_generator; } | sort -u > "$NW/logs/preflight-targets.txt"
log "preflight targets: $(wc -l < "$NW/logs/preflight-targets.txt")"; sed 's/^/  /' "$NW/logs/preflight-targets.txt"
