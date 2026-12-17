#!/usr/bin/env bash
# Step 12: compares the RPM of release 5 with a second build of release 5, with the RPM of
# release 3, and System.CommandLine.dll with the package on nuget.org. Writes the report to stdout
# (results/pinta-release-5-compare.txt).
#
# Each RPM folder is the content of an RPM, extracted (for example with rpm2cpio | cpio -idm).
# Needs the .NET SDK (for scripts/AssemblyShape and scripts/AssemblyIdentity) and Python 3.
#
# Usage: ./compare-pinta-release-5.sh <release 5 RPM folder> <second release 5 RPM folder>
#            <release 3 RPM folder> <folder of the nuget.org System.CommandLine 3.0.0 package>
set -uo pipefail

release5="$(realpath "$1")"
second="$(realpath "$2")"
release3="$(realpath "$3")"
nuget="$(realpath "$4")"
scripts_dir="$(dirname "$(realpath "$0")")"
pinta=usr/share/pinta
tools_dir="$(mktemp -d)"

dotnet build "$scripts_dir/AssemblyShape/AssemblyShape.csproj" -c Release -o "$tools_dir/shape" -v q > /dev/null
dotnet build "$scripts_dir/AssemblyIdentity/AssemblyIdentity.csproj" -c Release -o "$tools_dir/identity" -v q > /dev/null
shape() { dotnet "$tools_dir/shape/AssemblyShape.dll" "$1"; }
identity() { dotnet "$tools_dir/identity/AssemblyIdentity.dll" "$1" | grep -v '^reference '; }

(cd "$release5" && find . -type f | sort) > "$tools_dir/list-release5"
(cd "$second" && find . -type f | sort) > "$tools_dir/list-second"
(cd "$release3" && find . -type f | sort) > "$tools_dir/list-release3"

echo "=== 1. Two builds of release 5, in the same build folder (/buildroot/top), in two containers."
echo "The second one ran without Microsoft.NET.ILLink.Tasks in the SDK's library-packs folder, like on ppc64le and s390x."
diff -q "$tools_dir/list-release5" "$tools_dir/list-second" > /dev/null && echo "same list of files: $(wc -l < "$tools_dir/list-release5")"
different=0
while read -r file; do
    cmp -s "$release5/$file" "$second/$file" || { echo "different: $file"; different=$((different + 1)); }
done < "$tools_dir/list-release5"
echo "files with different bytes: $different"

echo
echo "=== 2. Release 5 compared with release 3 (built with the two source-built-artifacts packages)"
diff -q "$tools_dir/list-release3" "$tools_dir/list-release5" > /dev/null && echo "same list of files: $(wc -l < "$tools_dir/list-release5")"
echo "--- DLLs: number of types, number of methods, IL bytes, public API (scripts/AssemblyShape)"
for dll in "$release5/$pinta"/*.dll; do
    name="$(basename "$dll")"
    new="$(shape "$dll")"
    old="$(shape "$release3/$pinta/$name")"
    if [ "$new" = "$old" ]; then
        echo "same       $name  $new"
    else
        echo "different  $name"
        echo "    release 3: $old"
        echo "    release 5: $new"
    fi
done
for name in System.CommandLine.dll Tmds.DBus.Protocol.dll; do
    echo "--- $name, release 3 (scripts/AssemblyIdentity, without the references)"
    identity "$release3/$pinta/$name"
    echo "--- $name, release 5"
    identity "$release5/$pinta/$name"
done
echo "--- Pinta.dll's reference to System.CommandLine, release 3 then release 5"
dotnet "$tools_dir/identity/AssemblyIdentity.dll" "$release3/$pinta/Pinta.dll" | grep "reference System.CommandLine"
dotnet "$tools_dir/identity/AssemblyIdentity.dll" "$release5/$pinta/Pinta.dll" | grep "reference System.CommandLine"
echo "--- Pinta.runtimeconfig.json"
diff "$release3/$pinta/Pinta.runtimeconfig.json" "$release5/$pinta/Pinta.runtimeconfig.json" && echo "identical"
echo "--- Pinta.deps.json without the sha512 lines (< release 3, > release 5)"
diff <(grep -v sha512 "$release3/$pinta/Pinta.deps.json") <(grep -v sha512 "$release5/$pinta/Pinta.deps.json")
echo "--- Microsoft.CodeAnalysis files in the release 5 RPM"
grep -ci codeanalysis "$tools_dir/list-release5"

echo
echo "=== 3. System.CommandLine 3.0.0 from nuget.org (https://api.nuget.org/v3-flatcontainer/system.commandline/3.0.0/system.commandline.3.0.0.nupkg)"
for tfm in net10.0 netstandard2.0; do
    echo "--- lib/$tfm"
    identity "$nuget/lib/$tfm/System.CommandLine.dll"
    shape "$nuget/lib/$tfm/System.CommandLine.dll"
done
echo "--- release 5"
shape "$release5/$pinta/System.CommandLine.dll"
echo "--- strong-name signature (scripts/strong_name_signature.py)"
(cd "$(dirname "$nuget")" && python3 "$scripts_dir/strong_name_signature.py" "$(basename "$nuget")/lib/net10.0/System.CommandLine.dll")
(cd "$(dirname "$release3")" && python3 "$scripts_dir/strong_name_signature.py" "$(basename "$release3")/$pinta/System.CommandLine.dll")
(cd "$(dirname "$release5")" && python3 "$scripts_dir/strong_name_signature.py" "$(basename "$release5")/$pinta/System.CommandLine.dll")

rm -rf "$tools_dir"
