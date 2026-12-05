"""The WoW Forever data tables (see fetch_db.py), read once, for gen_areas.py and audit_db.py."""
import csv
import re
from collections import defaultdict
from pathlib import Path

csv.field_size_limit(10**9)

# AreaGroup -> biome. Checked on build 1.60.1.71309: every item whose text names a biome and whose spells need an
# area group needs the group listed here for that biome.
BIOME_GROUPS = {9161: "forest", 9162: "marsh", 9163: "wasteland", 9164: "snowy", 9165: "mountain", 9202: "haunted",
                9203: "volcanic", 9324: "cavern", 9326: "city", 9097: "desert"}

INVENTORY = {1: "Head", 2: "Neck", 3: "Shoulder", 4: "Shirt", 5: "Chest", 6: "Waist", 7: "Legs", 8: "Feet", 9: "Wrist",
             10: "Hands", 11: "Finger", 12: "Trinket", 13: "One-Hand", 14: "Shield", 15: "Ranged", 16: "Back",
             17: "Two-Hand", 20: "Robe", 21: "Main Hand", 22: "Off Hand", 23: "Held", 25: "Thrown", 26: "Ranged",
             28: "Relic"}


class GameData:
    def __init__(self, folder):
        self.folder = Path(folder)
        self.build = (self.folder / "BUILD.txt").read_text(encoding="utf-8").strip() if (self.folder / "BUILD.txt").exists() else "?"
        self.spells = {int(r["ID"]): r for r in self.rows("Spell")}
        self.spell_names = {int(r["ID"]): r["Name_lang"] for r in self.rows("SpellName")}
        self.areas = {int(r["ID"]): r["AreaName_lang"] for r in self.rows("AreaTable")}
        self.groups = defaultdict(list)
        for r in self.rows("AreaGroupMember"):
            self.groups[int(r["AreaGroupID"])].append(int(r["AreaID"]))
        self.required = {int(r["SpellID"]): int(r["RequiredAreasID"])
                         for r in self.rows("SpellCastingRequirements") if int(r["RequiredAreasID"])}
        self.triggers = defaultdict(set)
        for r in self.rows("SpellEffect"):
            if int(r["EffectTriggerSpell"]):
                self.triggers[int(r["SpellID"])].add(int(r["EffectTriggerSpell"]))
        effects = {int(r["ID"]): r for r in self.rows("ItemEffect")}
        self.item_spells = defaultdict(list)
        for r in self.rows("ItemXItemEffect"):
            effect = effects.get(int(r["ItemEffectID"]))
            if effect and int(effect["SpellID"]):
                self.item_spells[int(r["ItemID"])].append(int(effect["SpellID"]))
        self.items = {int(r["ID"]): r for r in self.rows("Item")}
        self.item_names = {int(r["ID"]): r["Display_lang"] for r in self.rows("ItemSparse")}
        self.sets = {int(r["ID"]): r for r in self.rows("ItemSet")}
        self.set_spells = defaultdict(list)
        for r in self.rows("ItemSetSpell"):
            self.set_spells[int(r["ItemSetID"])].append((int(r["Threshold"]), int(r["SpellID"])))

    def rows(self, name):
        with open(self.folder / f"{name}.csv", encoding="utf-8", newline="") as handle:
            yield from csv.DictReader(handle)

    def text(self, spell_id):
        r = self.spells.get(spell_id)
        return ((r["Description_lang"] or "") + " " + (r["AuraDescription_lang"] or "")).strip() if r else ""

    def tooltip_lines(self, item_id):
        """Roughly what the item's tooltip says: one line per spell it carries."""
        lines = [self.label(item_id)]
        for spell_id in self.item_spells.get(item_id, []):
            r = self.spells.get(spell_id)
            if r and r["Description_lang"]:
                lines.append("Equip: " + re.sub(r"\s+", " ", r["Description_lang"]))
        return lines

    def reach(self, spell_ids):
        """The spells and everything they trigger, two steps deep."""
        seen = set(spell_ids)
        frontier = set(spell_ids)
        for _ in range(2):
            frontier = {t for s in frontier for t in self.triggers.get(s, ())} - seen
            seen |= frontier
        return seen

    def equippable(self, item_id):
        row = self.items.get(item_id)
        return row is not None and int(row["InventoryType"]) not in (0, 18, 24, 27)  # not bags, ammo, quivers

    def label(self, item_id):
        row = self.items.get(item_id)
        slot = INVENTORY.get(int(row["InventoryType"]), row["InventoryType"]) if row else "?"
        name = self.item_names.get(item_id)
        if not name:  # an item this build only has through a hotfix: its spells' names are the nearest thing
            name = "/".join(sorted({self.spell_names.get(s, "?") for s in self.item_spells.get(item_id, [])}))[:50] + " (spell name)"
        return f"{item_id} {name} [{slot}]"

    def biomes_by_group(self, spell_ids):
        return sorted({BIOME_GROUPS[self.required[s]] for s in self.reach(spell_ids) if self.required.get(s) in BIOME_GROUPS})

    def other_groups(self, spell_ids):
        return sorted({self.required[s] for s in self.reach(spell_ids) if s in self.required and self.required[s] not in BIOME_GROUPS})

    def set_pieces(self, set_id):
        row = self.sets[set_id]
        return [int(row[f"ItemID_{i}"]) for i in range(17) if row.get(f"ItemID_{i}") not in (None, "", "0")]
