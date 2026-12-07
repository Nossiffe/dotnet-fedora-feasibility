#!/usr/bin/env python3
"""Reads the license metadata of every .nupkg found under a directory.

For each package, reports how the license is declared in its .nuspec:
  - expression : <license type="expression">SPDX</license>
  - file       : <license type="file">path</license> (license text shipped in the package)
  - url        : only the deprecated <licenseUrl>
  - none       : nothing at all

Usage: nuget_licenses.py <directory> [--csv output.csv]
"""

import argparse
import csv
import re
import sys
import zipfile
from collections import Counter
from pathlib import Path
from xml.etree import ElementTree

DEPRECATED_LICENSE_URL = "https://aka.ms/deprecateLicenseUrl"
NUGET_LICENSE_URL_PREFIX = "https://licenses.nuget.org/"


def find_child(element, local_name):
    for child in element.iter():
        if child.tag.split("}")[-1] == local_name:
            return child

    return None


def read_nuspec(package_path):
    with zipfile.ZipFile(package_path) as archive:
        nuspec_names = [name for name in archive.namelist() if name.endswith(".nuspec") and "/" not in name]

        if not nuspec_names:
            return None

        return ElementTree.fromstring(archive.read(nuspec_names[0]))


def classify_license(metadata):
    license_element = find_child(metadata, "license")
    license_url_element = find_child(metadata, "licenseUrl")
    license_url = (license_url_element.text or "").strip() if license_url_element is not None else ""

    if license_element is not None:
        license_type = license_element.get("type", "")
        license_value = (license_element.text or "").strip()

        if license_type == "expression":
            return "expression", license_value

        if license_type == "file":
            return "file", license_value

    if license_url and license_url != DEPRECATED_LICENSE_URL:
        if license_url.startswith(NUGET_LICENSE_URL_PREFIX):
            return "expression", license_url.removeprefix(NUGET_LICENSE_URL_PREFIX)

        return "url", license_url

    return "none", ""


def describe_package(package_path):
    nuspec = read_nuspec(package_path)

    if nuspec is None:
        return None

    metadata = find_child(nuspec, "metadata")
    package_id = (find_child(metadata, "id").text or "").strip()
    version = (find_child(metadata, "version").text or "").strip()
    repository = find_child(metadata, "repository")
    repository_url = repository.get("url", "") if repository is not None else ""
    repository_commit = repository.get("commit", "") if repository is not None else ""
    kind, value = classify_license(metadata)

    return {
        "id": package_id,
        "version": version,
        "license_kind": kind,
        "license_value": value,
        "repository_url": repository_url,
        "repository_commit": repository_commit,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("directory")
    parser.add_argument("--csv")
    arguments = parser.parse_args()

    packages = []

    for package_path in sorted(Path(arguments.directory).rglob("*.nupkg")):
        description = describe_package(package_path)

        if description is not None:
            packages.append(description)

    kinds = Counter(package["license_kind"] for package in packages)
    expressions = Counter(package["license_value"] for package in packages if package["license_kind"] == "expression")
    with_repository_commit = sum(1 for package in packages if package["repository_commit"])

    print(f"packages: {len(packages)}")

    for kind in ("expression", "file", "url", "none"):
        print(f"  {kind:<10} {kinds.get(kind, 0):>4}  ({100 * kinds.get(kind, 0) / max(len(packages), 1):.0f} %)")

    print(f"with <repository commit>: {with_repository_commit} ({100 * with_repository_commit / max(len(packages), 1):.0f} %)")
    print("SPDX expressions:")

    for expression, count in expressions.most_common():
        print(f"  {count:>4}  {expression}")

    print("not machine-readable (file / url / none):")

    for package in packages:
        if package["license_kind"] != "expression":
            print(f"  {package['id']} {package['version']}: {package['license_kind']} {package['license_value']}")

    if arguments.csv:
        with open(arguments.csv, "w", newline="") as csv_file:
            writer = csv.DictWriter(csv_file, fieldnames=list(packages[0].keys()))
            writer.writeheader()
            writer.writerows(packages)

    return 0


if __name__ == "__main__":
    sys.exit(main())
