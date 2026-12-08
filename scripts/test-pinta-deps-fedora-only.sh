#!/usr/bin/env bash
# Feasibility test, step 2: can Pinta's dependencies be rebuilt for net10.0 with Fedora's packages only?
#
#   Mono.Cecil, SharpZipLib, ParagonClipper, Mono.Addins, Mono.Addins.CecilReflector,
#   Mono.Addins.Setup, Tmds.DBus.Protocol, Tmds.DBus.Generator
#
# nuget.org is never used to build: the only package sources are Fedora's source-built packages,
# the packages inside Fedora's .NET SDK, and the packages this test rebuilds itself
# (Mono.Cecil and SharpZipLib, which other dependencies need). The patches are small and listed in the report.
#
#   Phase 1 (network)    : fetches SharpZipLib 1.3.3 (source, and the published package to compare with)
#                          and Pinta's two D-Bus files, and builds the comparison tool.
#   Phase 2 (NO network) : patches a copy of the sources, rebuilds, compares the public APIs (full signatures),
#                          then checks that the rebuilt D-Bus generator generates Pinta's proxies like the published one.
#
# Needs the folder prepared by test-pinta-deps-fedora.sh: run it first, from the same folder.
# This runs third-party build code: keep it inside containers.
#
# Usage: ./test-pinta-deps-fedora-only.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
work_dir="$(pwd)/pinta-deps-feasibility"
image_name="pinta-deps-feasibility:fedora45"

if [ ! -d "$work_dir" ]; then
    echo "ERROR: $work_dir does not exist. Run test-pinta-deps-fedora.sh first, from this folder."
    exit 1
fi

if ! "$engine" image inspect "$image_name" > /dev/null 2>&1; then
    echo "ERROR: the image $image_name does not exist. Run test-pinta-deps-fedora.sh first, with the same engine ($engine)."
    exit 1
fi

cp "$script_dir/pinta-deps/fedora-only.sh" "$work_dir/"
cp -r "$script_dir/AssemblyShape" "$work_dir/"

# The :Z volume label is only needed on hosts with SELinux (Fedora); WSL has none.
volume_label=""

if command -v selinuxenabled > /dev/null && selinuxenabled; then
    volume_label=":Z"
fi

echo "=== Phase 1: SharpZipLib, Pinta's D-Bus files, comparison tool (network allowed)"
"$engine" run --rm -v "$work_dir:/work$volume_label" "$image_name" bash /work/fedora-only.sh fetch

echo "=== Phase 2: rebuild with Fedora's packages only, WITHOUT network"
"$engine" run --rm --network none -v "$work_dir:/work$volume_label" "$image_name" bash /work/fedora-only.sh build

echo "Detailed logs: $work_dir/fedora-only/report"
