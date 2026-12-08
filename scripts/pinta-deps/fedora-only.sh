#!/usr/bin/env bash
# Runs inside the Fedora 45 container started by test-pinta-deps-fedora-only.sh.
# It needs the work folder prepared by test-pinta-deps-fedora.sh (sources, published packages,
# Fedora's source-built packages, comparison tool).
#
# Question answered: can Pinta's dependencies be rebuilt for net10.0 with Fedora's packages only?
# nuget.org is never used: the only package sources are Fedora's source-built packages,
# the packages shipped inside Fedora's .NET SDK, and the packages rebuilt by this script.
#
#   fetch (network allowed) : fetches SharpZipLib 1.3.3 (source + published package to compare with),
#                             which Mono.Addins.Setup needs and Fedora does not ship; Pinta's two D-Bus files;
#                             and builds the comparison tool.
#   build (NO network)      : copies the sources, applies small documented patches, rebuilds each
#                             dependency, packs the ones other dependencies need, compares public APIs.
#                             Then checks the rebuilt D-Bus generator on Pinta's D-Bus files, against the published one.
#
# Usage: fedora-only.sh fetch|build
set -euo pipefail

phase="${1:?Usage: fedora-only.sh fetch|build}"

work_dir=/work
pristine_sources_dir="$work_dir/src"
upstream_dir="$work_dir/upstream"
fedora_feed_dir="$work_dir/fedora-feed"
fedora_packages_list="$work_dir/report/fedora-packages.txt"
shape_tool="$work_dir/shape/AssemblyShape.dll"
pinta_dbus_dir="$work_dir/pinta-dbus-xml"

test_dir="$work_dir/fedora-only"
sources_dir="$test_dir/src"
fedora_flat_feed_dir="$test_dir/fedora-flat-feed"
rebuilt_feed_dir="$test_dir/rebuilt-feed"
packages_dir="$test_dir/packages"
packer_dir="$test_dir/packer"
report_dir="$test_dir/report"
generator_check_dir="$test_dir/generator-check"

export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
export HOME=/tmp/home DOTNET_CLI_HOME=/tmp/home
mkdir -p "$HOME"

sharpziplib_repository="https://github.com/icsharpcode/SharpZipLib"
sharpziplib_commit="1b1ab013ce1df02d8f27cf582197759c614d9126"

# The Pinta commit used by test-pinta-fedora.sh, and the D-Bus files that Pinta gives to the generator (Pinta/Pinta.csproj).
pinta_commit="4152e12c0e30be98db5ee2b21e188abde29ad650"
pinta_dbus_files=(org.freedesktop.portal.Request.xml org.freedesktop.portal.Screenshot.xml)

published_generator_dir="$upstream_dir/tmds.dbus.generator.0.95.3"

# Path of each assembly rebuilt successfully, by rebuild name.
declare -A rebuilt_assemblies=()

