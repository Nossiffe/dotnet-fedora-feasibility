#!/usr/bin/env bash
# Runs inside the Fedora 45 container started by test-gircore-libs-fedora-only.sh.
#
# GirCore, step A: can the 14 GirCore libraries that Pinta uses, and their 2 source generators,
# be built for net10.0 with Fedora's packages only?
#
#   prepare (network allowed) : gir.core and its GIR files at the commits of the published packages,
#                               the published packages (to compare with), Fedora's packages, and the
#                               NuGet packages of the code generator GirTool. These come from nuget.org:
#                               building GirTool with Fedora's packages only is step B.
#   build (NO network)        : builds GirTool, generates the C# code from the GIR files like gir.core's
#                               scripts/GenerateLibs.fsx, then builds the 14 libraries with Fedora's
#                               packages only, and compares their public API with the published packages.
#
# Usage: inside-container.sh prepare|build
set -euo pipefail

phase="${1:?Usage: inside-container.sh prepare|build}"

work_dir=/work

# shellcheck source=../lib/feasibility-common.sh
source "$work_dir/feasibility-common.sh"

gircore_repository="https://github.com/gircore/gir.core"
gircore_commit="7a4bb23b39f3fba529f137e1fec9fcf1446a2af8"
gir_files_repository="https://github.com/Gir-Core/gir-files.git"
gir_files_commit="520c994d143786b6c65e5bffdb6caa7ebcb1eac2"
published_version="0.9.0-preview.2"

pristine_dir="$work_dir/src/gircore"
girtool_packages_dir="$work_dir/girtool-packages"
girtool_feed_dir="$work_dir/girtool-feed"
girtool_dir="$work_dir/girtool"
upstream_dir="$work_dir/upstream"
rpms_dir="$work_dir/source-built-rpms"
own_fedora_feed_dir="$work_dir/fedora-feed"
cached_fedora_feed_dir=/cache/fedora-feed
shape_tool="$work_dir/shape/AssemblyShape.dll"
report_dir="$work_dir/report"
fedora_list="$report_dir/fedora-packages.txt"

test_dir="$work_dir/fedora-only"
sources_dir="$test_dir/src/gircore"
fedora_flat_feed_dir="$test_dir/fedora-flat-feed"
packages_dir="$test_dir/packages"

# The GIR files of gir.core's scripts/GenerateLibs.fsx, in the same order.
gir_files=(
    Adw-1.gir cairo-1.0.gir freetype2-2.0.gir Gdk-4.0.gir GdkPixbuf-2.0.gir GdkWayland-4.0.gir
    GdkWin32-4.0.gir Gio-2.0.gir GLib-2.0.gir GObject-2.0.gir Graphene-1.0.gir Gsk-4.0.gir Gst-1.0.gir
    GstApp-1.0.gir GstAudio-1.0.gir GstBase-1.0.gir GstPbutils-1.0.gir GstVideo-1.0.gir Gtk-4.0.gir
    GtkSource-5.gir HarfBuzz-0.0.gir JavaScriptCore-6.0.gir Pango-1.0.gir PangoCairo-1.0.gir Rsvg-2.0.gir
    Secret-1.gir Soup-3.0.gir WebKit-6.0.gir WebKitWebProcessExtension-6.0.gir
)

# The 14 libraries that Pinta uses, in build order (each one after the libraries it references).
# The project, the assembly and the package have the same name (package id: GirCore.<name>).
libraries=(
    GLib-2.0 GObject-2.0 Gio-2.0 cairo-1.0 freetype2-2.0 HarfBuzz-0.0 Pango-1.0 PangoCairo-1.0
    GdkPixbuf-2.0 Graphene-1.0 Gdk-4.0 Gsk-4.0 Gtk-4.0 Adw-1
)

# The source generators that GObject-2.0 and Gtk-4.0 ship in their packages: generator | library
integrations=(
    "GObject-2.0.Integration|GObject-2.0"
    "Gtk-4.0.Integration|Gtk-4.0"
)

package_folder() {
    local library="$1"

    echo "$upstream_dir/gircore.${library,,}"
}

# The Fedora packages, taken out of the Fedora packages by test-pinta-deps-fedora.sh when that folder is
# mounted, or by this script.
fedora_feed_dir() {
    if compgen -G "$cached_fedora_feed_dir/*" > /dev/null; then
        echo "$cached_fedora_feed_dir"
    else
        echo "$own_fedora_feed_dir"
    fi
}

