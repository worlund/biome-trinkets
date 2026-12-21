-- Biome Trinkets: the window (/biome). Left, a raid's bosses, and above them the whole raid; right, what is chosen
-- there. For a boss: what it is, where it is fought, its plan (what the raid card shows, and what is left to do),
-- and three lists to change the plan from: your gear that fits, the consumables that fit, and what fits that you do
-- not have. For the whole raid: what the plans need you to bring, and what you lack that would help the most
-- bosses. Below, how the card behaves. At the end of this file, the minimap button that opens the window.
local _, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8x8"
local W, H = 784, 552
local PAD = 14
local LIST_W = 232                      -- the boss list
local BOSS_ROW = 28
local BODY = -72                        -- below the title and the raid tabs
local FOOT = 40                         -- the card's settings, at the bottom
local DETAIL_X = PAD + LIST_W + 18
local DETAIL_W = W - DETAIL_X - PAD
local LINE = 24                         -- a line of the lists
local PLAN_TOP, PLAN_H = -66, 60        -- the plan's box, in the detail
local LIST_TOP = BODY + PLAN_TOP - PLAN_H - 10
local LIST_H = H - FOOT - 8 + LIST_TOP
local SHOWN = math.floor(LIST_H / LINE) -- lines shown at once
local RAID = 0                          -- the list's first row: the whole raid

local window
local tabs, modeChips = {}, {}
local bossRows, lines, planIcons, tags = {}, {}, {}, {}
local selected = {} -- map ID -> the encounter ID clicked in the list (RAID: the whole raid); none: the next boss
local scroll = 0
local lastShown
local shownData = {} -- every line of the lists, shown or scrolled away