# One line per rebuild, in build order:
#   name | source folder | project | configuration | target framework | extra MSBuild properties | published assembly | package to create
# The published assembly path is relative to $upstream_dir.
# "package to create" (id version) is packed into the local feed, for the rebuilds that come after it.
rebuilds=(
    "mono.cecil|cecil|Mono.Cecil.csproj|netstandard_Release|net10.0||mono.cecil.0.10.1/lib/netstandard1.3/Mono.Cecil.dll|Mono.Cecil 0.10.1"
    "sharpziplib|sharpziplib|src/ICSharpCode.SharpZipLib/ICSharpCode.SharpZipLib.csproj|Release|net10.0|-p:PublicSign=true -p:GeneratePackageOnBuild=false|sharpziplib.1.3.3/lib/netstandard2.1/ICSharpCode.SharpZipLib.dll|SharpZipLib 1.3.3"
    "paragonclipper|clipper|Clipper.csproj|Release|net10.0||paragonclipper.6.4.2/lib/netstandard2.0/Clipper.dll|"
    "mono.addins|mono-addins|Mono.Addins/Mono.Addins.csproj|Release|net10.0|-p:PublicSign=true|mono.addins.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.dll|"
    "mono.addins.cecilreflector|mono-addins|Mono.Addins.CecilReflector/Mono.Addins.CecilReflector.csproj|Release|net10.0|-p:PublicSign=true|mono.addins.cecilreflector.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.CecilReflector.dll|"
    "mono.addins.setup|mono-addins|Mono.Addins.Setup/Mono.Addins.Setup.csproj|Release|net10.0|-p:PublicSign=true|mono.addins.setup.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.Setup.dll|"
    "tmds.dbus.protocol|tmds-dbus-protocol|src/Tmds.DBus.Protocol/Tmds.DBus.Protocol.csproj|Release|net10.0||tmds.dbus.protocol.0.95.2/lib/net9.0/Tmds.DBus.Protocol.dll|"
    "tmds.dbus.generator/netstandard2.0|tmds-dbus-generator|src/Tmds.DBus.Generator/Tmds.DBus.Generator.csproj|Release|netstandard2.0||tmds.dbus.generator.0.95.3/analyzers/dotnet/cs/Tmds.DBus.Generator.dll|"
    "tmds.dbus.generator/net10.0|tmds-dbus-generator|src/Tmds.DBus.Generator/Tmds.DBus.Generator.csproj|Release|net10.0||tmds.dbus.generator.0.95.3/analyzers/dotnet/cs/Tmds.DBus.Generator.dll|"
)

fetch_commit() {
    local folder="$1"
    local repository="$2"
    local commit="$3"

    rm -rf "${pristine_sources_dir:?}/$folder"
    git init -q "$pristine_sources_dir/$folder"
    git -C "$pristine_sources_dir/$folder" remote add origin "$repository"
    git -C "$pristine_sources_dir/$folder" fetch -q --depth 1 origin "$commit"
    git -C "$pristine_sources_dir/$folder" checkout -q FETCH_HEAD
    echo "source $folder: $repository @ $(git -C "$pristine_sources_dir/$folder" rev-parse HEAD)"
}

# Fails when the work folder was not prepared by test-pinta-deps-fedora.sh.
check_prepared_work_folder() {
    local required

    for required in "$pristine_sources_dir/mono-addins" "$pristine_sources_dir/cecil" "$pristine_sources_dir/clipper" \
        "$pristine_sources_dir/tmds-dbus-protocol" "$pristine_sources_dir/tmds-dbus-generator" \
        "$fedora_packages_list" "$shape_tool"; do
        if [ ! -e "$required" ]; then
            echo "ERROR: $required is missing. Run test-pinta-deps-fedora.sh first, in the same folder."
            exit 1
        fi
    done

    if [ ! -s "$fedora_packages_list" ]; then
        echo "ERROR: $fedora_packages_list is empty. Run test-pinta-deps-fedora.sh again: it did not get Fedora's packages."
        exit 1
    fi
}

fetch() {
    check_prepared_work_folder

    echo "=== SharpZipLib 1.3.3 (needed by Mono.Addins.Setup, not shipped by Fedora)"
    fetch_commit sharpziplib "$sharpziplib_repository" "$sharpziplib_commit"

    rm -rf "$upstream_dir/sharpziplib.1.3.3" "$upstream_dir/sharpziplib.1.3.3.nupkg"
    curl -fsSL -o "$upstream_dir/sharpziplib.1.3.3.nupkg" "https://api.nuget.org/v3-flatcontainer/sharpziplib/1.3.3/sharpziplib.1.3.3.nupkg"
    unzip -q "$upstream_dir/sharpziplib.1.3.3.nupkg" -d "$upstream_dir/sharpziplib.1.3.3"
    echo "published sharpziplib 1.3.3 (only to compare the public API)"

    echo "=== Pinta's D-Bus files (Pinta @ $pinta_commit)"
    rm -rf "$pinta_dbus_dir"
    mkdir -p "$pinta_dbus_dir"

    local dbus_file

    for dbus_file in "${pinta_dbus_files[@]}"; do
        curl -fsSL -o "$pinta_dbus_dir/$dbus_file" "https://raw.githubusercontent.com/PintaProject/Pinta/$pinta_commit/Pinta/dbus-xml/$dbus_file"
        echo "fetched $dbus_file"
    done

    echo "=== Comparison tool (now compares full signatures)"
    rm -rf "$work_dir/shape"
    dotnet build "$work_dir/AssemblyShape/AssemblyShape.csproj" -c Release -o "$work_dir/shape" -p:UseAppHost=false > /dev/null
    echo "built $shape_tool"
    echo "FETCH OK"
}