prepare() {
    rm -rf "$work_dir/src" "$girtool_packages_dir" "$girtool_feed_dir" "$upstream_dir" "$report_dir" "$work_dir/shape"
    mkdir -p "$work_dir/src" "$girtool_feed_dir" "$upstream_dir" "$report_dir"

    echo "=== Sources (the commit recorded in the published packages, and the GIR files used with it)"
    fetch_commit "$pristine_dir" "$gircore_repository" "$gircore_commit"
    fetch_commit "$pristine_dir/ext/gir-files" "$gir_files_repository" "$gir_files_commit"

    echo "=== NuGet packages of GirTool (from nuget.org: GirTool with Fedora's packages only is step B)"
    dotnet restore "$pristine_dir/src/Generation/GirTool/GirTool.csproj" --packages "$girtool_packages_dir" > "$report_dir/girtool-restore.log" 2>&1
    find "$girtool_packages_dir" -name '*.nupkg' -exec cp {} "$girtool_feed_dir/" \;
    ls "$girtool_feed_dir"

    echo "=== Published packages (only to compare the public API)"
    local library
    local package_id
    local package_file

    for library in "${libraries[@]}"; do
        package_id="gircore.${library,,}"
        package_file="$upstream_dir/$package_id.$published_version.nupkg"
        curl -fsSL -o "$package_file" "https://api.nuget.org/v3-flatcontainer/$package_id/$published_version/$package_id.$published_version.nupkg"
        unzip -q "$package_file" -d "$(package_folder "$library")"
        echo "published $package_id $published_version"
    done

    echo "=== Fedora's packages"
    if compgen -G "$cached_fedora_feed_dir/*" > /dev/null; then
        echo "reused from test-pinta-deps-fedora.sh: $cached_fedora_feed_dir"
    else
        download_fedora_artifacts "$rpms_dir"
        rm -rf "$own_fedora_feed_dir"
        extract_fedora_artifacts "$rpms_dir" "$own_fedora_feed_dir"
    fi

    list_packages "$(fedora_feed_dir)" "$fedora_list"
    echo "packages in Fedora's source-built artifacts: $(wc -l < "$fedora_list")"

    # The comparison tool is not part of the test: build it while the network is allowed.
    dotnet build "$work_dir/AssemblyShape/AssemblyShape.csproj" -c Release -o "$work_dir/shape" -p:UseAppHost=false > /dev/null
    echo "PREPARE OK"
}

generate_code() {
    echo "=== GirTool (built from the nuget.org packages of the prepare phase, see step B)"
    rm -rf "$girtool_dir"
    if ! dotnet build "$pristine_dir/src/Generation/GirTool/GirTool.csproj" -c Release -o "$girtool_dir" --source "$girtool_feed_dir" \
        > "$report_dir/girtool-build.log" 2>&1; then
        echo "ERROR: GirTool did not build, last lines of report/girtool-build.log:"
        tail -n 20 "$report_dir/girtool-build.log"
        exit 1
    fi

    echo "GirTool built"

    echo "=== Code generation, like gir.core's scripts/GenerateLibs.fsx (${#gir_files[@]} GIR files)"
    cp -a "$pristine_dir" "$sources_dir"
    # Remove the build outputs of GirTool from the copy.
    git -C "$sources_dir" clean -fdxq

    if ! (
        cd "$sources_dir/ext/gir-files"
        dotnet "$girtool_dir/GirTool.dll" generate "${gir_files[@]}" --output ../../src/Libs \
            --search-path-linux linux --search-path-macos macos --search-path-windows windows
    ) > "$report_dir/generate.log" 2>&1; then
        echo "ERROR: the code generation failed, last lines of report/generate.log:"
        tail -n 20 "$report_dir/generate.log"
        exit 1
    fi

    # The hash of every generated file: step B must generate exactly the same files.
    (
        cd "$sources_dir/src/Libs"
        find . -name '*.Generated.cs' -print0 | sort -z | xargs -0 sha256sum
    ) > "$report_dir/generated-files.sha256"

    echo "generated files: $(wc -l < "$report_dir/generated-files.sha256")"
    echo "hash of all generated files: $(sha256sum "$report_dir/generated-files.sha256" | cut -c 1-16)"
}

