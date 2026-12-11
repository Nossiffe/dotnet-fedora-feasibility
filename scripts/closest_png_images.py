"""For each PNG image of one folder, find the closest image of the same size in another folder.

Usage: python3 closest_png_images.py <folder to check> <reference folder> [<lines to show>]

The score is the part of the pixels that are different (RGBA, alpha included): 0% means the same
image. A small score can mean a modified copy. The script shows the closest pairs first. It needs
Pillow.
"""

import sys
from pathlib import Path

from PIL import Image, ImageChops


def load(path):
    return Image.open(path).convert("RGBA")


def different_pixels(first, second):
    difference = ImageChops.difference(first, second).tobytes()
    pixel_count = first.size[0] * first.size[1]
    same_pixels = 0

    for start in range(0, len(difference), 4):
        if difference[start:start + 4] == b"\0\0\0\0":
            same_pixels += 1

    return 1 - same_pixels / pixel_count


def load_reference(folder):
    images_by_size = {}

    for path in sorted(Path(folder).rglob("*.png")):
        image = load(path)
        images_by_size.setdefault(image.size, []).append((path, image))

    return images_by_size


def main():
    checked_folder = Path(sys.argv[1])
    reference_folder = Path(sys.argv[2])
    lines_to_show = int(sys.argv[3]) if len(sys.argv) > 3 else 10

    reference = load_reference(reference_folder)
    results = []
    checked = 0

    for path in sorted(checked_folder.rglob("*.png")):
        image = load(path)
        candidates = reference.get(image.size, [])

        if not candidates:
            continue

        checked += 1
        score, closest = min((different_pixels(image, other), other_path) for other_path, other in candidates)
        results.append((score, path.relative_to(checked_folder), closest.relative_to(reference_folder)))

    results.sort()
    print(f"{checked} PNG files with a reference image of the same size. The closest ones:")

    for score, path, closest in results[:lines_to_show]:
        print(f"{score:6.1%}  {path}  ~  {closest}")


if __name__ == "__main__":
    main()
