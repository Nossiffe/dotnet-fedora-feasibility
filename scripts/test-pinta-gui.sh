#!/usr/bin/env bash
# Feasibility test, step 5: does Pinta's user interface start and work, when Pinta is built from the
# rebuilt packages (step 4)?
#
# It starts Pinta in a Fedora 45 container that has only what a user would install: the .NET 10
# runtime (no SDK), GTK 4 and libadwaita. The container has no network, and Pinta's folder is
# mounted read-only, like an installed package. The window is shown on the host's display.
#
# Needs the folder of step 4 (test-pinta-from-source-fedora-only.sh), run from the same folder.
# Display: X11 (DISPLAY must be set). The script mounts the first X11 socket folder that the container
# engine can mount: /tmp/.X11-unix, then /mnt/wslg/.X11-unix (WSLg, Windows 11). Docker Desktop
# reads paths under /mnt as Windows drives, so it cannot mount /mnt/wslg.
#
# Files: the host folder ./pinta-gui-files is mounted as /files, to open and save images.
#
# Usage: ./test-pinta-gui.sh [podman|docker] [fedora-only|published]
#   fedora-only : Pinta built from the rebuilt packages and Fedora's packages (default)
#   published   : Pinta built from the packages of nuget.org, to compare if something fails
set -euo pipefail

engine="${1:-podman}"
build_name="${2:-fedora-only}"

pinta_bin_dir="$(pwd)/pinta-from-source/fedora-only/$build_name/pinta/build/bin"
files_dir="$(pwd)/pinta-gui-files"
image_name="pinta-gui-test:fedora45"

if [ ! -f "$pinta_bin_dir/Pinta.dll" ]; then
    echo "ERROR: $pinta_bin_dir/Pinta.dll is missing. Run test-pinta-from-source-fedora-only.sh first, from this folder."
    exit 1
fi

if [ -z "${DISPLAY:-}" ]; then
    echo "ERROR: no X11 display (DISPLAY is empty)."
    exit 1
fi

# DISPLAY=:0 or :0.0 -> socket X0
display_number="${DISPLAY#*:}"
display_number="${display_number%%.*}"

mkdir -p "$files_dir"

echo "=== Building the image (Fedora 45 + .NET 10 runtime + GTK 4 + libadwaita, no SDK)"
build_context="$(mktemp -d)"
"$engine" build -t "$image_name" -f - "$build_context" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install dotnet-runtime-10.0 gtk4 libadwaita adwaita-icon-theme dejavu-sans-fonts && dnf clean all
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
CONTAINERFILE
rmdir "$build_context"

# The :Z volume label is only needed on hosts with SELinux (Fedora); WSL has none.
label=""

if command -v selinuxenabled > /dev/null && selinuxenabled; then
    label=":Z"
fi

# Pinta runs as the host user, so that it can use the display and write in ./pinta-gui-files.
options=(
    --rm
    --network none
    --user "$(id -u):$(id -g)"
    -e HOME=/tmp
    -v "$pinta_bin_dir:/pinta:ro$label"
    -v "$files_dir:/files$label"
    -w /files
    -e "DISPLAY=$DISPLAY"
    -e GDK_BACKEND=x11
)

# The container has no access to the GPU: GTK draws with the CPU. Set GSK_RENDERER before the script to change it.
options+=(-e "GSK_RENDERER=${GSK_RENDERER:-cairo}")

# The container has no D-Bus session, so dconf cannot save GTK's settings: keep them in memory instead.
options+=(-e GSETTINGS_BACKEND=memory)

echo "=== Versions in the image"
"$engine" run --rm "$image_name" bash -c 'dotnet --list-runtimes; rpm -q gtk4 libadwaita'
echo "container engine: $("$engine" info --format '{{.OperatingSystem}}' 2> /dev/null || echo "$engine")"

echo "=== X11 socket folder that the container can use (DISPLAY=$DISPLAY)"
x11_socket_dir=""

for candidate in /tmp/.X11-unix /mnt/wslg/.X11-unix; do
    if [ ! -d "$candidate" ]; then
        continue
    fi

    if "$engine" run --rm --network none -v "$candidate:/tmp/.X11-unix:ro" "$image_name" \
        test -S "/tmp/.X11-unix/X$display_number"; then
        x11_socket_dir="$candidate"
        break
    fi

    echo "$candidate: cannot be mounted, or has no X$display_number socket"
done

if [ -z "$x11_socket_dir" ]; then
    echo "ERROR: no X11 socket folder can be mounted in the container"
    exit 1
fi

echo "using $x11_socket_dir"
options+=(-v "$x11_socket_dir:/tmp/.X11-unix:ro")

echo "=== Starting Pinta ($build_name build). Close its window to end the test."
echo "Images: open and save them in /files (on the host: $files_dir)"
exit_code=0
"$engine" run "${options[@]}" "$image_name" dotnet /pinta/Pinta.dll || exit_code=$?
echo "=== Pinta exited with code $exit_code"
