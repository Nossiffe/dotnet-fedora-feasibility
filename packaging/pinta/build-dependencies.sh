#!/usr/bin/bash
# Makes the NuGet packages that Pinta and its build need: most are built from their sources, and
# Microsoft.CodeAnalysis is packed from the C# compiler DLLs of the .NET SDKs, for the build only.
# Called from %build in pinta.spec, in the top build folder (see %prep for the folder layout).
#
# There is no network. The package sources are the folder of the packages that this script makes
# (the rebuilt feed), and the .NET SDK's own library-packs folder (Microsoft.NET.ILLink.Tasks).
# No package comes from Fedora's dotnet-sdk-*-source-built-artifacts packages (see pinta.spec).
# The steps and options are the ones of the feasibility tests:
# https://github.com/Nossiffe/dotnet-fedora-feasibility
#
# Usage: build-dependencies.sh <rebuilt feed folder>
set -euo pipefail

mkdir -p "$1"
rebuilt_feed="$(realpath "$1")"
top_dir="$PWD"
packer_dir="$top_dir/packer"
girtool_dir="$top_dir/girtool"
gircore_dir="$top_dir/gir.core"
commandline_dir="$top_dir/command-line-api"

package_sources=(--source "$rebuilt_feed")

# Fixed file times in the .nupkg files, so that the sha512 values of the packages in
# Pinta.deps.json are the same in every build. rpmbuild sets SOURCE_DATE_EPOCH from %changelog.
# DeterministicTimestamp: https://learn.microsoft.com/en-us/nuget/create-packages/deterministic-packages
# That page says that SOURCE_DATE_EPOCH alone does the same, but with the .NET 11.0.100 SDK it does
# not: Omair Majid calls it a documentation bug, on the dotnet-sig list:
# https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/LBB2SBB5LH4HO6OAIN4OF42HQM7WAXST/
# The .NET 10 SDK ignores DeterministicTimestamp. All the packs below use the .NET 11 SDK: there is
# no global.json in the top build folder. In the same mail, Omair Majid warns that with the same
# time for every file, MSBuild's PreserveNewest cannot tell which file is newer: none of the
# projects built here uses PreserveNewest.
pack_properties=("-p:DeterministicTimestamp=${SOURCE_DATE_EPOCH:?is not set: rpmbuild sets it from %changelog}")

# Public signing (PublicSign=true, for several libraries below): full strong-name signing needs
# RSA+SHA1, which Fedora disables (Omair Majid on the dotnet-sig list:
# https://lists.fedoraproject.org/archives/list/dotnet-sig@lists.fedoraproject.org/message/LAVQ4DAGOUN4TFFM5ECGRM4EL6S4TEEG/).
# With Fedora's .NET, SharpZipLib's full signing fails with "invalid digest". More:
# https://github.com/dotnet/roslyn/issues/59880 and https://github.com/dotnet/runtime/issues/65874

# Microsoft.NET.ILLink.Tasks, the package for trimming and AOT, is in the .NET SDK's library-packs
# folder on x86_64 and aarch64, but not on ppc64le and s390x: there, the build failed with NU1101
# (Copr build 11543114, https://download.copr.fedorainfracloud.org/results/nossiffe/pinta-from-source/fedora-45-ppc64le/11543114-pinta/builder-live.log.gz).
# System.CommandLine, Tmds.DBus.Protocol and Serilog ask for it (IsAotCompatible, IsTrimmable and
# the trim analyzers). They are built without it on every architecture, so that the noarch RPM is
# the same on all of them. Their DLLs then have no IsTrimmable and IsAotCompatible metadata: only
# trimmed or AOT-compiled applications use it, and Pinta is neither.
no_illink_properties="-p:IsAotCompatible=false -p:IsTrimmable=false -p:EnableTrimAnalyzer=false -p:EnableAotAnalyzer=false -p:EnableSingleFileAnalyzer=false"

