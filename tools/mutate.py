"""Proves the test bites: each change below breaks the addon on purpose, and the test must then fail.

    python tools\\mutate.py
"""
import sys
from pathlib import Path

from lupa import lua51

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "addon" / "BiomeTrinkets"
FILES = ("Data.lua", "Areas.lua", "BiomeTrinkets.lua", "Options.lua", "Setups.lua")

# (what breaks, file, text to change, what it becomes)
MUTATIONS = [
    ("mark made on a protected button in combat", "BiomeTrinkets.lua",
     b"if button.IsProtected and button:IsProtected() and InCombatLockdown and InCombatLockdown() then",
     b"if false then"),
    ("hidden values looked at", "BiomeTrinkets.lua",
     b"if issecretvalue and issecretvalue(value) then return nil end", b""),
    ("other names for a place ignored", "BiomeTrinkets.lua", b"placeBiomes[Key(alias)] = placeBiomes[Key(place)]", b""),
    ("'The' not dropped from a place name", "BiomeTrinkets.lua", b':gsub("^the ", "")', b""),
    ("subzone not read", "BiomeTrinkets.lua", b"add(GetSubZoneText())\n  add(GetMinimapZoneText())", b""),
    ("instance name not read", "BiomeTrinkets.lua",
     b"  if inside then add((GetInstanceInfo())) end\n", b""),
    ("place items ignored", "BiomeTrinkets.lua", b"if places[key] then return true end", b""),
    ("an item's bonus elsewhere marked too", "BiomeTrinkets.lua",
     b"SetMark(button, type(item) == \"table\" and Works(item.id) == true)",
     b"SetMark(button, type(item) == \"table\" and Works(item.id) ~= nil)"),
    ("lists not re-marked after the menu redraws them", "BiomeTrinkets.lua",
     b'after("ShowItemMenu", function() MarkList(menu.itemMenu) end)', b""),
    ("tooltip of an unlisted item not read", "BiomeTrinkets.lua", b"local read = ScanTooltip(id)", b"local read = false"),
    ("'area' taken for 'areas'", "BiomeTrinkets.lua", b'if HasWord(text, "areas") then', b'if text:find("area") then'),
    ("tooltip line ignores its setting", "BiomeTrinkets.lua", b"if not (db and db.tooltip) or", b"if"),
    ("a friendly target counts as the enemy", "BiomeTrinkets.lua",
     b' and Plain(UnitCanAttack("player", "target")) then', b" then"),
    ("the dungeon's kind not used", "BiomeTrinkets.lua",
     b'for kind in pairs(EffectiveSet("places", key, "kinds")) do says[kind] = "place" end', b""),
    ("the target's tooltip not tried", "BiomeTrinkets.lua", b"kind = TooltipKind()", b"kind = nil"),
    ("the target's name read as its kind", "BiomeTrinkets.lua",
     b'if index > 1 and HasWord(text, "level") then', b"if true then"),
    ("the kind's number ignored", "BiomeTrinkets.lua", b"ns.KIND_IDS[id] or ", b""),
    ("any mention of a kind in an item's tooltip counts", "BiomeTrinkets.lua",
     b"local versus = false", b"local versus = true"),
    ("a new target not noticed", "BiomeTrinkets.lua", b'"PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED",', b'"PLAYER_REGEN_ENABLED",'),
    ("an item's bonus against a kind ignored", "BiomeTrinkets.lua", b"if kinds[kind] then return true, kindSource[kind] end", b""),
    ("a Troll's name not read", "BiomeTrinkets.lua",
     b'if HasWord(lower, word) then now[narrow], from[narrow] = true, "target" end', b""),
    ("the place not asked about Trolls for a Humanoid", "BiomeTrinkets.lua",
     b"if known and not now[narrow] and says[narrow] then now[narrow], from[narrow] = true, says[narrow] end", b""),
    ("a Beast can be a Troll", "BiomeTrinkets.lua", b'      if not known or wide == kind or wide == "any" then', b"      if true then"),
    ("areas not named by their ID", "BiomeTrinkets.lua", b"    NameAreas()\n", b""),
    ("a biome named without 'areas' missed", "BiomeTrinkets.lua", b"if not has[biome] and text:find(phrase, 1, true) then", b"if false then"),
    ("a kind in another sentence counts", "BiomeTrinkets.lua", b'gmatch("[^%.]+")', b'gmatch(".+")'),
    ("a set's bonus given for one piece", "BiomeTrinkets.lua",
     b"if worn and (wornPieces[worn] or 0) >= worn.need then", b"if worn then"),
    ("a set's places given for one piece", "BiomeTrinkets.lua",
     b"if set and (wornPieces[set] or 0) >= set.need then return set end", b"if set then return set end"),
    ("worn set pieces not counted", "BiomeTrinkets.lua", b"  ReadWorn()\n  ReadPlace()", b"  ReadPlace()"),
    ("a kind of any type needs a Humanoid", "BiomeTrinkets.lua", b' or wide == "any" then', b" then"),
    ("an item's kinds read as its biomes", "BiomeTrinkets.lua",
     b"    listed = ns.KIND_ITEMS[id] or", b"    listed = ns.BIOME_ITEMS[id] or ns.KIND_ITEMS[id] or"),
    ("your own mappings not laid over the lists", "BiomeTrinkets.lua", b"set[value] = on and true or nil", b""),
    ("a mapping equal to the lists kept anyway", "BiomeTrinkets.lua",
     b"if now == base then own[field][value] = nil else own[field][value] = now end", b"own[field][value] = now"),
    ("an emptied mapping left behind", "BiomeTrinkets.lua",
     b"if not next(own.biomes or {}) and not next(own.kinds or {}) then own = nil end", b""),
    ("enemy bonuses cannot be turned off", "BiomeTrinkets.lua", b"local against = (db and db.creature) and", b"local against = true and"),
    ("marks already drawn keep the old style", "BiomeTrinkets.lua", b"for _, mark in ipairs(marks) do Style(mark) end", b""),
    ("the border has no backing", "BiomeTrinkets.lua", b'back:SetShown(style == "border")', b"back:SetShown(false)"),
    ("brackets not drawn", "BiomeTrinkets.lua", b'bar:SetShown(style == "brackets")', b"bar:SetShown(false)"),
    ("a hidden mark pulses", "BiomeTrinkets.lua", b"if db.pulse and mark:IsShown() then", b"if db.pulse then"),
    ("pulse never stops", "BiomeTrinkets.lua", b"    mark.pulse:Stop()\n", b""),
    ("a faded mark stays faded", "BiomeTrinkets.lua", b"    mark:SetAlpha(1)\n", b""),
    ("the glow ignores the size", "BiomeTrinkets.lua", b"or (size - 2) * 0.5", b"or 0"),
    ("the glow spreads off the icon with the size", "BiomeTrinkets.lua", b"glow:SetSize(width * HALO, width * HALO)", b"glow:SetSize(width * (HALO + size * 0.1), width * (HALO + size * 0.1))"),
    ("the dashes stand still", "BiomeTrinkets.lua", b"mark.travel = (mark.travel + elapsed * DASH_SPEED) % (mark.side * 4)", b"mark.travel = mark.travel % (mark.side * 4)"),
    ("a dash stops at the corner", "BiomeTrinkets.lua", b"Stretch(mark, mark.dashes[piece + 2], (on + 1) % 4 + 1, 0, over, thick, 1)", b"Stretch(mark, mark.dashes[piece + 2], (on + 1) % 4 + 1, 0, 0, thick, 1)"),
    ("dashes keep marching under another style", "BiomeTrinkets.lua", b'    mark:SetScript("OnUpdate", nil)\n', b""),
    ("dashes left on screen under another style", "BiomeTrinkets.lua", b"    dash:Hide()\n", b""),
    ("the preview carries no mark", "Options.lua", b"    ns.Preview(sample)\n", b""),
    ("any size accepted", "BiomeTrinkets.lua", b"math.min(ns.MAX_SIZE, math.floor(db.size))", b"math.min(99, math.floor(db.size))"),
    ("a 'no' read from an item still loading is kept", "BiomeTrinkets.lua", b"if whole then scanned[itemID] = read end", b"scanned[itemID] = read"),
    ("hidden text counts as the whole text", "BiomeTrinkets.lua",
     b"if issecretvalue and issecretvalue(line.leftText) then whole = false end", b""),
    ("an item's text arriving is not listened for", "BiomeTrinkets.lua", b'"ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "ENCOUNTER_START"', b'"GET_ITEM_INFO_RECEIVED", "ENCOUNTER_START"'),
    ("fights are not listened for", "BiomeTrinkets.lua", b', "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL" }) do', b', "BOSS_KILL" }) do'),
    ("every item's arrival redraws everything", "BiomeTrinkets.lua", b"    if not waiting[Plain(name)] then return end\n", b""),
    ("the list generated from the game tables is ignored", "BiomeTrinkets.lua", b" or (ns.KNOWN_KIND_ITEMS or {})[id]", b""),
    ("the client is not asked to load the item", "BiomeTrinkets.lua",
     b"if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end", b""),
    ("a fight does not name its boss", "BiomeTrinkets.lua", b"    fightBoss = bossOfEncounter[Plain(name)] -- name", b"    -- name"),
    ("a wipe forgets the boss", "BiomeTrinkets.lua", b"    if Plain(success) == 1 then -- dead", b"    if true then -- dead"),
    ("a dead boss stays in effect", "BiomeTrinkets.lua", b"      fightBoss = nil\n", b""),
    ("a boss carries over to another place", "BiomeTrinkets.lua",
     b"    instanceID, fightBoss, pickedBoss = map, nil, nil", b"    instanceID = map"),
    ("a boss targeted by name is not recognised", "BiomeTrinkets.lua", b"named = named and bossOf[named] and named or nil", b"named = nil"),
    ("a boss's kinds are not used", "BiomeTrinkets.lua",
     b"  if bossKinds and next(bossKinds) then", b"  if false then"),
    ("a boss's built-in kinds are ignored", "BiomeTrinkets.lua",
     b'    return SetOf(field == "kinds" and known and ns.BOSS_KINDS[known.name] or nil)', b"    return {}"),
    ("picking the picked boss again keeps it", "BiomeTrinkets.lua",
     b"pickedBoss = (key ~= pickedBoss and bossOf[key]) and key or nil", b"pickedBoss = bossOf[key] and key or nil"),
    ("killing the picked boss leaves it picked", "BiomeTrinkets.lua",
     b"if pickedBoss == fightBoss or pickedBoss == dead then pickedBoss = nil end", b""),
    ("the boss list does not follow the instance", "Options.lua", b"    chip.bossKey = entry.key\n", b"    chip.bossKey = chip.bossKey or entry.key\n"),
    ("the window keeps one height", "Options.lua", b"  panel:SetHeight(upper - panel.upperTop + panel.lowerHeight + PAD)\n", b""),
    ("an unset boss is not flagged", "Options.lua", b'and "" or " ?")', b'and "" or "")'),
    ("a name counts only where the type can be read", "BiomeTrinkets.lua",
     b'      if not known or wide == kind or wide == "any" then', b'      if known and (wide == kind or wide == "any") then'),
    ("parts of a name that mean a kind are ignored", "BiomeTrinkets.lua",
     b'if lower:find(part, 1, true) then now[narrow], from[narrow] = true, "target" end', b""),
    ("with no boss picked the bosses ahead do not count", "BiomeTrinkets.lua", b"    if not boss then\n      for _, entry", b"    if false then\n      for _, entry"),
    ("with a boss picked the others still count", "BiomeTrinkets.lua", b"    if not boss then\n      for _, entry", b"    if true then\n      for _, entry"),
    ("a dead boss still counts", "BiomeTrinkets.lua", b"        if not killed[key] then\n", b"        if true then\n"),
    ("a dead boss is still named in the tooltip", "BiomeTrinkets.lua", b'local theirs = not killed[key] and EffectiveSet("bosses", key, "kinds") or {}', b'local theirs = EffectiveSet("bosses", key, "kinds")'),
    ("a kill is not recorded", "BiomeTrinkets.lua",
     b"      if dead then killed[dead], lastKilled, db.run.last = true, dead, dead end\n", b""),
    ("kills reported without a fight are missed", "BiomeTrinkets.lua", b'"ENCOUNTER_END", "BOSS_KILL" }) do', b'"ENCOUNTER_END" }) do'),
    ("a run is never forgotten", "BiomeTrinkets.lua", b" or now - (run.at or 0) > RUN_LASTS then", b" then"),
    ("a run is forgotten on walking out", "BiomeTrinkets.lua", b'if run.instance ~= map or type(run.killed) ~= "table" or', b"if true or"),
    ("the tooltip does not name the bosses", "BiomeTrinkets.lua", b'why = "for bosses here (" .. table.concat(names, ", ") .. more .. ")"', b'why = "for bosses here"'),
    ("a dead boss looks alive in the window", "Options.lua", b"    chip:SetAlpha(entry.dead and 0.35 or 1)", b"    chip:SetAlpha(1)"),
    ("a hidden value is written to the saved settings", "BiomeTrinkets.lua",
     b'  if issecretvalue and issecretvalue(value) then return "hidden" end\n  if value == nil', b"  if value == nil"),
    ("the recorder notes the open world too", "BiomeTrinkets.lua", b" or not Plain((IsInInstance())) then return end", b" then return end"),
    ("the recorder never stops", "BiomeTrinkets.lua", b"if probe.off or #probe.targets >= RECORD_MAX or", b"if probe.off or"),
    ("the recorder cannot be turned off", "BiomeTrinkets.lua", b"  if probe.off or #probe.targets >= RECORD_MAX", b"  if #probe.targets >= RECORD_MAX"),
    ("the same enemy is noted over and over", "BiomeTrinkets.lua", b"  if same == probe.last then return end\n", b""),
    ("fights are not noted", "BiomeTrinkets.lua", b"    RecordEvent(event, name, ...)\n", b""),
    ("a setup assigned to the boss does not win", "Setups.lua", b"  if bossKey and setup.bosses[bossKey] then return 4 end\n", b""),
    ("kinds and biomes together mean either", "Setups.lua", b"return kindsFit and biomesFit and 3 or nil", b"return (kindsFit or biomesFit) and 3 or nil"),
    ("a setup for the biome beats one for the kind", "Setups.lua", b"if hasKinds then return kindsFit and 2 or nil end", b"if hasKinds then return kindsFit and 0 or nil end"),
    ("an empty setup stands in the way", "Setups.lua", b"local fit = (setup.t1 or setup.t2) and Fit(", b"local fit = Fit("),
    ("the next boss ignores the last kill", "Setups.lua", b"    if entry.key == ns.LastKill() then from = index end\n", b""),
    ("a dead boss can be next", "Setups.lua", b'    if not entry.dead then return entry.key, "next" end', b'    do return entry.key, "next" end'),
    ("a boss in effect does not lead the card", "Setups.lua", b"  if key then return key, how end\n", b""),
    ("no suggestion without a setup", "Setups.lua", b"  if #found > 0 then return { found[1], found[2] }, nil, bossKey, how end\n", b""),
    ("a trinket already on is put on again", "Setups.lua", b"if worn and wanted[worn] then wanted[worn] = nil else free[#free + 1] = slotID end", b"free[#free + 1] = slotID"),
    ("trinkets are swapped in combat", "Setups.lua", b"  if InCombatLockdown and InCombatLockdown() then\n    waiting = items", b"  if false then\n    waiting = items"),
    ("a swap asked for in combat is forgotten", "Setups.lua", b'  if event == "PLAYER_REGEN_ENABLED" and waiting then ns.Wear(waiting) end\n', b""),
    ("the card shows in combat", "Setups.lua", b"  if not db.card.show or (InCombatLockdown and InCombatLockdown()) then", b"  if not db.card.show then"),
    ("the card cannot be turned off", "Setups.lua", b"  if not db.card.show or (InCombatLockdown", b"  if (InCombatLockdown"),
    ("the card shows everywhere", "Setups.lua", b"  if not instance and not setupName then", b"  if false then"),
    ("a ready check with the setup on still nags", "Setups.lua", b"or Wearing(card.wanted) then return end", b"then return end"),
    ("no reminder on a ready check", "Setups.lua", b'  if event == "READY_CHECK" or event == "START_PLAYER_COUNTDOWN" or event == "START_TIMER" then\n    Remind()', b'  if event == "READY_CHECK" or event == "START_PLAYER_COUNTDOWN" or event == "START_TIMER" then'),
    ("picking from the list does nothing", "Setups.lua", b"        if self.bossKey ~= ns.Boss() then ns.PickBoss(self.bossKey) end\n", b""),
    ("a kill does not move the next boss on", "BiomeTrinkets.lua", b"      if dead then killed[dead], lastKilled, db.run.last = true, dead, dead end", b"      if dead then killed[dead] = true end"),
    ("the dungeon picked in the window is ignored", "Setups.lua", b"  local name, bosses, id = ns.Instance(chosenInstance)", b"  local name, bosses, id = ns.Instance()"),
    ("walking into a dungeon keeps the one picked before", "Setups.lua", b"  if here ~= lastInstance then chosenInstance, lastInstance = nil, here end\n", b""),
    ("raids are not told from dungeons", "Setups.lua", b'(entry.raid and " (raid)" or "")', b'""'),
    ("raids are listed among the dungeons", "BiomeTrinkets.lua", b"    if a.raid ~= b.raid then return b.raid end\n", b""),
    ("the list stays open when the window closes", "Setups.lua", b"    if instanceList then instanceList:Hide() end\n  end)", b"  end)"),
    ("damaged saved settings kept", "BiomeTrinkets.lua", b"if type(db[key]) ~= type(value) then db[key] = value end",
     b"if db[key] == nil then db[key] = value end"),
    ("the window edits the zone when the subzone is shown", "Options.lua",
     b"return \"places\", seen[placeIndex].key, seen[placeIndex].name", b"return \"places\", seen[1].key, seen[1].name"),
    ("an item on the cursor not taken", "Options.lua", b"pickedItem = itemID\n    ClearCursor()", b"ClearCursor()"),
    ("hidden minimap button comes back when something shows it", "Options.lua",
     b"if ns.DB().minimap.hide then self:Hide() end", b""),
    ("the window does not follow the game", "Options.lua", b"function ns.OnRefresh()\n  Update()\nend", b"function ns.OnRefresh()\nend"),
]


def passes(sources: dict) -> bool:
    for with_menu in (True, False):
        lua = lua51.LuaRuntime(unpack_returned_tuples=True, encoding=None)
        load = lua.eval("function(src, name) return assert(loadstring(src, name)) end")
        try:
            load((ROOT / "tools" / "test.lua").read_bytes(), b"@test.lua")(*[sources[name] for name in FILES], with_menu)
        except Exception:
            return False
    return True


def main() -> int:
    sources = {name: (ADDON / name).read_bytes().replace(b"\r\n", b"\n") for name in FILES}
    if not passes(sources):
        print("FAILED: the unchanged addon does not pass")
        return 1
    missed = 0
    for what, name, old, new in MUTATIONS:
        if sources[name].count(old) != 1:
            print(f"  stale   {what}: the text to change is not in {name} exactly once")
            missed += 1
        elif passes({**sources, name: sources[name].replace(old, new)}):
            print(f"  MISSED  {what}")
            missed += 1
        else:
            print(f"  caught  {what}")
    print(f"all {len(MUTATIONS)} caught" if not missed else f"{missed} of {len(MUTATIONS)} not caught")
    return 1 if missed else 0


if __name__ == "__main__":
    sys.exit(main())
