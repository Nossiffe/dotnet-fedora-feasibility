#!/usr/bin/env bash
# Runs inside the privileged Fedora 45 container started by test-pinta-rpm.sh.
# /work/packaging has pinta.spec and its files. The results go to /work/results.
#
# mock runs as the user 'builder', not as root. Its files stay in the container,
# and only the results are copied to /work.
#
# Usage: inside-container.sh
set -euo pipefail

builder_home=/home/builder
topdir="$builder_home/rpmbuild"
mock_results="$builder_home/mock-results"
results_dir=/work/results
mock_config=fedora-45-x86_64

as_builder() {
    runuser -u builder -- "$@"
}

prepare_tree() {
    mkdir -p "$topdir/SOURCES" "$topdir/SPECS" "$topdir/SRPMS" "$mock_results" "$results_dir"
    cp /work/packaging/* "$topdir/SOURCES/"
    mv "$topdir/SOURCES/pinta.spec" "$topdir/SPECS/"
    chown -R builder: "$builder_home"
}

download_sources() {
    echo "=== Sources listed in pinta.spec (network allowed)"
    as_builder spectool --get-files --directory "$topdir/SOURCES" "$topdir/SPECS/pinta.spec" > /tmp/spectool.log 2>&1 \
        || { tail -n 20 /tmp/spectool.log; exit 1; }

    # Source0 has no URL: it is Pinta's archive without the icons from Paint.NET (see pinta.spec).
    local pinta_commit
    pinta_commit="$(awk '$1 == "%global" && $2 == "pinta_commit" { print $3 }' "$topdir/SPECS/pinta.spec")"
    echo "=== Pinta's archive without the icons from Paint.NET"
    as_builder bash -c "cd '$topdir/SOURCES' && bash pinta-generate-tarball.sh '$pinta_commit'"

    (
        cd "$topdir/SOURCES"
        sha256sum -- *.tar.gz *.zip
    ) | tee "$results_dir/sources.sha256"
}

build_source_rpm() {
    echo "=== Source RPM"
    as_builder rpmbuild -bs --define "_topdir $topdir" "$topdir/SPECS/pinta.spec"

    # Kept even if mock fails: it is the file to upload to Copr.
    cp "$topdir"/SRPMS/*.src.rpm "$results_dir/"
}

# Information only: mock's rpmbuild_networking setting (False: rpmbuild gets no network).
# test-pinta-rpm-offline.sh checks the build in a container without network.
show_mock_network_setting() {
    echo "=== mock: network during rpmbuild (False means no network)"
    as_builder mock -r "$mock_config" --debug-config 2>&1 | grep -i 'rpmbuild_networking' \
        || echo "(mock --debug-config does not show rpmbuild_networking)"
}

rebuild_in_mock() {
    local source_rpm
    local status=0

    source_rpm="$(find "$topdir/SRPMS" -name 'pinta-*.src.rpm' | head -n 1)"
    echo "=== mock --rebuild $(basename "$source_rpm")"
    echo "(mock installs the BuildRequires from Fedora's repositories, then runs rpmbuild)"

    # --isolation=simple: a plain chroot, without systemd-nspawn.
    as_builder mock -r "$mock_config" --isolation=simple --no-bootstrap-image \
        --resultdir "$mock_results" --rebuild "$source_rpm" || status=$?

    cp "$mock_results"/*.log "$results_dir/" 2> /dev/null || true
    find "$mock_results" -name '*.rpm' -exec cp {} "$results_dir/" \;

    # The results belong to the owner of the work folder, not to root.
    chown -R "$(stat -c '%u:%g' /work)" "$results_dir"

    echo "mock exit code: $status"
    echo "RPMs: $(find "$results_dir" -name '*.rpm' -printf '%f ')"
    return "$status"
}

prepare_tree
download_sources
build_source_rpm
show_mock_network_setting
rebuild_in_mock
