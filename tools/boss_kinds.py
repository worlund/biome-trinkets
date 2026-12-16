r"""Checks each raid boss's kinds (RAIDS in Data.lua) against what the game says its creatures are.

    python tools\boss_kinds.py <creaturecache.wdb>   the client's own cache: Cache\WDB\<locale>\creaturecache.wdb
    python tools\boss_kinds.py --wowhead             Wowhead's WoW Forever data (built from what clients receive)

The client keeps every creature it has met in its cache, with the creature type the server sent; the cache is
written when the game closes. A boss not met yet is reported as such. Exit code 1 if a kind differs.
Only creature types are checked: kinds such as Trolls or Furbolg are not types, and neither source has them.
"""
import json
import struct
import sys
import time
import urllib.request
from pathlib import Path

from lupa import lua51

ROOT = Path(__file__).resolve().parent.parent
TYPES = {1: "beast", 2: "dragonkin", 3: "demon", 4: "elemental", 5: "giant", 6: "undead", 7: "humanoid",
         9: "mechanical"}


def read_cache(path):
    """creature ID -> (name, type number). Layout of build 1.60.1.71427 (record version 4)."""
    data = Path(path).read_bytes()
    magic, build = struct.unpack_from("<4sI", data, 0)
    if magic != b"BOMW":
        raise SystemExit(f"{path}: not a creature cache")
    out, offset = {}, 24
    while offset + 8 <= len(data):
        creature, size = struct.unpack_from("<II", data, offset)
        if size == 0:
            break
        record = data[offset + 8:offset + 8 + size]
        offset += 8 + size
        bits = int.from_bytes(record[:15], "big")  # 29 bits of title lengths, then 4 x (name, alt name) lengths
        lengths = [(bits >> (120 - 29 - 11 * (i + 1))) & 0x7FF for i in range(8)]
        position = 15
        name = record[position:position + lengths[0]].rstrip(b"\0").decode("utf-8", "replace")
        position += sum(lengths)
        out[creature] = (name, record[position + 12])  # after two flag words and four more bytes
    print(f"creature cache of build {build}: {len(out)} creatures")
    return out


def read_wowhead(ids):
    """creature ID -> (name, type number), from Wowhead's tooltips for WoW Forever."""
    out = {}
    for creature in ids:
        request = urllib.request.Request(f"https://nether.wowhead.com/forever/tooltip/npc/{creature}",
                                         headers={"User-Agent": "Mozilla/5.0"})
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                data = json.loads(response.read())
        except OSError:
            continue
        tip = data.get("tooltip", "")
        number = next((n for n, kind in TYPES.items() if f">{kind.capitalize()} (" in tip or f" {kind.capitalize()} (" in tip), None)
        out[creature] = (data.get("name", "?"), number)
        time.sleep(0.25)
    print(f"Wowhead (WoW Forever): {len(out)} of {len(ids)} creatures found")
    return out


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    ns = lua.eval("function(src) local ns = {} ; assert(loadstring(src))('BiomeTrinkets', ns) ; return ns end")(
        (ROOT / "addon" / "BiomeTrinkets" / "Data.lua").read_text(encoding="utf-8"))
    bosses = [(raid.name, boss) for _, raid in sorted(ns.RAIDS.items()) for boss in raid.bosses.values()]
    ids = [int(npc) for _, boss in bosses for npc in boss.npcs.values()]
    known = read_wowhead(ids) if sys.argv[1] == "--wowhead" else read_cache(sys.argv[1])

    wrong = 0
    for raid, boss in bosses:
        listed = {str(k) for k in boss.kinds.values() if str(k) in TYPES.values()}
        found, missing = set(), []
        for npc in boss.npcs.values():
            entry = known.get(int(npc))
            if entry is None or entry[1] is None:
                missing.append(str(npc))
            else:
                found.add(TYPES.get(entry[1], f"type {entry[1]}"))
        if missing and not found:
            print(f"  not met  {raid}: {boss.name} (creatures {', '.join(missing)})")
            continue
        ok = found == listed or (missing and found <= listed)
        wrong += not ok
        print(f"  {'ok     ' if ok else 'DIFFERS'}  {raid}: {boss.name}: listed {sorted(listed)}, game {sorted(found)}"
              + (f", not met: {', '.join(missing)}" if missing else ""))
    print("\nevery kind met agrees" if not wrong else f"\n{wrong} bosses differ")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
