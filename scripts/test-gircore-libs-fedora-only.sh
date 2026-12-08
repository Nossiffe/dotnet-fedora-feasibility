#!/usr/bin/env bash
# Feasibility test, GirCore step A: can the 14 GirCore libraries that Pinta uses, and their 2 source
# generators, be built for net10.0 with Fedora's packages only, without nuget.org?
#
#   Phase 1 (network)    : gir.core and its GIR files at the commits of the published 0.9.0-preview.2
#                          packages, the published packages (to compare with), Fedora's packages, and
#                          the NuGet packages of the code generator GirTool (from nuget.org: building
#                          GirTool with Fedora's packages only is step B).
#   Phase 2 (NO network) : generates the C# code from the GIR files, builds the 14 libraries with
#                          Fedora's packages only, and compares their public API with the published ones.
#
# If test-pinta-deps-fedora.sh ran in the same folder, its copy of Fedora's packages is reused
# (read-only) instead of downloading them again.
# This runs third-party build code: keep it inside containers.
#
# Usage: ./test-gircore-libs-fedora-only.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
work_dir="$(pwd)/gircore-libs-feasibility"
cached_fedora_feed="$(pwd)/pinta-deps-feasibility/fedora-feed"
image_name="gircore-libs-feasibility:fedora45"

mkdir -p "$work_dir"
cp -r "$script_dir/AssemblyShape" "$work_dir/"
cp "$script_dir/lib/feasibility-common.sh" "$work_dir/"
cp "$script_dir/gircore-libs/inside-container.sh" "$work_dir/"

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
    echo "Fedora's packages: reusing $cached_fedora_feed"
fi

echo "=== Building the test image (Fedora 45 + .NET 10 and .NET 11 SDKs)"
"$engine" build -t "$image_name" -f - "$work_dir" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install dotnet-sdk-10.0 dotnet-sdk-11.0 git unzip findutils tar gzip cpio && dnf clean all
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
CONTAINERFILE

echo "=== Phase 1: sources, published packages, Fedora's packages, GirTool's packages (network allowed)"
"$engine" run --rm "${volumes[@]}" "$image_name" bash /work/inside-container.sh prepare

echo "=== Phase 2: generate the code, then build the 14 libraries with Fedora's packages only, WITHOUT network"
"$engine" run --rm --network none "${volumes[@]}" "$image_name" bash /work/inside-container.sh build

echo "Detailed logs: $work_dir/report"
