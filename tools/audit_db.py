r"""Checks the addon against the game's own data tables: every biome area, and every equippable item.

    python tools\audit_db.py <folder with the tables> [-v]

Run fetch_db.py first. The addon itself is loaded (Lua 5.1) with the tables standing in for the client: an item's
tooltip is the text of the spells it carries, an area's name is the table's. What the addon then makes of each area
and item is compared with what the tables say. Exit code 1 if a biome area or a biome item differs.

It cannot check creature kinds the same way: the tables do not say which creatures an item's bonus is for, only
the item's text does. Those are listed for reading (-v lists every item recognised, too).
"""
import re
import sys
from pathlib import Path

from lupa import lua51

from gamedata import BIOME_GROUPS, LEFT_OUT, GameData

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "addon" / "BiomeTrinkets"

HARNESS = r"""
local game = ...
local function Widget()
  local w = { scripts = {} }
  function w:SetScript(name, fn) self.scripts[name] = fn end
  return setmetatable(w, { __index = function() return function() end end })
end
local frames = {}
function CreateFrame() local f = Widget() ; frames[#frames + 1] = f ; return f end
function issecretvalue() return false end
function hooksecurefunc() end
SlashCmdList = {}
function GetRealZoneText() return "" end
GetZoneText, GetSubZoneText, GetMinimapZoneText = GetRealZoneText, GetRealZoneText, GetRealZoneText
function IsInInstance() return false end
function GetInstanceInfo() return "" end
function InCombatLockdown() return false end
function GetInventoryItemID() return nil end
function UnitExists() return false end
C_Map = { GetAreaInfo = function(areaID) return game.area(areaID) end }
C_TooltipInfo = { GetItemByID = function(itemID)
  local lines = game.lines(itemID)
  if not lines then return nil end
  local data = { id = itemID, lines = {} }
  for i = 1, #lines do data.lines[i] = { leftText = lines[i] } end
  return data
end }
local ns = {}
for _, source in ipairs(game.sources) do assert(loadstring(source[2], "@" .. source[1]))("BiomeTrinkets", ns) end
for _, frame in ipairs(frames) do
  if frame.scripts.OnEvent then frame.scripts.OnEvent(frame, "ADDON_LOADED", "BiomeTrinkets") end
end
local listed = {}
for _, items in ipairs({ ns.BIOME_ITEMS, ns.PLACE_ITEMS, ns.KIND_ITEMS, ns.KNOWN_KIND_ITEMS or {}, ns.KIND_CONSUMABLES or {},
  ns.PLACE_CONSUMABLES or {} }) do
  for itemID in pairs(items) do listed[#listed + 1] = itemID end
end
for _, set in ipairs(ns.SETS) do
  for _, itemID in ipairs(set.pieces) do listed[#listed + 1] = itemID end
end
local function list(set) local out = {} ; for value in pairs(set or {}) do out[#out + 1] = value end ; table.sort(out) ; return table.concat(out, ",") end
return {
  item = function(itemID)
    local bonus = ns.Bonus(itemID)
    return list(bonus and bonus.biomes), list(bonus and bonus.kinds)
  end,
  place = function(name) return list(ns.PlaceBiomes(name)) end,
  biome_places = ns.BIOME_PLACES, place_items = ns.PLACE_ITEMS, sets = ns.SETS, kind_words = ns.KIND_WORDS,
  listed = listed, raids = ns.RAIDS, kind_names = ns.KIND_NAMES,
}
"""


def load_addon(game, lua, files=("Data.lua", "Areas.lua", "BiomeTrinkets.lua")):
    """The addon itself, running against the tables: an item's tooltip is its spells' text, an area's name the table's."""
    sources = lua.table_from([lua.table_from([name, (ADDON / name).read_text(encoding="utf-8")]) for name in files])
    bridge = lua.table_from({
        "sources": sources,
        "area": lambda area_id: game.areas.get(area_id),
        "lines": lambda item_id: lua.table_from(game.tooltip_lines(item_id)) if item_id in game.item_spells or item_id in game.item_stats else None,
    })
    return lua.eval("function(src, game) return assert(loadstring(src, '@harness'))(game) end")(HARNESS, bridge)


def key(name):
    return re.sub(r"[\s!-/:-@\[-`{-~]", "", re.sub(r"^the ", "", name.lower()))


