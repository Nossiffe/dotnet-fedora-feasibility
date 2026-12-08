#!/usr/bin/env bash
# Feasibility test, step C: does Pinta itself build from the rebuilt packages and Fedora's packages only,
# without nuget.org, and does it give the same result as with the packages from nuget.org?
#
#   Phase 1 (network)    : Pinta at the commit of the first test, and its packages from nuget.org (only for
#                          the comparison build).
#   Phase 2 (NO network) : packs the 22 rebuilt packages from the patched sources of the earlier tests,
#                          builds Pinta with them and Fedora's packages only, builds it again with the
#                          packages from nuget.org, compares the code generated during both builds and the
#                          public API of Pinta's assemblies, and runs 'Pinta --version'.
#
# Needs the folders of the earlier tests, run from the same folder and in this order:
#   test-pinta-deps-fedora.sh, test-pinta-deps-fedora-only.sh, test-gircore-libs-fedora-only.sh, test-girtool-fedora-only.sh
# This runs third-party build code: keep it inside containers.
#
# Usage: ./test-pinta-from-source-fedora-only.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
work_dir="$(pwd)/pinta-from-source"
deps_dir="$(pwd)/pinta-deps-feasibility"
gircore_dir="$(pwd)/gircore-libs-feasibility"
image_name="gircore-libs-feasibility:fedora45"

if [ ! -d "$deps_dir" ] || [ ! -d "$gircore_dir" ] || ! "$engine" image inspect "$image_name" > /dev/null 2>&1; then
    echo "ERROR: run the earlier tests first, from this folder and with the same engine ($engine)."
    exit 1
fi

mkdir -p "$work_dir"
cp "$script_dir/lib/feasibility-common.sh" "$work_dir/"
cp "$script_dir/pinta-from-source/inside-container.sh" "$work_dir/"

# The :Z volume label is only needed on hosts with SELinux (Fedora); WSL has none.
label=""

if command -v selinuxenabled > /dev/null && selinuxenabled; then
    label=":Z"
fi

volumes=(-v "$work_dir:/work$label" -v "$deps_dir:/deps$label" -v "$gircore_dir:/gircore$label")

echo "=== Phase 1: Pinta and its packages from nuget.org, for the comparison build (network allowed)"
"$engine" run --rm "${volumes[@]}" "$image_name" bash /work/inside-container.sh fetch

echo "=== Phase 2: pack the rebuilt packages, build Pinta twice, compare, WITHOUT network"
"$engine" run --rm --network none "${volumes[@]}" "$image_name" bash /work/inside-container.sh build

echo "Detailed logs: $work_dir/fedora-only/report"
