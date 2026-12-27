#!/usr/bin/env python3
"""Extract selected DXconvert/TXconvert implementation paths for code review."""
import re
import zipfile

ARCHIVES = ["research/DXconvert-3.2.4.zip", "research/DXconvert-3.2.5beta.zip"]
TARGETS = {
    "fb01.py": {"fb2vmem", "fb2vmm", "vmm2fb", "fb2syx", "tfi2fb", "vgi2fb", "fbclean", "opconv"},
    "TXC.py": {"read", "read2", "write_fb", "fb2list", "list2fb", "fb2txt"},
    "fourop.py": {"vcd2vmm", "vmm2vcd", "cleanvmm", "carrier", "tx81z_dx21"},
}

def extract_functions(source, wanted):
    lines = source.splitlines()
    starts = []
    for i, line in enumerate(lines):
        m = re.match(r"^def ([A-Za-z_][A-Za-z0-9_]*)\s*\(", line)
        if m and m.group(1) in wanted:
            starts.append((i, m.group(1)))
    chunks = []
    for j, (start, name) in enumerate(starts):
        end = starts[j + 1][0] if j + 1 < len(starts) else len(lines)
        while end > start + 1 and not lines[end - 1].strip():
            end -= 1
        chunks.append("### " + name + " (lines " + str(start + 1) + "-" + str(end) + ")\n\n~~~python\n" +
                      "\n".join(lines[start:end]) + "\n~~~\n")
    return "\n".join(chunks) if chunks else "No matching functions found.\n"

def main():
    out = ["# DXconvert/TXconvert targeted source excerpts", ""]
    for archive in ARCHIVES:
        out += ["## " + archive, ""]
        with zipfile.ZipFile(archive) as zf:
            names = zf.namelist()
            out.append("Archive entries: " + str(len(names)))
            for wanted_file, wanted_funcs in TARGETS.items():
                matches = [n for n in names if n.endswith("/" + wanted_file)]
                for name in matches:
                    source = zf.read(name).decode("utf-8", errors="replace")
                    out += ["### File: " + name, "", extract_functions(source, wanted_funcs)]
            # Full implementation modules are included in the temporary CI artifact
            # so the Pascal port can inspect constants/tables as well as selected functions.
            for wanted_file in ("fb01.py", "fourop.py", "dxcommon.py"):
                matches = [n for n in names if n.endswith("/" + wanted_file)]
                for name in matches:
                    source = zf.read(name).decode("utf-8", errors="replace")
                    out += ["### Full source: " + name, "", "~~~python", source, "~~~", ""]
            for name in names:
                base = name.rsplit("/", 1)[-1].lower()
                if base in ("license.txt", "formats.txt", "readme.txt", "changes.txt"):
                    data = zf.read(name).decode("utf-8", errors="replace")
                    out += ["### Document: " + name, ""]
                    if base == "license.txt":
                        out.append(data[:12000])
                    else:
                        lines = data.splitlines()
                        hits = [(i + 1, line) for i, line in enumerate(lines)
                                if re.search(r"fb.?01|txconvert|import|export|vgi|tfi|tx81z|v50", line, re.I)]
                        out.extend("L" + str(i) + ": " + line for i, line in hits[:250])
                    out.append("")
    with open("work/dxconvert-targeted-source.md", "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print("Targeted source excerpts written: work/dxconvert-targeted-source.md")

if __name__ == "__main__":
    main()
