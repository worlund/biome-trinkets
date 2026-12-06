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
    ("the boss list does not follow the instance", "Options.lua", b"    chip.bossKey, chip.here = entry.key, here\n", b"    chip.bossKey, chip.here = chip.bossKey or entry.key, here\n"),
    ("the window keeps one height", "Options.lua", b"  panel:SetHeight(HEAD + height + PAD)\n", b""),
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
    ("no suggestion without a setup", "Setups.lua", b"  if #found > 0 then return { found[1], found[2] } end\n", b""),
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
    ("the list stays open when the window closes", "Setups.lua", b"    if instanceList then instanceList:Hide() end\n", b""),
    ("a dungeon is planned by the biomes you stand in", "Setups.lua", b"  if not id or id == here then return (ns.Now()), ns.Places() end\n", b"  do return (ns.Now()), ns.Places() end\n"),
    ("a setup is fitted to the biomes you stand in, whatever is planned", "Setups.lua", b"  biomes = biomes or active\n", b"  biomes = active\n"),
    ("a dungeon's name tells no biome", "BiomeTrinkets.lua", b'  return EffectiveSet("places", key, "biomes"), { [key] = instance.name }', b"  return {}, { [key] = instance.name }"),
    ("a dungeon is no place for an item's bonus", "BiomeTrinkets.lua", b'  return EffectiveSet("places", key, "biomes"), { [key] = instance.name }', b'  return EffectiveSet("places", key, "biomes"), {}'),
    ("a boss with no kind of its own is not what its dungeon is", "BiomeTrinkets.lua", b"  if next(own) or not instance then return own end\n", b"  do return own end\n"),
    ("a trinket with a bonus in the place itself is not suggested", "Setups.lua", b"  for place in pairs(itemPlaces or {}) do\n    if (where or {})[place] then return 1 end\n  end\n", b""),
    ("saving again ties the bosses that have a setup", "Setups.lua", b"  if not items or fits then return false end\n", b"  if not items then return false end\n"),
    ("the same two trinkets are saved as a second setup", "Setups.lua", b"    if SamePair(setup, items) then", b"    if false then"),
    ("a saved setup is for no kind and no biome", "Setups.lua", b"  setup.t1, setup.t2, setup.kinds, setup.biomes = items[1], items[2], kinds, inBiomes\n", b"  setup.t1, setup.t2 = items[1], items[2]\n"),
    ("a saved setup is for every kind its trinket is against", "Setups.lua", b"kinds[kind] = bossKinds[kind] end", b"kinds[kind] = true end"),
    ("a saved setup is for every biome of its trinket", "Setups.lua", b"inBiomes[biome] = biomes[biome] end", b"inBiomes[biome] = true end"),
    ("a name taken is given again", "Setups.lua", b"  while taken[try] do\n", b"  while false do\n"),
    ("a boss stays tied to the setup it was tied to before", "Setups.lua", b"  for _, other in ipairs(Setups()) do other.bosses[bossKey] = nil end\n  setup.bosses[bossKey] = true\n", b"  setup.bosses[bossKey] = true\n"),
    ("a second click on the tie does not let go", "Setups.lua", b"  if setup.bosses[chosenBoss] then setup.bosses[chosenBoss] = nil else TieTo(setup, chosenBoss) end\n", b"  TieTo(setup, chosenBoss)\n"),
    ("a click on a trinket with no setup does nothing", "Setups.lua", b"  local setup = Current() or StartSetup()\n", b"  local setup = Current()\n  if not setup then return end\n"),
    ("a setup started with a boss picked is not for that boss", "Setups.lua", b"    TieTo(setup, chosenBoss)\n    setup.manual = true", b"    setup.manual = true"),
    ("one trinket in both squares", "Setups.lua", b"  if setup[other] == itemID then setup[other] = setup[mine] end\n", b""),
    ("anything goes in a setup", "Setups.lua", b'  if Plain(where) ~= "INVTYPE_TRINKET" then', b"  if false then"),
    ("the chips show without Advanced", "Setups.lua", b"  rules:SetShown(setup ~= nil and db.advanced == true)", b"  rules:SetShown(setup ~= nil)"),
    ("a dead boss is not dimmed in the plan", "Setups.lua", b"    row:SetAlpha(entry.dead and 0.35 or 1)", b"    row:SetAlpha(1)"),
    ("a tie is not starred", "Setups.lua", b'row.wears:SetText(used.name .. (used.bosses[entry.key] and " *" or ""))', b"row.wears:SetText(used.name)"),
    ("a row does not say what the boss is", "Setups.lua", b'    row.kind:SetText(table.concat(kinds, ", "))\n', b'    row.kind:SetText("")\n'),
    ("no ? where the data does not say what a boss is", "Setups.lua", b"    row.fix:SetShown(#kinds == 0)\n", b"    row.fix:SetShown(false)\n"),
    ("every row with a setup is lit", "Setups.lua", b"    row.fill:SetShown(used ~= nil and used == setup)", b"    row.fill:SetShown(used ~= nil)"),
    ("the boss picked is not marked", "Setups.lua", b"    row.bar:SetShown(entry.key == chosenBoss)\n", b"    row.bar:SetShown(false)\n"),
    ("the chip to save stays with nothing to save", "Setups.lua", b"  window.make:SetShown(suggested > 0)", b"  window.make:SetShown(true)"),
    ("trinkets with no bonus for what is picked are not dimmed", "Setups.lua", b"    button:SetAlpha(button.lit and 1 or 0.35)\n", b"    button:SetAlpha(1)\n"),
    ("opening the plan makes a setup", "Setups.lua", b'function ns.ToggleSetups()\n  ns.Open("plan")\n', b'function ns.ToggleSetups()\n  if #Setups() == 0 then NewSetup() end\n  ns.Open("plan")\n'),
    ("a boss picked does not light the trinkets", "Setups.lua", b"  if chosenBoss then\n    return ns.BossKinds(chosenBoss), biomes, where,", b"  if false then\n    return ns.BossKinds(chosenBoss), biomes, where,"),
    ("what a setup is for does not light the trinkets", "Setups.lua", b"  if setup and (Any(own) or Any(inBiomes) or Any(setup.bosses)) then\n", b"  if false then\n"),
    ("a setup is not for what its trinkets have a bonus for", "Setups.lua", b"  if setup.manual or Any(setup.kinds) or Any(setup.biomes) then return setup.kinds, setup.biomes, false end\n", b"  do return setup.kinds, setup.biomes, false end\n"),
    ("a setup with chips lit goes by its trinkets all the same", "Setups.lua", b"  if setup.manual or Any(setup.kinds) or Any(setup.biomes) then return", b"  if setup.manual then return"),
    ("a setup emptied by hand goes by its trinkets again", "Setups.lua", b"  if setup.manual or Any(setup.kinds) or Any(setup.biomes) then return", b"  if Any(setup.kinds) or Any(setup.biomes) then return"),
    ("a chip lit by hand starts from nothing", "Setups.lua", b"  if theirs then setup.kinds, setup.biomes = kinds, biomes end\n", b""),
    ("a setup started for a boss is for what its trinkets are, too", "Setups.lua", b"    setup.manual = true -- for that boss alone\n", b""),
    ("the line does not say the trinkets decide", "Setups.lua", b'parts[#parts] .. " (from its trinkets)"', b"parts[#parts]"),
    ("the chip over the kinds does not show who decides", "Setups.lua", b"    window.follow:SetState(theirs)\n", b"    window.follow:SetState(false)\n"),
    ("handing the chips back to the trinkets keeps what was lit", "Setups.lua", b"setup.kinds, setup.biomes, setup.manual = {}, {}, nil end", b"setup.manual = nil end"),
    ("the dungeon in view does not light the trinkets", "Setups.lua", b"  if bosses then\n    local kinds = {}\n    for _, entry in ipairs(bosses) do", b"  if false then\n    local kinds = {}\n    for _, entry in ipairs(bosses) do"),
    ("lit trinkets are not framed", "Setups.lua", b"    button:SetEdge(button.lit)\n", b"    button:SetEdge(false)\n"),
    ("a trinket in the setup is not dotted", "Setups.lua", b"    button.dot:SetShown(button.inSetup)\n", b"    button.dot:SetShown(false)\n"),
    ("a click on a trinket in the setup does not take it out", "Setups.lua", b"  if setup.t1 == itemID then\n    setup.t1 = nil\n  elseif setup.t2 == itemID then\n    setup.t2 = nil\n  else\n", b"  do\n"),
    ("the next trinket ignores the square that is marked", "Setups.lua", b"or armed)] = itemID", b"or 1)] = itemID"),
    ("a click on a square marks nothing", "Setups.lua", b"        armed = index\n", b""),
    ("a square is marked while the other is empty", "Setups.lua", b"SetEdge(setup.t1 ~= nil and setup.t2 ~= nil and index == armed)", b"SetEdge(index == armed)"),
    ("picking a boss leaves another setup in view", "Setups.lua", b"      if setup == used then editing = index end\n", b""),
    ("a second click keeps the boss picked", "Setups.lua", b"  chosenBoss = bossKey ~= chosenBoss and bossKey or nil\n", b"  chosenBoss = bossKey\n"),
    ("another dungeon keeps the boss picked", "Setups.lua", b"  if not listed then chosenBoss = nil end", b""),
    ("the chip to tie shows with no boss picked", "Setups.lua", b"    window.tie:SetShown(chosenBoss ~= nil)\n", b"    window.tie:SetShown(true)\n"),
    ("a right-click on a boss picks it", "Setups.lua", b'    if mouseButton == "RightButton" then ns.EditBoss(self.bossKey) else Pick(self.bossKey) end\n', b"    Pick(self.bossKey)\n"),
    ("every page shows at once", "Options.lua", b"    if panel.pages[name] then panel.pages[name]:SetShown(name == page) end\n", b"    if panel.pages[name] then panel.pages[name]:SetShown(true) end\n"),
    ("an item dropped on any page is taken", "Options.lua", b'    if page == "mappings" and PickFromCursor() then', b"    if PickFromCursor() then"),
    ("the chip of the page in view closes the window", "Options.lua", b"function() ns.Open(name, true) end", b"function() ns.Open(name) end"),
    ("/biome config does not go to Settings", "BiomeTrinkets.lua", b'    if ns.Open then ns.Open("settings") end\n', b"    if ns.Open then ns.Open() end\n"),
    ("a boss picked to correct is not the one the chips are about", "Options.lua", b"    local key = editBoss or ns.Boss()\n", b"    local key = ns.Boss()\n"),
    ("the Bosses chip keeps the boss picked to correct", "Options.lua", b"      tab, editBoss = name, nil\n", b"      tab = name\n"),
    ("a boss clicked in another dungeon's list becomes the next boss", "Options.lua", b"        if self.here then\n", b"        if true then\n"),
    ("the card's chip on the Settings page does nothing", "Options.lua", b"    if ns.ToggleCard then ns.ToggleCard() end\n", b""),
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
