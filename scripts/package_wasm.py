#!/usr/bin/env python3
"""Pack the WebAssembly tool with the license files of the libraries linked into it, as
dist/flang-dumper-wasm-wasm32.tar.zst.

Fails if a license could restrict how the tool is distributed. Prints the sizes, also to the
summary of the CI job.
"""
import io
import os
import re
import subprocess
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "dist/flang-dumper-wasm-wasm32.tar.zst"
# Everything linked so far has a permissive license, so a match needs a decision. LLVM's license
# mentions the GPLv2 by that name, to allow combining the two.
RESTRICTIVE = r"General\s+Public\s+License|Mozilla\s+Public\s+License|Eclipse\s+Public\s+License|\b[AL]GPL"


def main():
    build, licenses = ROOT / "build-wasm", ROOT / ".deps/wasm-sdk/share/licenses"
    files = {path.name: path for path in (build / "flang-dumper.mjs", build / "flang-dumper.wasm")}
    texts = {f"licenses/{path.relative_to(licenses)}": path for path in licenses.rglob("*") if path.is_file()}

    restrictive = [name for name, path in texts.items() if re.search(RESTRICTIVE, path.read_text(errors="replace"))]
    if not texts or restrictive:
        sys.exit(f"Check whether we can ship these: {restrictive}" if texts else "No license files")

    data = io.BytesIO()
    with tarfile.open(fileobj=data, mode="w") as archive:
        for name, path in sorted((files | texts).items()):
            archive.add(path, name)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["zstd", "-19", "-T0", "-qf", "-o", OUTPUT], input=data.getvalue(), check=True)

    sizes = "\n".join(["| File | Size |", "|---|---:|",
                       *(f"| {path.name} | {path.stat().st_size / 1e6:.1f} MB |" for path in [*files.values(), OUTPUT])])
    print(sizes)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as file:
            print(sizes, file=file)


if __name__ == "__main__":
    main()
