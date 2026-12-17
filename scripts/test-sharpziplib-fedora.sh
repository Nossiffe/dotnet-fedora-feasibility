#!/usr/bin/bash
# Step 12: can Pinta use Fedora's sharpziplib package (a Mono build) instead of its own copy?
#
# In Pinta, only Mono.Addins.Setup uses SharpZipLib, for add-in packages (.mpack zip files). Runs in
# a Fedora 45 container that has the .NET SDKs, without network:
#   1. packs Fedora's sharpziplib DLL as the SharpZipLib 1.3.3 NuGet package;
#   2. rebuilds Mono.Addins.Setup against it, with the options of build-dependencies.sh;
#   3. runs AddinPackageTest twice: with the release 3 DLLs (set a), then with this Mono.Addins.Setup
#      and Fedora's DLL (set b).
#
# Inputs, mounted in the container:
#   /work/top/BUILD/...: the build folder of release 3 (rpmbuild -bc), for its feeds and mono-addins
#   /work/rpm-top3: the files of the release 3 RPM
#   /szl/fedora-rpm: the files of sharpziplib-1.3.3-11.fc45.x86_64.rpm
#   /szl/harness: scripts/AddinPackageTest
#
# Usage (in the container): bash test-sharpziplib-fedora.sh
set -euo pipefail

build_tree=/work/top/BUILD/pinta-3.1.2_20261212.3db2e26-build/pinta-3.1.2^20261212.3db2e26-build
pinta_dir=/work/rpm-top3/usr/share/pinta
fedora_dll=/szl/fedora-rpm/usr/lib/mono/gac/ICSharpCode.SharpZipLib/1.3.3.0__1b03e6acf1164f73/ICSharpCode.SharpZipLib.dll
work=/tmp/szl

rm -rf "$work"
mkdir -p "$work/feed-szl" "$work/feed-rebuilt" "$work/packer" "$work/fedora-dll"
export NUGET_PACKAGES="$work/nuget-packages"
export DOTNET_CLI_TELEMETRY_OPTOUT=1

echo "=== 1. SharpZipLib 1.3.3 package from Fedora's DLL"
cp "$fedora_dll" "$work/fedora-dll/"
cat > "$work/packer/Packer.csproj" <<'PROJECT'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
</Project>
PROJECT
cat > "$work/packer/SharpZipLib.nuspec" <<'NUSPEC'
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
    <id>SharpZipLib</id>
    <version>1.3.3</version>
    <authors>Fedora sharpziplib package</authors>
    <description>Fedora's sharpziplib DLL (Mono build).</description>
  </metadata>
  <files>
    <file src="ICSharpCode.SharpZipLib.dll" target="lib/net10.0" />
  </files>
</package>
NUSPEC
dotnet pack "$work/packer/Packer.csproj" -p:NuspecFile="$work/packer/SharpZipLib.nuspec" \
    -p:NuspecBasePath="$work/fedora-dll" -o "$work/feed-szl" --source "$work/feed-szl" -v q

echo "=== 2. Mono.Addins.Setup built against it"
cp "$build_tree"/feeds/rebuilt/*.nupkg "$work/feed-rebuilt/"
rm "$work/feed-rebuilt/SharpZipLib.1.3.3.nupkg"
cp -a "$build_tree/mono-addins" "$work/mono-addins"
rm -rf "$work/mono-addins/bin" "$work"/mono-addins/*/obj
dotnet build "$work/mono-addins/Mono.Addins.Setup/Mono.Addins.Setup.csproj" \
    -p:Configuration=Release -p:TargetFramework=net10.0 -p:TargetFrameworks=net10.0 \
    -p:ContinuousIntegrationBuild=true -p:PublicSign=true \
    --source "$build_tree/feeds/fedora" --source "$work/feed-rebuilt" --source "$work/feed-szl" 2>&1 \
    | grep -E "warning|error|Build succeeded|Warn|Error" | sort -u | head -30
rebuilt_setup="$work/mono-addins/bin/net10.0/Mono.Addins.Setup.dll"
ls -la "$rebuilt_setup"

echo "=== 3. Test program"
cp -a /szl/harness "$work/harness"
dotnet build "$work/harness/AddinPackageTest.csproj" -c Release -p:PintaDir="$pinta_dir" -p:NuGetAudit=false -p:UseAppHost=false --source "$work/feed-szl" -o "$work/harness-bin" -v q 2>&1 \
    | grep -E "error|Error" | head -10

# Set A: the release 3 DLLs.
mkdir -p "$work/set-a"
cp -a "$work/harness-bin/." "$work/set-a/"
cp "$pinta_dir/Mono.Addins.dll" "$pinta_dir/Mono.Addins.Setup.dll" "$pinta_dir/ICSharpCode.SharpZipLib.dll" "$work/set-a/"
# Mono.Addins loads its Cecil reflector at run time, like in Pinta.
cp "$pinta_dir/Mono.Addins.CecilReflector.dll" "$pinta_dir/Mono.Cecil.dll" "$work/set-a/"

# Set B: Mono.Addins.Setup rebuilt against Fedora's DLL, and Fedora's DLL.
mkdir -p "$work/set-b"
cp -a "$work/harness-bin/." "$work/set-b/"
cp "$pinta_dir/Mono.Addins.dll" "$rebuilt_setup" "$fedora_dll" "$work/set-b/"
cp "$pinta_dir/Mono.Addins.CecilReflector.dll" "$pinta_dir/Mono.Cecil.dll" "$work/set-b/"

for set in a b; do
    if [ "$set" = a ]; then
        echo "--- set a: Pinta's own copy (the DLLs of the release 3 RPM)"
    else
        echo "--- set b: Fedora's sharpziplib DLL, with Mono.Addins.Setup rebuilt against it"
    fi

    rm -rf "$work/run-$set"
    mkdir -p "$work/run-$set"
    set +e
    dotnet "$work/set-$set/AddinPackageTest.dll" "$work/run-$set" > "$work/run-$set.log" 2>&1
    status=$?
    set -e
    grep -vE "^\s*$" "$work/run-$set.log" | tail -60
    echo "exit=$status"
    python3 -m zipfile -t "$work"/run-$set/packages/*.mpack && echo "zip test ok ($set)"
    python3 -m zipfile -l "$work"/run-$set/packages/*.mpack
done
