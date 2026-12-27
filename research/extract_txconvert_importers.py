#!/usr/bin/env python3
"""Extract import/conversion entry points from the bundled GPL DXconvert reference archives.

This creates review material only. It never copies code into the Pascal application.
"""
from __future__ import annotations
import re
import zipfile

ARCHIVES = ["research/DXconvert-3.2.4.zip", "research/DXconvert-3.2.5beta.zip"]
FILES = ("TXC.py", "fb01.py", "fourop.py", "vopm.py", "rym2612.py", "bohmorla.py", "txconvert.py")
TOKENS = re.compile(r"read|import|fb|vmm|vcd|vopm|rym|bhm|four|vog|tfi|vgi|b16|fbd|write|convert|clean", re.I)

def extract(path: str, data: bytes) -> str:
    text = data.decode("utf-8", errors="replace")
    lines = text.splitlines()
    starts = []
    for i, line in enumerate(lines):
        m = re.match(r"^(?:def|class)\s+([A-Za-z_][A-Za-z0-9_]*)", line)
        if m and TOKENS.search(m.group(1)):
            starts.append((i, m.group(1)))
    out = [f"## {path}", ""]
    for n, (start, name) in enumerate(starts):
        end = starts[n + 1][0] if n + 1 < len(starts) else len(lines)
        # Keep top-level declarations only; the next top-level declaration is the boundary.
        while end > start + 1 and not lines[end - 1].strip():
            end -= 1
        out += [f"### {name} (source lines {start+1}-{end})", "", "~~~python",
                *lines[start:end], "~~~", ""]
    return "\n".join(out)

def main() -> int:
    out = ["# TXconvert importer and FB-01 source navigation", "",
           "Generated from the checked-in DXconvert archives for code review only.",
           "DXconvert is GPL-3. Do not copy or adapt these excerpts into MDX Tool without an explicit licensing decision.",
           "The output is a navigation aid, not a substitute for reading the complete upstream source.", ""]
    for archive in ARCHIVES:
        out += [f"# Archive: {archive}", ""]
        with zipfile.ZipFile(archive) as zf:
            for wanted in FILES:
                matches = [n for n in zf.namelist()
                           if n.rsplit("/", 1)[-1].lower() == wanted.lower()]
                for path in matches:
                    raw = zf.read(path)
                    if wanted.lower() == 'txconvert.py':
                        out += [f'## {path} (complete launcher source)', '', '~~~python', raw.decode('utf-8', errors='replace'), '~~~', '']
                    else:
                        out.append(extract(path, raw))
    with open("work/txconvert-importer-source.md", "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print("Wrote work/txconvert-importer-source.md")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
