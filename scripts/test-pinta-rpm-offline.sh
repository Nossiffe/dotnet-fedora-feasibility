#!/usr/bin/env bash
# Feasibility test, step 6, second part: does the source RPM of step 6 build in a container that has
# no network at all? mock's own network setting is not checked here: the container has none.
#
#   1. Image: Fedora 45 and the BuildRequires of the source RPM (dnf builddep, while the image is built).
#   2. rpmbuild --rebuild, in a container started with --network none.
#   3. The file list, Requires and Provides of this RPM are compared with the RPM built by mock.
#
# Needs pinta-rpm/results from test-pinta-rpm.sh, run from the same folder.
# This runs third-party build code: keep it inside containers.
#
# Usage: ./test-pinta-rpm-offline.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

results_dir="$(pwd)/pinta-rpm/results"
offline_dir="$(pwd)/pinta-rpm/offline"
image_name="pinta-rpm-offline:fedora45"

source_rpm="$(find "$results_dir" -name 'pinta-*.src.rpm' 2> /dev/null | head -n 1)"
mock_rpm="$(find "$results_dir" -name 'pinta-*.noarch.rpm' 2> /dev/null | head -n 1)"

if [ -z "$source_rpm" ] || [ -z "$mock_rpm" ]; then
    echo "ERROR: run test-pinta-rpm.sh first, from this folder (it makes pinta-rpm/results)."
    exit 1
fi

rm -rf "$offline_dir"
mkdir -p "$offline_dir"

echo "=== Building the image (Fedora 45 + rpmbuild + the BuildRequires of $(basename "$source_rpm"))"
build_context="$(mktemp -d)"
cp "$source_rpm" "$build_context/pinta.src.rpm"
"$engine" build -t "$image_name" -f - "$build_context" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install rpm-build util-linux && dnf clean all
COPY pinta.src.rpm /home/builder/pinta.src.rpm
RUN dnf -y builddep /home/builder/pinta.src.rpm && dnf clean all
RUN useradd builder && chown -R builder: /home/builder
CONTAINERFILE
rm -rf "$build_context"

echo "=== rpmbuild --rebuild, WITHOUT network (the full log is in pinta-rpm/offline/rpmbuild.log)"
build_status=0
# shellcheck disable=SC2016 # The variables are expanded inside the container.
"$engine" run --rm --network none -v "$offline_dir:/out" "$image_name" bash -c '
    set -euo pipefail

    # bash and not curl: the check must not depend on a tool that the image may not have.
    if timeout 10 bash -c "exec 3<>/dev/tcp/api.nuget.org/443" 2> /dev/null; then
        echo "ERROR: api.nuget.org is reachable: this test must run without network"
        exit 1
    fi

    echo "network check: api.nuget.org is unreachable, as expected"
    status=0
    runuser -u builder -- rpmbuild --rebuild --define "_topdir /home/builder/rpmbuild" /home/builder/pinta.src.rpm \
        > /out/rpmbuild.log 2>&1 || status=$?
    find /home/builder/rpmbuild/RPMS -name "*.rpm" -exec cp {} /out/ \;
    chown -R "$(stat -c "%u:%g" /out)" /out
    echo "rpmbuild exit code: $status"
    exit "$status"
' || build_status=$?

grep -E '^(=== |Wrote: |configure: Found dotnet|configure: Using target framework|C# compiler of)' "$offline_dir/rpmbuild.log" || true

if [ "$build_status" -ne 0 ]; then
    echo "FAILED. Last lines of pinta-rpm/offline/rpmbuild.log:"
    tail -n 30 "$offline_dir/rpmbuild.log"
    exit 1
fi

offline_rpm="$(find "$offline_dir" -name 'pinta-*.noarch.rpm' | head -n 1)"

echo "=== The RPM built without network, compared with the RPM built by mock"
# shellcheck disable=SC2016 # The variables are expanded inside the container.
"$engine" run --rm -v "$results_dir:/mock:ro" -v "$offline_dir:/offline:ro" registry.fedoraproject.org/fedora:45 bash -c '
    set -uo pipefail
    mock_rpm="/mock/$(basename "$1")"
    offline_rpm="/offline/$(basename "$2")"

    for query in "--list" "--requires" "--provides"; do
        rpm -qp "$query" "$mock_rpm" 2> /dev/null | sort > /tmp/mock.txt
        rpm -qp "$query" "$offline_rpm" 2> /dev/null | sort > /tmp/offline.txt

        # comm and not diff: the Fedora container image has no diffutils.
        differences="$(comm -3 /tmp/mock.txt /tmp/offline.txt)"

        if [ -z "$differences" ]; then
            echo "rpm -qp $query: same ($(wc -l < /tmp/mock.txt) lines)"
        else
            echo "rpm -qp $query: DIFFERENT (first column: mock, second column: without network)"
            echo "$differences" | head -n 20
        fi
    done
' bash "$mock_rpm" "$offline_rpm"

echo "RPM built without network: $offline_rpm"
