#!/usr/bin/env bash
# Runs inside the Fedora 45 container started by test-girtool-fedora-only.sh, in the work folder of
# test-gircore-libs-fedora-only.sh (GirCore step A), which must have run first.
#
# GirCore, step B: can the code generator GirTool be built with Fedora's packages only, and does it
# still generate exactly the same code?
#
#   fetch (network allowed) : the sources of OneOf, Serilog and Serilog.Sinks.Console, at the commits
#                             recorded in the packages that GirTool uses. Fedora does not ship them.
#   build (NO network)      : rebuilds OneOf, Serilog and Serilog.Sinks.Console for net10.0, packs them,
#                             builds GirTool with them and with Fedora's packages only (with two patches:
#                             System.CommandLine 2.0 instead of a preview, and no StrongInject), generates
#                             the code again, and compares every generated file with step A.
#
# Usage: girtool-fedora-only.sh fetch|build
set -euo pipefail

phase="${1:?Usage: girtool-fedora-only.sh fetch|build}"

work_dir=/work

# shellcheck source=../lib/feasibility-common.sh
source "$work_dir/feasibility-common.sh"

pristine_sources_dir="$work_dir/src"
girtool_feed_dir="$work_dir/girtool-feed"
own_fedora_feed_dir="$work_dir/fedora-feed"
cached_fedora_feed_dir=/cache/fedora-feed
shape_tool="$work_dir/shape/AssemblyShape.dll"
fedora_list="$work_dir/report/fedora-packages.txt"
step_a_hashes="$work_dir/report/generated-files.sha256"
patches_dir="$work_dir/girtool-patches"

test_dir="$work_dir/girtool-fedora-only"
sources_dir="$test_dir/src"
upstream_dir="$test_dir/upstream"
fedora_flat_feed_dir="$test_dir/fedora-flat-feed"
rebuilt_feed_dir="$test_dir/rebuilt-feed"
packages_dir="$test_dir/packages"
packer_dir="$test_dir/packer"
girtool_dir="$test_dir/girtool"
report_dir="$test_dir/report"
patches_file="$report_dir/patches.txt"

# The GIR files of gir.core's scripts/GenerateLibs.fsx, in the same order (as in step A).
gir_files=(
    Adw-1.gir cairo-1.0.gir freetype2-2.0.gir Gdk-4.0.gir GdkPixbuf-2.0.gir GdkWayland-4.0.gir
    GdkWin32-4.0.gir Gio-2.0.gir GLib-2.0.gir GObject-2.0.gir Graphene-1.0.gir Gsk-4.0.gir Gst-1.0.gir
    GstApp-1.0.gir GstAudio-1.0.gir GstBase-1.0.gir GstPbutils-1.0.gir GstVideo-1.0.gir Gtk-4.0.gir
    GtkSource-5.gir HarfBuzz-0.0.gir JavaScriptCore-6.0.gir Pango-1.0.gir PangoCairo-1.0.gir Rsvg-2.0.gir
    Secret-1.gir Soup-3.0.gir WebKit-6.0.gir WebKitWebProcessExtension-6.0.gir
)

# The libraries that GirTool uses and Fedora does not ship, in build order:
#   name | source folder | project | extra MSBuild properties | published assembly (in the published package) | package id | version | dependency id | dependency version
# The published packages come from the local feed of step A, only to compare the public API.
# Serilog.Sinks.Console sets FEATURE_SPAN only for net6.0 and net8.0: built for net10.0, it uses its
# other (internal) code path to write timestamps.
libraries=(
    "oneof|oneof|OneOf/OneOf.csproj|-p:GeneratePackageOnBuild=false|lib/netstandard2.0/OneOf.dll|OneOf|3.0.271||"
    "serilog|serilog|src/Serilog/Serilog.csproj|-p:PublicSign=true|lib/net10.0/Serilog.dll|Serilog|4.3.1||"
    "serilog.sinks.console|serilog-sinks-console|src/Serilog.Sinks.Console/Serilog.Sinks.Console.csproj|-p:PublicSign=true|lib/net8.0/Serilog.Sinks.Console.dll|Serilog.Sinks.Console|6.1.1|Serilog|4.0.0"
)

