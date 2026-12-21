r"""Reads which items the game's server has sent to this machine's client, and which it refused, into ItemSent.csv.

    python tools\sent_items.py <the game's _forever_ folder> <folder with the tables>

Most new items come by hotfix, so the downloaded tables have no name, stats or classes for them. The client keeps
what it was sent in Cache\ADB\<locale>\DBCache.bin (read only here). An item it asked for and was refused does not
exist for players. Only items this client has met are in it: run it again after playing. What an earlier run found
is kept (the client empties its cache with a new build), and a newer answer replaces an older one.
"""
import csv
import struct
import sys
from pathlib import Path

from gamedata import SENT_FIELDS, GameData

ITEM_SPARSE = 0x919BE54E  # the table's hash
SENT, REFUSED = 1, 3      # a record's status
STATS_AT, CLASSES_AT = 116, 282  # in a record, after its five texts. main() checks them against ItemSparse.csv


def records(data):
    """(record ID, status, bytes) of every ItemSparse record, oldest first."""
    if data[:4] != b"XFTH":
        raise SystemExit("not a hotfix cache")
    at = 44
    while at + 32 <= len(data):
        if data[at:at + 4] != b"XFTH":
            raise SystemExit(f"the cache's layout has changed (at byte {at})")
        table, record, size, status = struct.unpack_from("<IIII", data, at + 16)
        at += 32
        if table == ITEM_SPARSE:
            yield record, status & 255, data[at:at + size]
        at += size


def decode(record):
    texts, at = [], 0
    for _ in range(5):  # description, three other names, the name
        end = record.index(0, at)
        texts.append(record[at:end].decode("utf-8", "replace"))
        at = end + 1
    stats = struct.unpack_from("<10i", record, at + STATS_AT)
    return texts[4], struct.unpack_from("<h", record, at + CLASSES_AT)[0], [s for s in stats if s > 0]


def main() -> int:
    game_folder, tables = Path(sys.argv[1]), Path(sys.argv[2])
    game = GameData(tables)
    items = {i: dict(row) for i, row in game.sent_rows.items()}
    before = len(items)
    for path in sorted(game_folder.glob("Cache/ADB/*/DBCache.bin")):
        for item_id, status, record in records(path.read_bytes()):
            if status == SENT:
                name, classes, stats = decode(record)
                items[item_id] = {"ID": item_id, "Sent": 1, "Name": name, "AllowableClass": classes,
                                  "Stats": " ".join(map(str, stats))}
            elif status == REFUSED:
                items[item_id] = {"ID": item_id, "Sent": 0, "Name": "", "AllowableClass": -1, "Stats": ""}
    if not items:
        raise SystemExit("no hotfix cache found: start the game once")
    # Items both in the tables and sent: the same classes in each, or the layout has changed.
    both = [(r, items[int(r["ID"])]) for r in game.rows("ItemSparse") if int(items.get(int(r["ID"]), {"Sent": 0})["Sent"])]
    same = sum(int(r["AllowableClass"]) == int(row["AllowableClass"]) for r, row in both)
    if same < 0.95 * len(both):
        raise SystemExit(f"the records' layout has changed: {same} of {len(both)} items have the tables' classes")
    with open(tables / "ItemSent.csv", "w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, SENT_FIELDS)
        writer.writeheader()
        writer.writerows(items[i] for i in sorted(items))
    named = {int(r["ID"]) for r in game.rows("ItemSparse")}
    unknown = [i for i in game.items if i >= 249000 and game.equippable(i) and i not in named and i not in items]
    print(f"ItemSent.csv: {sum(int(r['Sent']) for r in items.values())} items sent, "
          f"{sum(not int(r['Sent']) for r in items.values())} refused ({len(items) - before} new); "
          f"{same} of {len(both)} agree with the tables; {len(unknown)} new worn items never met")
    return 0


if __name__ == "__main__":
    sys.exit(main())