# The GIR files of gir.core's scripts/GenerateLibs.fsx, in the same order.
gir_files=(
    Adw-1.gir cairo-1.0.gir freetype2-2.0.gir Gdk-4.0.gir GdkPixbuf-2.0.gir GdkWayland-4.0.gir
    GdkWin32-4.0.gir Gio-2.0.gir GLib-2.0.gir GObject-2.0.gir Graphene-1.0.gir Gsk-4.0.gir Gst-1.0.gir
    GstApp-1.0.gir GstAudio-1.0.gir GstBase-1.0.gir GstPbutils-1.0.gir GstVideo-1.0.gir Gtk-4.0.gir
    GtkSource-5.gir HarfBuzz-0.0.gir JavaScriptCore-6.0.gir Pango-1.0.gir PangoCairo-1.0.gir Rsvg-2.0.gir
    Secret-1.gir Soup-3.0.gir WebKit-6.0.gir WebKitWebProcessExtension-6.0.gir
)

# The 14 GirCore libraries that Pinta uses, each one after the libraries it references.
gircore_libraries=(
    GLib-2.0 GObject-2.0 Gio-2.0 cairo-1.0 freetype2-2.0 HarfBuzz-0.0 Pango-1.0 PangoCairo-1.0
    GdkPixbuf-2.0 Graphene-1.0 Gdk-4.0 Gsk-4.0 Gtk-4.0 Adw-1
)

# The 23 packages that Pinta needs from the rebuilt feed.
expected_packages=(
    system.commandline.3.0.0 mono.cecil.0.10.1 sharpziplib.1.3.3 paragonclipper.6.4.2
    mono.addins.1.4.2-alpha.4 mono.addins.cecilreflector.1.4.2-alpha.4 mono.addins.setup.1.4.2-alpha.4
    tmds.dbus.protocol.0.95.2 tmds.dbus.generator.0.95.3
)

for library in "${gircore_libraries[@]}"; do
    expected_packages+=("gircore.${library,,}.0.9.0-preview.2")
done

# Sets the global 'arguments' array. -p:Configuration and not -c: 'dotnet msbuild' does not accept -c.
msbuild_arguments() {
    local configuration="$1"
    local extra_properties="$2"
    local extra

    arguments=("-p:Configuration=$configuration" -p:TargetFramework=net10.0 -p:TargetFrameworks=net10.0 -p:ContinuousIntegrationBuild=true)

    if [ -n "$extra_properties" ]; then
        read -ra extra <<< "$extra_properties"
        arguments+=("${extra[@]}")
    fi
}

# The folder of the newest .NET SDK of a major version, for example /usr/lib64/dotnet/sdk/10.0.115.
sdk_folder_of_major() {
    local sdk_major="$1"
    local sdk_line
    local sdk_version
    local sdk_root

    sdk_line="$(dotnet --list-sdks | grep "^$sdk_major\." | tail -n 1)"

    if [ -z "$sdk_line" ]; then
        echo "ERROR: no .NET $sdk_major SDK" >&2
        return 1
    fi

    sdk_version="${sdk_line%% *}"
    sdk_root="${sdk_line#*\[}"
    sdk_root="${sdk_root%]}"
    echo "$sdk_root/$sdk_version"
}

# The version of the C# compiler of a .NET SDK, for example 5.0.0-2.26529.108 for the .NET 10 SDK.
# The Microsoft.CodeAnalysis packages that pack_sdk_compiler makes have this version.
compiler_version_of_sdk() {
    local sdk_folder

    sdk_folder="$(sdk_folder_of_major "$1")"
    dotnet "$sdk_folder/Roslyn/bincore/csc.dll" -version | cut -d ' ' -f 1
}

# Sets the version of a package, in a project file (PackageReference) or in Directory.Packages.props
# (PackageVersion). Fails when the package is not there: a change must never silently do nothing.
set_package_version() {
    local file="$1"
    local package="$2"
    local version="$3"
    local pattern="(<Package(Reference|Version) Include=\"${package//./\\.}\" Version=\")[^\"]+"

    if ! grep -qE "$pattern" "$file"; then
        echo "ERROR: $package not found in $file" >&2
        return 1
    fi

    sed -i -E "s#$pattern#\\1$version#" "$file"
    echo "$file: $package set to $version"
}

# A project that only runs 'dotnet pack' with a .nuspec file.
create_packer_project() {
    mkdir -p "$packer_dir"
    cat > "$packer_dir/Packer.csproj" <<'PROJECT'
<Project Sdk="Microsoft.NET.Sdk">
  <!-- Only used to run 'dotnet pack' with a .nuspec file: it packs a built assembly, nothing of its own. -->
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
</Project>
PROJECT
}

