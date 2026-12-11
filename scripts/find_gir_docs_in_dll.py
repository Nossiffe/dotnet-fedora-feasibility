"""Look for the documentation text of a GIR file inside a .NET DLL.

Usage: python3 find_gir_docs_in_dll.py <file.gir> <file.dll>

GirCore generates C# code from GIR files. The GIR files also have the documentation of the C
library. This script takes the first 40 characters of each documentation text of the GIR file
(texts of at least 30 characters) and looks for them in the DLL, in UTF-8 and in UTF-16.
"""

import re
import sys

MINIMUM_LENGTH = 30
PHRASE_LENGTH = 40


def documentation_phrases(gir_path):
    with open(gir_path, encoding="utf-8") as gir_file:
        gir = gir_file.read()

    phrases = []

    for text in re.findall(r'<doc xml:space="preserve"[^>]*>([^<]+)', gir):
        phrase = text.split("\n")[0][:PHRASE_LENGTH]

        if len(phrase) >= MINIMUM_LENGTH:
            phrases.append(phrase)

    return phrases


def main():
    gir_path = sys.argv[1]
    dll_path = sys.argv[2]

    with open(dll_path, "rb") as dll_file:
        dll = dll_file.read()

    phrases = documentation_phrases(gir_path)
    found = []

    for phrase in phrases:
        if phrase.encode() in dll or phrase.encode("utf-16-le") in dll:
            found.append(phrase)

    print(f"{len(phrases)} documentation phrases from {gir_path}, {len(found)} found in {dll_path}")

    for phrase in found[:10]:
        print(f"    found: {phrase}")


if __name__ == "__main__":
    main()
