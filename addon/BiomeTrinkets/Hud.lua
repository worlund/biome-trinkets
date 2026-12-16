-- Biome Trinkets: the raid card, and the pieces the window shares with it. Top left, small and see-through: the
-- bosses likely next, what each is, and its plan: the gear to wear and the consumables to use, each with a badge
-- (a tick: on you; a question mark: in your bags, to put on or use: a click, out of combat, puts gear on or uses a
-- consumable; a cross: not with you).
-- After them, grey, the trinkets the plan takes off. The next boss's plan says what is left to do ("2 to equip").
-- In combat it stays, fades or hides, as set in the window.
local _, ns = ...

local WIDTH = 300
local BIG, SMALL = 26, 18 -- icons of the next boss's plan, and of the others'
local PER_NEXT, PER_LATER = 8, 4
ns.HUD_BOSSES = 3    -- bosses shown at most
ns.CARD_TOP = 22     -- the card's title line
local FADED = 0.35
local WHITE = "Interface\\Buttons\\WHITE8x8"

local card
local rows = {}
local fighting = false -- combat began: PLAYER_REGEN_DISABLED comes before InCombatLockdown() is true
ns.preview = 2981       -- the window's raid: the one the card shows outside raids, when moved or previewed
ns.previewing = false   -- the window's Preview: the card for that raid, as it looks there
ns.previewFight = nil   -- an encounter ID: the preview shows that boss's fight, in combat

-------------------------------------------------------------------------------
-- Colours. Green, amber and red say what to do (done, do it, cannot); gold marks what is chosen or matters; a
-- kind or biome nothing of yours has a bonus for is grey.
-------------------------------------------------------------------------------
ns.GOLD = { 1, 0.82, 0 }
ns.AMBER = { 1, 0.66, 0.12 }
ns.RED = { 1, 0.3, 0.25 }
ns.DIM = { 0.5, 0.5, 0.5 }
ns.LIT = { 0.95, 0.95, 0.95 }
ns.QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0.25, 0.6, 1 },
  [4] = { 0.7, 0.35, 1 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 } }

function ns.Hex(color, text)
  return ("|cff%02x%02x%02x%s|r"):format(color[1] * 255, color[2] * 255, color[3] * 255, text)
end

-- The client's ready-check marks: a shape for each state, so that colour is not the only sign.
ns.BADGE = {
  worn = "Interface\\RaidFrame\\ReadyCheck-Ready", applied = "Interface\\RaidFrame\\ReadyCheck-Ready",
  bags = "Interface\\RaidFrame\\ReadyCheck-Waiting",
  bank = "Interface\\RaidFrame\\ReadyCheck-NotReady", missing = "Interface\\RaidFrame\\ReadyCheck-NotReady",
  out = "Interface\\Buttons\\UI-MinusButton-Up",
}
-- What each state asks of you, for tooltips and the lists.
ns.STATE_TEXT = {
  worn = "You wear it.", applied = "It is on you.", bags = "In your bags: put it on, or use it before the pull.",
  bank = "In your bank: not with you.", missing = "You do not have it.",
  out = "The plan takes this off: put on the trinket with the question mark in its place.",
}

