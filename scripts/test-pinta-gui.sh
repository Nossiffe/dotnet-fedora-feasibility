#!/usr/bin/env bash
# Feasibility test, step 5: does Pinta's user interface start and work, when Pinta is built from the
# rebuilt packages (step 4)? Also used in step 6, with the RPM built by mock.
#
# It starts Pinta in a Fedora 45 container that has only what a user would install: the .NET 10
# runtime (no SDK), GTK 4 and libadwaita. With 'rpm', the container has the RPM of step 6, installed
# with dnf, and only the packages that this RPM asks for. The container has no network, and Pinta's
# folder is read-only, like an installed package. The window is shown on the host's display.
#
# Needs the folder of step 4 (test-pinta-from-source-fedora-only.sh), or with 'rpm' the folder of
# step 6 (test-pinta-rpm.sh), run from the same folder.
# Display: X11 (DISPLAY must be set). The script mounts the first X11 socket folder that the container
# engine can mount: /tmp/.X11-unix, then /mnt/wslg/.X11-unix (WSLg, Windows 11). Docker Desktop
# reads paths under /mnt as Windows drives, so it cannot mount /mnt/wslg.
#
# Files: the host folder ./pinta-gui-files is mounted as /files, to open and save images.
#
# Usage: ./test-pinta-gui.sh [podman|docker] [fedora-only|published|rpm] [folder] [language]
#   fedora-only : Pinta built from the rebuilt packages and Fedora's packages (default)
#   published   : Pinta built from the packages of nuget.org, to compare if something fails
#   rpm         : the RPM of step 6 (pinta-rpm/results), installed with dnf
#
# Step 9, with 'rpm' only: in which folder can the RPM put Pinta's files?
#   folder   : /usr/lib/pinta, /usr/share/pinta or /usr/lib64/pinta. The folder where the RPM puts
#              Pinta (the default) is started with 'pinta'. The two others are copies of it, made in
#              the image, started with 'dotnet <folder>/Pinta.dll'.
#   language : the LANG of the container, e.g. fr_FR.UTF-8 (the image has the French language pack)
# Pinta finds its translations from its own folder (Pinta.Core/Managers/SystemManager.cs,
# GetDataRootDirectory): the menus are French only if Pinta finds /usr/share/locale.
set -euo pipefail

engine="${1:-podman}"
build_name="${2:-fedora-only}"
rpm_folder="${3:-}"
language="${4:-}"

files_dir="$(pwd)/pinta-gui-files"

if [ "$build_name" = rpm ]; then
    rpm_file="$(find "$(pwd)/pinta-rpm/results" -name 'pinta-*.noarch.rpm' 2> /dev/null | head -n 1)"

    if [ -z "$rpm_file" ]; then
        echo "ERROR: no Pinta RPM in pinta-rpm/results. Run test-pinta-rpm.sh first, from this folder."
        exit 1
    fi

    image_name="pinta-rpm-gui-test:fedora45"

    case "$rpm_folder" in
        "" | /usr/lib/pinta | /usr/share/pinta | /usr/lib64/pinta)
            ;;
        *)
            echo "ERROR: the folder must be /usr/lib/pinta, /usr/share/pinta or /usr/lib64/pinta."
            exit 1
            ;;
    esac
elif [ -n "${3:-}" ] || [ -n "$language" ]; then
    echo "ERROR: the folder and the language are only for 'rpm'."
    exit 1
else
    pinta_bin_dir="$(pwd)/pinta-from-source/fedora-only/$build_name/pinta/build/bin"

    if [ ! -f "$pinta_bin_dir/Pinta.dll" ]; then
        echo "ERROR: $pinta_bin_dir/Pinta.dll is missing. Run test-pinta-from-source-fedora-only.sh first, from this folder."
        exit 1
    fi

    image_name="pinta-gui-test:fedora45"
    pinta_command=(dotnet /pinta/Pinta.dll)
fi

if [ -z "${DISPLAY:-}" ]; then
    echo "ERROR: no X11 display (DISPLAY is empty)."
    exit 1
fi

# DISPLAY=:0 or :0.0 -> socket X0
display_number="${DISPLAY#*:}"
display_number="${display_number%%.*}"

mkdir -p "$files_dir"

