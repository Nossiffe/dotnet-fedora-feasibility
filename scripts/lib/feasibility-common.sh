#!/usr/bin/env bash
# Functions shared by the scripts that run inside the Fedora test containers.
# Source it, do not run it.

export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
export HOME=/tmp/home DOTNET_CLI_HOME=/tmp/home
mkdir -p "$HOME"

fedora_artifact_packages=(dotnet-sdk-10.0-source-built-artifacts dotnet-sdk-11.0-source-built-artifacts)

# Clones one commit of a git repository into a new folder.
fetch_commit() {
    local target_dir="$1"
    local repository="$2"
    local commit="$3"

    rm -rf "${target_dir:?}"
    git init -q "$target_dir"
    git -C "$target_dir" remote add origin "$repository"
    git -C "$target_dir" fetch -q --depth 1 origin "$commit"
    git -C "$target_dir" checkout -q FETCH_HEAD
    echo "source $(basename "$target_dir"): $repository @ $(git -C "$target_dir" rev-parse HEAD)"
}

# Stops the script when the network is reachable: the build phases must run without network.
require_no_network() {
    if timeout 5 bash -c 'echo > /dev/tcp/api.nuget.org/443' 2> /dev/null; then
        echo "ERROR: network is reachable, the test is not valid"
        exit 1
    fi

    echo "network check: api.nuget.org is unreachable, as expected"
}

# Sets the global 'arguments' array: the same MSBuild properties for restore, build and msbuild.
# -p:Configuration and not -c: 'dotnet restore' and 'dotnet msbuild' do not accept -c.
msbuild_arguments() {
    local configuration="$1"
    local target_framework="$2"
    local extra_properties="$3"
    local extra

    arguments=("-p:Configuration=$configuration" "-p:TargetFramework=$target_framework" "-p:TargetFrameworks=$target_framework" -p:ContinuousIntegrationBuild=true)

    if [ -n "$extra_properties" ]; then
        read -ra extra <<< "$extra_properties"
        arguments+=("${extra[@]}")
    fi
}

# The version of the C# compiler of an installed SDK, for example 5.0.0-2.26529.108 for SDK 10.
compiler_version_of_sdk() {
    local sdk_major="$1"
    local sdk_line
    local sdk_version
    local sdk_folder

    sdk_line="$(dotnet --list-sdks | grep "^$sdk_major\." | tail -n 1)"

    if [ -z "$sdk_line" ]; then
        return 1
    fi

    sdk_version="${sdk_line%% *}"
    sdk_folder="${sdk_line#*\[}"
    sdk_folder="${sdk_folder%]}"
    dotnet "$sdk_folder/$sdk_version/Roslyn/bincore/csc.dll" -version | cut -d ' ' -f 1
}

# Downloads the Fedora packages that hold the NuGet packages built by Fedora (not installed: the .NET 11
# one would also install the .NET 11 SDK). Keeps them, so that a new run does not download them again.
download_fedora_artifacts() {
    local rpms_dir="$1"
    local artifacts_package
    local attempt

    mkdir -p "$rpms_dir"

    for artifacts_package in "${fedora_artifact_packages[@]}"; do
        for attempt in 1 2 3; do
            if compgen -G "$rpms_dir/$artifacts_package-*.rpm" > /dev/null; then
                break
            fi

            if ! dnf -q download --destdir "$rpms_dir" "$artifacts_package" > /tmp/dnf-download.log 2>&1; then
                echo "$artifacts_package: download attempt $attempt failed: $(tail -n 1 /tmp/dnf-download.log)"
            fi
        done

        if ! compgen -G "$rpms_dir/$artifacts_package-*.rpm" > /dev/null; then
            echo "ERROR: $artifacts_package could not be downloaded"
            exit 1
        fi

        echo "$artifacts_package: $(basename "$(ls "$rpms_dir"/"$artifacts_package"-*.rpm)")"
    done
}