-- An item's icon that shows its tooltip, with a badge in its corner for its state ("worn", "applied", "bags",
-- "bank", "missing", "out"; none for nil), a count (consumables) and its cooldown (a trinket just put on cannot be
-- used for 30 seconds). Not with you, or to take off: grey.
function ns.ItemButton(parent, size)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints(button)
  button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
  button.cooldown:SetAllPoints(button)
  if button.cooldown.SetHideCountdownNumbers then button.cooldown:SetHideCountdownNumbers(true) end
  -- The badge and the count above the cooldown's swipe.
  local over = CreateFrame("Frame", nil, button)
  over:SetAllPoints(button)
  over:SetFrameLevel(button:GetFrameLevel() + 4)
  local mark = math.max(10, math.floor(size * 0.5))
  button.badge = over:CreateTexture(nil, "OVERLAY", nil, 2)
  button.badge:SetSize(mark, mark)
  button.badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", math.floor(mark / 3), math.floor(mark / 3))
  button.badge:Hide()
  button.count = over:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, 0)
  button:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    if self.stateName and ns.STATE_TEXT[self.stateName] then
      local color = (self.stateName == "worn" or self.stateName == "applied") and ns.GREEN
        or self.stateName == "bags" and ns.AMBER or self.stateName == "out" and ns.DIM or ns.RED
      GameTooltip:AddLine(ns.STATE_TEXT[self.stateName], color[1], color[2], color[3], true)
    end
    if self.useHint then GameTooltip:AddLine(self.useHint, 1, 0.82, 0, true) end
    if self.hint then GameTooltip:AddLine(self.hint, 0.6, 0.6, 0.6, true) end
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function button:SetItem(itemID, state, count)
    self.itemID, self.stateName = itemID, state
    self.icon:SetTexture(itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID) or nil)
    if state and ns.BADGE[state] then self.badge:SetTexture(ns.BADGE[state]) end
    self.badge:SetShown(state ~= nil and ns.BADGE[state] ~= nil)
    self.count:SetText(count and count > 0 and tostring(count) or "")
    local away = state == "bank" or state == "missing"
    self.icon:SetDesaturated(away or state == "out")
    self.icon:SetAlpha((away or state == "out") and 0.55 or 1)
    local cooldown = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local start, duration, enable = 0, 0, 1
    if itemID and cooldown then
      local ok, a, b, c = pcall(cooldown, itemID)
      if ok then start, duration, enable = ns.Plain(a) or 0, ns.Plain(b) or 0, ns.Plain(c) end
    end
    -- enable 0: a potion's cooldown waits for the end of the fight; there is nothing to count down yet.
    if type(start) == "number" and type(duration) == "number" and duration > 1.5 and enable ~= 0 and enable ~= false then
      self.cooldown:SetCooldown(start, duration)
      self.cooldown:Show()
    else
      self.cooldown:Hide()
    end
    self:SetShown(itemID ~= nil)
  end
  return button
end