# Packs a .nuspec file into the rebuilt feed. The paths in its <files> are relative to base_path.
pack_nuspec() {
    local nuspec="$1"
    local base_path="$2"

    dotnet pack "$packer_dir/Packer.csproj" -p:NuspecFile="$nuspec" -p:NuspecBasePath="$base_path" \
        "${pack_properties[@]}" -o "$rebuilt_feed" --source "$rebuilt_feed"
}

# Packs a built assembly with a .nuspec file, for the projects that cannot be packed as they are.
# Optional extra arguments: pairs of dependency id and version.
pack_assembly() {
    local package_id="$1"
    local package_version="$2"
    local assembly="$3"
    shift 3
    local nuspec="$packer_dir/$package_id.nuspec"
    local dependencies=""

    while [ "$#" -ge 2 ]; do
        dependencies+="        <dependency id=\"$1\" version=\"$2\" />"$'\n'
        shift 2
    done

    cat > "$nuspec" <<NUSPEC
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
    <id>$package_id</id>
    <version>$package_version</version>
    <authors>Built from source for the Fedora pinta package</authors>
    <description>$package_id $package_version built from source with Fedora's packages only.</description>
    <dependencies>
      <group targetFramework="net10.0">
$dependencies      </group>
    </dependencies>
  </metadata>
  <files>
    <file src="$(basename "$assembly")" target="lib/net10.0" />
  </files>
</package>
NUSPEC

    pack_nuspec "$nuspec" "$(dirname "$assembly")"
}

# Builds a project for net10.0, then packs its assembly with a .nuspec file.
build_and_pack_assembly() {
    local project="$1"
    local configuration="$2"
    local extra_properties="$3"
    local package_id="$4"
    local package_version="$5"
    shift 5
    local assembly

    echo "=== $package_id $package_version"
    msbuild_arguments "$configuration" "$extra_properties"
    dotnet build "$top_dir/$project" "${arguments[@]}" "${package_sources[@]}"
    assembly="$(dotnet msbuild "$top_dir/$project" "${arguments[@]}" -getProperty:TargetPath)"
    pack_assembly "$package_id" "$package_version" "$assembly" "$@"
}

# Packs a project for net10.0 with 'dotnet pack'.
pack_project() {
    local project="$1"
    local extra_properties="$2"

    echo "=== $(basename "$project" .csproj)"
    msbuild_arguments Release "$extra_properties"
    dotnet pack "$top_dir/$project" "${arguments[@]}" "${pack_properties[@]}" "${package_sources[@]}" -o "$rebuilt_feed"
}

# Writes the .nuspec file of a Microsoft.CodeAnalysis package made from a compiler DLL.
write_compiler_nuspec() {
    local package_id="$1"
    local version="$2"
    local assembly="$3"
    local tfm="$4"
    local dependency="$5"

    cat > "$packer_dir/$package_id.$version.nuspec" <<NUSPEC
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
    <id>$package_id</id>
    <version>$version</version>
    <authors>Packed from the Fedora .NET SDK for the Fedora pinta package</authors>
    <description>$package_id $version, the C# compiler of the Fedora .NET SDK.</description>
    <dependencies>
      <group targetFramework="$tfm">
        $dependency
      </group>
    </dependencies>
  </metadata>
  <files>
    <file src="$assembly" target="lib/$tfm" />
  </files>
</package>
NUSPEC
}