fedora_feed_dir() {
    if compgen -G "$cached_fedora_feed_dir/*" > /dev/null; then
        echo "$cached_fedora_feed_dir"
    else
        echo "$own_fedora_feed_dir"
    fi
}

check_step_a() {
    local required

    for required in "$pristine_sources_dir/gircore" "$girtool_feed_dir" "$fedora_list" "$shape_tool" "$step_a_hashes"; do
        if [ ! -e "$required" ]; then
            echo "ERROR: $required is missing. Run test-gircore-libs-fedora-only.sh first, in the same folder."
            exit 1
        fi
    done
}

fetch() {
    check_step_a

    echo "=== Sources of the libraries that GirTool uses and Fedora does not ship (commits recorded in their packages)"
    fetch_commit "$pristine_sources_dir/oneof" https://github.com/mcintyre321/OneOf.git 6e02dbe75d0f20f198c640d4c04190a85c5ac9e6
    fetch_commit "$pristine_sources_dir/serilog" https://github.com/serilog/serilog 5625030e8f8fceca2e3180575aba174751ef7add
    fetch_commit "$pristine_sources_dir/serilog-sinks-console" https://github.com/serilog/serilog-sinks-console b3cb1f042f5636161b831fa8816d70d865a5eec4
    echo "FETCH OK"
}

copy_source() {
    local folder="$1"

    cp -a "$pristine_sources_dir/$folder" "$sources_dir/$folder"
    git -C "$sources_dir/$folder" clean -fdxq
}

patch_libraries() {
    remove_lines "$sources_dir/oneof/OneOf/OneOf.csproj" '<PackageReference Include="Microsoft.SourceLink.GitHub"' \
        "the .NET SDK includes Source Link since .NET 8" "$patches_file"
    remove_lines "$sources_dir/serilog/src/Serilog/Serilog.csproj" '<PackageReference Include="PolySharp"' \
        "it only adds missing language attributes to old target frameworks; net10.0 has them" "$patches_file"
    remove_lines "$sources_dir/serilog-sinks-console/src/Serilog.Sinks.Console/Serilog.Sinks.Console.csproj" '<PackageReference Include="Nullable"' \
        "it only adds the nullable attributes to old target frameworks; net10.0 has them" "$patches_file"
}

rebuild_libraries() {
    local summary="$1"
    local line
    local name
    local folder
    local project
    local extra_properties
    local published
    local package_id
    local package_version
    local dependency_id
    local dependency_version
    local log
    local variant_packages
    local build_result
    local api_result
    local counts
    local rebuilt_assembly
    local dependency_arguments

    for line in "${libraries[@]}"; do
        IFS='|' read -r name folder project extra_properties published package_id package_version dependency_id dependency_version <<< "$line"
        # Warnings do not stop these builds: Fedora's compilers are newer than the ones of the published packages.
        # Serilog and its console sink have a full strong-name key: public signing, as for SharpZipLib in step 1.
        msbuild_arguments Release net10.0 "-p:TreatWarningsAsErrors=false $extra_properties"
        log="$report_dir/$name.log"
        variant_packages="$packages_dir/$name"
        build_result="FAILED"
        api_result="-"

        echo "=== $name (net10.0)"
        mkdir -p "$variant_packages" "$upstream_dir/$name"
        unzip -q -o "$girtool_feed_dir/${package_id,,}.$package_version.nupkg" -d "$upstream_dir/$name"

        if dotnet restore "$sources_dir/$folder/$project" "${arguments[@]}" --packages "$variant_packages" \
            --source "$fedora_flat_feed_dir" --source "$rebuilt_feed_dir" > "$log" 2>&1 \
            && NUGET_PACKAGES="$variant_packages" dotnet build "$sources_dir/$folder/$project" "${arguments[@]}" --no-restore >> "$log" 2>&1; then
            build_result="OK"
            rebuilt_assembly="$(NUGET_PACKAGES="$variant_packages" dotnet msbuild "$sources_dir/$folder/$project" "${arguments[@]}" -getProperty:TargetPath)" || rebuilt_assembly=""
            api_result="$(compare_public_api "$shape_tool" "$report_dir" "$name" "$upstream_dir/$name/$published" "$rebuilt_assembly")"

            dependency_arguments=()

            if [ -n "$dependency_id" ]; then
                dependency_arguments=("$dependency_id" "$dependency_version")
            fi

            if pack_assembly "$packer_dir" "$rebuilt_feed_dir" "$package_id" "$package_version" "$rebuilt_assembly" net10.0 "$log" "${dependency_arguments[@]}"; then
                echo "${package_id,,}.$package_version" >> "$report_dir/rebuilt-packages.txt"
                echo "packed $package_id $package_version into the local feed"
            else
                echo "PACK FAILED, see girtool-fedora-only/report/$name.log"
            fi
        else
            echo "build failed. Missing packages and errors (girtool-fedora-only/report/$name.log):"
            grep -oE 'error [A-Z]+[0-9]+: .*' "$log" | sort -u | head -n 20 || true
        fi

        counts="$(classify_used_packages "$variant_packages" "$report_dir/$name.packages.txt" "$report_dir/rebuilt-packages.txt" "$fedora_list" "$report_dir/sdk-packages.txt")"
        print_used_packages "$name" "$log"
        printf '%-26s %-7s %-10s %s\n' "$name" "$build_result" "$api_result" "${counts// //}" >> "$summary"
    done
}

