#!/bin/bash
# Makes Pinta-<commit>-clean.tar.gz: Pinta's source archive without the 33 PNG icons that come from
# Paint.NET. Paint.NET's license puts its PNG files under CC-BY-NC-ND-2.5, which Fedora does not
# allow, even in a source package.
#
# Usage, in the folder of the archives:
#   ./pinta-generate-tarball.sh <commit>   downloads Pinta-<commit>.tar.gz from GitHub if it is not
#                                          there, then writes Pinta-<commit>-clean.tar.gz
#   ./pinta-generate-tarball.sh --list     prints the names of the 33 icons (pinta.spec checks them)
set -euo pipefail

icons=(
    adjustments-autolevel adjustments-blackandwhite adjustments-huesaturation
    adjustments-invertcolors adjustments-levels adjustments-posterize adjustments-sepia
    edit-selection-erase edit-selection-fill edit-selection-invert
    effects-distort-bulge effects-distort-dents effects-distort-pixelate
    effects-distort-polarinversion effects-distort-tile effects-distort-twist
    effects-noise-median effects-photo-softenportrait effects-photo-vignette
    effects-render-clouds effects-render-juliafractal effects-render-mandelbrotfractal
    effects-stylize-emboss effects-stylize-outline
    image-flatten image-resize image-resize-canvas layer-import
    view-grid view-rulers view-zoom-100 view-zoom-selection view-zoom-window
)

if [ "${1:-}" = "--list" ]; then
    printf '%s\n' "${icons[@]}"
    exit 0
fi

commit="${1:?Usage: pinta-generate-tarball.sh <commit> | --list}"
upstream_archive="Pinta-${commit}.tar.gz"
clean_archive="Pinta-${commit}-clean.tar.gz"
top_folder="Pinta-${commit}"
icon_folder="${top_folder}/Pinta.Resources/icons/hicolor/16x16/actions"

if [ ! -f "$upstream_archive" ]; then
    curl -fsSL -o "$upstream_archive" \
        "https://github.com/PintaProject/Pinta/archive/${commit}/${upstream_archive}"
fi

echo "upstream archive:"
sha256sum "$upstream_archive"

work_folder="$(mktemp -d)"
trap 'rm -rf "$work_folder"' EXIT

tar -xzf "$upstream_archive" -C "$work_folder"

# 'rm' without -f: the script stops if Pinta renames or removes one of these icons.
for icon in "${icons[@]}"; do
    rm "${work_folder}/${icon_folder}/${icon}.png"
done

# All the files of a GitHub archive have the commit's date: the new archive keeps it, with a fixed
# order, owner and mode (without the write permission of group and others, whatever the umask),
# so that the same commit gives the same files in the archive.
commit_date="$(stat -c %Y "${work_folder}/${top_folder}/readme.md")"

tar --sort=name --mtime="@${commit_date}" --owner=0 --group=0 --numeric-owner --mode=go-w \
    --format=gnu -C "$work_folder" -cf - "$top_folder" | gzip -n -9 > "$clean_archive"

echo "clean archive, without ${#icons[@]} icons:"
sha256sum "$clean_archive"