local function RaidOrder()
  local list = {}
  for mapID in pairs(ns.RAIDS) do list[#list + 1] = mapID end
  table.sort(list)
  return list
end

local function Text(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  if width then text:SetWidth(width) end
  return text
end

local function Fill(parent, r, g, b, a, layer)
  local texture = parent:CreateTexture(nil, layer or "BACKGROUND")
  texture:SetColorTexture(r, g, b, a)
  return texture
end

local function Tip(frame, text)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(type(text) == "function" and text() or text, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A button: lit gold while what it stands for is on.
local function Chip(parent, text, onClick, tip)
  local chip = CreateFrame("Button", nil, parent, "BackdropTemplate")
  chip:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  chip.label = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  chip.label:SetPoint("CENTER", chip, "CENTER", 0, 0)
  chip.label:SetText(text)
  chip:SetSize(math.max(40, chip.label:GetStringWidth() + 18), 20)
  chip:SetScript("OnClick", onClick)
  function chip:SetOn(on)
    if on then
      self:SetBackdropColor(0.3, 0.24, 0.02, 1)
      self:SetBackdropBorderColor(1, 0.82, 0, 0.9)
      self.label:SetTextColor(1, 0.9, 0.5)
    else
      self:SetBackdropColor(0.1, 0.1, 0.11, 1)
      self:SetBackdropBorderColor(0.32, 0.32, 0.34, 1)
      self.label:SetTextColor(0.9, 0.9, 0.9)
    end
  end
  function chip:SetLabel(label)
    self.label:SetText(label)
    self:SetWidth(math.max(40, self.label:GetStringWidth() + 18))
  end
  if tip then Tip(chip, tip) end
  chip:SetOn(false)
  return chip
end

-- A checkbox and its label: for what is on or off.
local function CheckBox(parent, text, onClick, tip)
  local box = CreateFrame("Button", nil, parent)
  box.frame = box:CreateTexture(nil, "ARTWORK")
  box.frame:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
  box.frame:SetSize(22, 22)
  box.frame:SetPoint("LEFT", box, "LEFT", -3, 0)
  box.tick = box:CreateTexture(nil, "ARTWORK", nil, 1)
  box.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  box.tick:SetAllPoints(box.frame)
  box.label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  box.label:SetPoint("LEFT", box, "LEFT", 20, 0)
  box.label:SetText(text)
  box:SetSize(box.label:GetStringWidth() + 22, 20)
  box:SetScript("OnClick", onClick)
  function box:SetOn(on) self.tick:SetShown(on) end
  if tip then Tip(box, tip) end
  return box
end

-- A raid's tab: its name, gold and underlined while it is the one shown.
local function Tab(parent, text, onClick)
  local tab = CreateFrame("Button", nil, parent)
  tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  tab.label:SetPoint("CENTER", tab, "CENTER", 0, 1)
  tab.label:SetText(text)
  tab:SetSize(tab.label:GetStringWidth() + 24, 26)
  tab.line = Fill(tab, 1, 0.82, 0, 1, "ARTWORK")
  tab.line:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 6, 0)
  tab.line:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -6, 0)
  tab.line:SetHeight(2)
  tab:SetScript("OnClick", onClick)
  function tab:SetOn(on)
    if on then self.label:SetTextColor(1, 0.82, 0) else self.label:SetTextColor(0.62, 0.62, 0.62) end
    self.line:SetShown(on)
  end
  return tab
end

-- A small tag: a creature kind or a biome. Lit (gold edge, white) when something of yours has a bonus for it.
local function Tag(index)
  if tags[index] then return tags[index] end
  local tag = CreateFrame("Frame", nil, window.detail, "BackdropTemplate")
  tag:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  tag:SetHeight(18)
  tag.label = tag:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tag.label:SetPoint("CENTER", tag, "CENTER", 0, 0)
  tag:EnableMouse(true)
  Tip(tag, function() return tag.tip end)
  tags[index] = tag
  return tag
end

local function SetTag(tag, text, lit, tip)
  tag.label:SetText(text)
  if lit then
    tag.label:SetTextColor(ns.LIT[1], ns.LIT[2], ns.LIT[3])
    tag:SetBackdropColor(1, 0.82, 0, 0.1)
    tag:SetBackdropBorderColor(1, 0.82, 0, 0.6)
  else
    tag.label:SetTextColor(ns.DIM[1], ns.DIM[2], ns.DIM[3])
    tag:SetBackdropColor(1, 1, 1, 0.02)
    tag:SetBackdropBorderColor(1, 1, 1, 0.14)
  end
  tag:SetWidth(tag.label:GetStringWidth() + 14)
  tag.tip = tip
  tag:Show()
end

-------------------------------------------------------------------------------
-- Words
-------------------------------------------------------------------------------
local SLOT_NAMES = {
  INVTYPE_TRINKET = "Trinket", INVTYPE_FINGER = "Ring", INVTYPE_NECK = "Neck", INVTYPE_CLOAK = "Back",
  INVTYPE_HEAD = "Head", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest",
  INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands",
  INVTYPE_WEAPON = "One-hand", INVTYPE_2HWEAPON = "Two-hand", INVTYPE_WEAPONMAINHAND = "Main hand",
  INVTYPE_WEAPONOFFHAND = "Off hand", INVTYPE_SHIELD = "Shield", INVTYPE_HOLDABLE = "Off hand",
  INVTYPE_RANGED = "Ranged", INVTYPE_RANGEDRIGHT = "Ranged", INVTYPE_THROWN = "Thrown", INVTYPE_RELIC = "Relic",
}

-- "vs Undead", "Forest", "Hyjal Summit": why an item fits.
local function Why(why, what, partial)
  if why == "kind" then return "vs " .. (partial and "some " or "") .. (ns.KIND_ONE[what] or ns.KIND_NAMES[what] or what) end
  if why == "biome" then return ns.BIOME_SHORT[what] or what end
  if why == "place" then return ns.AreaName(what) or "this place" end
  return ""
end

-- The slot, the item level when it is known, and "BoE" for an item you could buy: "Trinket  63".
local function SlotText(loc, level, itemID)
  local slot = SLOT_NAMES[loc] or ""
  local text = (level and level > 0) and (slot .. "  " .. ns.Hex(ns.DIM, level)) or slot
  if itemID and select(5, ns.ItemInfo(itemID)) == 2 then text = text .. "  " .. ns.Hex(ns.QUALITY[2], "BoE") end
  return text
end

-- "+45 AP vs Undead": how big the bonus is (from the item's text) and why it counts here; "vs some Elemental" where
-- the text names only some of the kind ("Earth Elementals"). No "use" for a consumable: it is always used.
local function WhyText(itemID, why, what, partial, plain)
  local size = itemID and ns.BonusText(itemID, why, what, plain)
  return (size and (ns.Hex(ns.LIT, size) .. " ") or "") .. ns.Hex({ 0.78, 0.78, 0.78 }, Why(why, what, partial))
end

-- An item's name in its quality's colour; enchant scrolls without their "Enchant Weapon - ".
local function ItemLabel(itemID)
  local name, quality = ns.ItemInfo(itemID)
  name = name and name:gsub("^Enchant Weapon %- ", "") or ("item " .. itemID)
  return name, ns.QUALITY[quality or 1] or ns.QUALITY[1]
end

-- The consumables of a list that you have none of, by name. The flasks as one: only one can be on you.
local function Lacking(list)
  local names, flask = {}, false
  for _, item in ipairs(list) do
    if not item.permanent and item.state == "missing" then
      if not item.flask then names[#names + 1] = (ItemLabel(item.id)) end
      flask = flask or item.flask
    end
  end
  if flask then names[#names + 1] = "Hyjal flask" end
  return names
end

local GEAR_STATE = { worn = { "worn", "GREEN" }, bags = { "in bags", "AMBER" }, bank = { "in bank", "RED" },
  missing = { "not owned", "RED" } }
local function GearState(state)
  local text = GEAR_STATE[state] or GEAR_STATE.missing
  return ns.Hex(ns[text[2]], text[1])
end
local function UseState(state, count)
  if state == "applied" then return ns.Hex(ns.GREEN, "on you") end
  if state == "bags" then return ns.Hex(ns.AMBER, count .. " in bags") end
  if state == "bank" then return ns.Hex(ns.RED, "in bank") end
  return ns.Hex(ns.RED, "none")
end

-------------------------------------------------------------------------------
-- What is shown
-------------------------------------------------------------------------------
-- The next boss, by the raid lock (and in the raid by where you are).
local function NextBoss(mapID)
  local first = ns.Upcoming(mapID)[1]
  return first and first.boss
end

local function Selected(mapID)
  local id = selected[mapID]
  if id == RAID then return nil end
  for _, boss in ipairs(ns.RAIDS[mapID].bosses) do
    if boss.id == id then return boss end
  end
  return NextBoss(mapID) or ns.RAIDS[mapID].bosses[1]
end

-- The checkpoint the card is previewed (or moved) at, outside raids: the boss chosen in the list next, all before it
-- dead, whatever the raid lock says. The whole raid chosen: its start. In a raid nil: there the card is the raid's.
function ns.Checkpoint()
  if ns.Raid() or not (ns.previewing or not ns.DB().hud.locked) then return nil end
  local boss = Selected(ns.preview)
  return { boss = boss and boss.id, outside = ns.previewOutside, fight = ns.previewFight and boss ~= nil }
end

-- The boss being fought: in the raid, or in the preview.
local function Fought()
  local _, engaged = ns.Raid()
  local at = ns.Checkpoint()
  return at and at.fight and at.boss or engaged
end

-- The lines of the lists for a boss: headings, items, and a line where a list is empty.
local function BossLines(boss, mapID, plan)
  local out = {}
  local inGear, inUse = {}, {}
  for _, item in ipairs(plan.gear) do inGear[item.id] = true end
  for _, item in ipairs(plan.use) do inUse[item.id] = true end

  local all = ns.DB().window.allClasses
  local fitting = ns.Fitting(boss, mapID, all)
  out[#out + 1] = { kind = "head", text = "Your gear that fits", count = #fitting }
  for _, item in ipairs(fitting) do
    out[#out + 1] = { kind = "gear", id = item.id, why = item.why, what = item.what, state = item.state, loc = item.loc,
      level = item.level, partial = item.partial, checked = inGear[item.id] or false }
  end
  if #fitting == 0 then out[#out + 1] = { kind = "empty", text = "Nothing you carry has a bonus for this boss." } end

  local consumables = ns.ConsumablesFor(boss, ns.DB().window.allClasses)
  out[#out + 1] = { kind = "head", text = "Consumables", count = #consumables }
  for _, item in ipairs(consumables) do
    out[#out + 1] = { kind = item.permanent and "enchant" or "use", id = item.id, why = item.why, what = item.what,
      count = item.count, state = item.state, checked = inUse[item.id] or false }
  end
  if #consumables == 0 then
    local kinds = {}
    for _, kind in ipairs(boss.kinds or {}) do kinds[#kinds + 1] = ns.KIND_NAMES[kind] or kind end
    out[#out + 1] = { kind = "empty", text = "No consumable has a bonus against " .. table.concat(kinds, " or ") .. "." }
  end

  local missing, sets = ns.Missing(boss, mapID, all), ns.SetsFor(boss, mapID, all)
  out[#out + 1] = { kind = "head", text = "You don't have", count = #missing + #sets }
  for _, item in ipairs(missing) do
    out[#out + 1] = { kind = "wish", id = item.id, why = item.why, what = item.what, loc = item.loc, level = item.level,
      helps = item.helps, partial = item.partial, match = item.match }
  end
  for _, entry in ipairs(sets) do
    out[#out + 1] = { kind = "set", id = entry.set.pieces[1], set = entry.set, why = entry.why, what = entry.what,
      have = entry.have, helps = entry.helps }
  end
  if #missing + #sets == 0 then
    out[#out + 1] = { kind = "empty", text = all and "Nothing else in the game fits this boss."
      or ("Nothing else for " .. ns.ROLE_NAMES[ns.Role()]:lower() .. " fits this boss.") }
  end
  return out, #missing + #sets
end

-- The lines for the whole raid: what its plans need, and what would help the most bosses.
local function RaidLines(mapID)
  local all = ns.DB().window.allClasses
  local pack = ns.Packing(mapID, all)
  local out = {}
  out[#out + 1] = { kind = "head", text = "Gear your plans use", count = #pack.gear }
  for _, item in ipairs(pack.gear) do
    out[#out + 1] = { kind = "packgear", id = item.id, state = item.state, loc = item.loc, bosses = item.bosses,
      level = select(3, ns.ItemInfo(item.id)), names = item.names }
  end
  if #pack.gear == 0 then out[#out + 1] = { kind = "empty", text = "No plan has gear: nothing you carry fits these bosses." } end
  out[#out + 1] = { kind = "head", text = "Consumables your plans use", count = #pack.use }
  for _, item in ipairs(pack.use) do
    out[#out + 1] = { kind = "packuse", id = item.id, state = item.state, count = item.count, bosses = item.bosses,
      need = item.need, names = item.names }
  end
  if #pack.use == 0 then out[#out + 1] = { kind = "empty", text = "No plan has a consumable." } end
  out[#out + 1] = { kind = "head", text = "Would help the most bosses", count = #pack.wish }
  local headAt = #out
  for _, item in ipairs(pack.wish) do
    out[#out + 1] = { kind = "packwish", id = item.id, why = item.why, what = item.what, loc = item.loc, level = item.level,
      helps = item.helps }
  end
  for _, entry in ipairs(pack.sets) do
    out[#out + 1] = { kind = "set", id = entry.set.pieces[1], set = entry.set, why = entry.why, what = entry.what,
      have = entry.have, helps = entry.helps }
  end
  out[headAt].count = #pack.wish + #pack.sets
  if #pack.wish + #pack.sets == 0 then out[#out + 1] = { kind = "empty", text = "You have everything that would help here." } end
  return out, pack
end

-------------------------------------------------------------------------------
-- The boss list
-------------------------------------------------------------------------------
local function BossRow(index)
  if bossRows[index] then return bossRows[index] end
  local row = CreateFrame("Button", nil, window)
  row:SetSize(LIST_W, BOSS_ROW)
  row:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, BODY - 20 - (index - 1) * BOSS_ROW - (index > 1 and 8 or 0))
  row.selected = Fill(row, 1, 0.82, 0, 0.1)
  row.selected:SetAllPoints(row)
  row.hover = Fill(row, 1, 1, 1, 0.05, "HIGHLIGHT")
  row.hover:SetAllPoints(row)
  row.bar = Fill(row, 1, 0.82, 0, 1, "ARTWORK")
  row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -3)
  row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 3)
  row.bar:SetWidth(3)
  row.name = Text(row, "GameFontHighlight", LIST_W - 20)
  row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -2)
  row.sub = Text(row, "GameFontHighlightSmall", LIST_W - 20)
  row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
  row.icons = {}
  for slot = 1, 3 do
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetPoint("RIGHT", row, "RIGHT", -4 - (slot - 1) * 18, 0)
    row.icons[slot] = icon
  end
  row:SetScript("OnClick", function(self)
    selected[ns.preview] = self.bossID
    scroll = 0
    ns.Refresh()
  end)
  bossRows[index] = row
  return row
end

-- A row's icons: what its plan has for this boss alone (against its kind), not what every boss of the raid shares.
local function OwnIcons(plan)
  local out = {}
  for _, item in ipairs(plan.gear) do
    if item.why == "kind" then out[#out + 1] = item.id end
  end
  for _, item in ipairs(plan.use) do out[#out + 1] = item.id end
  return out
end

local function UpdateBosses(mapID, chosenID)
  local list = ns.Bosses(mapID)
  local nextBoss, fought = NextBoss(mapID), Fought()
  local dead = 0
  -- The whole raid.
  local top = BossRow(1)
  top.bossID = RAID
  top.name:SetText("Whole raid")
  top.name:SetTextColor(1, 0.82, 0)
  top.sub:SetText(ns.Hex(ns.DIM, "What to bring, what would help most"))
  top.selected:SetShown(chosenID == RAID)
  top.bar:Hide()
  for _, icon in ipairs(top.icons) do icon:Hide() end
  top:Show()
  for index, entry in ipairs(list) do
    local row = BossRow(index + 1)
    local b = entry.boss
    row.bossID = b.id
    row.name:SetText(b.shown or b.name)
    row.selected:SetShown(b.id == chosenID)
    local fighting = b.id == fought
    local isNext = not fought and nextBoss and nextBoss.id == b.id
    local shown = {}
    if entry.dead then
      dead = dead + 1
      row.name:SetTextColor(0.45, 0.45, 0.45)
      row.sub:SetText(ns.Hex(ns.DIM, "Defeated"))
    else
      if isNext then row.name:SetTextColor(1, 0.82, 0) else row.name:SetTextColor(0.92, 0.92, 0.92) end
      local status = fighting and ns.Hex(ns.RED, "Fighting  \194\183  ") or isNext and ns.Hex(ns.GOLD, "Next  \194\183  ") or ""
      row.sub:SetText(status .. ns.KindText(b))
      shown = OwnIcons(ns.Plan(b, mapID))
    end
    row.bar:SetShown(not entry.dead and (isNext or fighting))
    if fighting then row.bar:SetColorTexture(ns.RED[1], ns.RED[2], ns.RED[3], 1) else row.bar:SetColorTexture(1, 0.82, 0, 1) end
    local count = math.min(#shown, 3)
    for slot, icon in ipairs(row.icons) do
      local itemID = shown[count - slot + 1] -- slot 1 is the rightmost
      icon:SetTexture(itemID and C_Item.GetItemIconByID(itemID) or nil)
      icon:SetShown(itemID ~= nil)
    end
    row.name:SetWidth(LIST_W - 14 - count * 18 - 4)
    row:Show()
  end
  for index = #list + 2, #bossRows do bossRows[index]:Hide() end
  window.bossCount:SetText(("%d of %d defeated"):format(dead, #list))
end

-------------------------------------------------------------------------------
-- The detail: a boss, or the whole raid
-------------------------------------------------------------------------------
local function PlanIcon(index)
  if planIcons[index] then return planIcons[index] end
  local icon = ns.ItemButton(window.plan, 26)
  icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  -- The window plans: a right-click takes an item out of the plan (gear goes on from the raid card).
  icon:SetScript("OnClick", function(self, button)
    if not self.itemID or self.isOut or button ~= "RightButton" then return end
    if self.isUse then ns.ToggleUse(window.bossID, self.itemID) else ns.ToggleGear(window.bossID, self.itemID) end
  end)
  planIcons[index] = icon
  return icon
end

-------------------------------------------------------------------------------
-- The plan's two trinkets, as the character pane's slots: a click opens the list of every trinket you have, those
-- with a bonus for this boss first; a right-click empties the slot.
-------------------------------------------------------------------------------
local trinketSlots = {}
local picker
local PICK_ROW, PICK_SHOWN, PICK_W = 22, 12, 408

local function BossByID(id)
  for _, boss in ipairs(ns.RAIDS[ns.preview].bosses) do
    if boss.id == id then return boss end
  end
end

-- The picker's lines: your trinkets with a bonus for the boss (for your role), best first; then the others, by item
-- level; and, when the slot holds one, a line to empty it.
local function PickerLines(boss, mapID, current)
  local fit, other = {}, {}
  for _, trinket in ipairs(ns.Trinkets()) do
    local why, what = ns.Fits(trinket.id, boss, mapID)
    local match = why and ns.ForRole(trinket.id, why, what)
    local info = why and ns.BonusInfo(trinket.id, why, what)
    local priority, passive, value = ns.Worth(info)
    local entry = { kind = "pick", id = trinket.id, state = trinket.state, why = why, what = what,
      partial = info and info.partial or nil, level = select(3, ns.ItemInfo(trinket.id)) or 0,
      current = trinket.id == current, priority = priority, passive = passive, value = value }
    if why and match ~= "no" then fit[#fit + 1] = entry else other[#other + 1] = entry end
  end
  table.sort(fit, function(a, b)
    if a.priority ~= b.priority then return a.priority < b.priority end
    if a.passive ~= b.passive then return a.passive < b.passive end
    if a.value ~= b.value then return a.value > b.value end
    if a.level ~= b.level then return a.level > b.level end
    return a.id < b.id
  end)
  table.sort(other, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    return a.id < b.id
  end)
  local lines = { { kind = "head", text = "With a bonus here" } }
  for _, entry in ipairs(fit) do lines[#lines + 1] = entry end
  if #fit == 0 then lines[#lines + 1] = { kind = "empty", text = "None of your trinkets has a bonus for this boss." } end
  lines[#lines + 1] = { kind = "head", text = "Your other trinkets" }
  for _, entry in ipairs(other) do entry.plain = true ; lines[#lines + 1] = entry end
  if #other == 0 then lines[#lines + 1] = { kind = "empty", text = "None." } end
  if current then lines[#lines + 1] = { kind = "clear" } end
  return lines
end

local function PickerRow(index)
  if picker.rows[index] then return picker.rows[index] end
  local row = CreateFrame("Button", nil, picker)
  row:SetSize(PICK_W - 16, PICK_ROW)
  row:SetPoint("TOPLEFT", picker, "TOPLEFT", 8, -8 - (index - 1) * PICK_ROW)
  row.hover = Fill(row, 1, 1, 1, 0.07, "HIGHLIGHT")
  row.hover:SetAllPoints(row)
  row.mark = Fill(row, 1, 0.82, 0, 0.14)
  row.mark:SetAllPoints(row)
  row.bar = Fill(row, 1, 0.82, 0, 1, "ARTWORK")
  row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
  row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
  row.bar:SetWidth(3)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(18, 18)
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
  row.name = Text(row, "GameFontHighlight", 150)
  row.name:SetPoint("LEFT", row, "LEFT", 32, 0)
  row.ilvl = Text(row, "GameFontDisableSmall", 24)
  row.ilvl:SetPoint("LEFT", row, "LEFT", 184, 0)
  row.why = Text(row, "GameFontHighlightSmall", 140)
  row.why:SetPoint("LEFT", row, "LEFT", 208, 0)
  row.state = Text(row, "GameFontHighlightSmall", 40)
  row.state:SetPoint("RIGHT", row, "RIGHT", -2, 0)
  row.state:SetJustifyH("RIGHT")
  row.head = Text(row, "GameFontNormalSmall", PICK_W - 30)
  row.head:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 4)
  row:SetScript("OnClick", function(self)
    local data = self.data
    if not data or not (data.kind == "pick" or data.kind == "clear") then return end
    picker:Hide()
    ns.SetTrinket(window.bossID, picker.index, data.kind == "pick" and data.id or nil)
  end)
  row:SetScript("OnEnter", function(self)
    if not (self.data and self.data.id) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.data.id)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  picker.rows[index] = row
  return row
end

local function ShowPicker()
  local lines = picker.lines
  local most = math.max(0, #lines - PICK_SHOWN)
  picker.scroll = math.max(0, math.min(picker.scroll, most))
  local count = math.min(#lines, PICK_SHOWN)
  for index = 1, math.max(count, #picker.rows) do
    local data = index <= count and lines[index + picker.scroll]
    local row = data and PickerRow(index) or picker.rows[index]
    if data then
      row.data = data
      local item = data.kind == "pick"
      for _, part in ipairs({ row.icon, row.name, row.ilvl, row.why, row.state }) do part:SetShown(item) end
      row.head:SetShown(not item)
      row.mark:SetShown(item and data.current)
      row.bar:SetShown(item and data.current)
      row.hover:SetShown(item or data.kind == "clear")
      if item then
        row.icon:SetTexture(C_Item.GetItemIconByID(data.id))
        local name, color = ItemLabel(data.id)
        if data.plain then color = { color[1] * 0.8, color[2] * 0.8, color[3] * 0.8 } end
        row.name:SetText(name)
        row.name:SetTextColor(color[1], color[2], color[3])
        row.ilvl:SetText(data.level > 0 and data.level or "")
        row.why:SetText(data.why and WhyText(data.id, data.why, data.what, data.partial) or ns.Hex(ns.DIM, "no bonus here"))
        row.state:SetText(GearState(data.state))
      elseif data.kind == "clear" then
        row.head:SetText(ns.Hex(ns.LIT, "Empty this slot"))
      elseif data.kind == "empty" then
        row.head:SetText(ns.Hex(ns.DIM, data.text))
      else
        row.head:SetText(data.text:upper())
      end
      row:Show()
    elseif row then
      row:Hide()
    end
  end
  picker:SetHeight(16 + count * PICK_ROW)
end

local function Picker()
  if picker then return picker end
  picker = CreateFrame("Frame", "BiomeTrinketsPicker", window, "BackdropTemplate")
  picker:SetFrameStrata("FULLSCREEN_DIALOG")
  picker:SetWidth(PICK_W)
  picker:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  picker:SetBackdropColor(0.06, 0.06, 0.07, 0.98)
  picker:SetBackdropBorderColor(1, 0.82, 0, 0.5)
  picker:EnableMouse(true)
  picker:EnableMouseWheel(true)
  picker:SetScript("OnMouseWheel", function(self, delta)
    self.scroll = self.scroll - delta * 3
    ShowPicker()
  end)
  picker.rows = {}
  -- A click anywhere else closes it.
  pcall(picker.RegisterEvent, picker, "GLOBAL_MOUSE_DOWN")
  picker:SetScript("OnEvent", function(self)
    if not self:IsShown() then return end
    if self:IsMouseOver() or (self.anchor and self.anchor:IsMouseOver()) then return end
    self:Hide()
  end)
  picker:Hide()
  return picker
end

-- Opens the list for a trinket slot of the boss shown; the same slot again closes it.
local function OpenPicker(index, anchor)
  local p = Picker()
  if p:IsShown() and p.index == index then return p:Hide() end
  local boss = BossByID(window.bossID)
  if not boss then return end
  local current
  local place = 0
  for _, item in ipairs(ns.Plan(boss, ns.preview).gear) do
    if item.loc == "INVTYPE_TRINKET" then
      place = place + 1
      if place == index then current = item.id end
    end
  end
  p.index, p.anchor, p.scroll, p.bossID = index, anchor, 0, boss.id
  p.lines = PickerLines(boss, ns.preview, current)
  p:ClearAllPoints()
  p:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
  p:Show()
  ShowPicker()
end
ns.OpenPicker = function(index) OpenPicker(index, trinketSlots[index]) end
ns.TrinketSlots = function() return trinketSlots end
ns.Picker = function() return picker end

local function TrinketSlot(index)
  if trinketSlots[index] then return trinketSlots[index] end
  local slot = CreateFrame("Button", nil, window.plan)
  slot:SetSize(26, 26)
  slot:SetPoint("TOPLEFT", window.plan, "TOPLEFT", 10 + (index - 1) * 32, -26)
  slot.art = slot:CreateTexture(nil, "BACKGROUND")
  slot.art:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket")
  slot.art:SetAllPoints(slot)
  slot.item = ns.ItemButton(slot, 26)
  slot.item:SetPoint("TOPLEFT", slot, "TOPLEFT", 0, 0)
  local function Clicked(_, button)
    if button == "RightButton" then
      if slot.item.itemID then ns.SetTrinket(window.bossID, index, nil) end
    else
      OpenPicker(index, slot)
    end
  end
  for _, part in ipairs({ slot, slot.item }) do
    part:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    part:SetScript("OnClick", Clicked)
  end
  Tip(slot, "Trinket " .. index .. ": click to choose one of your trinkets.")
  trinketSlots[index] = slot
  return slot
end

-- "After Old Gloomlurker", "After 9 bosses": what a boss waits for.
local function After(boss, mapID)
  local dead, waiting = {}, {}
  for _, entry in ipairs(ns.Bosses(mapID)) do dead[entry.boss.id] = entry.dead end
  for _, need in ipairs(boss.after or {}) do
    if not dead[need] then waiting[#waiting + 1] = need end
  end
  if #waiting == 1 then
    for _, other in ipairs(ns.RAIDS[mapID].bosses) do
      if other.id == waiting[1] then return "After " .. (other.shown or other.name) end
    end
  end
  return ("After %d bosses"):format(#waiting)
end

-- A line of tags; as many as fit, then "+N" for the rest (its tooltip names them).
local function AddTags(list)
  local d, left, shown, rest = window.detail, 0, 0, {}
  for index, spec in ipairs(list) do
    local tag = Tag(index)
    SetTag(tag, spec[1], spec[2], spec[3])
    if #rest > 0 or left + (spec.gap or 0) + tag:GetWidth() > DETAIL_W - 40 then
      tag:Hide()
      rest[#rest + 1] = spec[1]
    else
      shown = index
      tag:ClearAllPoints()
      tag:SetPoint("TOPLEFT", d, "TOPLEFT", left + (spec.gap or 0), -42)
      left = left + (spec.gap or 0) + tag:GetWidth() + 4
    end
  end
  for index = #list + 1, #tags do tags[index]:Hide() end
  if #rest > 0 then
    local more = Tag(#list + 1)
    SetTag(more, "+" .. #rest, false, table.concat(rest, ", "))
    more:ClearAllPoints()
    more:SetPoint("TOPLEFT", d, "TOPLEFT", left, -42)
  end
  return shown
end

local function UpdateHeader(boss, mapID, entry)
  local d = window.detail
  d.name:SetText(boss.shown or boss.name)
  local nextBoss = NextBoss(mapID)
  if entry.dead then
    d.status:SetText(ns.Hex(ns.DIM, "Defeated"))
  elseif boss.id == Fought() then
    d.status:SetText(ns.Hex(ns.RED, "Fighting"))
  elseif nextBoss and nextBoss.id == boss.id then
    d.status:SetText(ns.Hex(ns.GOLD, "Next boss"))
  elseif not entry.open then
    d.status:SetText(ns.Hex(ns.DIM, After(boss, mapID)))
  else
    d.status:SetText("")
  end
  local biomes, _, _, known, area = ns.BossPlace(boss, mapID)
  d.where:SetText((area or (known and "" or "Subzone unknown until its first pull")) .. ((area or not known) and
    "  \194\183  " or "") .. ns.RAIDS[mapID].name)
  local covered, list = ns.Covered(), {}
  for _, kind in ipairs(boss.kinds or {}) do
    list[#list + 1] = { ns.KIND_ONE[kind] or kind, covered.kinds[kind] and true or false,
      (ns.KIND_NAMES[kind] or kind) .. ": what this boss is. Lit: something of yours has a bonus against it." }
  end
  for index, biome in ipairs(ns.SortedBiomes(biomes)) do
    list[#list + 1] = { ns.BIOME_SHORT[biome], covered.biomes[biome] and true or false,
      ns.BIOME_NAMES[biome] .. ": the fight is in this biome. Lit: something of yours has a bonus in it.",
      gap = index == 1 and 8 or 0 }
  end
  if not known then
    list[#list + 1] = { "?", false, "Where in the raid this fight is, is not known yet: more biomes may count. The "
      .. "addon learns it when the boss is pulled.", gap = #list == #(boss.kinds or {}) and 8 or 0 }
  end
  AddTags(list)
  local previewing = ns.previewing and not ns.Raid()
  d.fight:SetShown(previewing)
  d.fight:SetOn(ns.previewFight)
  d.outside:SetShown(previewing)
  d.outside:SetOn(ns.previewOutside)
end

local function UpdatePlan(boss, mapID, plan, wishes)
  local p = window.plan
  local out = ns.Out(boss, mapID, plan)
  -- The two trinkets first, in their slots; then the rest of the gear, the consumables, what the plan takes off.
  local trinkets, shown = {}, {}
  for _, item in ipairs(plan.gear) do
    if item.loc == "INVTYPE_TRINKET" and #trinkets < 2 then
      trinkets[#trinkets + 1] = item
    else
      shown[#shown + 1] = { item.id, item.state, nil, false }
    end
  end
  for index = 1, 2 do
    local slot, item = TrinketSlot(index), trinkets[index]
    slot.item:SetItem(item and item.id, item and item.state)
    slot.item.hint = "Click: choose another trinket.  Right-click: empty this slot."
    local info = item and item.state == "bags" and ns.BonusInfo(item.id, item.why, item.what)
    slot.item.useHint = info and info.use and "Put it on 30 seconds before the pull: a trinket just put on cannot be used."
      or nil
  end
  if picker and picker:IsShown() and picker.bossID ~= boss.id then picker:Hide() end
  local gap = #shown
  for _, item in ipairs(plan.use) do shown[#shown + 1] = { item.id, item.state, item.count, true } end
  local gap2 = #shown
  for _, item in ipairs(out) do shown[#shown + 1] = { item.id, "out", nil, false, true } end
  local parts = {}
  if not plan.autoGear then parts[#parts + 1] = "gear" end
  if not plan.autoUse then parts[#parts + 1] = "consumables" end
  p.mode:SetText(#parts == 0 and ns.Hex(ns.DIM, "Auto: best trinkets, consumables carried")
    or ns.Hex(ns.GOLD, "Edited: " .. table.concat(parts, " and ")))
  -- As many icons as fit left of the plan's mode (and its button).
  local right = p.mode:GetStringWidth() + (#parts > 0 and (p.reset:GetWidth() + 16) or 0) + 20
  local room = math.max(1, math.floor((DETAIL_W - 20 - right - 74) / 32))
  for index = 1, math.max(#shown, #planIcons) do
    local item = index <= room and shown[index]
    if item then
      local icon = PlanIcon(index)
      icon.isUse, icon.isOut = item[4], item[5] or false
      icon.hint = item[5] and "Not in the plan: it makes way." or "Right-click: out of the plan."
      icon:SetItem(item[1], item[2], item[3])
      icon:ClearAllPoints()
      local x = 84 + (index - 1) * 32 + ((gap > 0 and index > gap) and 8 or 0) + ((gap2 > gap and index > gap2) and 8 or 0)
      icon:SetPoint("TOPLEFT", p, "TOPLEFT", x, -26)
    elseif planIcons[index] then
      planIcons[index]:SetItem(nil)
    end
  end
  -- What is left to do, and a consumable for this boss you do not have (the plan only uses those you carry).
  local todo = ns.ToDo(plan)
  local lacks = Lacking(ns.ConsumablesFor(boss))
  local lacking = lacks[1]
  p.todo:SetText(todo .. ((lacking and #plan.gear + #plan.use > 0) and ns.Hex(ns.DIM, "  \194\183  no " .. lacking) or ""))
  local empty = #plan.gear + #plan.use == 0
  p.reset:SetShown(#parts > 0)
  p.mode:SetShown(not empty or #parts > 0)
  p.mode:ClearAllPoints()
  if #parts > 0 then
    p.mode:SetPoint("RIGHT", p.reset, "LEFT", -8, 0)
  else
    p.mode:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 12)
  end
  p.empty:SetShown(empty)
  p.empty:SetWidth(#parts > 0 and (DETAIL_W - 324) or (DETAIL_W - 94))
  if empty then
    -- What would help, as you could get it: a consumable first, then what the lists below hold.
    local text = #parts > 0 and "Nothing chosen: tick gear or consumables below."
      or #lacks > 0 and ("Nothing you have helps here. Get " .. table.concat(lacks, " or ") .. ".")
      or wishes > 0 and ("Nothing you have helps here. " .. wishes .. " item" .. (wishes == 1 and "" or "s")
      .. " in the game would: see below.") or "Nothing in the game has a bonus for this boss."
    p.empty:SetText(text)
  end
end

local function LineFrame(index)
  if lines[index] then return lines[index] end
  local line = CreateFrame("Button", nil, window.list)
  line:SetSize(DETAIL_W - 12, LINE)
  line:SetPoint("TOPLEFT", window.list, "TOPLEFT", 0, -(index - 1) * LINE)
  line.hover = Fill(line, 1, 1, 1, 0.05, "HIGHLIGHT")
  line.hover:SetAllPoints(line)
  line.box = line:CreateTexture(nil, "ARTWORK")
  line.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
  line.box:SetSize(20, 20)
  line.box:SetPoint("LEFT", line, "LEFT", -2, 0)
  line.tick = line:CreateTexture(nil, "ARTWORK", nil, 1)
  line.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  line.tick:SetAllPoints(line.box)
  line.icon = line:CreateTexture(nil, "ARTWORK")
  line.icon:SetSize(18, 18)
  line.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  line.icon:SetPoint("LEFT", line, "LEFT", 22, 0)
  line.name = Text(line, "GameFontHighlight", 160)
  line.name:SetPoint("LEFT", line, "LEFT", 46, 0)
  line.slot = Text(line, "GameFontHighlightSmall", 70)
  line.slot:SetPoint("LEFT", line, "LEFT", 210, 0)
  line.slot:SetTextColor(0.7, 0.7, 0.7)
  line.why = Text(line, "GameFontHighlightSmall", 140)
  line.why:SetPoint("LEFT", line, "LEFT", 284, 0)
  line.state = Text(line, "GameFontHighlightSmall", 64)
  line.state:SetPoint("RIGHT", line, "RIGHT", -2, 0)
  line.state:SetJustifyH("RIGHT")
  line.head = Text(line, "GameFontNormalSmall", 280)
  line.head:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 2, 5)
  line.rule = Fill(line, 1, 0.82, 0, 0.25, "ARTWORK")
  line.rule:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 0, 1)
  line.rule:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 0, 1)
  line.rule:SetHeight(1)
  line.empty = Text(line, "GameFontDisableSmall", DETAIL_W - 40)
  line.empty:SetPoint("LEFT", line, "LEFT", 22, 0)
  line:SetScript("OnClick", function(self)
    local data = self.data
    if not data or not data.id then return end
    if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
      local _, _, _, link = ns.ItemInfo(data.id)
      if link then ChatEdit_InsertLink(link) end
      return
    end
    if data.kind == "gear" then ns.ToggleGear(window.bossID, data.id)
    elseif data.kind == "use" then ns.ToggleUse(window.bossID, data.id) end
  end)
  line:SetScript("OnEnter", function(self)
    local data = self.data
    if not data or not data.id then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(data.id)
    if data.kind == "set" then
      GameTooltip:AddLine(("%s: its bonus needs %d of its %d pieces. You have %d."):format(data.set.name, data.set.need,
        #data.set.pieces, data.have), 1, 0.82, 0, true)
    end
    if data.helps then
      GameTooltip:AddLine(("Fits %d of the bosses still alive here."):format(data.helps), 1, 0.82, 0, true)
    end
    if data.names then
      GameTooltip:AddLine("For: " .. table.concat(data.names, ", "), 1, 0.82, 0, true)
    end
    if data.kind == "packuse" then
      GameTooltip:AddLine(("You have %d; the plans need %d."):format(data.count, data.need or data.bosses), 1, 0.82, 0, true)
    end
    if data.kind == "enchant" then
      GameTooltip:AddLine("An enchant is for good: put it on your weapon before the raid, not for one boss.", 1, 0.82, 0, true)
    end
    local click = (data.kind == "gear" or data.kind == "use") and "Click: in or out of the plan.  " or ""
    GameTooltip:AddLine(click .. "Shift-click: link it.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  line:SetScript("OnLeave", function() GameTooltip:Hide() end)
  lines[index] = line
  return line
end

local ITEM_LINES = { gear = true, use = true, enchant = true, wish = true, set = true, packgear = true, packuse = true,
  packwish = true }

local function ShowLine(line, data)
  line.data = data
  local item = ITEM_LINES[data.kind]
  local check = data.kind == "gear" or data.kind == "use"
  for _, part in ipairs({ line.icon, line.name, line.slot, line.why, line.state }) do part:SetShown(item) end
  line.box:SetShown(check)
  line.tick:SetShown(check and data.checked)
  line.head:SetShown(data.kind == "head")
  line.rule:SetShown(data.kind == "head")
  line.empty:SetShown(data.kind == "empty")
  line.hover:SetShown(check)
  if data.kind == "head" then
    line.head:SetText(data.text:upper() .. ns.Hex(ns.DIM, "  " .. data.count))
  elseif data.kind == "empty" then
    line.empty:SetText(data.text)
  elseif item then
    line.icon:SetTexture(C_Item.GetItemIconByID(data.id))
    local away = data.kind == "wish" or data.kind == "set" or data.kind == "packwish" or data.state == "missing"
      or data.state == "bank"
    line.icon:SetDesaturated(away)
    local name, color = ItemLabel(data.id)
    if data.kind == "set" then name, color = data.set.name, ns.QUALITY[2] end
    if away then color = { color[1] * 0.72, color[2] * 0.72, color[3] * 0.72 } end
    line.name:SetText(name)
    line.name:SetTextColor(color[1], color[2], color[3])
    line.why:SetText(WhyText(data.kind ~= "set" and data.id or nil, data.why, data.what, data.partial,
      data.kind == "use" or data.kind == "enchant"))
    if data.kind == "gear" then
      line.slot:SetText(SlotText(data.loc, data.level))
      line.state:SetText(GearState(data.state))
    elseif data.kind == "use" then
      line.slot:SetText(ns.UseKind(data.id))
      line.state:SetText(UseState(data.state, data.count))
    elseif data.kind == "enchant" then
      line.slot:SetText(ns.UseKind(data.id))
      line.state:SetText(data.state == "applied" and ns.Hex(ns.GREEN, "on weapon") or ns.Hex(ns.DIM, "not on"))
    elseif data.kind == "set" then
      line.slot:SetText(data.set.need .. "-piece set")
      line.state:SetText(ns.Hex(ns.DIM, ("%d/%d"):format(data.have, data.set.need)))
    elseif data.kind == "wish" then
      line.slot:SetText(SlotText(data.loc, data.level, data.id))
      line.state:SetText(ns.Hex(ns.DIM, data.match == "unknown" and "?" or (data.partial and (data.helps or 0) == 0)
        and "some only" or data.helps == 1 and "1 boss" or ((data.helps or 0) .. " bosses")))
    elseif data.kind == "packwish" then
      -- The whole raid's columns: how many bosses, then where it is (here: why it would help).
      line.slot:SetText(SlotText(data.loc, data.level, data.id))
      line.state:SetText(ns.Hex(ns.DIM, data.helps == 1 and "1 boss" or ((data.helps or 0) .. " bosses")))
    elseif data.kind == "packgear" then
      line.slot:SetText(SlotText(data.loc, data.level))
      line.why:SetText(ns.Hex(ns.LIT, data.bosses == 1 and "1 boss" or (data.bosses .. " bosses")))
      line.state:SetText(GearState(data.state))
    elseif data.kind == "packuse" then
      local need = data.need or data.bosses
      line.slot:SetText(ns.UseKind(data.id))
      line.why:SetText(ns.Hex(ns.LIT, data.bosses == 1 and "1 boss" or (data.bosses .. " bosses"))
        .. ns.Hex(ns.DIM, "  \194\183  need " .. need))
      line.state:SetText(ns.Hex(data.count >= need and ns.GREEN or data.count > 0 and ns.AMBER or ns.RED, "have " .. data.count))
    end
  end
  line:Show()
end

-- The lines on screen from `scroll`, and the scroll bar.
local function UpdateLists()
  local all = shownData
  local most = math.max(0, #all - SHOWN)
  scroll = math.max(0, math.min(scroll, most))
  for index = 1, SHOWN do
    local data = all[index + scroll]
    if data then ShowLine(LineFrame(index), data) elseif lines[index] then lines[index]:Hide() end
  end
  local bar = window.bar
  bar:SetShown(most > 0)
  if most > 0 then
    local thumb = math.max(28, LIST_H * SHOWN / #all)
    bar.thumb:SetHeight(thumb)
    bar.thumb:ClearAllPoints()
    bar.thumb:SetPoint("TOP", bar, "TOP", 0, -(LIST_H - thumb) * scroll / most)
  end
end
ns.ScrollLists = function(count)
  scroll = scroll + count
  UpdateLists()
end

local function Update()
  if not (window and window:IsShown()) then return end
  local db = ns.DB()
  for mode, chip in pairs(modeChips) do chip:SetOn(db.hud.mode == mode) end
  window.cardOn:SetOn(not db.hud.off)
  window.minimap:SetOn(not db.minimap.hide)
  local role, set = ns.Role(), ns.RoleSet()
  for name, chip in pairs(window.roles) do
    chip:SetOn(name == role)
    chip:SetLabel(chip.short .. ((name == role and not set) and "?" or ""))
    chip:SetWidth(chip.fixed)
  end
  for _, chip in pairs(modeChips) do chip:SetAlpha(db.hud.off and 0.4 or 1) end
  window.only:SetOn(not db.window.allClasses)
  window.move:SetLabel(db.hud.locked and "Move" or "Lock")
  window.move:SetOn(not db.hud.locked)
  window.preview:SetOn(ns.previewing)
  for mapID, tab in pairs(tabs) do tab:SetOn(mapID == ns.preview) end

  local mapID = ns.preview
  local boss = Selected(mapID)
  local key = boss and boss.id or RAID
  if lastShown ~= key then scroll, lastShown = 0, key end
  window.bossID = boss and boss.id or nil
  UpdateBosses(mapID, key)
  local d, p = window.detail, window.plan
  if boss then
    local entry
    for _, e in ipairs(ns.Bosses(mapID)) do if e.boss.id == boss.id then entry = e end end
    UpdateHeader(boss, mapID, entry)
    local plan = ns.Plan(boss, mapID)
    local all, wishes = BossLines(boss, mapID, plan)
    shownData = all
    p:Show()
    UpdatePlan(boss, mapID, plan, wishes)
  else
    -- The whole raid.
    local all, pack = RaidLines(mapID)
    shownData = all
    d.name:SetText("Whole raid")
    d.status:SetText("")
    d.where:SetText(("%d boss%s still alive  \194\183  %s"):format(pack.bosses, pack.bosses == 1 and "" or "es",
      ns.RAIDS[mapID].name))
    -- What the bosses still alive are, and where they are fought: how many of each.
    local covered, counts, order, biomeCount = ns.Covered(), {}, {}, {}
    for _, entry in ipairs(ns.Bosses(mapID)) do
      if not entry.dead then
        for _, kind in ipairs(entry.boss.kinds or {}) do
          if not counts[kind] then order[#order + 1] = kind end
          counts[kind] = (counts[kind] or 0) + 1
        end
        for biome in pairs((ns.BossPlace(entry.boss, mapID))) do biomeCount[biome] = (biomeCount[biome] or 0) + 1 end
      end
    end
    local list = {}
    for _, kind in ipairs(order) do
      list[#list + 1] = { (ns.KIND_ONE[kind] or kind) .. "  " .. counts[kind], covered.kinds[kind] and true or false,
        ("%d of the bosses still alive are %s."):format(counts[kind], ns.KIND_NAMES[kind] or kind), count = counts[kind] }
    end
    for _, biome in ipairs(ns.SortedBiomes(biomeCount)) do
      list[#list + 1] = { ns.BIOME_SHORT[biome] .. "  " .. biomeCount[biome], covered.biomes[biome] and true or false,
        ("%d of the bosses still alive are fought in %s areas."):format(biomeCount[biome], ns.BIOME_NAMES[biome]),
        count = biomeCount[biome] }
    end
    -- What you have something for first (it is why your gear works here), then the most bosses.
    for index, spec in ipairs(list) do spec.order = index end
    table.sort(list, function(a, b)
      if a[2] ~= b[2] then return a[2] end
      if (a.count or 0) ~= (b.count or 0) then return (a.count or 0) > (b.count or 0) end
      return a.order < b.order
    end)
    AddTags(list)
    d.fight:Hide()
    d.outside:Hide()
    p:Hide()
    -- What is left to do for the whole raid, where a boss's plan would be: fetch, buy, stock up.
    local bank, missing, short = 0, 0, 0
    for _, item in ipairs(pack.gear) do
      if item.state == "bank" then bank = bank + 1 elseif item.state == "missing" then missing = missing + 1 end
    end
    for _, item in ipairs(pack.use) do
      if item.state == "bank" then bank = bank + 1 elseif item.count < (item.need or item.bosses) then short = short + 1 end
    end
    local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
    local parts = {}
    if bank > 0 then parts[#parts + 1] = ns.Hex(ns.AMBER, "Fetch " .. plural(bank, "item", "items") .. " from the bank") end
    if missing > 0 then parts[#parts + 1] = ns.Hex(ns.RED, plural(missing, "planned item", "planned items") .. " missing") end
    if short > 0 then parts[#parts + 1] = ns.Hex(ns.AMBER, plural(short, "consumable", "consumables") .. " short") end
    if #pack.buy > 0 then
      parts[#parts + 1] = ns.Hex(ns.AMBER, "Get: " .. table.concat(Lacking(pack.buy), ", "))
    end
    window.raidSummary:SetText(#parts > 0 and table.concat(parts, ns.Hex(ns.DIM, "  \194\183  "))
      or ns.Hex(ns.GREEN, "All set: what your plans use is with you"))
    window.raidBox.label:SetText("BEFORE YOU GO" .. ns.Hex(ns.DIM, ("  \194\183  %d boss%s left"):format(pack.bosses,
      pack.bosses == 1 and "" or "es")))
  end
  window.raidBox:SetShown(not boss)
  UpdateLists()
end

-------------------------------------------------------------------------------
-- Building it
-------------------------------------------------------------------------------
local function ScrollBar()
  local bar = CreateFrame("Frame", nil, window)
  bar:SetPoint("TOPRIGHT", window.list, "TOPRIGHT", 0, 0)
  bar:SetSize(12, LIST_H)
  bar.track = Fill(bar, 1, 1, 1, 0.06)
  bar.track:SetAllPoints(bar)
  bar:EnableMouse(true)
  -- A click on the track pages towards it.
  bar:SetScript("OnMouseDown", function(self)
    local _, y = GetCursorPosition()
    local _, thumbY = self.thumb:GetCenter()
    y = y / (self:GetEffectiveScale() or 1)
    ns.ScrollLists((thumbY and y > thumbY) and -SHOWN or SHOWN)
  end)
  bar.thumb = CreateFrame("Button", nil, bar)
  bar.thumb:SetWidth(12)
  bar.thumb.fill = Fill(bar.thumb, 1, 1, 1, 0.35, "ARTWORK")
  bar.thumb.fill:SetAllPoints(bar.thumb)
  -- The thumb follows the mouse while held.
  bar.thumb:SetScript("OnMouseDown", function(self)
    local _, y = GetCursorPosition()
    self.from, self.start = y / (self:GetEffectiveScale() or 1), scroll
  end)
  bar.thumb:SetScript("OnMouseUp", function(self) self.from = nil end)
  bar.thumb:SetScript("OnUpdate", function(self)
    if not self.from then return end
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then self.from = nil return end
    local _, y = GetCursorPosition()
    y = y / (self:GetEffectiveScale() or 1)
    local most = math.max(1, #shownData - SHOWN)
    local track = math.max(1, LIST_H - self:GetHeight())
    local want = math.floor(self.start + (self.from - y) / track * most + 0.5)
    if want ~= scroll then
      scroll = want
      UpdateLists()
    end
  end)
  return bar
end

local function Build()
  window = CreateFrame("Frame", "BiomeTrinketsWindow", UIParent, "BackdropTemplate")
  window:SetSize(W, H)
  window:SetPoint("CENTER", UIParent, "CENTER", 60, 40) -- clear of the raid card, top left, while previewing
  window:SetFrameStrata("DIALOG")
  window:SetClampedToScreen(true)
  window:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  window:SetBackdropColor(0.045, 0.045, 0.055, 0.96)
  window:SetBackdropBorderColor(0.2, 0.2, 0.22, 1)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  window:SetScript("OnShow", Update)
  window:SetScript("OnHide", function() -- the preview lasts only as long as the window
    ns.previewing, ns.previewFight, ns.previewOutside = false, false, false
    ns.Refresh()
  end)
  UISpecialFrames = UISpecialFrames or {}
  table.insert(UISpecialFrames, "BiomeTrinketsWindow") -- Escape closes it

  local title = Text(window, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -12)
  title:SetText("Biome Trinkets")
  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", 0, 0)
  window.minimap = CheckBox(window, "Minimap button", function()
    local minimap = ns.DB().minimap
    minimap.hide = not minimap.hide
    ns.Refresh()
  end, "A button on the minimap that opens this window. /biome minimap does the same.")
  window.minimap:SetPoint("LEFT", title, "RIGHT", 16, 0)
  -- What you play: the plans and lists keep to it. One button a role; the one lit is yours ("?": your class's usual
  -- one, not chosen yet: a click on it confirms it).
  window.roles = {}
  local right = -36
  local SHORT = { physical = "Physical", spells = "Spells", healer = "Healer", tank = "Tank" }
  for index = #ns.ROLES, 1, -1 do
    local role = ns.ROLES[index]
    local chip = Chip(window, SHORT[role] .. "?", function() ns.SetRole(role) end,
      "Your role on this character: " .. ns.ROLE_NAMES[role] .. ". Plans and lists keep to gear and consumables for it.")
    chip.fixed = chip:GetWidth() -- room for the "?": a button does not grow into the next
    chip:SetHeight(18)
    chip:SetPoint("TOPRIGHT", window, "TOPRIGHT", right, -10)
    right = right - chip:GetWidth() - 2
    chip.role, chip.short = role, SHORT[role]
    window.roles[role] = chip
  end
  window.roleLabel = Text(window, "GameFontDisableSmall")
  window.roleLabel:SetPoint("RIGHT", window, "TOPRIGHT", right - 4, -19)
  window.roleLabel:SetText("Role:")
  window.only = CheckBox(window, "Only what I would use", function()
    local w = ns.DB().window
    w.allClasses = not w.allClasses
    ns.Refresh()
  end, "Ticked: only gear your class wears (its armour, near your level) and your role uses, and its consumables. "
    .. "Unticked: everything in the game with a bonus.")
  window.only:SetPoint("TOPRIGHT", window, "TOPRIGHT", -14, -40)

  -- The raids, as tabs.
  local left = PAD - 6
  for _, mapID in ipairs(RaidOrder()) do
    local tab = Tab(window, ns.RAIDS[mapID].name, function()
      ns.preview, ns.previewFight, ns.previewOutside = mapID, false, false
      selected[mapID], scroll = nil, 0
      ns.Refresh()
    end)
    tab:SetPoint("TOPLEFT", window, "TOPLEFT", left, -36)
    left = left + tab:GetWidth() + 2
    tabs[mapID] = tab
  end
  local rule = Fill(window, 1, 1, 1, 0.08)
  rule:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -62)
  rule:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, -62)
  rule:SetHeight(1)

  -- The boss list.
  local bossHead = Text(window, "GameFontNormalSmall")
  bossHead:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + 2, BODY - 4)
  bossHead:SetText("BOSSES")
  window.bossCount = Text(window, "GameFontDisableSmall")
  window.bossCount:SetPoint("TOPRIGHT", window, "TOPLEFT", PAD + LIST_W - 4, BODY - 4)
  window.bossCount:SetJustifyH("RIGHT")
  local split = Fill(window, 1, 1, 1, 0.07)
  split:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + LIST_W + 8, BODY + 2)
  split:SetSize(1, H - FOOT + BODY - 6)

  -- The detail.
  local d = CreateFrame("Frame", nil, window)
  d:SetPoint("TOPLEFT", window, "TOPLEFT", DETAIL_X, BODY)
  d:SetSize(DETAIL_W, H - FOOT + BODY)
  window.detail = d
  d.name = Text(d, "GameFontNormalLarge", DETAIL_W - 150)
  d.name:SetPoint("TOPLEFT", d, "TOPLEFT", 0, -2)
  d.status = Text(d, "GameFontNormal", 150)
  d.status:SetPoint("TOPRIGHT", d, "TOPRIGHT", 0, -4)
  d.status:SetJustifyH("RIGHT")
  d.where = Text(d, "GameFontDisableSmall", DETAIL_W - 270) -- clear of the preview's two buttons
  d.where:SetPoint("TOPLEFT", d, "TOPLEFT", 0, -24)
  d.fight = Chip(d, "Show as in combat", function()
    ns.previewFight, ns.previewOutside = not ns.previewFight, false
    ns.Refresh()
  end, "The raid card as it looks during this boss's fight, with your combat setting below.")
  d.fight:SetHeight(18)
  d.fight:SetPoint("TOPRIGHT", d, "TOPRIGHT", 0, -22)
  d.outside = Chip(d, "Outside its wing", function()
    ns.previewOutside, ns.previewFight = not ns.previewOutside, false
    ns.Refresh()
  end, "The raid card before you walk to this boss: every boss that can be pulled at that point of the raid.")
  d.outside:SetHeight(18)
  d.outside:SetPoint("RIGHT", d.fight, "LEFT", -4, 0)

  -- The plan: what the raid card shows for this boss, and what is left to do.
  local p = CreateFrame("Frame", nil, d, "BackdropTemplate")
  p:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  p:SetBackdropColor(1, 1, 1, 0.03)
  p:SetBackdropBorderColor(1, 1, 1, 0.08)
  p:SetPoint("TOPLEFT", d, "TOPLEFT", 0, PLAN_TOP)
  p:SetSize(DETAIL_W, PLAN_H)
  window.plan = p
  p.label = Text(p, "GameFontNormalSmall")
  p.label:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -8)
  p.label:SetText("PLAN FOR THIS BOSS")
  p.todo = Text(p, "GameFontHighlightSmall", 300)
  p.todo:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -8)
  p.todo:SetJustifyH("RIGHT")
  p.reset = Chip(p, "Reset to auto", function() ns.ResetPlan(window.bossID) end,
    "Back to your best trinkets for this boss and the consumables you carry that fit it.")
  p.reset:SetHeight(18)
  p.reset:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -8, 8)
  p.mode = Text(p, "GameFontHighlightSmall", 200)
  p.mode:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 12)
  p.mode:SetJustifyH("RIGHT")
  p.empty = Text(p, "GameFontDisableSmall", DETAIL_W - 180)
  p.empty:SetPoint("TOPLEFT", p, "TOPLEFT", 84, -32)
  -- For the whole raid, in the plan's place: what is left to do.
  local r = CreateFrame("Frame", nil, d, "BackdropTemplate")
  r:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  r:SetBackdropColor(1, 1, 1, 0.03)
  r:SetBackdropBorderColor(1, 1, 1, 0.08)
  r:SetPoint("TOPLEFT", d, "TOPLEFT", 0, PLAN_TOP)
  r:SetSize(DETAIL_W, PLAN_H)
  window.raidBox = r
  r.label = Text(r, "GameFontNormalSmall")
  r.label:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -8)
  r.label:SetText("BEFORE YOU GO" .. ns.Hex(ns.DIM, "  \194\183  every plan of the bosses still alive"))
  window.raidSummary = Text(r, "GameFontHighlightSmall", DETAIL_W - 20)
  window.raidSummary:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -26)
  window.raidSummary:SetWordWrap(true)
  window.raidSummary:SetJustifyV("TOP")
  window.raidSummary:SetHeight(28)

  -- The lists, scrolled with the mouse wheel or the bar.
  local list = CreateFrame("Frame", nil, window)
  list:SetPoint("TOPLEFT", window, "TOPLEFT", DETAIL_X, LIST_TOP)
  list:SetSize(DETAIL_W, LIST_H)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta) ns.ScrollLists(-delta * 3) end)
  window.list = list
  window.bar = ScrollBar()

  -- The raid card's settings.
  local foot = Fill(window, 1, 1, 1, 0.08)
  foot:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 1, FOOT)
  foot:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -1, FOOT)
  foot:SetHeight(1)
  local cardLabel = Text(window, "GameFontNormalSmall")
  cardLabel:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", PAD, 15)
  cardLabel:SetText("RAID CARD")
  window.cardOn = CheckBox(window, "Show it", function()
    local hud = ns.DB().hud
    hud.off = not hud.off
    ns.Refresh()
  end, "The card shows in raids: the bosses you can pull now and their plans.")
  window.cardOn:SetPoint("LEFT", cardLabel, "RIGHT", 10, 0)
  local inFight = Text(window, "GameFontDisableSmall")
  inFight:SetPoint("LEFT", window.cardOn, "RIGHT", 16, 0)
  inFight:SetText("In combat:")
  local x = inFight
  for _, mode in ipairs({ { "show", "Stays" }, { "fade", "Fades" }, { "hide", "Hides" } }) do
    local chip = Chip(window, mode[2], function()
      ns.DB().hud.mode = mode[1]
      ns.Refresh()
    end)
    chip:SetPoint("LEFT", x, "RIGHT", x == inFight and 8 or 4, 0)
    x = chip
    modeChips[mode[1]] = chip
  end
  local reset = Chip(window, "Reset position", function() ns.ResetCard() end, "The card back at its first place.")
  reset:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PAD, 10)
  window.move = Chip(window, "Move", function()
    local hud = ns.DB().hud
    hud.locked = not hud.locked
    ns.Refresh()
  end, "Unlock the card to drag it; Lock when it is where you want it.")
  window.move:SetPoint("RIGHT", reset, "LEFT", -4, 0)
  window.preview = Chip(window, "Preview", function()
    ns.previewing, ns.previewFight, ns.previewOutside = not ns.previewing, false, false
    ns.Refresh()
  end, "The card as it will look when the boss chosen in the list is next, also one already dead. Click through the "
    .. "bosses to see each. Ends when the window closes.")
  window.preview:SetPoint("RIGHT", window.move, "LEFT", -4, 0)
  window:Hide()
end

-- Opens the window on the raid you are in, or on the last one looked at, at the next boss.
function ns.Open()
  if not window then Build() end
  local raid = ns.Raid()
  if raid then ns.preview = raid end
  if window:IsShown() then
    window:Hide()
  else
    selected, scroll = {}, 0
    window:Show() -- OnShow draws it
  end
end

function ns.Window() return window end
-- For the test: the window's parts, choosing a boss in the list (RAID: the whole raid), scrolling the lists.
ns.RAID_ROW = RAID
function ns.WindowParts() return bossRows, lines, planIcons, tags, shownData end
function ns.Select(id) selected[ns.preview] = id ; scroll = 0 ; Update() end
function ns.Scroll(count) ns.ScrollLists(count) end

table.insert(ns.listeners, Update)

function BiomeTrinkets_OnAddonCompartmentClick()
  ns.Open()
end

-------------------------------------------------------------------------------
-- The minimap button
-------------------------------------------------------------------------------
-- With LibDataBroker and LibDBIcon loaded (another addon brings them) the button is theirs, and goes wherever your
-- minimap addon puts such buttons. Without them it is a plain round one of our own, under the name LibDBIcon gives
-- its buttons, so minimap addons treat both alike. Its place: an angle in degrees, 0 at the right, counter-clockwise,
-- as LibDBIcon counts it (BiomeTrinketsDB.minimap.minimapPos).
local NAME = "BiomeTrinkets"
local ICON = 134413 -- the addon's icon in the addon list (Briarwood Reed)
local made          -- the button is there: ours or LibDBIcon's
local own           -- ours, when LibDBIcon is not there
local appliedHide   -- the setting last applied: shown or hidden only when it changes, not against a minimap addon

local function FillTooltip(tooltip)
  local here, biomes, coming = ns.Summary()
  local green = ns.GREEN
  tooltip:AddLine("Biome Trinkets", green[1], green[2], green[3])
  tooltip:AddLine(here, 1, 1, 1, true)
  tooltip:AddLine("Biomes: " .. biomes, 0.85, 0.85, 0.85, true)
  if coming then tooltip:AddLine(coming, 0.85, 0.85, 0.85, true) end
  tooltip:AddLine("Click: the window. Right-click: what the addon sees, in chat. Drag: move it.", 0.5, 0.5, 0.5, true)
end

local function Click(_, mouseButton)
  if mouseButton == "RightButton" then SlashCmdList.BIOMETRINKETS("where") else ns.Open() end
end

local function Place()
  local angle = math.rad(ns.DB().minimap.minimapPos)
  own:ClearAllPoints()
  own:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * (Minimap:GetWidth() / 2 + 5),
    math.sin(angle) * (Minimap:GetHeight() / 2 + 5))
end

-- The angle from the minimap's centre to the cursor.
local function Follow()
  local x, y = GetCursorPosition()
  local midX, midY = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  x, y, midX, midY, scale = ns.Plain(x), ns.Plain(y), ns.Plain(midX), ns.Plain(midY), ns.Plain(scale)
  if not (x and y and midX and midY and scale and scale > 0) then return end
  ns.DB().minimap.minimapPos = math.deg(math.atan2(y / scale - midY, x / scale - midX)) % 360
  Place()
end

local function MakeOwn()
  own = CreateFrame("Button", "LibDBIcon10_" .. NAME, Minimap)
  own:SetSize(31, 31)
  own:SetFrameStrata("MEDIUM")
  own:SetFrameLevel(8)
  own:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local ring = own:CreateTexture(nil, "OVERLAY")
  ring:SetSize(50, 50)
  ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  ring:SetPoint("TOPLEFT", own, "TOPLEFT", 0, 0)
  local back = own:CreateTexture(nil, "BACKGROUND")
  back:SetSize(24, 24)
  back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  back:SetPoint("CENTER", own, "CENTER", 0, 0)
  local icon = own:CreateTexture(nil, "ARTWORK")
  icon:SetSize(18, 18)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  icon:SetPoint("CENTER", own, "CENTER", 0, 0)
  own:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  own:RegisterForDrag("LeftButton")
  own:SetScript("OnClick", Click)
  own:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Follow) end)
  own:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  own:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    FillTooltip(GameTooltip)
    GameTooltip:Show()
  end)
  own:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Something else showing it (a minimap button collector) does not undo "hidden".
  own:HookScript("OnShow", function(self)
    if ns.DB().minimap.hide then self:Hide() end
  end)
  Place()
  Minimap:HookScript("OnSizeChanged", Place)
end

local function ApplyMinimap()
  local hide = ns.DB().minimap.hide
  if not made or hide == appliedHide then return end
  appliedHide = hide
  local icons = LibStub and LibStub("LibDBIcon-1.0", true)
  if icons and icons:IsRegistered(NAME) then
    if hide then icons:Hide(NAME) else icons:Show(NAME) end
  elseif own then
    own:SetShown(not hide)
  end
end

-- At login, when every addon, and the libraries they bring, are loaded.
local function MakeButton()
  if made or not Minimap then return end
  made = true
  local broker = LibStub and LibStub("LibDataBroker-1.1", true)
  local icons = LibStub and LibStub("LibDBIcon-1.0", true)
  if broker and icons then
    local object = broker:GetDataObjectByName(NAME) or broker:NewDataObject(NAME, {
      type = "launcher", text = "Biome Trinkets", icon = ICON, OnClick = Click, OnTooltipShow = FillTooltip,
    })
    if not icons:IsRegistered(NAME) then icons:Register(NAME, object, ns.DB().minimap) end
  else
    MakeOwn()
  end
  ApplyMinimap()
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  MakeButton()
end)
table.insert(ns.listeners, ApplyMinimap)