build_context="$(mktemp -d)"

if [ "$build_name" = rpm ]; then
    echo "=== Building the image (Fedora 45 + $(basename "$rpm_file"), installed with dnf)"
    cp "$rpm_file" "$build_context/pinta.rpm"

    # Fedora's container image can limit the languages that rpm installs (%_install_langs in
    # /etc/rpm/macros.image-language-conf): rpm would then skip pinta.mo, which has %lang(fr).
    # Removing the file makes rpm install all languages, like on a Fedora desktop.
    "$engine" build -t "$image_name" -f - "$build_context" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
COPY pinta.rpm /tmp/pinta.rpm
RUN echo "image: $(rpm --eval '%_install_langs')" && rm -f /etc/rpm/macros.image-language-conf
RUN dnf -y install /tmp/pinta.rpm glibc-langpack-fr && dnf clean all && rm /tmp/pinta.rpm
# The folder where the RPM puts Pinta: the one in the launcher. The two other folders are copies.
RUN rpm_folder="$(dirname "$(grep -o '/usr/[^ ]*/Pinta.dll' /usr/bin/pinta)")" \
    && echo "$rpm_folder" > /etc/pinta-rpm-folder \
    && for folder in /usr/lib/pinta /usr/share/pinta /usr/lib64/pinta; do \
           if [ "$folder" != "$rpm_folder" ]; then cp -a "$rpm_folder" "$folder"; fi; \
       done
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
CONTAINERFILE
else
    echo "=== Building the image (Fedora 45 + .NET 10 runtime + GTK 4 + libadwaita, no SDK)"
    "$engine" build -t "$image_name" -f - "$build_context" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
RUN dnf -y install dotnet-runtime-10.0 gtk4 libadwaita adwaita-icon-theme dejavu-sans-fonts && dnf clean all
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
CONTAINERFILE
fi

rm -rf "$build_context"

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
    -v "$files_dir:/files$label"
    -w /files
    -e "DISPLAY=$DISPLAY"
    -e GDK_BACKEND=x11
)

# The container has no access to the GPU: GTK draws with the CPU. Set GSK_RENDERER before the script to change it.
options+=(-e "GSK_RENDERER=${GSK_RENDERER:-cairo}")

# The container has no D-Bus session, so dconf cannot save GTK's settings: keep them in memory instead.
options+=(-e GSETTINGS_BACKEND=memory)

# The build folder of step 4, read-only like an installed package (with 'rpm', Pinta is in the image).
if [ "$build_name" != rpm ]; then
    options+=(-v "$pinta_bin_dir:/pinta:ro$label")
fi

if [ -n "$language" ]; then
    options+=(-e "LANG=$language")
fi

echo "=== Versions in the image"
"$engine" run --rm "$image_name" bash -c 'dotnet --list-runtimes; rpm -q gtk4 libadwaita; rpm -q pinta || true'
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

if [ "$build_name" = rpm ]; then
    rpm_own_folder="$("$engine" run --rm "$image_name" cat /etc/pinta-rpm-folder)"
    echo "=== The RPM puts Pinta in $rpm_own_folder"

    if [ -z "$rpm_folder" ] || [ "$rpm_folder" = "$rpm_own_folder" ]; then
        rpm_folder="$rpm_own_folder"
        pinta_command=(pinta)
    else
        pinta_command=(dotnet "$rpm_folder/Pinta.dll")
    fi

    echo "=== Pinta's folder: $rpm_folder (started with '${pinta_command[*]}'), LANG: ${language:-(not set)}"
    echo "rpm %_install_langs: $("$engine" run --rm "$image_name" rpm --eval '%_install_langs')"

    if ! "$engine" run --rm "$image_name" ls -d "$rpm_folder/Pinta.dll" /usr/share/locale/fr/LC_MESSAGES/pinta.mo; then
        echo "ERROR: Pinta.dll or the French pinta.mo is missing in the image."
        exit 1
    fi
fi

echo "=== Starting Pinta ($build_name build). Close its window to end the test."
echo "Images: open and save them in /files (on the host: $files_dir)"
exit_code=0
"$engine" run "${options[@]}" "$image_name" "${pinta_command[@]}" || exit_code=$?
echo "=== Pinta exited with code $exit_code"
