#!/usr/bin/env bash
# Feasibility test for the GirCore generator chain on Fedora, run inside disposable containers.
#
#   Phase 1 (network)    : clones gir.core and its GIR files at the commits used for the
#                          published 0.9.0-preview.2 packages, then copies the NuGet
#                          dependencies of the generator (GirTool) to a local feed.
#   Phase 2 (NO network) : builds GirTool from the local feed only, regenerates the GLib and
#                          GObject bindings from the GIR files, then builds GLib-2.0.
#   Phase 3 (no network) : compares the public API of the rebuilt GLib-2.0.dll with the
#                          assembly published on nuget.org.
#
# This runs third-party build code (gir.core): keep it inside containers.
#
# Usage: ./test-gircore-fedora.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
work_dir="$(pwd)/gircore-feasibility"
image_name="gircore-feasibility:fedora45"

gircore_repository="https://github.com/gircore/gir.core"
gircore_commit="7a4bb23b39f3fba529f137e1fec9fcf1446a2af8"
gir_files_repository="https://github.com/Gir-Core/gir-files.git"
gir_files_commit="520c994d143786b6c65e5bffdb6caa7ebcb1eac2"
published_version="0.9.0-preview.2"

mkdir -p "$work_dir"
cp -r "$script_dir/AssemblyShape" "$work_dir/"

# The :Z volume label is only needed on hosts with SELinux (Fedora); WSL has none.
volume_label=""

if command -v selinuxenabled > /dev/null && selinuxenabled; then
    volume_label=":Z"
fi

echo "=== Building the test image (Fedora 45 + .NET 10 and .NET 11 SDKs)"
"$engine" build -t "$image_name" -f - "$work_dir" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install dotnet-sdk-10.0 dotnet-sdk-11.0 git findutils && dnf clean all
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
CONTAINERFILE

echo "=== Phase 1: clone sources and collect the generator dependencies (network allowed)"
"$engine" run --rm -v "$work_dir:/work$volume_label" "$image_name" bash -euc "
    rm -rf /work/gircore /work/generator-packages /work/generator-vendor /work/published

    git init -q /work/gircore
    git -C /work/gircore remote add origin $gircore_repository
    git -C /work/gircore fetch -q --depth 1 origin $gircore_commit
    git -C /work/gircore checkout -q FETCH_HEAD

    git init -q /work/gircore/ext/gir-files
    git -C /work/gircore/ext/gir-files remote add origin $gir_files_repository
    git -C /work/gircore/ext/gir-files fetch -q --depth 1 origin $gir_files_commit
    git -C /work/gircore/ext/gir-files checkout -q FETCH_HEAD

    dotnet restore /work/gircore/src/Generation/GirTool/GirTool.csproj --packages /work/generator-packages
    mkdir -p /work/generator-vendor
    find /work/generator-packages -name '*.nupkg' -exec cp {} /work/generator-vendor/ \;
    echo \"generator packages in local feed: \$(ls /work/generator-vendor | wc -l)\"
    ls /work/generator-vendor

    # The published package, to compare with in phase 3.
    mkdir -p /work/published-project
    cat > /work/published-project/Published.csproj <<'PROJECT'
<Project Sdk=\"Microsoft.NET.Sdk\">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include=\"GirCore.GLib-2.0\" Version=\"$published_version\" />
  </ItemGroup>
</Project>
PROJECT
    dotnet restore /work/published-project/Published.csproj --packages /work/published

    # The comparison tool is not part of the offline proof: build it while the network is allowed.
    dotnet build /work/AssemblyShape/AssemblyShape.csproj -c Release -o /work/shape -p:UseAppHost=false
"

echo "=== Phase 2: build the generator, regenerate GLib and GObject, build GLib WITHOUT network"
"$engine" run --rm --network none -v "$work_dir:/work$volume_label" "$image_name" bash -euc "
    export HOME=/tmp/home DOTNET_CLI_HOME=/tmp/home NUGET_PACKAGES=/tmp/nuget-packages
    mkdir -p /tmp/home /tmp/nuget-packages

    if timeout 5 bash -c 'echo > /dev/tcp/api.nuget.org/443' 2> /dev/null; then
        echo 'ERROR: network is reachable, the test is not valid'
        exit 1
    fi

    echo 'network check: api.nuget.org is unreachable, as expected'

    dotnet restore /work/gircore/src/Generation/GirTool/GirTool.csproj --source /work/generator-vendor
    dotnet build /work/gircore/src/Generation/GirTool/GirTool.csproj -c Release --no-restore -o /work/girtool

    cd /work/gircore/ext/gir-files
    dotnet /work/girtool/GirTool.dll generate GLib-2.0.gir GObject-2.0.gir \
        --output ../../src/Libs \
        --search-path-linux linux --search-path-macos macos --search-path-windows windows

    echo \"generated GLib files: \$(find /work/gircore/src/Libs/GLib-2.0 -name '*.Generated.cs' | wc -l)\"

    dotnet build /work/gircore/src/Libs/GLib-2.0/GLib-2.0.csproj -c Release \
        -p:TargetFrameworks=net10.0 -p:TargetFramework=net10.0 -p:ContinuousIntegrationBuild=true
    echo 'PHASE 2 OK: GLib-2.0 rebuilt offline from its GIR files'
"

echo "=== Phase 3: compare the rebuilt GLib-2.0 with the published one"
"$engine" run --rm --network none -v "$work_dir:/work$volume_label" "$image_name" bash -euc "
    export HOME=/tmp/home DOTNET_CLI_HOME=/tmp/home
    mkdir -p /tmp/home

    rebuilt=\$(find /work/gircore/src/Libs/GLib-2.0 -path '*/bin/Release/net10.0/GLib-2.0.dll' | head -1)
    published=/work/published/gircore.glib-2.0/$published_version/lib/net10.0/GLib-2.0.dll
    echo \"published: \$(dotnet /work/shape/AssemblyShape.dll \$published)\"
    echo \"rebuilt  : \$(dotnet /work/shape/AssemblyShape.dll \$rebuilt)\"
    echo 'PHASE 3 done: same public_surface value means the same public API'
"
