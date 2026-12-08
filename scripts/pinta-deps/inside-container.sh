#!/usr/bin/env bash
# Runs inside the Fedora 45 container started by test-pinta-deps-fedora.sh.
#
#   prepare (network allowed) : fetches the sources, the published packages to compare with,
#                               and the build dependencies of each rebuild.
#   rebuild (NO network)      : rebuilds each dependency from source, from the local feed only,
#                               then compares it with the published assembly.
#
# Usage: inside-container.sh prepare|rebuild
set -euo pipefail

phase="${1:?Usage: inside-container.sh prepare|rebuild}"

work_dir=/work
sources_dir="$work_dir/src"
upstream_dir="$work_dir/upstream"
dependencies_dir="$work_dir/dependencies"
vendor_dir="$work_dir/vendor"
fedora_feed_dir="$work_dir/fedora-feed"
report_dir="$work_dir/report"

export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
export HOME=/tmp/home DOTNET_CLI_HOME=/tmp/home
mkdir -p "$HOME"

clipper_url="https://sourceforge.net/projects/polyclipping/files/clipper_ver6.4.2.zip/download"
clipper_sha256="a14320d82194807c4480ce59c98aa71cd4175a5156645c4e2b3edd330b930627"

# One line per rebuild:
#   name | source folder | project | configuration | target framework | extra MSBuild properties | published assembly
# The published assembly path is relative to $upstream_dir. A dependency is rebuilt twice when useful:
# once for the target framework of the published package, once for net10.0 (the .NET that Fedora ships).
rebuilds=(
    "mono.addins/netstandard2.0|mono-addins|Mono.Addins/Mono.Addins.csproj|Release|netstandard2.0|-p:PublicSign=true|mono.addins.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.dll"
    "mono.addins/net10.0|mono-addins|Mono.Addins/Mono.Addins.csproj|Release|net10.0|-p:PublicSign=true|mono.addins.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.dll"
    "mono.addins.cecilreflector/netstandard2.0|mono-addins|Mono.Addins.CecilReflector/Mono.Addins.CecilReflector.csproj|Release|netstandard2.0|-p:PublicSign=true|mono.addins.cecilreflector.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.CecilReflector.dll"
    "mono.addins.cecilreflector/net10.0|mono-addins|Mono.Addins.CecilReflector/Mono.Addins.CecilReflector.csproj|Release|net10.0|-p:PublicSign=true|mono.addins.cecilreflector.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.CecilReflector.dll"
    "mono.addins.setup/netstandard2.0|mono-addins|Mono.Addins.Setup/Mono.Addins.Setup.csproj|Release|netstandard2.0|-p:PublicSign=true|mono.addins.setup.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.Setup.dll"
    "mono.addins.setup/net10.0|mono-addins|Mono.Addins.Setup/Mono.Addins.Setup.csproj|Release|net10.0|-p:PublicSign=true|mono.addins.setup.1.4.2-alpha.4/lib/netstandard2.0/Mono.Addins.Setup.dll"
    "mono.cecil/netstandard1.3|cecil|Mono.Cecil.csproj|netstandard_Release|netstandard1.3||mono.cecil.0.10.1/lib/netstandard1.3/Mono.Cecil.dll"
    "mono.cecil/net10.0|cecil|Mono.Cecil.csproj|netstandard_Release|net10.0||mono.cecil.0.10.1/lib/netstandard1.3/Mono.Cecil.dll"
    "paragonclipper/netstandard2.0|clipper|Clipper.csproj|Release|netstandard2.0||paragonclipper.6.4.2/lib/netstandard2.0/Clipper.dll"
    "paragonclipper/net10.0|clipper|Clipper.csproj|Release|net10.0||paragonclipper.6.4.2/lib/netstandard2.0/Clipper.dll"
    "tmds.dbus.protocol/net9.0|tmds-dbus-protocol|src/Tmds.DBus.Protocol/Tmds.DBus.Protocol.csproj|Release|net9.0||tmds.dbus.protocol.0.95.2/lib/net9.0/Tmds.DBus.Protocol.dll"
    "tmds.dbus.protocol/net10.0|tmds-dbus-protocol|src/Tmds.DBus.Protocol/Tmds.DBus.Protocol.csproj|Release|net10.0||tmds.dbus.protocol.0.95.2/lib/net9.0/Tmds.DBus.Protocol.dll"
    "tmds.dbus.generator/netstandard2.0|tmds-dbus-generator|src/Tmds.DBus.Generator/Tmds.DBus.Generator.csproj|Release|netstandard2.0||tmds.dbus.generator.0.95.3/analyzers/dotnet/cs/Tmds.DBus.Generator.dll"
)