print_used_packages() {
    local name="$1"
    local log="$2"

    echo "packages used:"

    if [ -s "$report_dir/$name.packages.txt" ]; then
        sed 's/^/  /' "$report_dir/$name.packages.txt"
    else
        echo "  (none)"
    fi

    if grep -qE 'warning NU1603: ' "$log"; then
        echo "NuGet picked a newer version than the one asked:"
        grep -oE 'warning NU1603: .*' "$log" | sed -E 's/ \[[^]]*\]$//' | sort -u | sed 's/^/  /'
    fi
}

build_girtool() {
    local summary="$1"
    local girtool_sources="$sources_dir/gircore"
    local log="$report_dir/girtool.log"
    local variant_packages="$packages_dir/girtool"
    local project="$girtool_sources/src/Generation/GirTool/GirTool.csproj"
    local roslyn_version
    local patch_file
    local counts
    local build_result="FAILED"

    echo "=== Patches of GirTool"
    copy_source gircore

    for patch_file in "$patches_dir"/*.patch; do
        git -C "$girtool_sources" apply "$patch_file"
        echo "- $(basename "$patch_file"): applied" | tee -a "$patches_file"
    done

    # GirTool uses Roslyn as a library, to write C# string literals: the Roslyn of the .NET 11 SDK that builds it.
    roslyn_version="$(compiler_version_of_sdk 11)" || roslyn_version=""

    if [ -z "$roslyn_version" ] || ! grep -qxF "microsoft.codeanalysis.csharp.$roslyn_version" "$fedora_list"; then
        echo "ERROR: Fedora has no Microsoft.CodeAnalysis.CSharp package for the C# compiler of its .NET 11 SDK (${roslyn_version:-not found})"
        exit 1
    fi

    set_package_reference_version "$girtool_sources/src/Generation/Generator/Generator.csproj" Microsoft.CodeAnalysis.CSharp "$roslyn_version" \
        "the version of the C# compiler in Fedora's .NET 11 SDK; the published packages were generated with 5.0.0" "$patches_file"
    git -C "$girtool_sources" diff > "$report_dir/girtool.diff"

    echo "=== GirTool (net11.0)"
    mkdir -p "$variant_packages"

    if dotnet restore "$project" --packages "$variant_packages" --source "$fedora_flat_feed_dir" --source "$rebuilt_feed_dir" > "$log" 2>&1 \
        && NUGET_PACKAGES="$variant_packages" dotnet build "$project" -c Release --no-restore -o "$girtool_dir" >> "$log" 2>&1; then
        build_result="OK"
        echo "GirTool built"
    else
        echo "build failed. Missing packages and errors (girtool-fedora-only/report/girtool.log):"
        grep -oE 'error [A-Z]+[0-9]+: .*' "$log" | sort -u | head -n 20 || true
    fi

    counts="$(classify_used_packages "$variant_packages" "$report_dir/girtool.packages.txt" "$report_dir/rebuilt-packages.txt" "$fedora_list" "$report_dir/sdk-packages.txt")"
    print_used_packages girtool "$log"
    printf '%-26s %-7s %-10s %s\n' "GirTool" "$build_result" "-" "${counts// //}" >> "$summary"

    [ "$build_result" = "OK" ]
}

generate_and_compare() {
    local summary="$1"
    local girtool_sources="$sources_dir/gircore"
    local generated_hashes="$report_dir/generated-files.sha256"
    local result

    echo "=== Code generation with the rebuilt GirTool (${#gir_files[@]} GIR files, like step A)"

    if ! (
        cd "$girtool_sources/ext/gir-files"
        dotnet "$girtool_dir/GirTool.dll" generate "${gir_files[@]}" --output ../../src/Libs \
            --search-path-linux linux --search-path-macos macos --search-path-windows windows
    ) > "$report_dir/generate.log" 2>&1; then
        echo "ERROR: the code generation failed, last lines of girtool-fedora-only/report/generate.log:"
        tail -n 20 "$report_dir/generate.log"
        printf '%-26s %s\n' "generated code" "GENERATION FAILED" >> "$summary"
        return
    fi

    (
        cd "$girtool_sources/src/Libs"
        find . -name '*.Generated.cs' -print0 | sort -z | xargs -0 sha256sum
    ) > "$generated_hashes"

    echo "generated files: $(wc -l < "$generated_hashes") (step A: $(wc -l < "$step_a_hashes"))"

    # git and not diff: Fedora's container image has no diffutils.
    if git diff --no-index --no-color "$step_a_hashes" "$generated_hashes" > "$report_dir/generated-files.diff"; then
        result="identical to step A ($(wc -l < "$generated_hashes") files)"
    else
        result="DIFFERENT from step A"
        echo "files with a different hash ('-' step A, '+' rebuilt GirTool), first lines of girtool-fedora-only/report/generated-files.diff:"
        grep -E '^[-+][0-9a-f]' "$report_dir/generated-files.diff" | head -n 20 || true
    fi

    echo "generated code: $result"
    printf '%-26s %s\n' "generated code" "$result" >> "$summary"
}

build() {
    require_no_network
    check_step_a

    if [ ! -d "$pristine_sources_dir/serilog" ] || [ ! -d "$patches_dir" ]; then
        echo "ERROR: the fetch phase did not run, or the patches are missing"
        exit 1
    fi

    rm -rf "$test_dir"
    mkdir -p "$sources_dir" "$upstream_dir" "$rebuilt_feed_dir" "$packages_dir" "$report_dir"
    : > "$patches_file"
    : > "$report_dir/rebuilt-packages.txt"

    echo "=== Package sources (and nothing else)"
    create_flat_feed "$(fedora_feed_dir)" "$fedora_flat_feed_dir"
    echo "Fedora's source-built packages: $(find "$fedora_flat_feed_dir" -name '*.nupkg' | wc -l)"
    list_sdk_packages "$report_dir/sdk-packages.txt"
    create_packer_project "$packer_dir"

    echo "=== Patches of the libraries"
    copy_source oneof
    copy_source serilog
    copy_source serilog-sinks-console
    patch_libraries

    local summary="$report_dir/summary.txt"
    printf '%-26s %-7s %-10s %s\n' "build" "result" "public API" "packages: Fedora/SDK/rebuilt/other" > "$summary"

    rebuild_libraries "$summary"

    if build_girtool "$summary"; then
        generate_and_compare "$summary"
    fi

    echo
    echo "=== Patches"
    cat "$patches_file"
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