# Microsoft.CodeAnalysis.Common and Microsoft.CodeAnalysis.CSharp, packed from the C# compiler DLLs
# of a .NET SDK (sdk/<version>/Roslyn/bincore), with the version of this compiler. The source
# generators and GirTool build against them (see below). They are only used during the build.
pack_sdk_compiler() {
    local sdk_major="$1"
    local tfm="$2"
    local bincore
    local compiler_version
    local package_id

    bincore="$(sdk_folder_of_major "$sdk_major")/Roslyn/bincore"
    compiler_version="$(compiler_version_of_sdk "$sdk_major")"

    echo "=== Microsoft.CodeAnalysis $compiler_version from $bincore ($tfm)"
    write_compiler_nuspec Microsoft.CodeAnalysis.Common "$compiler_version" Microsoft.CodeAnalysis.dll "$tfm" ""
    write_compiler_nuspec Microsoft.CodeAnalysis.CSharp "$compiler_version" Microsoft.CodeAnalysis.CSharp.dll "$tfm" \
        "<dependency id=\"Microsoft.CodeAnalysis.Common\" version=\"[$compiler_version]\" />"

    for package_id in Microsoft.CodeAnalysis.Common Microsoft.CodeAnalysis.CSharp; do
        pack_nuspec "$packer_dir/$package_id.$compiler_version.nuspec" "$bincore"
    done
}

# System.CommandLine 3.0.0, from tag v3.0.0 of command-line-api, without Arcade (see
# system-commandline-without-arcade.patch).
# - The public key of System.CommandLine 3.0.0 on nuget.org (token 31bf3856ad364e35): Arcade's
#   35MSSharedLib1024.snk (Source13 in pinta.spec), copied into command-line-api in %prep. Public
#   signing, like the DLL of this version in Fedora's dotnet-sdk-11.0-source-built-artifacts.
# - Like the package on nuget.org, the .targets file in build/ and buildTransitive/: it adds
#   System.CommandLine.ExecutableName to the runtimeconfig.json file of the application.
# The key file path is relative to the project folder: msbuild_arguments splits on spaces.
build_system_commandline() {
    local project="$commandline_dir/src/System.CommandLine/System.CommandLine.csproj"
    local targets="$commandline_dir/src/System.CommandLine/build/System.CommandLine.targets"
    local nuspec="$packer_dir/System.CommandLine.nuspec"
    local assembly

    echo "=== System.CommandLine 3.0.0"
    msbuild_arguments Release "-p:GeneratePackageOnBuild=false -p:Version=3.0.0 -p:SignAssembly=true -p:PublicSign=true -p:AssemblyOriginatorKeyFile=../../35MSSharedLib1024.snk $no_illink_properties"
    dotnet build "$project" "${arguments[@]}" "${package_sources[@]}"
    assembly="$(dotnet msbuild "$project" "${arguments[@]}" -getProperty:TargetPath)"

    cat > "$nuspec" <<NUSPEC
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
    <id>System.CommandLine</id>
    <version>3.0.0</version>
    <authors>Built from source for the Fedora pinta package</authors>
    <description>System.CommandLine 3.0.0 built from source with Fedora's packages only.</description>
    <dependencies>
      <group targetFramework="net10.0" />
    </dependencies>
  </metadata>
  <files>
    <file src="$(basename "$assembly")" target="lib/net10.0" />
    <file src="$targets" target="build" />
    <file src="$targets" target="buildTransitive" />
  </files>
</package>
NUSPEC

    pack_nuspec "$nuspec" "$(dirname "$assembly")"
}

build_pinta_dependencies() {
    local roslyn_version_10="$1"

    build_system_commandline
    build_and_pack_assembly cecil/Mono.Cecil.csproj netstandard_Release "" Mono.Cecil 0.10.1
    build_and_pack_assembly SharpZipLib/src/ICSharpCode.SharpZipLib/ICSharpCode.SharpZipLib.csproj Release \
        "-p:PublicSign=true -p:GeneratePackageOnBuild=false" SharpZipLib 1.3.3
    pack_project clipper/Clipper.csproj "-p:PackageId=ParagonClipper -p:Version=6.4.2"
    pack_project mono-addins/Mono.Addins/Mono.Addins.csproj -p:PublicSign=true
    pack_project mono-addins/Mono.Addins.CecilReflector/Mono.Addins.CecilReflector.csproj -p:PublicSign=true
    pack_project mono-addins/Mono.Addins.Setup/Mono.Addins.Setup.csproj -p:PublicSign=true
    pack_project tmds-dbus-protocol/src/Tmds.DBus.Protocol/Tmds.DBus.Protocol.csproj "-p:Version=0.95.2 $no_illink_properties"

    # The D-Bus generator runs in the C# compiler that builds Pinta: the one of the .NET 10 SDK.
    set_package_version "$top_dir/tmds-dbus-generator/Directory.Packages.props" Microsoft.CodeAnalysis.CSharp "$roslyn_version_10"
    pack_project tmds-dbus-generator/src/Tmds.DBus.Generator/Tmds.DBus.Generator.csproj -p:Version=0.95.3
}

