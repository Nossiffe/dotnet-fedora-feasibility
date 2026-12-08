#!/usr/bin/env bash
# Runs inside the Fedora 45 container started by test-pinta-from-source-fedora-only.sh.
# It needs the folders of the earlier tests, mounted read-write:
#   /deps    : test-pinta-deps-fedora.sh + test-pinta-deps-fedora-only.sh (Pinta's dependencies outside GirCore)
#   /gircore : test-gircore-libs-fedora-only.sh + test-girtool-fedora-only.sh (GirCore steps A and B)
#
# GirCore step C: does Pinta itself build from the rebuilt packages and Fedora's packages only, and does
# it give the same result as with the packages from nuget.org?
#
#   fetch (network allowed) : Pinta at the commit of the first test, and its packages from nuget.org,
#                             for the comparison build only.
#   build (NO network)      : packs the 22 rebuilt packages from the patched sources of the earlier tests,
#                             builds Pinta twice (with the packages from nuget.org, and with the rebuilt
#                             packages and Fedora's packages only), then compares the code generated during
#                             the builds and the public API of Pinta's assemblies, and runs 'Pinta --version'.
#
# Usage: inside-container.sh fetch|build
set -euo pipefail

phase="${1:?Usage: inside-container.sh fetch|build}"

work_dir=/work
deps_dir=/deps
gircore_dir=/gircore

# shellcheck source=../lib/feasibility-common.sh
source "$work_dir/feasibility-common.sh"

pinta_repository="https://github.com/PintaProject/Pinta"
pinta_commit="4152e12c0e30be98db5ee2b21e188abde29ad650"

pristine_pinta_dir="$work_dir/src/pinta"
published_packages_dir="$work_dir/published-packages"
published_feed_dir="$work_dir/published-feed"
fedora_feed_dir="$deps_dir/fedora-feed"
fedora_list="$deps_dir/report/fedora-packages.txt"
shape_tool="$gircore_dir/shape/AssemblyShape.dll"

deps_sources_dir="$deps_dir/fedora-only/src"
deps_rebuilt_feed_dir="$deps_dir/fedora-only/rebuilt-feed"
gircore_sources_dir="$gircore_dir/fedora-only/src/gircore"
girtool_report_dir="$gircore_dir/girtool-fedora-only/report"

test_dir="$work_dir/fedora-only"
fedora_flat_feed_dir="$test_dir/fedora-flat-feed"
rebuilt_feed_dir="$test_dir/rebuilt-feed"
packages_dir="$test_dir/packages"
report_dir="$test_dir/report"

# The 14 GirCore libraries that Pinta uses.
gircore_libraries=(
    GLib-2.0 GObject-2.0 Gio-2.0 cairo-1.0 freetype2-2.0 HarfBuzz-0.0 Pango-1.0 PangoCairo-1.0
    GdkPixbuf-2.0 Graphene-1.0 Gdk-4.0 Gsk-4.0 Gtk-4.0 Adw-1
)

# The packages that the test packs from source (besides Mono.Cecil and SharpZipLib, packed by the earlier test):
#   name | project | extra MSBuild properties
packs=(
    "paragonclipper|$deps_sources_dir/clipper/Clipper.csproj|-p:PackageId=ParagonClipper -p:Version=6.4.2"
    "mono.addins|$deps_sources_dir/mono-addins/Mono.Addins/Mono.Addins.csproj|-p:PublicSign=true"
    "mono.addins.cecilreflector|$deps_sources_dir/mono-addins/Mono.Addins.CecilReflector/Mono.Addins.CecilReflector.csproj|-p:PublicSign=true"
    "mono.addins.setup|$deps_sources_dir/mono-addins/Mono.Addins.Setup/Mono.Addins.Setup.csproj|-p:PublicSign=true"
    "tmds.dbus.protocol|$deps_sources_dir/tmds-dbus-protocol/src/Tmds.DBus.Protocol/Tmds.DBus.Protocol.csproj|-p:Version=0.95.2"
    "tmds.dbus.generator|$deps_sources_dir/tmds-dbus-generator/src/Tmds.DBus.Generator/Tmds.DBus.Generator.csproj|-p:Version=0.95.3"
)

