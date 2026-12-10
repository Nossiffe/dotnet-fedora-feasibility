"""Find the PNG images of one folder that are also in another folder.

Usage: python3 compare_png_images.py <folder to check> <reference folder> [<reference name>]

Two images are the same if they have the same size and the same RGBA pixels, even when the PNG
files are different (other compression or metadata). The script also says when the files are
identical byte for byte. It needs Pillow.
"""

import hashlib
import sys
from pathlib import Path

from PIL import Image


def file_hash(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def pixels_hash(path):
    image = Image.open(path).convert("RGBA")
    pixels = hashlib.sha256(image.tobytes()).hexdigest()

    return f"{image.size[0]}x{image.size[1]} {pixels}"


def index_reference(folder):
    by_file = {}
    by_pixels = {}

    for path in sorted(Path(folder).rglob("*.png")):
        by_file.setdefault(file_hash(path), path)
        by_pixels.setdefault(pixels_hash(path), path)

    return by_file, by_pixels


def main():
    checked_folder = Path(sys.argv[1])
    reference_folder = Path(sys.argv[2])
    reference_name = sys.argv[3] if len(sys.argv) > 3 else str(reference_folder)

    reference_by_file, reference_by_pixels = index_reference(reference_folder)
    checked = 0
    same_file = 0
    same_pixels = 0

    for path in sorted(checked_folder.rglob("*.png")):
        checked += 1
        relative_path = path.relative_to(checked_folder)
        image_file_hash = file_hash(path)

        if image_file_hash in reference_by_file:
            same_file += 1
            match = reference_by_file[image_file_hash].relative_to(reference_folder)
            print(f"same file    {relative_path} = {match}")

            continue

        image_pixels_hash = pixels_hash(path)

        if image_pixels_hash in reference_by_pixels:
            same_pixels += 1
            match = reference_by_pixels[image_pixels_hash].relative_to(reference_folder)
            print(f"same pixels  {relative_path} = {match}")

    print(
        f"{checked} PNG files checked. Also in {reference_name}: {same_file + same_pixels} "
        f"({same_file} identical files, {same_pixels} with the same pixels only)"
    )


if __name__ == "__main__":
    main()
