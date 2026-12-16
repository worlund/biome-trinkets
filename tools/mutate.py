"""Proves the test bites: each change below breaks the addon on purpose, and the test must then fail.

    python tools\\mutate.py
"""
import sys
from pathlib import Path

from lupa import lua51

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "addon" / "BiomeTrinkets"
FILES = ("Data.lua", "Areas.lua", "BiomeTrinkets.lua", "Hud.lua", "Options.lua")

M = "BiomeTrinkets.lua"
# (what breaks, file, text to change, what it becomes)
MUTATIONS = [
    # Where you are
    ("hidden values looked at", M, b"if issecretvalue and issecretvalue(value) then return nil end", b""),
    ("other names for a place ignored", M,
     b"for alias, place in pairs(ns.PLACE_ALIASES) do english[Key(alias)] = english[Key(place)] end", b""),
    ("'The' not dropped from a place name", M, b':gsub("^the ", "")', b""),
    ("subzone not read", M, b"  add(GetSubZoneText(), true)\n", b""),
    ("instance name not read", M, b"  if inside then add((GetInstanceInfo())) end\n", b""),
    ("areas not named by their ID", M, b"    NameAreas()\n", b""),
    ("a zone's name brings an inner area's biomes", M,
     b"local into = parents[areaID] and innerBiomes or zoneBiomes", b"local into = zoneBiomes"),
    ("an inner area's biomes not counted in it", M,
     b"      for biome in pairs(innerBiomes[key] or {}) do now[biome] = true end\n", b""),
    ("the minimap's zone name taken as an inner area", M, b'add(mini, not zones[Key(mini) or ""])', b"add(mini, true)"),
    # Items
    ("tooltip of an unlisted item not read", M, b"biomes = SetOf(scan() and read.biomes)", b"biomes = {}"),
    ("'area' taken for 'areas'", M, b'if HasWord(text, "areas") then', b'if text:find("area") then'),
    ("a biome named without 'areas' missed", M, b"if not has[biome] and text:find(phrase, 1, true) then", b"if false then"),
    ("any mention of a kind in an item's tooltip counts", M, b"local versus = false", b"local versus = true"),
    ("a kind in another sentence counts", M, b'gmatch("[^%.]+")', b'gmatch(".+")'),
    ("a half-loaded tooltip's 'no' kept", M, b"if whole then scanned[itemID] = read end", b"scanned[itemID] = read"),
    ("a set's bonus given for too few pieces", M, b"if set and (wornPieces[set] or 0) >= set.need then", b"if set then"),
    ("worn set pieces not counted", M, b"  ReadWorn()\n  ReadPlace()", b"  ReadPlace()"),
    ("place items ignored", M, b"if places[key] then return true end", b""),
    ("non-trinkets offered", M, b" and IsTrinket(itemID) and ", b" and "),
    # The raid
    ("the raid lock not asked", M,
     b"local ok, done = pcall(C_RaidLocks.IsEncounterComplete, mapID, id, mapID == raid and difficulty or nil)",
     b"local ok, done = false, nil"),
    ("the raid lock not asked for fresh", M, b"if RequestRaidInfo then pcall(RequestRaidInfo) end", b""),
    ("a kill seen not counted", M, b"if mapID == raid and killed[id] then return true end", b""),
    ("leaving keeps the kills seen", M, b"if map ~= raid then engaged, wiped, killed = nil, nil, {} end", b""),
    ("a fight not put first", M, b"  if here then now = engaged end\n", b""),
    ("a wipe forgotten", M, b"        else\n          wiped = id\n", b"        else\n"),
    ("the subzone you stand in not used", M, b"elseif zone and zone == spot then", b"elseif false then"),
    ("every boss of a wing counts as its first", M, b"local front = not fronts[part]", b"local front = true"),
    ("the last three each a part of their own", M, b"local part = zone or boss.area or boss.id", b"local part = zone or boss.id"),
    ("a boss waiting for another not put last", M, b"elseif entry.open then", b"elseif true then"),
    ("two waiting bosses of one wing before another wing's first", M, b"tier = front and 5 or 6", b"tier = 5"),
    ("the pull's subzone not noted", M, b'db.seen[id] = { sub = sub or "" }', b""),
    ("a boss's wing ignored", M, b"  elseif boss.area then\n    within(boss.area)\n", b"  elseif boss.area then\n"),
    ("the raid's own area ignored for a boss", M, b"  within(info.area)\n  -- Where", b"  -- Where"),
    ("a room's name hides the listed subzone", M, b"local useSub = sub and (areaNamed[sub] or", b"local useSub = sub and (true or"),
    ("a pull in another area of the tables ignored", M,
     b"local useSub = sub and (areaNamed[sub] or not boss.area", b"local useSub = sub and (false or not boss.area"),
    ("a place item not matched to a raid in its place", M, b'if ids[areaID] then return "place" end', b""),
    ("a chosen trinket left out", M, b'out[#out + 1] = { id = itemID, why = "preset", worn = worn[itemID] or false }', b""),
    ("a biome's trinket before a kind's", M, b"if RANK[a.why] ~= RANK[b.why] then return RANK[a.why] < RANK[b.why] end", b""),
    ("more than two trinkets chosen", M, b"out[math.min(#out + 1, ns.PRESET_MAX)] = itemID", b"out[#out + 1] = itemID"),
    # Marks and settings
    ("mark made on a protected button in combat", M,
     b"if button.IsProtected and button:IsProtected() and InCombatLockdown and InCombatLockdown() then return nil end",
     b""),
    ("an item's bonus elsewhere marked", M,
     b'SetMark(button, type(item) == "table" and Works(item.id) == true)',
     b'SetMark(button, type(item) == "table" and Works(item.id) ~= nil)'),
    ("lists not re-marked after the menu redraws them", M, b'after("ShowItemMenu", function() MarkList(menu.itemMenu) end)', b""),
    ("an item against the next boss not marked", M, b"      if bonus.kinds[kind] then return true end\n", b""),
    ("settings of earlier versions kept", M, b"if fresh[key] == nil then db[key] = nil end", b""),
    ("a damaged card setting kept", M, b'if type(db.hud.locked) ~= "boolean" then db.hud.locked = true end', b""),
    ("tooltip of a set short of pieces says nothing", M,
     b'line(false, ("%s: its bonus needs %d pieces worn"):format(set.name, set.need))', b""),
    # The card
    ("the card does not fade in combat", "Hud.lua",
     b'card:SetAlpha((fighting and db.hud.mode == "fade" and not moving) and FADED or 1)', b"card:SetAlpha(1)"),
    ("the card stays when set to hide in combat", "Hud.lua", b' and not (fighting and db.hud.mode == "hide")', b""),
    ("the card shows outside raids", "Hud.lua", b"((raid ~= nil or preview) and", b"((true or preview) and"),
    ("a fight's card shows other bosses", "Hud.lua", b"if list[1] and list[1].tier == 0 then count = 1 end", b""),
    ("the card's new place not kept", "Hud.lua", b"ns.DB().hud.point = { point, relPoint, x, y }", b""),
    ("the locked card catches clicks", "Hud.lua", b"card:EnableMouse(moving)", b"card:EnableMouse(true)"),
    ("no '+?' for a fight whose subzone is not known", "Hud.lua",
     b'if not known then where = (where ~= "" and where .. " " or "") .. "+?" end', b""),
    # The window
    ("a click on one of your trinkets does nothing", "Options.lua",
     b'  button:SetScript("OnClick", function(self)\n    if self.itemID then ns.TogglePreset(row.bossID, self.itemID) end\n  end)\n  row.mine[index] = button',
     b"  row.mine[index] = button"),
    ("dead bosses not shown so", "Options.lua", b' .. (entry.dead and "  (dead)" or "")', b""),
    ("the window not on the raid you are in", "Options.lua", b"if raid then ns.preview = raid end", b""),
    ("the window's card chips do nothing", "Options.lua", b"ns.DB().hud.mode = mode[1]", b""),
    ("the heading does not say you carry nothing", "Options.lua",
     b'#owned == 0 and "You carry no trinket with a biome or creature bonus"', b'false and ""'),
    ("the preview does not show the card", "Hud.lua", b"local show = moving or ((raid ~= nil or preview) and",
     b"local show = moving or ((raid ~= nil) and"),
    ("a previewed fight not played", M, b"  local now = fight\n", b"  local now = nil\n"),
    ("a previewed fight not in combat", "Hud.lua", b" or (preview and ns.previewFight ~= nil)", b""),
    ("the preview covers a real raid", "Hud.lua", b"local previewing = not raid and ns.previewing", b"local previewing = ns.previewing"),
    ("closing the window leaves the preview", "Options.lua", b"    ns.previewing, ns.previewFight = false, nil\n", b""),
    ("a boss's name does nothing", "Options.lua", b'row.pick:SetScript("OnClick", function() PreviewFight(row.bossID) end)', b""),
    ("the window lists trinkets that do not fit first", "Options.lua",
     b"table.insert(ns.Fits(item.id, boss, mapID) and fitting or other, item)", b"table.insert(fitting, item)"),
    ("a row of trinkets runs off the window", "Options.lua",
     b"      if row.mineLeft + (shown + 1) * (ICON + 3) > WIDTH - 24 then break end\n", b""),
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
