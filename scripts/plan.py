#!/usr/bin/env python3
"""Emit the job matrices. env: SHARDS (per primary arch), ARCHS (comma list), RISCV_SHARDS."""
import json, os
shards = int(os.environ.get("SHARDS") or 8); rv = int(os.environ.get("RISCV_SHARDS") or 2)
archs = [a.strip() for a in (os.environ.get("ARCHS") or "arm").split(",") if a.strip()]
full = (os.environ.get("RISCV_FULL") or "false") == "true"
info, inc, link = [], [], []
for a in archs:
    exp = a != "arm"; n = rv if exp else shards
    info.append({"arch": a, "experimental": exp, "shards": n})
    if exp and not full: continue   # experimental arches stop after the preflight probe unless RISCV_FULL=true
    inc += [{"arch": a, "shard": i, "nshards": n, "experimental": exp} for i in range(n)]
    link.append({"arch": a, "experimental": exp})
for k, v in (("arches", {"include": info}), ("compile", {"include": inc}), ("linkset", {"include": link})):
    line = "%s=%s" % (k, json.dumps(v, separators=(",", ":"))); print(line)
    with open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a") as f: f.write(line + "\n")
