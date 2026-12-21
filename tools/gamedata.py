"""The WoW Forever data tables (see fetch_db.py), read once, for gen_areas.py, audit_db.py and sent_items.py."""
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

# Item stats against a kind of creature, in the client's words (GlobalStrings, ITEM_MOD_*_VS_*).
VERSUS = ["Humanoids", "Elementals", "Demons", "Undead", "Dragonkin", "Giants", "Beasts", "Mechanical"]
VERSUS_STATS = {125 + i: f"Attack Power Vs {kind}" for i, kind in enumerate(VERSUS)}
VERSUS_STATS.update({133 + i: f"Spell Damage Vs {kind}" for i, kind in enumerate(VERSUS)})

SENT_FIELDS = ["ID", "Sent", "Name", "AllowableClass", "Stats"]  # ItemSent.csv, by sent_items.py

# In the tables, but not to be had in this version of the game (2026-12-21). Items the server refuses are left out
# without being named here.
SCOURGE, NAXXRAMAS, MOLTEN_CORE = "the Scourge Invasion has not come", "Naxxramas is not open", "Molten Core is not open"
LEFT_OUT = {
    3278: "a test item", 8708: "lasts an hour, nothing gives it", 17733: "an old copy of 17943, nothing gives it",
    18715: MOLTEN_CORE, 20487: "marked as removed", 23206: NAXXRAMAS, 23207: NAXXRAMAS,
    23078: SCOURGE, 23081: SCOURGE, 23082: SCOURGE, 23084: SCOURGE, 23122: SCOURGE, 23123: SCOURGE,
    273590: "its formula is another game mode's",
}
# Classes the item does not name, but the only quest that gives it does.
QUEST_CLASSES = {20620: 2}  # Holy Mightstone: Forging the Mightstone, a paladin's quest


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
        self.classes, self.item_stats = {}, {}
        for r in self.rows("ItemSparse"):
            self.classes[int(r["ID"])] = int(r["AllowableClass"])
            self.item_stats[int(r["ID"])] = [int(r[f"StatModifier_bonusStat_{i}"]) for i in range(10)]
        self.sent_rows = {}
        if (self.folder / "ItemSent.csv").exists():
            self.sent_rows = {int(r["ID"]): r for r in self.rows("ItemSent")}
        self.refused = {i for i, r in self.sent_rows.items() if r["Sent"] == "0"}
        for item_id, r in self.sent_rows.items():
            if r["Sent"] == "1":
                self.item_names[item_id] = r["Name"]
                self.classes[item_id] = int(r["AllowableClass"])
                self.item_stats[item_id] = [int(s) for s in r["Stats"].split()]
        self.item_stats = {i: [s for s in stats if s in VERSUS_STATS] for i, stats in self.item_stats.items()}
        self.item_stats = {i: stats for i, stats in self.item_stats.items() if stats}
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
        lines += [f"+1 {VERSUS_STATS[stat]}" for stat in self.item_stats.get(item_id, [])]
        return lines

    def bonus_items(self):
        """Every item with a spell or a stat against a kind of creature."""
        return sorted(set(self.item_spells) | set(self.item_stats))

    def obtainable(self, item_id):
        """Not refused by the server, not left out above, and not another game mode's (2xxxxx) unless it was sent."""
        if item_id in self.refused or item_id in LEFT_OUT:
            return False
        return not 200000 <= item_id < 249000 or item_id in self.sent_rows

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
