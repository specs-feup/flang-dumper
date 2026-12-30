#!/usr/bin/env python3
"""Check that the WebAssembly tool prints the same as the Flang plugin.

Usage: compare_with_plugin.py <DumpASTPlugin.so> <flang-dumper.mjs> <file or directory>...

Compares the exit code, the JSON and the error messages for each Fortran file. Node IDs contain
memory addresses, so they are numbered by order of appearance first. The tool prints text, so bytes
that are not UTF-8 become replacement characters.
"""
import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SUFFIXES = {".f", ".for", ".f77", ".f90", ".f95", ".f03", ".f08"}
RUNNER = Path(__file__).with_name("run_wasm.mts")


def normalize(output):
    ids = {}
    output = output.decode(errors="replace").encode()
    return re.sub(rb"0x[0-9a-f]+-(\w[^\"\s]*)",
                  lambda match: b"%d-%s" % (ids.setdefault(match[0], len(ids)), match[1]), output)


def run(*command):
    """Return the exit code, stdout and stderr."""
    # Flang writes a .mod file for each module to the current directory.
    with tempfile.TemporaryDirectory() as directory:
        result = subprocess.run(command, cwd=directory, capture_output=True, timeout=300)
    return result.returncode, normalize(result.stdout), normalize(result.stderr)


def compare(plugin, tool, file):
    """Return whether the plugin accepts the file, and a description of the first difference."""
    native = run("flang-22", "-fc1", "-fopenmp", "-load", plugin, "-plugin", "dump-ast", file)
    # The intrinsic modules have another location
    native = (*native[:2], re.sub(rb"\S*/bin/\.\./include/flang/", b"/usr/include/flang/", native[2]))
    wasm = run("node", RUNNER, tool, file)
    accepted = native[0] == 0
    for name, expected, actual in zip(("exit code", "JSON", "messages"), native, wasm):
        if expected != actual:
            if name != "exit code":
                lines = zip(expected.splitlines() + [b"<end>"], actual.splitlines() + [b"<end>"])
                expected, actual = next((pair for pair in lines if pair[0] != pair[1]), (expected, actual))
            return accepted, f"different {name}\n  plugin: {expected}\n  wasm:   {actual}\n  {wasm[2][-500:]}"
    return accepted, None


def main():
    plugin, tool, *paths = (Path(argument).resolve() for argument in sys.argv[1:])
    files = sorted(file for path in paths for file in (path.rglob("*") if path.is_dir() else [path])
                   if file.suffix.lower() in SUFFIXES)
    if not files:
        sys.exit("No Fortran files found")
    with ThreadPoolExecutor(min(os.cpu_count(), 8)) as pool:
        results = list(pool.map(lambda file: compare(plugin, tool, file), files))
    for file, (_, difference) in zip(files, results):
        if difference:
            print(f"{file}: {difference}")
    rejected = sum(not accepted for accepted, _ in results)
    different = sum(difference is not None for _, difference in results)
    print(f"{len(files) - different} of {len(files)} files give the same result ({rejected} are rejected by Flang)")
    sys.exit(different > 0)


if __name__ == "__main__":
    main()
