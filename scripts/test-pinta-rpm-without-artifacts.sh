#!/usr/bin/env bash
# Step 12: does the spec build without dotnet-sdk-10.0-source-built-artifacts and
# dotnet-sdk-11.0-source-built-artifacts, and without network?
#
# In a container started with --network none, from an image that has Fedora 45, rpm-build and the
# BuildRequires of the spec:
#   1. the two packages are removed (rpm -e --nodeps), if the image has them;
#   2. with 'no-illink', Microsoft.NET.ILLink.Tasks is removed from the SDK's library-packs folder,
#      like on ppc64le and s390x, where Fedora's .NET SDKs do not have it;
#   3. rpmbuild -bs, then rpmbuild --rebuild.
# The build path is always /buildroot/top, so that two builds can be compared byte by byte.
#
# In my runs, the image was the one of the earlier steps: it also had the BuildRequires of release 3
# (the two packages), which step 1 removes.
#
# Usage: ./test-pinta-rpm-without-artifacts.sh <podman|docker> <image> <rpmbuild top folder> <output folder> [no-illink]
#   rpmbuild top folder: has SPECS/pinta.spec and SOURCES/ with every Source and Patch of the spec
set -euo pipefail

engine="$1"
image="$2"
top_dir="$(realpath "$3")"
output_dir="$(realpath -m "$4")"
mode="${5:-}"

mkdir -p "$output_dir"

# shellcheck disable=SC2016 # The variables are expanded inside the container.
"$engine" run --rm --network none -e MODE="$mode" -v "$top_dir:/src:ro" -v "$output_dir:/buildroot" "$image" bash -c '
    set -uo pipefail
    log=/buildroot/build.log

    rpm -e --nodeps dotnet-sdk-10.0-source-built-artifacts dotnet-sdk-11.0-source-built-artifacts
    rpm -q dotnet-sdk-10.0-source-built-artifacts dotnet-sdk-11.0-source-built-artifacts > /buildroot/artifacts-check.txt 2>&1
    ls /usr/lib64/dotnet/source-built-artifacts >> /buildroot/artifacts-check.txt 2>&1

    if [ "$MODE" = no-illink ]; then
        rm -f /usr/lib64/dotnet/library-packs/Microsoft.NET.ILLink.Tasks.*
        ls /usr/lib64/dotnet/library-packs >> /buildroot/artifacts-check.txt
    fi

    rm -rf /buildroot/top
    mkdir -p /buildroot/top
    cp -r /src/SOURCES /src/SPECS /buildroot/top/
    cd /buildroot/top
    rpmbuild -bs --define "_topdir /buildroot/top" SPECS/pinta.spec > "$log" 2>&1
    echo "srpm_exit=$?" >> "$log"
    start=$(date +%s)
    rpmbuild --rebuild --define "_topdir /buildroot/top" SRPMS/pinta-*.src.rpm >> "$log" 2>&1
    echo "rpmbuild_exit=$? seconds=$(( $(date +%s) - start ))" >> "$log"
'

cat "$output_dir/artifacts-check.txt"
tail -n 1 "$output_dir/build.log"