# The 22 packages that must be in the rebuilt feed (the 23rd, System.CommandLine 3.0.0, comes from Fedora).
expected_packages=(
    mono.cecil.0.10.1 sharpziplib.1.3.3 paragonclipper.6.4.2 mono.addins.1.4.2-alpha.4
    mono.addins.cecilreflector.1.4.2-alpha.4 mono.addins.setup.1.4.2-alpha.4 tmds.dbus.protocol.0.95.2
    tmds.dbus.generator.0.95.3
)

for library in "${gircore_libraries[@]}"; do
    expected_packages+=("gircore.${library,,}.0.9.0-preview.2")
done

# Writes a global.json that chooses the .NET 10 SDK, which Pinta targets (the .NET 11 SDK is also installed).
# dotnet reads it from the current folder and its parents, not from the folder of the project.
write_sdk10_global_json() {
    local folder="$1"

    mkdir -p "$folder"
    cat > "$folder/global.json" <<'JSON'
{
  "sdk": {
    "version": "10.0.100",
    "rollForward": "latestFeature"
  }
}
JSON
}

check_earlier_tests() {
    local required

    for required in "$deps_sources_dir/mono-addins" "$deps_rebuilt_feed_dir/Mono.Cecil.0.10.1.nupkg" "$deps_rebuilt_feed_dir/SharpZipLib.1.3.3.nupkg" \
        "$fedora_feed_dir" "$fedora_list" "$gircore_sources_dir/src/Libs/GLib-2.0" "$shape_tool" "$girtool_report_dir/summary.txt"; do
        if [ ! -e "$required" ]; then
            echo "ERROR: $required is missing. Run the earlier tests first, from the same folder:"
            echo "  test-pinta-deps-fedora.sh, test-pinta-deps-fedora-only.sh, test-gircore-libs-fedora-only.sh, test-girtool-fedora-only.sh"
            exit 1
        fi
    done

    if ! grep -q 'identical to step A' "$girtool_report_dir/summary.txt"; then
        echo "ERROR: in GirCore step B, the rebuilt GirTool did not generate the same code as in step A"
        exit 1
    fi
}

fetch() {
    check_earlier_tests
    rm -rf "$work_dir/src" "$published_packages_dir" "$published_feed_dir"
    mkdir -p "$work_dir/src" "$published_feed_dir"

    echo "=== Pinta (the commit of the first test)"
    fetch_commit "$pristine_pinta_dir" "$pinta_repository" "$pinta_commit"

    echo "=== Pinta's packages from nuget.org (only for the comparison build)"
    # The .NET 10 SDK, like the builds: the SDK is chosen by the global.json of the current folder.
    write_sdk10_global_json "$work_dir/sdk10"
    (
        cd "$work_dir/sdk10"
        dotnet restore "$pristine_pinta_dir/Pinta/Pinta.csproj" --packages "$published_packages_dir"
    ) > "$work_dir/published-restore.log" 2>&1
    find "$published_packages_dir" -name '*.nupkg' -exec cp {} "$published_feed_dir/" \;
    echo "packages from nuget.org: $(find "$published_feed_dir" -name '*.nupkg' | wc -l)"
    echo "FETCH OK"
}

pack_rebuilt_packages() {
    local line
    local name
    local project
    local extra_properties
    local library
    local log

    echo "=== Packing the rebuilt packages (from the patched sources of the earlier tests)"
    cp "$deps_rebuilt_feed_dir/Mono.Cecil.0.10.1.nupkg" "$deps_rebuilt_feed_dir/SharpZipLib.1.3.3.nupkg" "$rebuilt_feed_dir/"

    for line in "${packs[@]}"; do
        IFS='|' read -r name project extra_properties <<< "$line"
        pack_project "$name" "$project" "$extra_properties"
    done

    # The version suffix of the published GirCore packages (VersionPrefix 0.9.0 is in gir.core's sources).
    for library in "${gircore_libraries[@]}"; do
        pack_project "gircore.${library,,}" "$gircore_sources_dir/src/Libs/$library/$library.csproj" "-p:VersionSuffix=preview.2"
    done

    log="$report_dir/rebuilt-feed.txt"
    find "$rebuilt_feed_dir" -name '*.nupkg' -printf '%f\n' | tr '[:upper:]' '[:lower:]' | sed 's/\.nupkg$//' | sort > "$log"

    local expected
    local missing=0

    for expected in "${expected_packages[@]}"; do
        if ! grep -qxF "$expected" "$log"; then
            echo "MISSING in the rebuilt feed: $expected"
            missing=$((missing + 1))
        fi
    done

    echo "rebuilt packages: $(grep -c . "$log"), missing: $missing"
    [ "$missing" -eq 0 ]
}

