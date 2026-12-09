#!/usr/bin/env python3
"""Compare two builds of the same noarch RPM, file by file.

Step 8 of the feasibility tests: the Pinta RPM is noarch, so Koji may build it on any
architecture. This script checks what changes when it is built on another machine.

For each file of the two RPMs: same path, same SHA-256? For Pinta.deps.json, it also
lists the "libraries" entries whose "sha512" differs, and checks that the rest of the
file is the same.

Needs rpm2archive (package rpm) and Python 3.

Usage: compare_noarch_rpms.py FIRST.rpm SECOND.rpm
"""

import hashlib
import json
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

DEPS_JSON_NAME = "Pinta.deps.json"


def extract_rpm(rpm_path, target_dir):
    tar_path = Path(target_dir) / "payload.tar"

    with open(rpm_path, "rb") as rpm_file, open(tar_path, "wb") as tar_file:
        subprocess.run(["rpm2archive", "-n"], stdin=rpm_file, stdout=tar_file, check=True)

    root = Path(target_dir) / "root"
    root.mkdir()

    with tarfile.open(tar_path) as archive:
        archive.extractall(root, filter="data")

    return root


def hash_files(root):
    hashes = {}

    for path in sorted(root.rglob("*")):
        if path.is_file() and not path.is_symlink():
            relative_path = "/" + str(path.relative_to(root))
            hashes[relative_path] = hashlib.sha256(path.read_bytes()).hexdigest()

    return hashes


def library_hashes(deps_json):
    return {name: entry.get("sha512") for name, entry in deps_json["libraries"].items()}


def without_library_hashes(deps_json):
    for entry in deps_json["libraries"].values():
        entry.pop("sha512", None)

    return deps_json


def compare_deps_json(first_path, second_path):
    first = json.loads(first_path.read_text())
    second = json.loads(second_path.read_text())

    first_hashes = library_hashes(first)
    second_hashes = library_hashes(second)
    different = sorted(name for name in first_hashes if first_hashes[name] != second_hashes.get(name))
    same = sorted(name for name in first_hashes if first_hashes[name] == second_hashes.get(name))

    print(f"{DEPS_JSON_NAME}: 'sha512' differs for {len(different)} libraries:")

    for name in different:
        print(f"  {name}")

    print(f"{DEPS_JSON_NAME}: 'sha512' is the same for {len(same)} libraries:")

    for name in same:
        print(f"  {name}")

    rest_is_same = without_library_hashes(first) == without_library_hashes(second)
    print(f"{DEPS_JSON_NAME} without the 'sha512' fields: {'same' if rest_is_same else 'DIFFERENT'}")


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 2

    first_rpm, second_rpm = sys.argv[1], sys.argv[2]

    with tempfile.TemporaryDirectory() as first_dir, tempfile.TemporaryDirectory() as second_dir:
        first_root = extract_rpm(first_rpm, first_dir)
        second_root = extract_rpm(second_rpm, second_dir)
        first_hashes = hash_files(first_root)
        second_hashes = hash_files(second_root)

        print(f"first:  {first_rpm} ({len(first_hashes)} files)")
        print(f"second: {second_rpm} ({len(second_hashes)} files)")

        only_first = sorted(set(first_hashes) - set(second_hashes))
        only_second = sorted(set(second_hashes) - set(first_hashes))
        common = sorted(set(first_hashes) & set(second_hashes))
        different = [path for path in common if first_hashes[path] != second_hashes[path]]
        dll_count = sum(1 for path in common if path.endswith(".dll"))
        same_dll_count = sum(1 for path in common if path.endswith(".dll") and path not in different)

        print(f"files only in the first RPM: {len(only_first)}")

        for path in only_first:
            print(f"  {path}")

        print(f"files only in the second RPM: {len(only_second)}")

        for path in only_second:
            print(f"  {path}")

        print(f"files in both RPMs: {len(common)}, with a different SHA-256: {len(different)}")

        for path in different:
            print(f"  {path}")

        print(f".dll files with the same SHA-256: {same_dll_count} of {dll_count}")

        deps_json_paths = [path for path in different if path.endswith("/" + DEPS_JSON_NAME)]

        for path in deps_json_paths:
            compare_deps_json(first_root / path.lstrip("/"), second_root / path.lstrip("/"))

    return 0


if __name__ == "__main__":
    sys.exit(main())