# GirTool generates most of GirCore's code. It needs OneOf, Serilog, Serilog.Sinks.Console and
# System.CommandLine 3.0.0, and targets net11.0: it is built with the .NET 11 SDK. Warnings do not
# stop these builds (TreatWarningsAsErrors=false), as in the feasibility tests.
build_girtool() {
    local roslyn_version_11="$1"

    build_and_pack_assembly OneOf/OneOf/OneOf.csproj Release \
        "-p:TreatWarningsAsErrors=false -p:GeneratePackageOnBuild=false" OneOf 3.0.271
    build_and_pack_assembly serilog/src/Serilog/Serilog.csproj Release \
        "-p:TreatWarningsAsErrors=false -p:PublicSign=true $no_illink_properties" Serilog 4.3.1
    build_and_pack_assembly serilog-sinks-console/src/Serilog.Sinks.Console/Serilog.Sinks.Console.csproj Release \
        "-p:TreatWarningsAsErrors=false -p:PublicSign=true" Serilog.Sinks.Console 6.1.1 Serilog 4.0.0

    echo "=== GirTool"
    # GirTool uses Roslyn as a library: the one of the .NET 11 SDK that builds it.
    set_package_version "$gircore_dir/src/Generation/Generator/Generator.csproj" Microsoft.CodeAnalysis.CSharp "$roslyn_version_11"
    dotnet build "$gircore_dir/src/Generation/GirTool/GirTool.csproj" -c Release -o "$girtool_dir" "${package_sources[@]}"
}

build_gircore_libraries() {
    local roslyn_version_10="$1"
    local library

    echo "=== GirCore code generation (${#gir_files[@]} GIR files)"
    (
        cd "$gircore_dir/ext/gir-files"
        dotnet "$girtool_dir/GirTool.dll" generate "${gir_files[@]}" --output ../../src/Libs \
            --search-path-linux linux --search-path-macos macos --search-path-windows windows
    )

    # GirCore's source generators run in the C# compiler that builds Pinta: the one of the .NET 10 SDK.
    set_package_version "$gircore_dir/properties/GirCore.Integrations.props" Microsoft.CodeAnalysis.CSharp "$roslyn_version_10"

    for library in "${gircore_libraries[@]}"; do
        # The version suffix of the published packages (VersionPrefix 0.9.0 is in gir.core's sources).
        pack_project "gir.core/src/Libs/$library/$library.csproj" -p:VersionSuffix=preview.2
    done
}

check_rebuilt_feed() {
    local built_packages
    local expected
    local missing=0

    built_packages="$(find "$rebuilt_feed" -name '*.nupkg' -printf '%f\n' | tr '[:upper:]' '[:lower:]' | sed 's/\.nupkg$//')"

    for expected in "${expected_packages[@]}"; do
        if ! grep -qxF "$expected" <<< "$built_packages"; then
            echo "ERROR: $expected is missing in the rebuilt feed" >&2
            missing=$((missing + 1))
        fi
    done

    echo "=== Rebuilt feed: $(grep -c . <<< "$built_packages") packages, missing: $missing"
    [ "$missing" -eq 0 ]
}

main() {
    local roslyn_version_10
    local roslyn_version_11

    roslyn_version_10="$(compiler_version_of_sdk 10)"
    roslyn_version_11="$(compiler_version_of_sdk 11)"
    echo "C# compiler of the .NET 10 SDK: $roslyn_version_10, of the .NET 11 SDK: $roslyn_version_11"

    create_packer_project
    # The compiler packages for the .NET 10 SDK (source generators) and the .NET 11 SDK (GirTool).
    pack_sdk_compiler 10 net10.0
    pack_sdk_compiler 11 net11.0
    build_pinta_dependencies "$roslyn_version_10"
    build_girtool "$roslyn_version_11"
    build_gircore_libraries "$roslyn_version_10"
    check_rebuilt_feed
}

main