pack_project() {
    local name="$1"
    local project="$2"
    local extra_properties="$3"
    local log="$report_dir/pack-$name.log"

    msbuild_arguments Release net10.0 "$extra_properties"

    if NUGET_PACKAGES="$packages_dir/pack-$name" dotnet pack "$project" "${arguments[@]}" \
        --source "$fedora_flat_feed_dir" --source "$rebuilt_feed_dir" -o "$rebuilt_feed_dir" > "$log" 2>&1; then
        echo "packed $name"
    else
        echo "PACK FAILED: $name. Errors (fedora-only/report/pack-$name.log):"
        grep -oE 'error [A-Z]+[0-9]+: .*' "$log" | sort -u | head -n 10 || true
    fi
}

# Builds Pinta from a copy of its sources, with one set of package sources.
# The code generated during the build is written next to each project, in 'generated'.
build_pinta() {
    local build_name="$1"
    shift
    local build_dir="$test_dir/$build_name"
    local log="$report_dir/pinta-$build_name.log"

    rm -rf "$build_dir"
    mkdir -p "$build_dir"
    cp -a "$pristine_pinta_dir" "$build_dir/pinta"
    # Remove what the restore of the fetch phase left in the copy.
    git -C "$build_dir/pinta" clean -fdxq

    # Not a patch of Pinta: it chooses the .NET 10 SDK. The build runs from this folder, so that dotnet finds it.
    write_sdk10_global_json "$build_dir/pinta"

    echo "=== Pinta, $build_name"

    if (
        cd "$build_dir/pinta"
        echo "SDK: $(dotnet --version)"
        NUGET_PACKAGES="$packages_dir/pinta-$build_name" dotnet build Pinta/Pinta.csproj -c Release \
            "$@" -p:EmitCompilerGeneratedFiles=true -p:CompilerGeneratedFilesOutputPath=generated
    ) > "$log" 2>&1; then
        echo "Pinta built ($(grep -cE ' -> ' "$log") assemblies), $(head -n 1 "$log"), native launcher: $([ -x "$build_dir/pinta/build/bin/Pinta" ] && echo yes || echo no)"
        return 0
    fi

    echo "BUILD FAILED. Missing packages and errors (fedora-only/report/pinta-$build_name.log):"
    grep -oE 'error [A-Z]+[0-9]+: .*' "$log" | sort -u | head -n 20 || true
    return 1
}

# The hash of every file generated during a build, with its path from the Pinta folder.
list_generated_files() {
    local pinta_dir="$1"
    local output_file="$2"

    (
        cd "$pinta_dir"
        find . -path '*/generated/*' -type f -print0 | sort -z | xargs -0 -r sha256sum
    ) > "$output_file"
}

compare_builds() {
    local summary="$1"
    local published_pinta="$test_dir/published/pinta"
    local rebuilt_pinta="$test_dir/fedora-only/pinta"
    local generated_result
    local assembly
    local name
    local api_result
    local api_same=0
    local api_different=0

    echo "=== Code generated during the builds (GirCore and Tmds.DBus generators, and the SDK's own)"
    list_generated_files "$published_pinta" "$report_dir/generated-published.sha256"
    list_generated_files "$rebuilt_pinta" "$report_dir/generated-fedora-only.sha256"

    # git and not diff: Fedora's container image has no diffutils.
    if git diff --no-index --no-color "$report_dir/generated-published.sha256" "$report_dir/generated-fedora-only.sha256" > "$report_dir/generated.diff"; then
        generated_result="identical ($(wc -l < "$report_dir/generated-published.sha256") files)"
    else
        generated_result="DIFFERENT"
        echo "files with a different hash ('-' published packages, '+' rebuilt packages):"
        grep -E '^[-+][0-9a-f]' "$report_dir/generated.diff" | head -n 20 || true
    fi

    echo "generated code: $generated_result"
    echo "generated files, by generator:"
    cut -d/ -f4 "$report_dir/generated-fedora-only.sha256" | sort | uniq -c | sed 's/^/ /'

    echo "=== Public API of Pinta's assemblies, built with the published packages and with the rebuilt ones"
    for assembly in "$published_pinta"/build/bin/Pinta*.dll; do
        name="$(basename "$assembly" .dll)"
        api_result="$(compare_public_api "$shape_tool" "$report_dir" "$name" "$assembly" "$rebuilt_pinta/build/bin/$name.dll" 2> /dev/null)"
        echo "$name: $api_result"

        if [ "$api_result" = "same" ]; then
            api_same=$((api_same + 1))
        else
            api_different=$((api_different + 1))
        fi
    done

    printf '%-34s %s\n' "code generated during the build" "$generated_result" >> "$summary"
    printf '%-34s %s\n' "public API of Pinta's assemblies" "same: $api_same, different: $api_different" >> "$summary"
}

