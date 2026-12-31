#!/usr/bin/env python3
"""Compare vendor module __versions CRCs with a kernel Module.symvers.

Usage: python3 check-vendor-crc.py [Module.symvers]
Exit 0 = all checked imported symbols match, 1 = mismatches or error.
"""
import collections
import glob
import os
import subprocess
import sys
import tempfile
from pathlib import Path

BASE = Path(__file__).resolve().parent
SYMVERS = Path(sys.argv[1]) if len(sys.argv) > 1 else BASE / "source-c29" / "Module.symvers"
MODDIR = BASE / "vendor-modules-orig"
OBJCOPY = "llvm-objcopy"


def main() -> int:
    if not SYMVERS.exists():
        print(f"missing {SYMVERS}", file=sys.stderr)
        return 1
    symvers = {}
    for line in SYMVERS.read_text().splitlines():
        parts = line.split("\t")
        if len(parts) >= 2:
            try:
                symvers[parts[1]] = int(parts[0], 16)
            except ValueError:
                pass
    modules = sorted(glob.glob(str(MODDIR / "*.ko")))
    if not symvers or not modules:
        print(f"empty inputs: symvers={len(symvers)} modules={len(modules)}", file=sys.stderr)
        return 1

    checked = 0
    mismatches = []
    sym_mismatch = collections.Counter()
    mod_mismatch = collections.Counter()
    with tempfile.TemporaryDirectory() as td:
        tmp = os.path.join(td, "versions.bin")
        for ko in modules:
            if os.path.exists(tmp):
                os.remove(tmp)
            r = subprocess.run(
                [OBJCOPY, "--dump-section", "__versions=" + tmp, ko],
                capture_output=True,
                text=True,
            )
            if r.returncode != 0:
                print(f"dump failed: {ko}: {r.stderr.strip()[:200]}", file=sys.stderr)
                continue
            data = Path(tmp).read_bytes()
            for off in range(0, len(data) - 63, 64):
                chunk = data[off : off + 64]
                crc = int.from_bytes(chunk[0:8], "little") & 0xFFFFFFFF
                name = chunk[8:64].split(b"\0", 1)[0].decode("ascii", "ignore")
                if not name or name not in symvers:
                    continue
                checked += 1
                if crc != symvers[name]:
                    base = os.path.basename(ko)
                    mismatches.append((base, name, crc, symvers[name]))
                    sym_mismatch[name] += 1
                    mod_mismatch[base] += 1

    print(f"kernel exported symbols: {len(symvers)}")
    print(f"vendor modules: {len(modules)}")
    print(f"checked imports: {checked}")
    print(f"mismatches: {len(mismatches)}")
    print(f"modules affected: {len(mod_mismatch)}")
    print(f"distinct mismatched symbols: {len(sym_mismatch)}")
    for name, count in sym_mismatch.most_common(20):
        print(f"  {name}: {count} modules, kernel_crc=0x{symvers[name]:08x}")
    for row in mismatches[:20]:
        print("  sample:", row)
    return 0 if not mismatches else 1


if __name__ == "__main__":
    sys.exit(main())
