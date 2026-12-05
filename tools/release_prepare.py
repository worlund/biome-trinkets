"""Run by the release action: stamps the version into the .toc and builds the zip that is attached.

    python tools/release_prepare.py <version>

Writes dist/BiomeTrinkets-<version>.zip with one top-level folder, BiomeTrinkets, as the game expects it.
"""
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "addon" / "BiomeTrinkets"
TOC = SOURCE / "BiomeTrinkets.toc"


def main() -> int:
    if len(sys.argv) != 2 or not re.fullmatch(r"\d+\.\d+\.\d+(-[\w.]+)?", sys.argv[1]):
        print(__doc__)
        return 2
    version = sys.argv[1]
    text = TOC.read_bytes().decode("utf-8")
    stamped, count = re.subn(r"(?m)^## Version:[^\r\n]*", f"## Version: {version}", text)
    if count != 1:
        print(f"expected one '## Version:' line in {TOC.name}, found {count}")
        return 1
    TOC.write_bytes(stamped.encode("utf-8"))
    (ROOT / "dist").mkdir(exist_ok=True)
    target = ROOT / "dist" / f"BiomeTrinkets-{version}.zip"
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
        for file in sorted(SOURCE.iterdir()):
            archive.write(file, f"BiomeTrinkets/{file.name}")
    with zipfile.ZipFile(target) as archive:
        names = archive.namelist()
        bad = archive.testzip()
    print(f"{target.name}: {', '.join(names)}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