run_version_check() {
    local summary="$1"
    local build_name
    local output

    echo "=== 'Pinta --version' (it parses the command line with System.CommandLine, before any GTK call)"
    for build_name in published fedora-only; do
        if output="$(cd "$test_dir/$build_name/pinta/build/bin" && timeout 60 dotnet Pinta.dll --version 2>&1)"; then
            echo "$build_name: $output"
        else
            output="FAILED: $(echo "$output" | tail -n 3 | tr '\n' ' ')"
            echo "$build_name: $output"
        fi

        printf '%-34s %s\n' "Pinta --version, $build_name" "$output" >> "$summary"
    done
}

build() {
    require_no_network
    check_earlier_tests

    if [ ! -d "$pristine_pinta_dir" ] || [ ! -d "$published_feed_dir" ]; then
        echo "ERROR: the fetch phase did not run, or failed"
        exit 1
    fi

    rm -rf "$test_dir"
    mkdir -p "$rebuilt_feed_dir" "$packages_dir" "$report_dir"

    echo "=== Package sources (and nothing else)"
    create_flat_feed "$fedora_feed_dir" "$fedora_flat_feed_dir"
    echo "Fedora's source-built packages: $(find "$fedora_flat_feed_dir" -name '*.nupkg' | wc -l)"
    list_sdk_packages "$report_dir/sdk-packages.txt"

    # The SDK chooses the native launcher (app host) of the operating system it runs on: fedora.45-x64.
    # Its pack is installed with the SDK, in the 'packs' folder, so no package is needed for it.
    echo "=== .NET SDKs and packs installed"
    dotnet --list-sdks | sed 's/^/  /'
    find "$(dirname "$(readlink -f "$(command -v dotnet)")")/packs" -mindepth 2 -maxdepth 2 -printf '  %P\n' | sort

    local summary="$report_dir/summary.txt"
    : > "$summary"

    if ! pack_rebuilt_packages; then
        echo "ERROR: some packages are missing, Pinta is not built"
        exit 1
    fi

    printf '%-34s %s\n' "rebuilt packages" "$(grep -c . "$report_dir/rebuilt-feed.txt") (all the 22 expected ones)" >> "$summary"

    local published_ok=false
    local rebuilt_ok=false

    if build_pinta published --source "$published_feed_dir"; then
        published_ok=true
    fi

    if build_pinta fedora-only --source "$fedora_flat_feed_dir" --source "$rebuilt_feed_dir"; then
        rebuilt_ok=true
    fi

    printf '%-34s %s\n' "Pinta, packages from nuget.org" "$([ "$published_ok" = true ] && echo OK || echo FAILED)" >> "$summary"
    printf '%-34s %s\n' "Pinta, Fedora + rebuilt packages" "$([ "$rebuilt_ok" = true ] && echo OK || echo FAILED)" >> "$summary"

    if [ "$rebuilt_ok" = true ]; then
        local counts
        counts="$(classify_used_packages "$packages_dir/pinta-fedora-only" "$report_dir/pinta-fedora-only.packages.txt" "$report_dir/rebuilt-feed.txt" "$fedora_list" "$report_dir/sdk-packages.txt")"
        echo "packages used by the build with the rebuilt packages:"
        sed 's/^/  /' "$report_dir/pinta-fedora-only.packages.txt"
        printf '%-34s %s\n' "packages: Fedora/SDK/rebuilt/other" "${counts// //}" >> "$summary"
    fi

    if [ "$published_ok" = true ] && [ "$rebuilt_ok" = true ]; then
        compare_builds "$summary"
        run_version_check "$summary"
    fi

    echo
    echo "=== Summary"
    cat "$summary"
    echo "BUILD DONE"
}

case "$phase" in
    fetch)
        fetch
        ;;
    build)
        build
        ;;
    *)
        echo "Unknown phase: $phase"
        exit 2
        ;;
esac
