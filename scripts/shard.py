#!/usr/bin/env python3
"""shard.py <out/Release> <index> <count> : print the ninja object targets of shard <index>, balanced by source size (LPT bin-packing).
Deterministic for a given configured tree, so every shard job computes the same partition without sharing files."""
import os, re, sys, glob, subprocess
out, idx, n = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
pat = re.compile(r"^build (\S+\.o): (\w+) (\S+)")
items = {}
for f in glob.glob(os.path.join(out, "**", "*.ninja"), recursive=True) + [os.path.join(out, "build.ninja")]:
    with open(f, errors="replace") as fh:
        text = re.sub(r"\$\n\s*", "", fh.read())  # ninja wraps long lines with "$\n    "; join them first
    for line in text.splitlines():
        m = pat.match(line.replace("$ ", " "))
        if m and m.group(2) != "phony":
            src = os.path.normpath(os.path.join(out, m.group(3)))
            # generated sources (torque-generated/...) do not exist before the generators ran: assume a mid-size file
            items[m.group(1)] = os.path.getsize(src) if os.path.exists(src) else 60000
if os.environ.get("NW_SHARD_ALL") != "1":   # default: only objects the `node` target really depends on
    try:
        need = set(l.strip() for l in subprocess.run(["ninja", "-C", out, "-t", "inputs", "node"], capture_output=True, text=True, check=True).stdout.splitlines() if l.endswith(".o"))
        if need:
            sys.stderr.write("shard.py: %d of %d objects are needed by `node`\n" % (len(need & set(items)), len(items)))
            items = {k: v for k, v in items.items() if k in need}
    except Exception as e:
        sys.stderr.write("shard.py: could not ask ninja for node's inputs (%s); sharding ALL objects\n" % e)
if not items:
    sys.exit("shard.py: no object targets found under " + out)
bins = [[0, []] for _ in range(n)]
for name, cost in sorted(items.items(), key=lambda kv: (-kv[1], kv[0])):
    b = min(range(n), key=lambda i: (bins[i][0], i)); bins[b][0] += cost; bins[b][1].append(name)
sys.stderr.write("shard %d/%d: %d objects, cost %d (all shards: %s)\n" % (idx, n, len(bins[idx][1]), bins[idx][0], [len(b[1]) for b in bins]))
print("\n".join(sorted(bins[idx][1])))
