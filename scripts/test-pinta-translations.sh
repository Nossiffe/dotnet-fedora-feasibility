#!/usr/bin/env bash
# Feasibility test, step 9: in which folder can the RPM put Pinta's files?
#
# Pinta finds its translations from its own folder: if Pinta is in $prefix/lib/pinta, it uses
# $prefix/share/locale. Otherwise it uses the locale folder inside its own folder
# (Pinta.Core/Managers/SystemManager.cs, GetDataRootDirectory). Since Pinta pull request 2417,
# $prefix/lib64/pinta and $prefix/share/pinta also use $prefix/share/locale.
#
# This test installs the RPM of step 6 (pinta-rpm/results) in a new Fedora 45 container, with the
# French language pack. Then, with LANG=fr_FR.UTF-8, it runs 'Pinta.dll --help' from three folders:
# /usr/lib/pinta, /usr/share/pinta and /usr/lib64/pinta. One is the folder where the RPM puts Pinta
# (the one in the launcher), the two others are copies of it.
# The help text is French only if Pinta finds /usr/share/locale/fr/LC_MESSAGES/pinta.mo.
#
# If the help text is English even from the RPM's folder, the test cannot answer: the command line
# text may not be translated at all. Then check the menus of the user interface instead:
#   ./test-pinta-gui.sh [podman|docker] rpm <folder> fr_FR.UTF-8
#
# Usage: ./test-pinta-translations.sh [podman|docker]
set -euo pipefail

engine="${1:-podman}"

results_dir="$(pwd)/pinta-rpm/results"
rpm_file="$(find "$results_dir" -name 'pinta-*.noarch.rpm' 2> /dev/null | head -n 1)"

if [ -z "$rpm_file" ]; then
    echo "ERROR: no Pinta RPM in pinta-rpm/results. Run test-pinta-rpm.sh first, from this folder."
    exit 1
fi

echo "=== RPM: $(basename "$rpm_file")"

# shellcheck disable=SC2016 # The variables are expanded inside the container.
"$engine" run --rm \
    -v "$results_dir:/results:ro" \
    -e RPM_NAME="$(basename "$rpm_file")" \
    registry.fedoraproject.org/fedora:45 bash -c '
    set -euo pipefail

    # The image can limit the languages that rpm installs: rpm would skip pinta.mo (%lang(fr)).
    echo "image rpm %_install_langs: $(rpm --eval "%_install_langs")"
    rm -f /etc/rpm/macros.image-language-conf
    dnf -y install "/results/$RPM_NAME" glibc-langpack-fr > /tmp/dnf.log 2>&1 || { tail -n 30 /tmp/dnf.log; exit 1; }
    ls -d /usr/share/locale/fr/LC_MESSAGES/pinta.mo
    export LANG=fr_FR.UTF-8
    rpm_folder="$(dirname "$(grep -o "/usr/[^ ]*/Pinta.dll" /usr/bin/pinta)")"
    echo "=== The RPM puts Pinta in $rpm_folder"
    french_from_rpm_folder=no

    for folder in /usr/lib/pinta /usr/share/pinta /usr/lib64/pinta; do
        if [ ! -d "$folder" ]; then
            cp -r "$rpm_folder" "$folder"
        fi

        help_text="$(dotnet "$folder/Pinta.dll" --help)"

        if grep -q "Fichiers à ouvrir" <<< "$help_text"; then
            echo "=== $folder: French help text (Pinta found its translations)"

            if [ "$folder" = "$rpm_folder" ]; then
                french_from_rpm_folder=yes
            fi
        else
            echo "=== $folder: English help text"
        fi

        head -n 8 <<< "$help_text"
    done

    if [ "$french_from_rpm_folder" = no ]; then
        echo "=== No answer: the help text is English even from $rpm_folder. Check the menus instead: test-pinta-gui.sh [podman|docker] rpm <folder> fr_FR.UTF-8"
    fi
'