# Published packages to compare with: id version
published_packages=(
    "mono.addins 1.4.2-alpha.4"
    "mono.addins.cecilreflector 1.4.2-alpha.4"
    "mono.addins.setup 1.4.2-alpha.4"
    "mono.cecil 0.10.1"
    "paragonclipper 6.4.2"
    "tmds.dbus.protocol 0.95.2"
    "tmds.dbus.generator 0.95.3"
)

fetch_commit() {
    local folder="$1"
    local repository="$2"
    local commit="$3"

    rm -rf "${sources_dir:?}/$folder"
    git init -q "$sources_dir/$folder"
    git -C "$sources_dir/$folder" remote add origin "$repository"
    git -C "$sources_dir/$folder" fetch -q --depth 1 origin "$commit"
    git -C "$sources_dir/$folder" checkout -q FETCH_HEAD
    echo "source $folder: $repository @ $(git -C "$sources_dir/$folder" rev-parse HEAD)"
}

# Turns "-p:A=1 -p:B=2" into an array; the target framework is always passed the same way.
msbuild_arguments() {
    local configuration="$1"
    local target_framework="$2"
    local extra_properties="$3"

    # -p:Configuration and not -c: 'dotnet restore' and 'dotnet msbuild' do not accept -c.
    arguments=("-p:Configuration=$configuration" "-p:TargetFramework=$target_framework" "-p:TargetFrameworks=$target_framework" -p:ContinuousIntegrationBuild=true)

    if [ -n "$extra_properties" ]; then
        read -ra extra <<< "$extra_properties"
        arguments+=("${extra[@]}")
    fi
}

