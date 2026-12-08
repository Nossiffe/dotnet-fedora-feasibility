#!/usr/bin/env bash
# Feasibility test: can Pinta's remaining NuGet dependencies be rebuilt from source on Fedora,
# without network, and what do they need to build?
#
#   Mono.Addins, Mono.Addins.CecilReflector, Mono.Addins.Setup, Mono.Cecil,
#   ParagonClipper, Tmds.DBus.Protocol, Tmds.DBus.Generator
#
#   Phase 1 (network)    : fetches each source at the commit recorded in its published package,
#                          the published packages, Fedora's source-built packages,
#                          and the build dependencies of each rebuild (local feed).
#   Phase 2 (NO network) : rebuilds each dependency from the local feed only, compares its public API
#                          with the published assembly, and counts the build dependencies Fedora lacks.
#
# This runs third-party build code: keep it inside containers.
#
# Usage: ./test-pinta-deps-fedora.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
work_dir="$(pwd)/pinta-deps-feasibility"
image_name="pinta-deps-feasibility:fedora45"

mkdir -p "$work_dir"
cp -r "$script_dir/AssemblyShape" "$work_dir/"
cp "$script_dir/pinta-deps/inside-container.sh" "$work_dir/"

# The :Z volume label is only needed on hosts with SELinux (Fedora); WSL has none.
volume_label=""

if command -v selinuxenabled > /dev/null && selinuxenabled; then
    volume_label=":Z"
fi

echo "=== Building the test image (Fedora 45 + .NET 10 SDK)"
"$engine" build -t "$image_name" -f - "$work_dir" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install dotnet-sdk-10.0 git unzip findutils tar gzip cpio && dnf clean all
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
CONTAINERFILE

echo "=== Phase 1: sources, published packages and build dependencies (network allowed)"
"$engine" run --rm -v "$work_dir:/work$volume_label" "$image_name" bash /work/inside-container.sh prepare

echo "=== Phase 2: rebuild WITHOUT network, then compare"
"$engine" run --rm --network none -v "$work_dir:/work$volume_label" "$image_name" bash /work/inside-container.sh rebuild

echo "Detailed logs: $work_dir/report"
