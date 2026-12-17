#!/usr/bin/env bash
# Step 12: does Pinta start from the RPM, installed with dnf in a new Fedora 45 container?
#
# Builds an image from fedora:45 with the RPM installed by dnf (with network, for the
# dependencies), then starts Pinta without network, on a virtual X display (Xvfb on the host),
# with an image to open. After 25 seconds, it takes a screenshot of the display (ImageMagick's
# import) and stops the container.
#
# Usage: ./test-pinta-rpm-start.sh <podman|docker> <pinta noarch RPM> <screenshot.png>
set -euo pipefail

engine="$1"
rpm_file="$(realpath "$2")"
screenshot="$(realpath -m "$3")"
image_name="pinta-rpm-start-test:fedora45"
display=:99
icon=/usr/share/icons/hicolor/96x96/apps/com.github.PintaProject.Pinta.png

echo "=== Image: fedora:45 + $(basename "$rpm_file"), installed with dnf"
build_context="$(mktemp -d)"
cp "$rpm_file" "$build_context/pinta.rpm"
"$engine" build -q -t "$image_name" -f - "$build_context" <<'CONTAINERFILE'
FROM registry.fedoraproject.org/fedora:45
COPY pinta.rpm /tmp/pinta.rpm
RUN dnf -y install /tmp/pinta.rpm && dnf clean all
CONTAINERFILE
rm -rf "$build_context"

echo "=== Packages in the image"
"$engine" run --rm --network none "$image_name" rpm -q pinta dotnet-runtime-10.0 gtk4 libadwaita
"$engine" run --rm --network none "$image_name" bash -c 'rpm -qa | grep -E "^mono-|dotnet-sdk" || echo "no mono-* package, no .NET SDK"'

echo "=== Pinta, started without network, opens $icon"
Xvfb "$display" -screen 0 1400x900x24 > /dev/null 2>&1 &
xvfb_pid=$!
sleep 2
container_id="$("$engine" run -d --network none --read-only --tmpfs /tmp --tmpfs /root \
    -e DISPLAY="$display" -e GSK_RENDERER=cairo -e LANG=C.UTF-8 \
    -v /tmp/.X11-unix:/tmp/.X11-unix:ro "$image_name" pinta "$icon")"
sleep 25
echo "container after 25 seconds: $("$engine" ps --filter "id=$container_id" --format '{{.Status}}')"
import -display "$display" -window root "$screenshot"
echo "screenshot: $(basename "$screenshot")"
echo "=== Pinta's output"
"$engine" logs "$container_id" 2>&1
"$engine" rm -f "$container_id" > /dev/null
kill "$xvfb_pid"