# Removes the lines that contain a text, and fails when no line contains it:
# a patch must never silently do nothing.
remove_lines() {
    local file="$1"
    local text="$2"
    local reason="$3"

    if ! grep -qF -- "$text" "$file"; then
        echo "ERROR: patch not applied, '$text' not found in $file"
        exit 1
    fi

    grep -vF -- "$text" "$file" > "$file.patched"
    mv "$file.patched" "$file"
    echo "- ${file#"$sources_dir"/}: removed $text ($reason)" | tee -a "$report_dir/patches.txt"
}

# Sets the version of a package in a Directory.Packages.props file (central package management).
set_package_version() {
    local file="$1"
    local package="$2"
    local version="$3"
    local reason="$4"
    local declaration="<PackageVersion Include=\"$package\" Version=\""

    if ! grep -qF -- "$declaration" "$file"; then
        echo "ERROR: patch not applied, '$declaration' not found in $file"
        exit 1
    fi

    sed -i -E "s#(<PackageVersion Include=\"${package//./\\.}\" Version=\")[^\"]+#\\1$version#" "$file"
    echo "- ${file#"$sources_dir"/}: $package set to $version ($reason)" | tee -a "$report_dir/patches.txt"
}

# The version of the C# compiler shipped in Fedora's SDK, for example 5.0.0-2.26529.108.
compiler_version() {
    local sdk_line
    local sdk_version
    local sdk_folder

    sdk_line="$(dotnet --list-sdks | tail -n 1)"
    sdk_version="${sdk_line%% *}"
    sdk_folder="${sdk_line#*\[}"
    sdk_folder="${sdk_folder%]}"
    dotnet "$sdk_folder/$sdk_version/Roslyn/bincore/csc.dll" -version | cut -d ' ' -f 1
}