def main() -> int:
    game = GameData(sys.argv[1])
    verbose = "-v" in sys.argv
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    addon = load_addon(game, lua)
    problems = 0
    print(f"game tables: build {game.build}")

    # --- biome areas -------------------------------------------------------------
    print("\n== biome areas")
    for group, biome in sorted(BIOME_GROUPS.items(), key=lambda kv: kv[1]):
        named = sorted({game.areas[a] for a in game.groups[group] if a in game.areas})
        unnamed = sorted(a for a in set(game.groups[group]) if a not in game.areas)
        missing = [name for name in named if biome not in addon.place(name).split(",")]
        mine = [str(p) for p in addon.biome_places[biome].values()]
        extra = [p for p in mine if key(p) not in {key(n) for n in named}]
        print(f"  {biome:9s} {len(named):3d} named areas, {len(unnamed):2d} with no name in the tables"
              f"{': ' + ', '.join(map(str, unnamed)) if unnamed and verbose else ''}")
        for name in missing:
            problems += 1
            print(f"      MISSING in the addon: {name}")
        for name in extra:
            problems += 1
            print(f"      IN THE ADDON ONLY: {name}")

    # --- biome items ---------------------------------------------------------------
    print("\n== items with a biome bonus (by the area list their spells need, or by their text)")
    text_rule = re.compile(r"\b(forest|grassland|marsh|swamp|wasteland|desert|snowy|mountainous|haunted|cavernous|underground|"
                           r"volcanic)\b[^.]*\bareas\b|strongholds and cities|stronghold or city|in swamps", re.I)
    count = 0
    for item_id in sorted(game.item_spells):
        if not game.equippable(item_id):
            continue
        by_group = game.biomes_by_group(game.item_spells[item_id])
        by_text = any(text_rule.search(game.text(s)) for s in game.item_spells[item_id])
        got = [b for b in addon.item(item_id)[0].split(",") if b]
        if not (by_group or by_text or got):
            continue
        count += 1
        ok = bool(got) and set(by_group) <= set(got)
        if not ok:
            problems += 1
        if verbose or not ok:
            print(f"  {'ok     ' if ok else 'PROBLEM'} {game.label(item_id)}: tables {by_group or '(text only)'}, addon {got or '-'}")
            if not ok:
                for spell_id in game.item_spells[item_id]:
                    if game.text(spell_id):
                        print(f"          {game.text(spell_id)[:200]}")
    print(f"  {count} items")

    # --- place items ---------------------------------------------------------------
    print("\n== items whose spells need a named place (worn items with a speed or damage bonus there)")
    mine = {int(i) for i in addon.place_items}
    bonus = re.compile(r"speed|damage taken|increases|reduces", re.I)
    for item_id in sorted(game.item_spells):
        if not game.equippable(item_id) or not game.obtainable(item_id):
            continue
        groups = game.other_groups(game.item_spells[item_id])
        texts = " ".join(game.text(s) for s in game.item_spells[item_id])
        if groups and bonus.search(texts) and re.search(r"\bin\b", texts):
            where = sorted({game.areas.get(a, f"#{a}") for g in groups for a in game.groups[g]})
            status = "ok     " if item_id in mine else "NOT LISTED"
            if verbose or item_id not in mine:
                print(f"  {status} {game.label(item_id)}: {', '.join(where)[:120]}\n          {texts[:160]}")

    # --- armour sets ---------------------------------------------------------------
    print("\n== armour sets whose bonus names a biome or a kind")
    mine = {str(s.name) for s in addon.sets.values()}
    kind_words = [str(w) for ws in addon.kind_words.values() for w in ws.values()]
    kind_rule = re.compile(r"\b(against|fighting|versus|vs|attacking|slaying|damage to|done to|as much)\b[^.]*\b(" +
                           "|".join(map(re.escape, kind_words)) + r")\b", re.I)
    for set_id, bonuses in sorted(game.set_spells.items()):
        for threshold, spell_id in bonuses:
            text = game.text(spell_id)
            if 1600 <= set_id < 2000 or re.search(r"\b(Form|Stance)\b", text):
                continue  # 16xx-19xx: sets of another game mode. Forms and stances are not places.
            if game.biomes_by_group([spell_id]) or text_rule.search(text) or kind_rule.search(text) \
                    or re.search(r"\b(speed|damage)\b[^.]*\bin (the )?[A-Z]", text):
                name = game.sets[set_id]["Name_lang"]
                gone = [p for p in game.set_pieces(set_id) if not game.obtainable(p)]
                status = "ok     " if name in mine else "left out: pieces nobody can have" if gone else "NOT LISTED"
                if verbose or name not in mine and not gone:
                    print(f"  {status} set {set_id} {name} ({threshold}): {text[:170]}")

    # --- items nobody can have --------------------------------------------------------
    print("\n== listed items that are not in this version of the game (ItemSent.csv, LEFT_OUT in gamedata.py)")
    if not game.sent_rows:
        print("  no ItemSent.csv: run sent_items.py")
    listed = {int(i) for i in addon.listed.values()}
    for item_id in sorted(listed):
        if not game.obtainable(item_id):
            problems += 1
            print(f"  PROBLEM {game.label(item_id)}: {LEFT_OUT.get(item_id, 'the server refuses it')}")
    print(f"  {len(listed)} listed items, {sum(i in game.item_names for i in listed)} with a name")

    # --- creature kinds --------------------------------------------------------------
    print("\n== items whose text names a kind of creature")
    broad = re.compile(r"\b(against|fighting|versus|vs\.?|attacking|slaying|damage to|done to|as much)\b[^.]*?\b([A-Z][a-z]+(?:-[a-z]+)?)\b")
    recognised, unknown = 0, {}
    for item_id in game.bonus_items():
        if not game.equippable(item_id):
            continue
        got = [k for k in addon.item(item_id)[1].split(",") if k]
        if got:
            recognised += 1
            if verbose:
                print(f"  {','.join(got):22s} {game.label(item_id)}")
        for spell_id in game.item_spells.get(item_id, []):
            for sentence in re.split(r"(?<!vs)\.", game.text(spell_id)):
                if re.search(r"\b(against|fighting|versus|vs|attacking|slaying|damage to|done to|as much)\b", sentence, re.I):
                    for word in re.findall(r"\b[A-Z][a-z]+(?:-[a-z]+)?\b", sentence[1:]):
                        if word.lower() not in kind_words and word.lower().rstrip("s") not in kind_words:
                            unknown.setdefault(word, set()).add(item_id)
    print(f"  {recognised} items recognised as stronger against a kind")
    print("  capitalised words in those sentences that are no kind the addon knows (read: is any a creature?):")
    for word, ids in sorted(unknown.items(), key=lambda kv: -len(kv[1])):
        print(f"      {word:16s} {len(ids):3d} items, e.g. {game.label(sorted(ids)[0])[:60]}")


    # --- raids -------------------------------------------------------------------------
    print("\n== raids (RAIDS in Data.lua against DungeonEncounter, AreaTable and the achievement criteria)")
    encounters = {int(r["ID"]): r for r in game.rows("DungeonEncounter")}
    area_rows = {int(r["ID"]): r for r in game.rows("AreaTable")}
    killed = set()
    if (game.folder / "Criteria.csv").exists():
        killed = {int(r["Asset"]) for r in game.rows("Criteria") if r["Type"] == "0"}  # "kill this creature"
    rooms = {}  # a room's name -> the areas it lies in, by the buildings' own table
    if (game.folder / "WMOAreaTable.csv").exists():
        for r in game.rows("WMOAreaTable"):
            rooms.setdefault(r["AreaName_lang"], set()).add(int(r["AreaTableID"]))
    for map_id, raid in sorted(addon.raids.items()):
        map_id = int(map_id)
        for room, area in (raid.rooms or {}).items():
            # The table may give the raid's own area for a room of a wing (The Undergrove's): no contradiction.
            inside = rooms.get(room, set()) - {0, int(raid.area)}
            if rooms and (room not in rooms or inside and inside != {int(area)}):
                problems += 1
                print(f"  PROBLEM {raid.name}: room {room} is listed in area {area}, the table has {sorted(rooms.get(room, []))}")
        listed = set()
        for boss in raid.bosses.values():
            enc = encounters.get(int(boss.id))
            listed.add(int(boss.id))
            if not enc or int(enc["MapID"]) != map_id or enc["Name_lang"] != boss.name:
                problems += 1
                print(f"  PROBLEM {raid.name}: {boss.id} {boss.name}: the table has {enc and (enc['Name_lang'], enc['MapID'])}")
            for kind in boss.kinds.values():
                if kind not in addon.kind_names:
                    problems += 1
                    print(f"  PROBLEM {boss.name}: kind {kind} is no kind the addon knows")
            area = boss.area or raid.area
            row = area_rows.get(int(area))
            if not row or int(row["ContinentID"]) != map_id and int(area) != int(raid.area):
                problems += 1
                print(f"  PROBLEM {boss.name}: area {area} is not in map {map_id}")
            for npc in boss.npcs.values():
                if killed and int(npc) not in killed and len(boss.npcs) == 1:
                    print(f"  note    {boss.name}: creature {npc} is in no kill criterion (fine for a fight of several)")
            for need in (boss.after or {}).values() if boss.after else []:
                if int(need) not in {int(b.id) for b in raid.bosses.values()}:
                    problems += 1
                    print(f"  PROBLEM {boss.name}: waits for {need}, which is no boss of {raid.name}")
        for enc_id, enc in sorted(encounters.items()):
            if int(enc["MapID"]) == map_id and enc_id not in listed:
                problems += 1
                print(f"  MISSING in {raid.name}: {enc_id} {enc['Name_lang']}")
        print(f"  {raid.name}: {len(listed)} bosses")
    print(f"\n{problems} problems" if problems else "\nno problems: the addon's biome areas and biome items agree with the game tables")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
