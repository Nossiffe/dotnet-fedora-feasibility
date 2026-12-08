#!/usr/bin/env bash
# Feasibility test, GirCore step B: can GirTool, the code generator of GirCore, be built with Fedora's
# packages only, and does it still generate exactly the same code as in step A?
#
#   Phase 1 (network)    : the sources of OneOf, Serilog and Serilog.Sinks.Console (Fedora does not ship them).
#   Phase 2 (NO network) : rebuilds them, builds GirTool with them and Fedora's packages only (two patches:
#                          System.CommandLine 2.0 instead of a preview, no StrongInject), generates the code
#                          again, and compares every generated file with step A.
#
# Needs the folder of test-gircore-libs-fedora-only.sh (step A): run it first, from the same folder.
# This runs third-party build code: keep it inside containers.
#
# Usage: ./test-girtool-fedora-only.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
work_dir="$(pwd)/gircore-libs-feasibility"
cached_fedora_feed="$(pwd)/pinta-deps-feasibility/fedora-feed"
image_name="gircore-libs-feasibility:fedora45"

if [ ! -d "$work_dir" ] || ! "$engine" image inspect "$image_name" > /dev/null 2>&1; then
    echo "ERROR: run test-gircore-libs-fedora-only.sh first, from this folder and with the same engine ($engine)."
    exit 1
fi

cp "$script_dir/lib/feasibility-common.sh" "$work_dir/"
cp "$script_dir/gircore-libs/girtool-fedora-only.sh" "$work_dir/"
mkdir -p "$work_dir/girtool-patches"
cp "$script_dir/gircore-libs/patches/"*.patch "$work_dir/girtool-patches/"

# The :Z and :z volume labels are only needed on hosts with SELinux (Fedora); WSL has none.
work_label=""
cache_label=""

if command -v selinuxenabled > /dev/null && selinuxenabled; then
    work_label=":Z"
    cache_label=",z"
fi

volumes=(-v "$work_dir:/work$work_label")

if [ -d "$cached_fedora_feed" ]; then
    volumes+=(-v "$cached_fedora_feed:/cache/fedora-feed:ro$cache_label")
fi

echo "=== Phase 1: sources of OneOf, Serilog and Serilog.Sinks.Console (network allowed)"
"$engine" run --rm "${volumes[@]}" "$image_name" bash /work/girtool-fedora-only.sh fetch

echo "=== Phase 2: rebuild them, build GirTool with Fedora's packages only, generate, compare, WITHOUT network"
"$engine" run --rm --network none "${volumes[@]}" "$image_name" bash /work/girtool-fedora-only.sh build

echo "Detailed logs: $work_dir/girtool-fedora-only/report"