copy_sources() {
    local folder

    cp -a "$pristine_sources_dir" "$sources_dir"

    # Remove the build outputs of test-pinta-deps-fedora.sh, which used packages from nuget.org.
    for folder in "$sources_dir"/*; do
        if [ -d "$folder/.git" ]; then
            git -C "$folder" clean -fdxq
        else
            find "$folder" -type d \( -name bin -o -name obj \) -prune -exec rm -rf {} +
        fi
    done
}

patch_sources() {
    local roslyn_version="$1"
    local folder

    echo "=== Patches (a Fedora packager would carry the same ones)"
    : > "$report_dir/patches.txt"
    echo "- mono-addins/global.json: removed by test-pinta-deps-fedora.sh (it pins the .NET 5 SDK)" | tee -a "$report_dir/patches.txt"
    echo "- clipper/Clipper.csproj: written by test-pinta-deps-fedora.sh (the archive only has an old .NET Framework project, clipper_library.csproj; the test builds clipper.cs with a minimal SDK project)" | tee -a "$report_dir/patches.txt"

    remove_lines "$sources_dir/mono-addins/Mono.Addins/Mono.Addins.csproj" '<PackageReference Include="Microsoft.SourceLink.GitHub"' \
        "the .NET SDK includes Source Link since .NET 8"
    remove_lines "$sources_dir/mono-addins/Mono.Addins/Mono.Addins.csproj" '<PackageReference Include="System.Reflection.Emit"' \
        "part of .NET 10, the package is not needed for net10.0"
    remove_lines "$sources_dir/mono-addins/Mono.Addins/Mono.Addins.csproj" '<PackageReference Include="System.Collections.Immutable"' \
        "part of .NET 10, the package is not needed for net10.0"
    remove_lines "$sources_dir/mono-addins/Mono.Addins.Setup/Mono.Addins.Setup.csproj" '<PackageReference Include="System.Net.Http"' \
        "part of .NET 10, the package is not needed for net10.0"
    remove_lines "$sources_dir/mono-addins/Mono.Addins.Setup/Mono.Addins.Setup.csproj" '<PackageReference Include="System.Collections.NonGeneric"' \
        "part of .NET 10, the package is not needed for net10.0"
    remove_lines "$sources_dir/mono-addins/Mono.Addins.Setup/Mono.Addins.Setup.csproj" '<PackageReference Include="System.Collections.Specialized"' \
        "part of .NET 10, the package is not needed for net10.0"
    remove_lines "$sources_dir/sharpziplib/src/ICSharpCode.SharpZipLib/ICSharpCode.SharpZipLib.csproj" '<PackageReference Include="Microsoft.SourceLink.GitHub"' \
        "the .NET SDK includes Source Link since .NET 8"
    remove_lines "$sources_dir/tmds-dbus-generator/src/Tmds.DBus.Generator/Tmds.DBus.Generator.csproj" '<PackageReference Include="Microsoft.CodeAnalysis.Analyzers"' \
        "it only checks the generator's own code while it builds, it adds nothing to the output"

    if [ -n "$roslyn_version" ]; then
        set_package_version "$sources_dir/tmds-dbus-generator/Directory.Packages.props" Microsoft.CodeAnalysis.CSharp "$roslyn_version" \
            "the version of the C# compiler in Fedora's SDK, which runs the generator; the published package used 4.12.0"
    fi

    # The full diff, for the report. ParagonClipper has no patch: its project file is written by test-pinta-deps-fedora.sh.
    for folder in mono-addins sharpziplib tmds-dbus-generator; do
        git -C "$sources_dir/$folder" diff >> "$report_dir/patches.diff"
    done
}

# A flat folder of Fedora's packages, with lower-case file names like NuGet's own folders.
# Hard links: no extra disk space.
create_fedora_flat_feed() {
    local package_file
    local flat_name

    mkdir -p "$fedora_flat_feed_dir"

    while read -r package_file; do
        flat_name="$(basename "$package_file" | tr '[:upper:]' '[:lower:]')"
        ln -f "$package_file" "$fedora_flat_feed_dir/$flat_name" 2> /dev/null || cp -f "$package_file" "$fedora_flat_feed_dir/$flat_name"
    done < <(find "$fedora_feed_dir" -name '*.nupkg')

    echo "Fedora's source-built packages: $(find "$fedora_flat_feed_dir" -name '*.nupkg' | wc -l)"
}

# Fedora's SDK also ships a few packages in its own folder, used as a package source by every restore.
list_sdk_packages() {
    local dotnet_root

    dotnet_root="$(dirname "$(readlink -f "$(command -v dotnet)")")"

    find "$dotnet_root/library-packs" -name '*.nupkg' -printf '%f\n' 2> /dev/null \
        | tr '[:upper:]' '[:lower:]' | sed 's/\.nupkg$//' | sort -u > "$report_dir/sdk-packages.txt" || true

    echo "packages inside Fedora's SDK ($dotnet_root/library-packs): $(tr '\n' ' ' < "$report_dir/sdk-packages.txt")"
}

create_packer_project() {
    mkdir -p "$packer_dir"
    cat > "$packer_dir/Packer.csproj" <<'PROJECT'
<Project Sdk="Microsoft.NET.Sdk">
  <!-- Only used to run 'dotnet pack' with a .nuspec file: it packs the rebuilt assembly, nothing of its own. -->
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
</Project>
PROJECT
}

# Packs a rebuilt assembly as a NuGet package, with the id and version that the next rebuilds reference.
pack_rebuilt_assembly() {
    local package_id="$1"
    local package_version="$2"
    local assembly="$3"
    local target_framework="$4"
    local log="$5"
    local nuspec="$packer_dir/$package_id.nuspec"

    cat > "$nuspec" <<NUSPEC
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
    <id>$package_id</id>
    <version>$package_version</version>
    <authors>rebuilt from source for this test</authors>
    <description>$package_id $package_version rebuilt from source with Fedora's packages only.</description>
    <dependencies>
      <group targetFramework="$target_framework" />
    </dependencies>
  </metadata>
  <files>
    <file src="$(basename "$assembly")" target="lib/$target_framework" />
  </files>
</package>
NUSPEC

    dotnet pack "$packer_dir/Packer.csproj" -p:NuspecFile="$nuspec" -p:NuspecBasePath="$(dirname "$assembly")" \
        -o "$rebuilt_feed_dir" --source "$rebuilt_feed_dir" >> "$log" 2>&1
}

# Turns "-p:A=1 -p:B=2" into an array; the target framework is always passed the same way.
msbuild_arguments() {
    local configuration="$1"
    local target_framework="$2"
    local extra_properties="$3"
    local extra

    # -p:Configuration and not -c: 'dotnet restore' and 'dotnet msbuild' do not accept -c.
    arguments=("-p:Configuration=$configuration" "-p:TargetFramework=$target_framework" "-p:TargetFrameworks=$target_framework" -p:ContinuousIntegrationBuild=true)

    if [ -n "$extra_properties" ]; then
        read -ra extra <<< "$extra_properties"
        arguments+=("${extra[@]}")
    fi
}

# Prints "same", "different" or "error". The details go to stderr, and the API lists to the report.
compare_public_api() {
    local file_name="$1"
    local published_assembly="$2"
    local rebuilt_assembly="$3"
    local published_api="$report_dir/$file_name.published-api.txt"
    local rebuilt_api="$report_dir/$file_name.rebuilt-api.txt"
    local api_diff="$report_dir/$file_name.api.diff"
    local published_shape
    local rebuilt_shape

    published_shape="$(dotnet "$shape_tool" "$published_assembly" "$published_api" 2>&1)" || published_shape="ERROR $published_shape"
    rebuilt_shape="$(dotnet "$shape_tool" "$rebuilt_assembly" "$rebuilt_api" 2>&1)" || rebuilt_shape="ERROR $rebuilt_shape"
    echo "published: $published_shape" >&2
    echo "rebuilt  : $rebuilt_shape ($rebuilt_assembly)" >&2

    if [[ "$published_shape" == ERROR* || "$rebuilt_shape" == ERROR* ]]; then
        echo "error"
    elif [ "${published_shape##*public_surface=}" = "${rebuilt_shape##*public_surface=}" ]; then
        echo "same"
    else
        # git and not diff: Fedora's container image has no diffutils.
        git diff --no-index --no-color "$published_api" "$rebuilt_api" > "$api_diff" || true
        echo "API differences ('-' published, '+' rebuilt), first lines of fedora-only/report/$file_name.api.diff:" >&2
        head -n 20 "$api_diff" >&2
        echo "different"
    fi
}

# Writes where each package used by a rebuild comes from, and prints the counts "fedora sdk rebuilt other".
classify_used_packages() {
    local variant_packages="$1"
    local origins_file="$2"
    local package
    local fedora_count=0
    local sdk_count=0
    local rebuilt_count=0
    local other_count=0

    : > "$origins_file"

    while read -r package; do
        if grep -qxF "$package" "$report_dir/rebuilt-packages.txt"; then
            rebuilt_count=$((rebuilt_count + 1))
            echo "rebuilt here      $package" >> "$origins_file"
        elif grep -qxF "$package" "$fedora_packages_list"; then
            fedora_count=$((fedora_count + 1))
            echo "Fedora artifacts  $package" >> "$origins_file"
        elif grep -qxF "$package" "$report_dir/sdk-packages.txt"; then
            sdk_count=$((sdk_count + 1))
            echo "Fedora SDK        $package" >> "$origins_file"
        else
            other_count=$((other_count + 1))
            echo "UNKNOWN ORIGIN    $package" >> "$origins_file"
        fi
    done < <(find "$variant_packages" -name '*.nupkg' -printf '%f\n' | sed 's/\.nupkg$//' | sort)

    echo "$fedora_count $sdk_count $rebuilt_count $other_count"
}

# Writes a small project that compiles Pinta's two D-Bus files with a given generator, like Pinta.csproj does,
# and code that calls the generated proxies like Pinta does (Pinta/Actions/File/NewScreenshotAction.cs).
write_generator_check_project() {
    local check_dir="$1"

    mkdir -p "$check_dir/dbus-xml"
    cp "$pinta_dbus_dir"/*.xml "$check_dir/dbus-xml/"

    cat > "$check_dir/GeneratorCheck.csproj" <<'PROJECT'
<Project Sdk="Microsoft.NET.Sdk">
  <!-- Compiles Pinta's D-Bus files with the generator given in GeneratorAssembly, like Pinta.csproj does. -->
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <EmitCompilerGeneratedFiles>true</EmitCompilerGeneratedFiles>
    <CompilerGeneratedFilesOutputPath>$(MSBuildProjectDirectory)/generated</CompilerGeneratedFilesOutputPath>
  </PropertyGroup>

  <Import Project="$(GeneratorProps)" />

  <ItemGroup>
    <Compile Remove="generated/**" />
    <Reference Include="Tmds.DBus.Protocol" HintPath="$(ProtocolAssembly)" />
    <Analyzer Include="$(GeneratorAssembly)" />
    <AdditionalFiles Include="dbus-xml/org.freedesktop.portal.Request.xml" Namespace="Requests.DBus" DBusGeneratorMode="Proxy" />
    <AdditionalFiles Include="dbus-xml/org.freedesktop.portal.Screenshot.xml" Namespace="ScreenshotPortal.DBus" DBusGeneratorMode="Proxy" />
  </ItemGroup>
</Project>
PROJECT

    cat > "$check_dir/ProxyUse.cs" <<'CODE'
using System.Collections.Generic;
using System.Threading.Tasks;
using Requests.DBus;
using ScreenshotPortal.DBus;
using Tmds.DBus.Protocol;

namespace GeneratorCheck;

// Calls the generated proxies the way Pinta does (Pinta/Actions/File/NewScreenshotAction.cs).
// This code is only compiled, never run: it compiles only if the generator generated the proxies.
public static class ProxyUse
{
    public static async Task<ObjectPath> RequestScreenshotAsync(DBusConnection connection, ObjectPath expectedPath)
    {
        var portal = new Screenshot(connection, "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop");
        var request = new Request(connection, "org.freedesktop.portal.Desktop", expectedPath);

        using var watcher = await request.WatchResponseAsync(
            (Notification<(uint Response, Dictionary<string, VariantValue> Results)> notification) =>
            {
            },
            ObserverFlags.EmitAll);

        var options = new Dictionary<string, VariantValue>();
        var actualPath = await portal.ScreenshotAsync("", options);

        return actualPath;
    }
}
CODE
}

# Compiles the check project with one generator. Prints "OK <generated files>" or "FAILED <generated files>";
# the details go to stderr.
run_generator_check() {
    local check_name="$1"
    local generator_assembly="$2"
    local generator_props="$3"
    local protocol_assembly="$4"
    local check_dir="$generator_check_dir/$check_name"
    local log="$report_dir/generator-check.$check_name.log"
    local result="FAILED"
    local generated_count

    write_generator_check_project "$check_dir"

    if dotnet build "$check_dir/GeneratorCheck.csproj" -p:GeneratorAssembly="$generator_assembly" -p:GeneratorProps="$generator_props" \
        -p:ProtocolAssembly="$protocol_assembly" --source "$rebuilt_feed_dir" > "$log" 2>&1; then
        result="OK"
    else
        echo "build failed (fedora-only/report/generator-check.$check_name.log):" >&2
        grep -oE 'error [A-Z]+[0-9]+: .*' "$log" | sort -u | head -n 10 >&2 || true
    fi

    # The compiler reports a generator it cannot load or run with these warnings, and goes on without it.
    grep -oE 'warning CS(8032|8033|8034|8784|8785|9057): .*' "$log" | sort -u >&2 || true

    generated_count=0

    if [ -d "$check_dir/generated" ]; then
        generated_count="$(find "$check_dir/generated" -name '*.cs' | wc -l)"
    fi

    echo "$check_name: $result, $generated_count generated files" >&2
    echo "$result $generated_count"
}

check_generator() {
    local protocol_assembly="${rebuilt_assemblies[tmds.dbus.protocol]:-}"
    local rebuilt_generator="${rebuilt_assemblies[tmds.dbus.generator/net10.0]:-}"
    local published_result
    local rebuilt_result
    local generated_code="-"

    echo "=== Generator check: Pinta's D-Bus files and proxy calls, compiled like Pinta does"
    echo "generator check (Pinta's D-Bus files, Tmds.DBus.Protocol rebuilt here):" >> "$summary"

    if [ -z "$protocol_assembly" ] || [ -z "$rebuilt_generator" ]; then
        echo "skipped: Tmds.DBus.Protocol or the net10.0 generator did not build"
        echo "  skipped (Tmds.DBus.Protocol or the net10.0 generator did not build)" >> "$summary"
        return
    fi

    published_result="$(run_generator_check published "$published_generator_dir/analyzers/dotnet/cs/Tmds.DBus.Generator.dll" \
        "$published_generator_dir/build/Tmds.DBus.Generator.props" "$protocol_assembly")"
    rebuilt_result="$(run_generator_check rebuilt-net10.0 "$rebuilt_generator" \
        "$sources_dir/tmds-dbus-generator/src/Tmds.DBus.Generator/Tmds.DBus.Generator.props" "$protocol_assembly")"

    if [[ "$published_result" == OK* && "$rebuilt_result" == OK* ]]; then
        # git and not diff: Fedora's container image has no diffutils. Exit code 0: identical, 1: different.
        if git diff --no-index --no-color "$generator_check_dir/published/generated" "$generator_check_dir/rebuilt-net10.0/generated" \
            > "$report_dir/generator-check.generated.diff"; then
            generated_code="identical"
        else
            generated_code="different"
            echo "generated code differences, first lines of fedora-only/report/generator-check.generated.diff:"
            head -n 20 "$report_dir/generator-check.generated.diff"
        fi
    fi

    echo "generated code, rebuilt generator compared with the published one: $generated_code"
    printf '  %-34s %-7s %s\n' "published generator (control)" "${published_result%% *}" "${published_result#* } generated files" >> "$summary"
    printf '  %-34s %-7s %s\n' "rebuilt generator, net10.0" "${rebuilt_result%% *}" "${rebuilt_result#* } generated files, generated code: $generated_code" >> "$summary"
}

build() {
    if timeout 5 bash -c 'echo > /dev/tcp/api.nuget.org/443' 2> /dev/null; then
        echo "ERROR: network is reachable, the test is not valid"
        exit 1
    fi

    echo "network check: api.nuget.org is unreachable, as expected"
    check_prepared_work_folder

    if [ ! -d "$pristine_sources_dir/sharpziplib" ]; then
        echo "ERROR: SharpZipLib is missing, the 'fetch' phase did not run"
        exit 1
    fi

    rm -rf "$test_dir"
    mkdir -p "$test_dir" "$rebuilt_feed_dir" "$packages_dir" "$report_dir"
    : > "$report_dir/rebuilt-packages.txt"

    local roslyn_version
    roslyn_version="$(compiler_version)" || roslyn_version=""
    echo "C# compiler in Fedora's SDK: ${roslyn_version:-NOT FOUND}"

    if [ -z "$roslyn_version" ] || ! grep -qxF "microsoft.codeanalysis.csharp.$roslyn_version" "$fedora_packages_list"; then
        echo "WARNING: Fedora has no Microsoft.CodeAnalysis.CSharp $roslyn_version package, the generator is not patched"
        roslyn_version=""
    fi

    copy_sources
    patch_sources "$roslyn_version"

    echo "=== Package sources (and nothing else)"
    create_fedora_flat_feed
    list_sdk_packages
    create_packer_project

    summary="$report_dir/summary.txt"
    printf '%-36s %-7s %-10s %-34s %s\n' "rebuild" "build" "public API" "packages: Fedora/SDK/rebuilt/other" "NuGet picked a newer version" > "$summary"

    local line name folder project configuration target_framework extra_properties published package_to_create
    local file_name log variant_packages build_result api_result counts substitutions rebuilt_assembly package_id package_version

    for line in "${rebuilds[@]}"; do
        IFS='|' read -r name folder project configuration target_framework extra_properties published package_to_create <<< "$line"
        msbuild_arguments "$configuration" "$target_framework" "$extra_properties"
        file_name="${name//\//_}"
        log="$report_dir/$file_name.log"
        variant_packages="$packages_dir/$file_name"
        build_result="FAILED"
        api_result="-"

        echo "=== $name ($target_framework)"
        mkdir -p "$variant_packages"

        # A fresh packages folder for each rebuild: it shows exactly what this rebuild used.
        if dotnet restore "$sources_dir/$folder/$project" "${arguments[@]}" --packages "$variant_packages" \
            --source "$fedora_flat_feed_dir" --source "$rebuilt_feed_dir" > "$log" 2>&1 \
            && NUGET_PACKAGES="$variant_packages" dotnet build "$sources_dir/$folder/$project" "${arguments[@]}" --no-restore >> "$log" 2>&1; then
            build_result="OK"
            rebuilt_assembly="$(NUGET_PACKAGES="$variant_packages" dotnet msbuild "$sources_dir/$folder/$project" "${arguments[@]}" -getProperty:TargetPath)" || rebuilt_assembly=""
            # Old project files (Mono.Cecil) build their output path with backslashes.
            rebuilt_assembly="${rebuilt_assembly//\\//}"
            rebuilt_assemblies["$name"]="$rebuilt_assembly"
            api_result="$(compare_public_api "$file_name" "$upstream_dir/$published" "$rebuilt_assembly")"

            if [ -n "$package_to_create" ]; then
                read -r package_id package_version <<< "$package_to_create"

                if pack_rebuilt_assembly "$package_id" "$package_version" "$rebuilt_assembly" "$target_framework" "$log"; then
                    echo "$package_id.$package_version" | tr '[:upper:]' '[:lower:]' >> "$report_dir/rebuilt-packages.txt"
                    echo "packed $package_id $package_version into the local feed"
                else
                    echo "PACK FAILED, see fedora-only/report/$file_name.log"
                fi
            fi
        else
            echo "build failed. Missing packages and errors (fedora-only/report/$file_name.log):"
            grep -oE 'error NU[0-9]+: .*' "$log" | sort -u | head -n 20 || true
            grep -oE 'error CS[0-9]+: .*' "$log" | sort -u | head -n 10 || true
        fi

        counts="$(classify_used_packages "$variant_packages" "$report_dir/$file_name.packages.txt")"
        grep -oE 'warning NU1603: .*' "$log" | sed -E 's/ \[[^]]*\]$//' | sort -u > "$report_dir/$file_name.newer-versions.txt" || true
        substitutions="$(wc -l < "$report_dir/$file_name.newer-versions.txt")"

        echo "packages used:"

        if [ -s "$report_dir/$file_name.packages.txt" ]; then
            sed 's/^/  /' "$report_dir/$file_name.packages.txt"
        else
            echo "  (none)"
        fi

        if [ "$substitutions" -gt 0 ]; then
            echo "NuGet picked a newer version than the one asked:"
            sed 's/^/  /' "$report_dir/$file_name.newer-versions.txt"
        fi

        printf '%-36s %-7s %-10s %-34s %s\n' "$name" "$build_result" "$api_result" "${counts// //}" "$substitutions" >> "$summary"
    done

    check_generator

    echo
    echo "=== Patches"
    cat "$report_dir/patches.txt"
    echo
    echo "=== Summary (net10.0 unless stated)"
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
