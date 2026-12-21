"""Downloads the WoW Forever data tables the audit and the area list are built from (wago.tools, product wowf).

    python tools\\fetch_db.py <folder> [build]

The build defaults to the one the addon's lists were last checked against. `https://wago.tools/api/builds` lists
the builds there are (key "wowf").
"""
import sys
import urllib.request
from pathlib import Path

BUILD = "1.60.1.71427"
TABLES = ["AreaGroupMember", "AreaTable", "Criteria", "CriteriaTree", "CreatureType", "DungeonEncounter", "Item", "Map", "ItemEffect", "ItemSet", "ItemSetSpell", "ItemSparse",
          "ItemXItemEffect", "Spell", "SpellCastingRequirements", "SpellEffect", "SpellName", "WMOAreaTable"]


def main() -> int:
    folder = Path(sys.argv[1])
    build = sys.argv[2] if len(sys.argv) > 2 else BUILD
    folder.mkdir(parents=True, exist_ok=True)
    for table in TABLES:
        request = urllib.request.Request(f"https://wago.tools/db2/{table}/csv?build={build}", headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(request, timeout=300) as response:
            data = response.read()
        (folder / f"{table}.csv").write_bytes(data)
        print(f"{table}: {len(data):,} bytes")
    (folder / "BUILD.txt").write_text(build + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
