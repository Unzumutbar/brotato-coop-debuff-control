"""Packs the mod into Local-CoopDebuffControl.zip (the layout Brotato's mod loader expects).

Usage: python build.py [output.zip]
"""
import os
import sys
import zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(ROOT, "mods-unpacked")


def main() -> None:
    output = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "Local-CoopDebuffControl.zip")
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for folder, _, files in os.walk(SOURCE):
            for name in sorted(files):
                path = os.path.join(folder, name)
                archive.write(path, os.path.relpath(path, ROOT).replace(os.sep, "/"))
    print(f"Wrote {output}")


if __name__ == "__main__":
    main()
