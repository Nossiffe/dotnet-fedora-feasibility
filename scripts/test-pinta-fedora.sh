#!/usr/bin/env bash
# Feasibility test for packaging Pinta on Fedora, run inside disposable containers.
#
#   Phase 1 (network)    : clones Pinta, locks its NuGet dependencies, copies them to a local feed.
#   Phase 2 (NO network) : restores in locked mode from the local feed only, then builds Pinta.
#   Phase 3 (optional)   : rebuilds one dependency (SharpZipLib 1.3.3) from its source commit
#                          and compares its public API with the upstream NuGet assembly.
#
# This runs third-party build code (Pinta, SharpZipLib): keep it inside containers.
#
# Usage: ./test-pinta-fedora.sh [podman|docker] [--rebuild-sharpziplib]
set -euo pipefail

engine="${1:-podman}"
rebuild_sharpziplib="${2:-}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
work_dir="$(pwd)/pinta-feasibility"
image_name="pinta-feasibility:fedora45"

pinta_repository="https://github.com/PintaProject/Pinta"
pinta_commit="4152e12c0e30be98db5ee2b21e188abde29ad650"
sharpziplib_repository="https://github.com/icsharpcode/SharpZipLib"
sharpziplib_commit="1b1ab013ce1df02d8f27cf582197759c614d9126"

mkdir -p "$work_dir"
cp -r "$script_dir/AssemblyShape" "$work_dir/"

# The :Z volume label is only needed on hosts with SELinux (Fedora); WSL has none.
volume_label=""

if command -v selinuxenabled > /dev/null && selinuxenabled; then
    volume_label=":Z"
fi

echo "=== Building the test image (Fedora 45 + .NET 10 SDK)"
"$engine" build -t "$image_name" -f - "$work_dir" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install dotnet-sdk-10.0 git findutils && dnf clean all
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
CONTAINERFILE

echo "=== Phase 1: clone and lock dependencies (network allowed)"
"$engine" run --rm -v "$work_dir:/work$volume_label" "$image_name" bash -euc "
    rm -rf /work/pinta /work/packages /work/vendor
    git clone -q $pinta_repository /work/pinta
    git -C /work/pinta checkout -q $pinta_commit
    cd /work/pinta
    dotnet restore Pinta/Pinta.csproj --use-lock-file --packages /work/packages -p:RuntimeIdentifiers=
    mkdir -p /work/vendor
    find /work/packages -name '*.nupkg' -exec cp {} /work/vendor/ \;
    echo \"packages in local feed: \$(ls /work/vendor | wc -l)\"
"

echo "=== Phase 2: restore and build WITHOUT network"
"$engine" run --rm --network none -v "$work_dir:/work$volume_label" "$image_name" bash -euc "
    export HOME=/tmp/home DOTNET_CLI_HOME=/tmp/home NUGET_PACKAGES=/tmp/nuget-packages
    mkdir -p /tmp/home /tmp/nuget-packages

    if timeout 5 bash -c 'echo > /dev/tcp/api.nuget.org/443' 2> /dev/null; then
        echo 'ERROR: network is reachable, the test is not valid'
        exit 1
    fi

    echo 'network check: api.nuget.org is unreachable, as expected'
    cd /work/pinta
    dotnet restore Pinta/Pinta.csproj --source /work/vendor --locked-mode -p:RuntimeIdentifiers=
    rm -rf /work/out
    dotnet build Pinta/Pinta.csproj -c Release --no-restore -p:RuntimeIdentifiers= -o /work/out
    echo \"native libraries in output: \$(find /work/out -name '*.so*' | wc -l)\"
    echo \"assemblies in output: \$(find /work/out -name '*.dll' | wc -l)\"
    echo 'PHASE 2 OK: Pinta builds offline from the local feed'
"

if [ "$rebuild_sharpziplib" != "--rebuild-sharpziplib" ]; then
    exit 0
fi

echo "=== Phase 3: rebuild SharpZipLib 1.3.3 from its source commit and compare"
"$engine" run --rm -v "$work_dir:/work$volume_label" "$image_name" bash -euc "
    rm -rf /work/sharpziplib /work/shape
    git init -q /work/sharpziplib
    git -C /work/sharpziplib remote add origin $sharpziplib_repository
    git -C /work/sharpziplib fetch -q --depth 1 origin $sharpziplib_commit
    git -C /work/sharpziplib checkout -q FETCH_HEAD
    dotnet build /work/AssemblyShape/AssemblyShape.csproj -c Release -o /work/shape
    # PublicSign keeps the strong name identity without an RSA-SHA1 signature,
    # which the default Fedora crypto policy refuses.
    dotnet build /work/sharpziplib/src/ICSharpCode.SharpZipLib/ICSharpCode.SharpZipLib.csproj \
        -c Release -p:TargetFrameworks=netstandard2.1 -p:TargetFramework=netstandard2.1 \
        -p:ContinuousIntegrationBuild=true -p:PublicSign=true
    rebuilt=\$(find /work/sharpziplib -path '*/bin/Release/netstandard2.1/ICSharpCode.SharpZipLib.dll' | head -1)
    upstream=/work/packages/sharpziplib/1.3.3/lib/netstandard2.1/ICSharpCode.SharpZipLib.dll
    echo \"upstream: \$(dotnet /work/shape/AssemblyShape.dll \$upstream)\"
    echo \"rebuilt : \$(dotnet /work/shape/AssemblyShape.dll \$rebuilt)\"
    echo 'PHASE 3 done: same public_surface value means the same public API'
"