prepare() {
    rm -rf "$sources_dir" "$upstream_dir" "$dependencies_dir" "$vendor_dir" "$fedora_feed_dir" "$report_dir" "$work_dir/shape"
    mkdir -p "$sources_dir" "$upstream_dir" "$dependencies_dir" "$vendor_dir" "$fedora_feed_dir" "$report_dir"

    echo "=== Sources (exact commits recorded in the published packages)"
    fetch_commit mono-addins https://github.com/mono/mono-addins.git 837c3290113fde43d7bc2a9b390d533bb3a5fbed
    fetch_commit cecil https://github.com/jbevain/cecil.git refs/tags/0.10.1
    fetch_commit tmds-dbus-protocol https://github.com/tmds/Tmds.DBus.git 5557e043025de2251128ab8048c9d3f0cf50495e
    fetch_commit tmds-dbus-generator https://github.com/tmds/Tmds.DBus.git 408b86b59372458dd7239c5668c2c4951ce6e7cf

    # Mono.Addins pins the .NET 5 SDK, which Fedora does not ship: a packager would drop this file.
    rm "$sources_dir/mono-addins/global.json"
    echo "patch mono-addins: removed global.json (it pins the .NET 5 SDK)"

    # ParagonClipper declares https://github.com/ParagonTruss/Clipper, which no longer exists.
    # It is a .NET Standard build of clipper.cs from Clipper 6.4.2 (https://sourceforge.net/projects/polyclipping/).
    mkdir -p "$sources_dir/clipper"
    curl -fsSL -o "$work_dir/clipper_ver6.4.2.zip" "$clipper_url"
    echo "$clipper_sha256  $work_dir/clipper_ver6.4.2.zip" | sha256sum --check --quiet
    unzip -q -j "$work_dir/clipper_ver6.4.2.zip" "C#/clipper_library/clipper.cs" -d "$sources_dir/clipper"
    cat > "$sources_dir/clipper/Clipper.csproj" <<'PROJECT'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <AssemblyName>Clipper</AssemblyName>
    <RootNamespace>ClipperLib</RootNamespace>
    <EnableDefaultCompileItems>false</EnableDefaultCompileItems>
  </PropertyGroup>
  <ItemGroup>
    <Compile Include="clipper.cs" />
  </ItemGroup>
</Project>
PROJECT
    echo "source clipper: clipper_ver6.4.2.zip (sha256 checked), clipper.cs + a minimal project file"

    echo "=== Published packages (to compare with)"
    for package in "${published_packages[@]}"; do
        read -r id version <<< "$package"
        curl -fsSL -o "$upstream_dir/$id.$version.nupkg" "https://api.nuget.org/v3-flatcontainer/$id/$version/$id.$version.nupkg"
        unzip -q "$upstream_dir/$id.$version.nupkg" -d "$upstream_dir/$id.$version"
        echo "published $id $version"
    done

    echo "=== Packages that Fedora already builds from source"
    # The RPMs are downloaded and unpacked, not installed: installing the .NET 11 ones
    # would also install the .NET 11 SDK and change the SDK used for the rebuilds.
    # They are kept in the work folder, so a new run does not download them again.
    rpms_dir="$work_dir/source-built-rpms"
    unpacked_dir=/tmp/source-built-unpacked
    mkdir -p "$rpms_dir" "$unpacked_dir"

    for artifacts_package in dotnet-sdk-10.0-source-built-artifacts dotnet-sdk-11.0-source-built-artifacts; do
        for attempt in 1 2 3; do
            if compgen -G "$rpms_dir/$artifacts_package-*.rpm" > /dev/null; then
                break
            fi

            if ! dnf -q download --destdir "$rpms_dir" "$artifacts_package" > /tmp/dnf-download.log 2>&1; then
                echo "$artifacts_package: download attempt $attempt failed: $(tail -n 1 /tmp/dnf-download.log)"
            fi
        done

        if compgen -G "$rpms_dir/$artifacts_package-*.rpm" > /dev/null; then
            echo "$artifacts_package: $(basename "$(ls "$rpms_dir"/"$artifacts_package"-*.rpm)")"
        else
            echo "$artifacts_package: NOT DOWNLOADED"
        fi
    done

    for rpm_file in "$rpms_dir"/*.rpm; do
        if [ ! -e "$rpm_file" ]; then
            continue
        fi

        (cd "$unpacked_dir" && rpm2cpio "$rpm_file" | cpio -idm --quiet)
    done

    find "$unpacked_dir" -name '*.tar.gz' | while read -r archive; do
        tar -xzf "$archive" -C "$fedora_feed_dir" --wildcards '*.nupkg'
    done

    find "$fedora_feed_dir" -name '*.nupkg' -printf '%f\n' | tr '[:upper:]' '[:lower:]' | sed 's/\.nupkg$//' | sort -u > "$report_dir/fedora-packages.txt"
    echo "packages in Fedora's source-built artifacts: $(wc -l < "$report_dir/fedora-packages.txt")"

    if [ ! -s "$report_dir/fedora-packages.txt" ]; then
        echo "WARNING: no package found in Fedora's source-built artifacts, the 'not in Fedora' counts will be wrong"
        find "$unpacked_dir" -maxdepth 6 | head -20
    fi
    echo "System.CommandLine versions in Fedora: $(grep '^system\.commandline\.[0-9]' "$report_dir/fedora-packages.txt" | tr '\n' ' ')"
    echo "Pinta needs System.CommandLine 3.0.0: $(grep -qx 'system.commandline.3.0.0' "$report_dir/fedora-packages.txt" && echo 'provided by Fedora' || echo 'NOT provided by Fedora')"
    echo "C++ Clipper library in Fedora (same upstream archive): $(dnf -q repoquery --qf '%{name}-%{version}\n' polyclipping 2> /dev/null | head -1 || true)"

    echo "=== Build dependencies of each rebuild (network allowed)"
    for line in "${rebuilds[@]}"; do
        IFS='|' read -r name folder project configuration target_framework extra_properties _ <<< "$line"
        msbuild_arguments "$configuration" "$target_framework" "$extra_properties"
        variant_dependencies="$dependencies_dir/${name//\//_}"
        # NuGet creates no folder when a rebuild needs no package at all.
        mkdir -p "$variant_dependencies"

        if dotnet restore "$sources_dir/$folder/$project" "${arguments[@]}" --packages "$variant_dependencies" \
            --source https://api.nuget.org/v3/index.json > "$report_dir/${name//\//_}.restore.log" 2>&1; then
            find "$variant_dependencies" -name '*.nupkg' -exec cp {} "$vendor_dir/" \;
            find "$variant_dependencies" -name '*.nupkg' -printf '%f\n' | sed 's/\.nupkg$//' | sort > "$report_dir/${name//\//_}.dependencies.txt"
            echo "$name: $(wc -l < "$report_dir/${name//\//_}.dependencies.txt") build dependencies"
        else
            echo "$name: RESTORE FAILED, last lines of report/${name//\//_}.restore.log:"
            tail -n 5 "$report_dir/${name//\//_}.restore.log"
        fi
    done

    echo "packages in the local feed: $(find "$vendor_dir" -name '*.nupkg' | wc -l)"

    # The comparison tool is not part of the test: build it while the network is allowed.
    dotnet build "$work_dir/AssemblyShape/AssemblyShape.csproj" -c Release -o "$work_dir/shape" -p:UseAppHost=false > /dev/null
    echo "PREPARE OK"
}

rebuild() {
    if timeout 5 bash -c 'echo > /dev/tcp/api.nuget.org/443' 2> /dev/null; then
        echo "ERROR: network is reachable, the test is not valid"
        exit 1
    fi

    echo "network check: api.nuget.org is unreachable, as expected"
    export NUGET_PACKAGES=/tmp/nuget-packages
    summary="$report_dir/summary.txt"
    printf '%-42s %-8s %-10s %-12s %s\n' "rebuild" "build" "public API" "not in Fedora" "(exact version / any version)" > "$summary"

    for line in "${rebuilds[@]}"; do
        IFS='|' read -r name folder project configuration target_framework extra_properties published <<< "$line"
        msbuild_arguments "$configuration" "$target_framework" "$extra_properties"
        log="$report_dir/${name//\//_}.build.log"
        dependencies="$report_dir/${name//\//_}.dependencies.txt"
        build_result="FAILED"
        api_result="-"

        echo "=== $name"

        if [ ! -f "$dependencies" ]; then
            echo "skipped: its build dependencies could not be restored in phase 1 (see report/${name//\//_}.restore.log)"
            printf '%-42s %-8s %-10s %-12s %s\n' "$name" "NO-DEPS" "-" "-" "(restore failed in phase 1)" >> "$summary"
            continue
        fi

        if dotnet restore "$sources_dir/$folder/$project" "${arguments[@]}" --source "$vendor_dir" > "$log" 2>&1 \
            && dotnet build "$sources_dir/$folder/$project" "${arguments[@]}" --no-restore >> "$log" 2>&1; then
            build_result="OK"
            rebuilt_assembly="$(dotnet msbuild "$sources_dir/$folder/$project" "${arguments[@]}" -getProperty:TargetPath)" || rebuilt_assembly=""
            # Old project files (Mono.Cecil) build their output path with backslashes.
            rebuilt_assembly="${rebuilt_assembly//\\//}"
            published_shape="$(dotnet "$work_dir/shape/AssemblyShape.dll" "$upstream_dir/$published" 2>&1)" || published_shape="ERROR $published_shape"
            rebuilt_shape="$(dotnet "$work_dir/shape/AssemblyShape.dll" "$rebuilt_assembly" 2>&1)" || rebuilt_shape="ERROR $rebuilt_shape"
            echo "published: $published_shape"
            echo "rebuilt  : $rebuilt_shape ($rebuilt_assembly)"

            if [[ "$published_shape" == ERROR* || "$rebuilt_shape" == ERROR* ]]; then
                api_result="error"
            elif [ "${published_shape##*public_surface=}" = "${rebuilt_shape##*public_surface=}" ]; then
                api_result="same"
            else
                api_result="different"
            fi
        else
            echo "build failed, last lines of report/${name//\//_}.build.log:"
            tail -n 5 "$log" 2> /dev/null || true
        fi

        missing_exact=0
        missing_any=0

        while read -r package; do
            if ! grep -qx "$package" "$report_dir/fedora-packages.txt"; then
                missing_exact=$((missing_exact + 1))
                echo "not in Fedora (exact version): $package" >> "$report_dir/${name//\//_}.missing.txt"
            fi

            id="$(sed -E 's/\.[0-9]+\.[0-9]+.*$//' <<< "$package")"

            if ! grep -q "^${id//./\\.}\.[0-9]" "$report_dir/fedora-packages.txt"; then
                missing_any=$((missing_any + 1))
            fi
        done < "$dependencies"

        total="$(wc -l < "$dependencies")"
        printf '%-42s %-8s %-10s %-12s %s\n' "$name" "$build_result" "$api_result" "$missing_exact/$total" "(any version: $missing_any/$total)" >> "$summary"
    done

    echo
    echo "=== Summary"
    cat "$summary"
    echo "REBUILD DONE"
}

case "$phase" in
    prepare)
        prepare
        ;;
    rebuild)
        rebuild
        ;;
    *)
        echo "Unknown phase: $phase"
        exit 2
        ;;
esac