# Takes the NuGet packages out of the Fedora packages.
extract_fedora_artifacts() {
    local rpms_dir="$1"
    local feed_dir="$2"
    local unpacked_dir=/tmp/source-built-unpacked
    local rpm_file
    local archive

    mkdir -p "$unpacked_dir" "$feed_dir"

    for rpm_file in "$rpms_dir"/*.rpm; do
        (cd "$unpacked_dir" && rpm2cpio "$rpm_file" | cpio -idm --quiet)
    done

    while read -r archive; do
        tar -xzf "$archive" -C "$feed_dir" --wildcards '*.nupkg'
    done < <(find "$unpacked_dir" -name '*.tar.gz')
}

# Writes the packages of a folder (searched recursively) as lower-case "id.version" lines.
list_packages() {
    local feed_dir="$1"
    local output_file="$2"

    find "$feed_dir" -name '*.nupkg' -printf '%f\n' | tr '[:upper:]' '[:lower:]' | sed 's/\.nupkg$//' | sort -u > "$output_file"
}

# A flat folder of links to the packages, with lower-case file names like NuGet's own folders.
create_flat_feed() {
    local source_dir="$1"
    local flat_dir="$2"
    local package_file
    local flat_name

    mkdir -p "$flat_dir"

    while read -r package_file; do
        flat_name="$(basename "$package_file" | tr '[:upper:]' '[:lower:]')"
        ln -sf "$package_file" "$flat_dir/$flat_name"
    done < <(find "$source_dir" -name '*.nupkg')
}

# Fedora's SDK also ships a few packages in its own folder, which every restore uses as a package source.
list_sdk_packages() {
    local output_file="$1"
    local dotnet_root

    dotnet_root="$(dirname "$(readlink -f "$(command -v dotnet)")")"

    find "$dotnet_root/library-packs" -name '*.nupkg' -printf '%f\n' 2> /dev/null \
        | tr '[:upper:]' '[:lower:]' | sed 's/\.nupkg$//' | sort -u > "$output_file" || true

    echo "packages inside Fedora's SDK ($dotnet_root/library-packs): $(tr '\n' ' ' < "$output_file")"
}

# Writes where each package used by a build comes from, and prints the counts "fedora sdk rebuilt other".
classify_used_packages() {
    local variant_packages="$1"
    local origins_file="$2"
    local rebuilt_list="$3"
    local fedora_list="$4"
    local sdk_list="$5"
    local package
    local fedora_count=0
    local sdk_count=0
    local rebuilt_count=0
    local other_count=0

    : > "$origins_file"

    while read -r package; do
        if [ -f "$rebuilt_list" ] && grep -qxF "$package" "$rebuilt_list"; then
            rebuilt_count=$((rebuilt_count + 1))
            echo "rebuilt here      $package" >> "$origins_file"
        elif grep -qxF "$package" "$fedora_list"; then
            fedora_count=$((fedora_count + 1))
            echo "Fedora artifacts  $package" >> "$origins_file"
        elif grep -qxF "$package" "$sdk_list"; then
            sdk_count=$((sdk_count + 1))
            echo "Fedora SDK        $package" >> "$origins_file"
        else
            other_count=$((other_count + 1))
            echo "UNKNOWN ORIGIN    $package" >> "$origins_file"
        fi
    done < <(find "$variant_packages" -name '*.nupkg' -printf '%f\n' | sed 's/\.nupkg$//' | sort)

    echo "$fedora_count $sdk_count $rebuilt_count $other_count"
}

# Prints "same", "different" or "error". The details go to stderr, and the API lists to the report folder.
compare_public_api() {
    local shape_tool="$1"
    local report_dir="$2"
    local file_name="$3"
    local published_assembly="$4"
    local rebuilt_assembly="$5"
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
        echo "API differences ('-' published, '+' rebuilt), first lines of $api_diff:" >&2
        head -n 20 "$api_diff" >&2
        echo "different"
    fi
}

# Sets the version of a PackageReference, and fails when the file has no such reference:
# a patch must never silently do nothing.
set_package_reference_version() {
    local file="$1"
    local package="$2"
    local version="$3"
    local reason="$4"
    local patches_file="$5"
    local reference="<PackageReference Include=\"$package\" Version=\""

    if ! grep -qF -- "$reference" "$file"; then
        echo "ERROR: patch not applied, '$reference' not found in $file"
        exit 1
    fi

    sed -i -E "s#(<PackageReference Include=\"${package//./\\.}\" Version=\")[^\"]+#\\1$version#" "$file"
    echo "- $file: $package set to $version ($reason)" | tee -a "$patches_file"
}

# Removes the lines that contain a text, and fails when no line contains it:
# a patch must never silently do nothing.
remove_lines() {
    local file="$1"
    local text="$2"
    local reason="$3"
    local patches_file="$4"

    if ! grep -qF -- "$text" "$file"; then
        echo "ERROR: patch not applied, '$text' not found in $file"
        exit 1
    fi

    grep -vF -- "$text" "$file" > "$file.patched"
    mv "$file.patched" "$file"
    echo "- $file: removed $text ($reason)" | tee -a "$patches_file"
}

# A project that is only used to run 'dotnet pack' with a .nuspec file.
create_packer_project() {
    local packer_dir="$1"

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

# Packs a rebuilt assembly as a NuGet package, with the id and version that other builds reference.
# Usage: pack_assembly <packer dir> <feed dir> <id> <version> <assembly> <target framework> <log> [<dependency id> <dependency version>]...
pack_assembly() {
    local packer_dir="$1"
    local feed_dir="$2"
    local package_id="$3"
    local package_version="$4"
    local assembly="$5"
    local target_framework="$6"
    local log="$7"
    shift 7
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
    <authors>rebuilt from source for this test</authors>
    <description>$package_id $package_version rebuilt from source with Fedora's packages only.</description>
    <dependencies>
      <group targetFramework="$target_framework">
$dependencies      </group>
    </dependencies>
  </metadata>
  <files>
    <file src="$(basename "$assembly")" target="lib/$target_framework" />
  </files>
</package>
NUSPEC

    dotnet pack "$packer_dir/Packer.csproj" -p:NuspecFile="$nuspec" -p:NuspecBasePath="$(dirname "$assembly")" \
        -o "$feed_dir" --source "$feed_dir" >> "$log" 2>&1
}
