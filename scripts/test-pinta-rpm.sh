#!/usr/bin/env bash
# Feasibility test, step 6: does packaging/pinta/pinta.spec build with mock, the tool that Koji and
# Copr use to build Fedora packages? And does the RPM install and start?
#
#   1. In a privileged Fedora 45 container: spectool downloads the sources listed in the spec,
#      pinta-generate-tarball.sh makes Pinta's archive without the icons from Paint.NET,
#      rpmbuild makes the source RPM, and mock rebuilds it. mock installs the BuildRequires from
#      Fedora's repositories, then runs rpmbuild. test-pinta-rpm-offline.sh checks the build without network.
#   2. In a new Fedora 45 container: dnf installs the built RPM, then 'pinta --version' runs.
#   3. In another new Fedora 45 container: rpmlint checks the source RPM and the RPM.
#
# Needs nothing from the earlier tests. This runs third-party build code: keep it inside containers.
# mock makes its own chroot: the container must be privileged.
#
# Usage: ./test-pinta-rpm.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

script_dir="$(cd "$(dirname "$0")" && pwd)"
packaging_dir="$script_dir/../packaging/pinta"
work_dir="$(pwd)/pinta-rpm"
results_dir="$work_dir/results"
image_name="pinta-rpm-mock:fedora45"

rm -rf "$work_dir/packaging" "$results_dir"
mkdir -p "$work_dir" "$results_dir"
cp -r "$packaging_dir" "$work_dir/packaging"
cp "$script_dir/pinta-rpm/inside-container.sh" "$work_dir/"

echo "=== Building the image (Fedora 45 + mock + rpmbuild tools)"
build_context="$(mktemp -d)"
"$engine" build -t "$image_name" -f - "$build_context" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install mock rpm-build rpmdevtools && dnf clean all
RUN useradd -m builder && usermod -aG mock builder
CONTAINERFILE
rmdir "$build_context"

echo "=== Phase 1: source RPM, then mock --rebuild"
if ! "$engine" run --rm --privileged -v "$work_dir:/work" "$image_name" bash /work/inside-container.sh; then
    echo "FAILED. mock logs (build.log, root.log): $results_dir"
    exit 1
fi

echo "=== Phase 2: install the RPM in a new Fedora 45 container, then run 'pinta --version'"
# shellcheck disable=SC2016 # The variables are expanded inside the container.
"$engine" run --rm -v "$results_dir:/results:ro" registry.fedoraproject.org/fedora:45 bash -c '
    set -euo pipefail
    rpm_file="$(find /results -name "pinta-*.noarch.rpm" | head -n 1)"
    echo "installing $(basename "$rpm_file")"
    dnf -y install "$rpm_file" > /tmp/dnf.log 2>&1 || { tail -n 30 /tmp/dnf.log; exit 1; }
    rpm -q pinta
    echo "architecture: $(rpm -q --qf "%{ARCH}" pinta)"
    echo "files in the package: $(rpm -ql pinta | wc -l)"
    echo "launcher: $(grep "^exec " /usr/bin/pinta)"
    echo "pinta --version: $(pinta --version)"
'

echo "=== Phase 3: rpmlint on the source RPM and the RPM"
# shellcheck disable=SC2016 # The variables are expanded inside the container.
"$engine" run --rm -v "$results_dir:/results:ro" registry.fedoraproject.org/fedora:45 bash -c '
    set -uo pipefail
    dnf -y install rpmlint > /tmp/dnf.log 2>&1 || { tail -n 30 /tmp/dnf.log; exit 1; }
    rpmlint /results/pinta-*.rpm
    echo "rpmlint exit code: $?"
'

echo "Logs and RPMs: $results_dir"