-- "Dragonkin  ·  Forest, Mountain", with "+?" where the fight's subzone is not known yet. Also each half.
function ns.BossLine(boss, mapID)
  local kinds = {}
  for _, kind in ipairs(boss.kinds or {}) do kinds[#kinds + 1] = ns.KIND_ONE[kind] or ns.KIND_NAMES[kind] or kind end
  local biomes, _, _, known = ns.BossPlace(boss, mapID)
  local where = ns.Names(biomes, ns.BIOME_NAMES, ns.BIOME_SHORT)
  if not known then where = (where ~= "" and where .. " " or "") .. "+?" end
  local what = #kinds > 0 and table.concat(kinds, ", ") or "?"
  where = where ~= "" and where or "no biome"
  return what .. "  \194\183  " .. where, what, where
end

-- A boss's kinds: white where something of yours has a bonus against it, grey where nothing does.
function ns.KindText(boss)
  local covered, out = ns.Covered(), {}
  for _, kind in ipairs(boss.kinds or {}) do
    local name = ns.KIND_ONE[kind] or ns.KIND_NAMES[kind] or kind
    out[#out + 1] = ns.Hex(covered.kinds[kind] and ns.LIT or ns.DIM, name)
  end
  return #out > 0 and table.concat(out, ", ") or "?"
end

-- The biomes of a boss's fight that something of yours has a bonus in (the others say nothing to you), and "?"
-- while its subzone is not known.
function ns.BiomeText(boss, mapID)
  local covered, out = ns.Covered(), {}
  local biomes, _, _, known = ns.BossPlace(boss, mapID)
  for _, biome in ipairs(ns.SortedBiomes(biomes)) do
    if covered.biomes[biome] then out[#out + 1] = ns.Hex(ns.LIT, ns.BIOME_SHORT[biome]) end
  end
  if not known then out[#out + 1] = ns.Hex(ns.DIM, "?") end
  return table.concat(out, ", ")
end

function ns.SortedBiomes(set)
  local list = {}
  for biome in pairs(set) do list[#list + 1] = biome end
  table.sort(list, function(a, b) return ns.BIOME_SHORT[a] < ns.BIOME_SHORT[b] end)
  return list
end

-- What is left to do before a boss: "Plan ready", or "2 to equip  ·  1 to use  ·  1 in bank  ·  1 missing".
function ns.ToDo(plan)
  local equip, use, bank, missing = 0, 0, 0, 0
  for _, item in ipairs(plan.gear) do
    if item.state == "bags" then equip = equip + 1
    elseif item.state == "bank" then bank = bank + 1
    elseif item.state ~= "worn" then missing = missing + 1 end
  end
  for _, item in ipairs(plan.use) do
    if item.state == "bags" then use = use + 1
    elseif item.state == "bank" then bank = bank + 1
    elseif item.state ~= "applied" then missing = missing + 1 end
  end
  local parts = {}
  if equip > 0 then parts[#parts + 1] = ns.Hex(ns.AMBER, equip .. " to equip") end
  if use > 0 then parts[#parts + 1] = ns.Hex(ns.AMBER, use .. " to use") end
  if bank > 0 then parts[#parts + 1] = ns.Hex(ns.RED, bank .. " in bank") end
  if missing > 0 then parts[#parts + 1] = ns.Hex(ns.RED, missing .. " missing") end
  if #parts == 0 then return (#plan.gear + #plan.use > 0) and ns.Hex(ns.GREEN, "Plan ready") or "", true end
  return table.concat(parts, ns.Hex(ns.DIM, "  \194\183  ")), false
end

-- A click on a plan's gear in your bags puts it on, out of combat: a trinket where the plan takes one off.
function ns.EquipClick(self)
  if self.isUse or self.stateName ~= "bags" or not self.itemID then return end
  ns.Equip(self.itemID, self.slotID)
end

-------------------------------------------------------------------------------
-- The card
-------------------------------------------------------------------------------
-- A boss's row. The first (the next boss, or the fight) has its plan on a line of its own, in big icons, and what
-- is left to do; the others have small icons at the end of their name.
local function Row(index)
  if rows[index] then return rows[index] end
  local row = CreateFrame("Frame", nil, card)
  row:SetWidth(WIDTH - 16)
  if index == 1 then
    row:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -ns.CARD_TOP)
  else
    row:SetPoint("TOPLEFT", rows[index - 1], "BOTTOMLEFT", 0, -ns.CARD_GAP)
  end
  row.name = row:CreateFontString(nil, "OVERLAY", index == 1 and "GameFontNormal" or "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.info:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -16)
  row.info:SetWidth(WIDTH - 16)
  row.info:SetJustifyH("LEFT")
  row.info:SetWordWrap(false)
  if index == 1 then
    row.todo = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.todo:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
    row.todo:SetJustifyH("RIGHT")
  end
  row.icons = {}
  local size = index == 1 and BIG or SMALL
  for slot = 1, index == 1 and PER_NEXT or PER_LATER do
    local icon = ns.ItemButton(row, size)
    if index == 1 then
      icon:SetPoint("TOPLEFT", row, "TOPLEFT", (slot - 1) * (BIG + 7), -34)
      icon:SetScript("OnClick", ns.EquipClick)
    else
      icon:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(slot - 1) * (SMALL + 6) - 4, 2)
    end
    row.icons[slot] = icon
  end
  rows[index] = row
  return row
end
ns.CARD_GAP = 6

-- Shown, faded or hidden: in a raid only (or while moved or previewed), and in combat as set.
local function Apply()
  if not card then return end
  local db = ns.DB()
  local raid = ns.Raid()
  local moving = not db.hud.locked
  local preview = raid == nil and ns.previewing
  local inFight = fighting or (InCombatLockdown and InCombatLockdown()) or (preview and ns.previewFight ~= nil)
  local show = moving or ((raid ~= nil or preview) and not db.hud.off and not (inFight and db.hud.mode == "hide"))
  card:SetShown(show)
  card:SetAlpha((inFight and db.hud.mode == "fade" and not moving) and FADED or 1)
  card:EnableMouse(moving)
  for _, row in ipairs(rows) do
    for _, icon in ipairs(row.icons) do icon:EnableMouse(not inFight) end -- no clicks caught in a fight
  end
end

-------------------------------------------------------------------------------
-- Consumables used with a click on the card, out of combat. Only the client's secure buttons may use an item, and an
-- addon may make, place, show or change them only out of combat. So one is laid over each consumable of the next
-- boss's plan that you carry, out of combat, and taken off (unanchored and hidden) as combat begins:
-- PLAYER_REGEN_DISABLED comes before the client's lockdown. The card stays an ordinary frame, free to fade or hide in
-- a fight.
-------------------------------------------------------------------------------
local users = {}
local function Locked() return InCombatLockdown and InCombatLockdown() end

local function User(index)
  if users[index] then return users[index] end
  local user = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  user:RegisterForClicks("AnyUp", "AnyDown") -- the template answers on the one the player's setting asks for
  user:SetAttribute("type", "macro")
  user:SetScript("OnEnter", function(self)
    local icon = self.icon
    local show = icon and icon.GetScript and icon:GetScript("OnEnter")
    if show then show(icon) end
  end)
  user:SetScript("OnLeave", function() GameTooltip:Hide() end)
  user:Hide()
  users[index] = user
  return user
end

-- All of them off the card. Not in the lockdown: then they are already off.
local function ReleaseUsers()
  if Locked() then return end
  for _, user in ipairs(users) do
    user:ClearAllPoints()
    user:Hide()
    user.icon = nil
  end
end

-- One over each consumable of a row that you carry and have not used: "/use item:ID", and for an oil or stone the
-- weapon it goes on ("/use 16").
local function PlaceUsers(row)
  local index = 0
  for _, icon in ipairs(row.icons) do
    if icon:IsShown() and icon.isUse and icon.itemID and icon.stateName == "bags" and not ns.Permanent(icon.itemID) then
      index = index + 1
      local user = User(index)
      local slot = ns.CoatingSlot(icon.itemID)
      user:SetAttribute("macrotext", "/use item:" .. icon.itemID .. (slot and ("\n/use " .. slot) or ""))
      user:SetFrameStrata("HIGH")
      user:SetFrameLevel(icon:GetFrameLevel() + 10)
      user:ClearAllPoints()
      user:SetAllPoints(icon)
      user.icon = icon
      icon.hint = slot and ("Click: put it on your weapon (out of combat).") or "Click: use it (out of combat)."
      user:Show()
    end
  end
end
function ns.CardUsers() return users end

-- A boss's plan as icons: its gear, then its consumables, then (first row, after a gap) the trinkets it takes off.
-- The first row's left to right, at most `room`; the others' end at the right edge. Returns how many are shown.
local function FillIcons(row, plan, out, first, room)
  local shown, slots = {}, {}
  for _, item in ipairs(out or {}) do slots[#slots + 1] = item.slot end
  for _, item in ipairs(plan.gear) do
    local slotID
    if item.state == "bags" and item.loc == "INVTYPE_TRINKET" then slotID = table.remove(slots, 1) end
    shown[#shown + 1] = { item.id, item.state, nil, false, slotID, item.why, item.what }
  end
  for _, item in ipairs(plan.use) do shown[#shown + 1] = { item.id, item.state, item.count, true } end
  local plain = #shown
  for _, item in ipairs(first and out or {}) do shown[#shown + 1] = { item.id, "out" } end
  local count = math.min(#shown, #row.icons, room or #row.icons)
  for slot, icon in ipairs(row.icons) do
    local item = slot <= count and shown[first and slot or (count - slot + 1)]
    if item then
      icon.isUse, icon.slotID = item[4], item[5]
      icon.hint = item[2] == "bags" and not item[4] and "Click: put it on (out of combat)." or nil
      local info = item[2] == "bags" and not item[4] and ns.BonusInfo(item[1], item[6], item[7])
      icon.useHint = info and info.use and "Put it on 30 seconds before the pull: a trinket just put on cannot be used."
        or nil
      icon:SetItem(item[1], item[2], item[3])
      if first then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", row, "TOPLEFT", (slot - 1) * (BIG + 7) + (slot > plain and 10 or 0), -34)
      end
    else
      icon:SetItem(nil)
    end
  end
  return count
end

local function Update()
  if not card then return end
  local db = ns.DB()
  local raid, engaged = ns.Raid()
  local free = not fighting and not Locked() -- the use buttons may change
  if free then ReleaseUsers() end
  local mapID = raid or ns.preview
  local previewing = not raid and ns.previewing -- in a raid the card is the raid's
  local fight = previewing and ns.previewFight or nil
  local list = ns.Upcoming(mapID, fight)
  local count = math.min(#list, ns.HUD_BOSSES)
  if list[1] and list[1].tier == 0 then count = 1 end -- in a fight only that boss matters
  local status = (engaged or fight) and "fighting" or "next"
  card.title:SetText(ns.RAIDS[mapID].name .. "  \194\183  " .. status
    .. (previewing and "  \194\183  preview" or "")
    .. (db.hud.locked and "" or "  \194\183  drag me, then Lock in /biome"))
  local height = ns.CARD_TOP
  for index = 1, math.max(count, #rows) do
    local entry = index <= count and list[index]
    local row = entry and Row(index) or rows[index]
    if entry then
      local boss = entry.boss
      local plan = ns.Plan(boss, mapID)
      local out = index == 1 and ns.Out(boss, mapID, plan) or nil
      row.name:SetText(boss.shown or boss.name)
      local biomes = ns.BiomeText(boss, mapID)
      row.info:SetText(ns.KindText(boss) .. (biomes ~= "" and (ns.Hex(ns.DIM, "  \194\183  ") .. biomes) or ""))
      local rowHeight, icons
      if index == 1 then
        row.todo:SetText((ns.ToDo(plan)))
        row.name:SetWidth(WIDTH - 16 - row.todo:GetStringWidth() - 8)
        row.info:SetWidth(WIDTH - 16)
        icons = FillIcons(row, plan, out, true)
        rowHeight = icons > 0 and (34 + BIG + 4) or 30
      else
        icons = FillIcons(row, plan, nil, false)
        row.name:SetWidth(WIDTH - 16 - icons * (SMALL + 6) - 8)
        rowHeight = 30
      end
      row:SetHeight(rowHeight)
      height = height + rowHeight + (index > 1 and ns.CARD_GAP or 0)
      row:Show()
    elseif row then
      row:Hide()
    end
  end
  if count == 0 then
    card.title:SetText(ns.RAIDS[mapID].name .. "  \194\183  every boss is dead")
  end
  card:SetHeight(height + 6)
  Apply()
  if free and raid and card:IsShown() and rows[1] and rows[1]:IsShown() then PlaceUsers(rows[1]) end
end

local function Place()
  local point = ns.DB().hud.point
  card:ClearAllPoints()
  if type(point) == "table" then
    card:SetPoint(point[1], UIParent, point[2], point[3], point[4])
  else
    card:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24, -180)
  end
end

local function Build()
  card = CreateFrame("Frame", "BiomeTrinketsCard", UIParent, "BackdropTemplate")
  card:SetSize(WIDTH, 60)
  card:SetFrameStrata("HIGH") -- other addons' bars drew over it in MEDIUM (seen in game, 2026-12-06)
  card:SetClampedToScreen(true)
  card:SetBackdrop({ bgFile = WHITE })
  card:SetBackdropColor(0, 0, 0, 0.5)
  card:SetMovable(true)
  card:RegisterForDrag("LeftButton")
  card:SetScript("OnDragStart", card.StartMoving)
  card:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    ns.DB().hud.point = { point, relPoint, x, y }
  end)
  card.title = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -5)
  card.title:SetWidth(WIDTH - 16)
  card.title:SetJustifyH("LEFT")
  card.title:SetWordWrap(false)
  Place()
end

-- Back at its first place (it can end up under something else).
function ns.ResetCard()
  ns.DB().hud.point = nil
  if card then Place() end
end

function ns.Card() return card, rows end
-- The card alone again (a buff came or went): its badges follow, without reading your bags again.
function ns.UpdateCard() if card then Update() end end

table.insert(ns.listeners, function()
  if not card then Build() end
  Update()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
  fighting = event == "PLAYER_REGEN_DISABLED"
  if fighting then
    ReleaseUsers() -- now, before the lockdown
    Apply()
  else
    Update() -- the use buttons back
  end
end)
