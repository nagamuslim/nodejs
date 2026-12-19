#!/usr/bin/env python3
"""summarize.py <ninja -v log> [more logs...] : condensed failure digest (markdown) for pasting back / the job summary."""
import re, sys, collections
PROG = re.compile(r"^\[(\d+)/(\d+)[ \]]")
ERR = re.compile(r"(?:fatal error|error|undefined symbol|undefined reference|cannot find|No such file)[:\s]", re.I)
def norm(m):
    m = re.sub(r"^.*?(?:fatal error|error):\s*", "", m)           # drop file:line:col
    m = re.sub(r"'?/[^\s':]+/(node-src|kit)/", r"\1/", m)           # shorten absolute paths
    m = re.sub(r"\b0x[0-9a-f]+\b", "0x…", m)
    return m.strip()[:230]
def parse(path):
    fails, cur, last, total = [], None, None, None
    with open(path, errors="replace") as fh:
        for line in fh:
            if line.startswith("FAILED:"):
                if cur: fails.append(cur)
                cur = {"target": re.sub(r"^\[code=\d+\]\s*", "", line[7:].strip()).split(" ")[0], "errs": [], "cmd": ""}   # newer ninja: "FAILED: [code=1] path"
                continue
            m = PROG.match(line)
            if m:
                last = (int(m.group(1)), int(m.group(2)))
                if cur: fails.append(cur); cur = None
                continue
            if line.startswith("ninja: build stopped") or line.startswith("ninja: error"):
                if cur: fails.append(cur); cur = None
                total = (total or []) + [line.strip()]
                continue
            if cur is not None:
                if not cur["cmd"]: cur["cmd"] = line[:300].strip()
                elif ERR.search(line) and len(cur["errs"]) < 6: cur["errs"].append(line.rstrip())
    if cur: fails.append(cur)
    return fails, last, total
out = []
for path in sys.argv[1:]:
    fails, last, notes = parse(path)
    out.append(f"### {path}\n- last progress: {last[0]}/{last[1]}" if last else f"### {path}\n- no ninja progress lines")
    out.append(f"- failed targets: {len(fails)}")
    for n in notes or []: out.append(f"- {n}")
    groups = collections.OrderedDict()
    for f in fails:
        key = norm(f["errs"][0]) if f["errs"] else "(no error line captured: see log around FAILED)"
        groups.setdefault(key, []).append(f["target"])
    for msg, ts in sorted(groups.items(), key=lambda kv: -len(kv[1]))[:25]:
        out.append(f"\n**{len(ts)}×** `{msg}`\n  e.g. `{ts[0]}`" + (f", `{ts[1]}`" if len(ts) > 1 else ""))
    syms = sorted({re.sub(r".*undefined symbol:\s*", "", l).strip() for l in open(path, errors="replace") if "undefined symbol:" in l})
    if syms: out.append("\n**undefined symbols (%d):** " % len(syms) + ", ".join("`%s`" % s for s in syms[:40]))
print("\n".join(out))