build() {
    require_no_network

    if [ ! -s "$fedora_list" ] || [ ! -f "$shape_tool" ] || [ ! -d "$girtool_feed_dir" ]; then
        echo "ERROR: the prepare phase did not run, or failed"
        exit 1
    fi

    rm -rf "$test_dir"
    mkdir -p "$test_dir/src" "$packages_dir"
    : > "$report_dir/patches.txt"

    generate_code

    echo "=== Patches (a Fedora packager would carry the same ones)"
    local roslyn_version
    roslyn_version="$(compiler_version_of_sdk 10)" || roslyn_version=""

    if [ -z "$roslyn_version" ] || ! grep -qxF "microsoft.codeanalysis.csharp.$roslyn_version" "$fedora_list"; then
        echo "ERROR: Fedora has no Microsoft.CodeAnalysis.CSharp package for the C# compiler of its .NET 10 SDK (${roslyn_version:-not found})"
        exit 1
    fi

    # The generators run in the compiler that builds the app (Pinta uses the .NET 10 SDK):
    # they must not need a newer Roslyn than the one of that compiler.
    set_package_reference_version "$sources_dir/properties/GirCore.Integrations.props" Microsoft.CodeAnalysis.CSharp "$roslyn_version" \
        "the version of the C# compiler in Fedora's .NET 10 SDK, which runs the generators; the published packages used 5.0.0" \
        "$report_dir/patches.txt"
    git -C "$sources_dir" diff -- properties > "$report_dir/patches.diff"

    echo "=== Package sources (and nothing else)"
    create_flat_feed "$(fedora_feed_dir)" "$fedora_flat_feed_dir"
    echo "Fedora's source-built packages: $(find "$fedora_flat_feed_dir" -name '*.nupkg' | wc -l)"
    list_sdk_packages "$report_dir/sdk-packages.txt"
    echo "SDK used for the libraries: $(dotnet --version)"

    local summary="$report_dir/summary.txt"
    printf '%-26s %-7s %-10s %-34s %s\n' "library" "build" "public API" "packages: Fedora/SDK/rebuilt/other" "NuGet picked a newer version" > "$summary"

    local library
    local log
    local variant_packages
    local build_result
    local api_result
    local counts
    local substitutions
    local rebuilt_assembly
    local project

    msbuild_arguments Release net10.0 ""

    for library in "${libraries[@]}"; do
        project="$sources_dir/src/Libs/$library/$library.csproj"
        log="$report_dir/$library.log"
        variant_packages="$packages_dir/$library"
        build_result="FAILED"
        api_result="-"

        echo "=== $library (net10.0)"
        mkdir -p "$variant_packages"

        # A fresh packages folder for each library: it shows exactly what this build used.
        if dotnet restore "$project" "${arguments[@]}" --packages "$variant_packages" --source "$fedora_flat_feed_dir" > "$log" 2>&1 \
            && NUGET_PACKAGES="$variant_packages" dotnet build "$project" "${arguments[@]}" --no-restore >> "$log" 2>&1; then
            build_result="OK"
            rebuilt_assembly="$(NUGET_PACKAGES="$variant_packages" dotnet msbuild "$project" "${arguments[@]}" -getProperty:TargetPath)" || rebuilt_assembly=""
            api_result="$(compare_public_api "$shape_tool" "$report_dir" "$library" "$(package_folder "$library")/lib/net10.0/$library.dll" "$rebuilt_assembly")"
        else
            echo "build failed. Missing packages and errors (report/$library.log):"
            grep -oE 'error NU[0-9]+: .*' "$log" | sort -u | head -n 20 || true
            grep -oE 'error CS[0-9]+: .*' "$log" | sort -u | head -n 10 || true
        fi

        counts="$(classify_used_packages "$variant_packages" "$report_dir/$library.packages.txt" "" "$fedora_list" "$report_dir/sdk-packages.txt")"
        grep -oE 'warning NU1603: .*' "$log" | sed -E 's/ \[[^]]*\]$//' | sort -u > "$report_dir/$library.newer-versions.txt" || true
        substitutions="$(wc -l < "$report_dir/$library.newer-versions.txt")"

        echo "packages used:"

        if [ -s "$report_dir/$library.packages.txt" ]; then
            sed 's/^/  /' "$report_dir/$library.packages.txt"
        else
            echo "  (none)"
        fi

        if [ "$substitutions" -gt 0 ]; then
            echo "NuGet picked a newer version than the one asked:"
            sed 's/^/  /' "$report_dir/$library.newer-versions.txt"
        fi

        printf '%-26s %-7s %-10s %-34s %s\n' "$library" "$build_result" "$api_result" "${counts// //}" "$substitutions" >> "$summary"
    done

    echo "=== Source generators shipped with GObject-2.0 and Gtk-4.0"
    local line
    local integration
    local generator_assembly

    for line in "${integrations[@]}"; do
        IFS='|' read -r integration library <<< "$line"
        generator_assembly="$sources_dir/src/Integrations/$integration/bin/Release/net10.0/$integration.dll"
        api_result="-"

        if [ -f "$generator_assembly" ]; then
            api_result="$(compare_public_api "$shape_tool" "$report_dir" "$integration" "$(package_folder "$library")/analyzers/dotnet/cs/$integration.dll" "$generator_assembly")"
            build_result="OK"
        else
            echo "$integration was not built"
            build_result="FAILED"
        fi

        printf '%-26s %-7s %-10s %s\n' "$integration" "$build_result" "$api_result" "(built with $library)" >> "$summary"
    done

    echo
    echo "=== Patches"
    cat "$report_dir/patches.txt"
    echo
    echo "=== Summary (net10.0)"
    cat "$summary"
    echo "BUILD DONE"
}

case "$phase" in
    prepare)
        prepare
        ;;
    build)
        build
        ;;
    *)
        echo "Unknown phase: $phase"
        exit 2
        ;;
esac
