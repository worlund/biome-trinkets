-- Biome Trinkets: the raid card, and the pieces the window shares with it. Small and see-through, as wide as what is
-- in it. One boss to pull: its name, what it is, and its plan's icons. Several (outside the wings): a line for each,
-- its name and icons. An amber edge: in your bags, to put on or use (a click does it, out of combat). Grey: not with
-- you. Nothing left to pull: no card.
-- In combat it stays, fades or hides, as set in the window.
local _, ns = ...

local PAD = 8              -- around the card's content
local LINE = 5             -- between two bosses
local GAP = 6              -- between icons
local BIG, SMALL = 26, 20  -- icons of a boss alone, and of one of several
local MOST_BIG, MOST_SMALL = 8, 4
ns.HUD_BOSSES = 5          -- bosses shown at most: as many as can be pulled at once (The Barrow Deeps)
local FADED = 0.35
local WHITE = "Interface\\Buttons\\WHITE8x8"

local card
local rows = {}
local fighting = false -- combat began: PLAYER_REGEN_DISABLED comes before InCombatLockdown() is true
ns.preview = 2981       -- the window's raid: the one the card shows outside raids, when moved or previewed
ns.previewing = false   -- the window's Preview: the card for that raid, as it looks there
ns.previewFight = false -- the preview: the chosen boss is being fought
ns.previewOutside = false -- the preview: you are not in the boss's part of the raid yet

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
-- `flat` (the raid card): no badge but a thin edge, amber when there is something to do.
function ns.ItemButton(parent, size, flat)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints(button)
  button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if flat then
    -- Amber around black: on a black line it shows against an icon of any colour.
    button.todo = button:CreateTexture(nil, "BACKGROUND", nil, 0)
    button.todo:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    button.todo:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    button.todo:SetColorTexture(ns.AMBER[1], ns.AMBER[2], ns.AMBER[3], 1)
    button.line = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    button.line:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 1)
    button.line:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, -1)
    button.line:SetColorTexture(0, 0, 0, 1)
  end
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
    self.badge:SetShown(not flat and state ~= nil and ns.BADGE[state] ~= nil)
    if flat then self.todo:SetShown(state == "bags") end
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
-- A boss's row. Alone: the name, what it is, and the icons on a line of their own. One of several: the name, and
-- small icons at the right edge.
local function Row(index)
  if rows[index] then return rows[index] end
  local row = CreateFrame("Frame", nil, card)
  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.info:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -16)
  row.info:SetJustifyH("LEFT")
  row.info:SetWordWrap(false)
  row.icons = {}
  for slot = 1, MOST_BIG do
    local icon = ns.ItemButton(row, BIG, true)
    icon:SetScript("OnClick", ns.EquipClick)
    row.icons[slot] = icon
  end
  rows[index] = row
  return row
end

local left = 0 -- bosses on the card
-- Shown, faded or hidden: in a raid only (or while moved or previewed), and in combat as set.
local function Apply()
  if not card then return end
  local db = ns.DB()
  local raid = ns.Raid()
  local moving = not db.hud.locked
  local preview = raid == nil and ns.previewing
  local inFight = fighting or (InCombatLockdown and InCombatLockdown()) or (preview and ns.previewFight)
  local show = moving or (((raid ~= nil and left > 0) or preview) and not db.hud.off
    and not (inFight and db.hud.mode == "hide"))
  card:SetShown(show)
  card:SetAlpha((inFight and db.hud.mode == "fade" and not moving) and FADED or 1)
  card:EnableMouse(moving)
  for _, row in ipairs(rows) do
    for _, icon in ipairs(row.icons) do icon:EnableMouse(not inFight) end -- no clicks caught in a fight
  end
end

-------------------------------------------------------------------------------
-- Consumables used with a click on the card, out of combat. Only the client's secure buttons may use an item, and an
-- addon may make, place, show or change them only out of combat. So one is laid over each consumable on the card
-- that you carry, out of combat, and taken off (unanchored and hidden) as combat begins:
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

-- One over each consumable on the card that you carry and have not used: "/use item:ID", and for an oil or stone the
-- weapon it goes on ("/use 16").
local function PlaceUsers()
  local index = 0
  for _, row in ipairs(rows) do
    for _, icon in ipairs(row:IsShown() and row.icons or {}) do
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
        icon.hint = slot and "Click: put it on your weapon (out of combat)." or "Click: use it (out of combat)."
        user:Show()
      end
    end
  end
end
function ns.CardUsers() return users end

-- A boss's plan as icons, left to right: its gear, then its consumables. A trinket to put on goes in the place of one
-- the plan takes off (its tooltip says which). Returns how many are shown.
local function FillIcons(row, plan, out, alone)
  local shown, off = {}, {}
  for _, item in ipairs(out) do off[#off + 1] = item end
  for _, item in ipairs(plan.gear) do
    local swap
    if item.state == "bags" and item.loc == "INVTYPE_TRINKET" then swap = table.remove(off, 1) end
    shown[#shown + 1] = { item = item, swap = swap }
  end
  for _, item in ipairs(plan.use) do shown[#shown + 1] = { item = item, use = true } end
  local size = alone and BIG or SMALL
  local count = math.min(#shown, alone and MOST_BIG or MOST_SMALL)
  for slot, icon in ipairs(row.icons) do
    local entry = slot <= count and shown[slot]
    if entry then
      local item = entry.item
      icon.isUse, icon.slotID, icon.hint, icon.useHint = entry.use, entry.swap and entry.swap.slot, nil, nil
      if item.state == "bags" and not entry.use then
        icon.hint = entry.swap and "Click: put it on in place of " .. ns.ItemName(entry.swap.id) .. " (out of combat)."
          or "Click: put it on (out of combat)."
        local info = ns.BonusInfo(item.id, item.why, item.what)
        if info and info.use then
          icon.useHint = "Put it on 30 seconds before the pull: a trinket just put on cannot be used."
        end
      end
      icon:SetSize(size, size)
      icon:SetItem(item.id, item.state, entry.use and item.count or nil)
      icon:ClearAllPoints()
      if alone then
        icon:SetPoint("TOPLEFT", row, "TOPLEFT", (slot - 1) * (BIG + GAP) + 2, -36)
      else
        icon:SetPoint("RIGHT", row, "RIGHT", -(count - slot) * (SMALL + GAP) - 2, 0)
      end
    else
      icon:SetItem(nil)
    end
  end
  return count
end

-- A boss's row filled in. Returns the width it needs.
local function FillRow(row, boss, mapID, alone)
  local plan = ns.Plan(boss, mapID)
  local count = FillIcons(row, plan, ns.Out(boss, mapID, plan), alone)
  row.name:SetText(boss.shown or boss.name)
  row.name:ClearAllPoints()
  row.info:SetShown(alone)
  local size = alone and BIG or SMALL
  local icons = count > 0 and count * (size + GAP) - GAP + 4 or 0 -- 2 more on each side for the edge
  if alone then
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.name:SetTextColor(ns.GOLD[1], ns.GOLD[2], ns.GOLD[3])
    local biomes = ns.BiomeText(boss, mapID)
    row.info:SetText(ns.KindText(boss) .. (biomes ~= "" and (ns.Hex(ns.DIM, "  \194\183  ") .. biomes) or ""))
    row:SetHeight(count > 0 and (36 + BIG + 2) or 28)
    return math.max(row.name:GetStringWidth(), row.info:GetStringWidth(), icons)
  end
  row.name:SetPoint("LEFT", row, "LEFT", 0, 0)
  row.name:SetTextColor(ns.LIT[1], ns.LIT[2], ns.LIT[3])
  row:SetHeight(count > 0 and SMALL + 4 or 16)
  return row.name:GetStringWidth() + (count > 0 and icons + 14 or 0)
end

local function Update()
  if not card then return end
  local db = ns.DB()
  local raid = ns.Raid()
  local free = not fighting and not Locked() -- the use buttons may change
  if free then ReleaseUsers() end
  local mapID = raid or ns.preview
  local list = ns.Upcoming(mapID, ns.Checkpoint())
  left = math.min(#list, ns.HUD_BOSSES)
  -- In a raid the card speaks for itself: a title only while it is moved or previewed.
  local title = not db.hud.locked and "Drag me, then Lock in /biome" or (not raid and ns.previewing) and "Preview" or ""
  card.title:SetText(title)
  local top = PAD + (title ~= "" and 14 or 0)
  local width = math.max(60, card.title:GetStringWidth())
  local y = top
  for index = 1, math.max(left, #rows) do
    local row = index <= left and Row(index) or rows[index]
    if index <= left then
      width = math.max(width, FillRow(row, list[index].boss, mapID, left == 1))
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
      y = y + row:GetHeight() + (index < left and LINE or 0)
    end
    row:SetShown(index <= left)
  end
  for index = 1, left do rows[index]:SetWidth(width) end
  card:SetSize(width + 2 * PAD, y + PAD)
  Apply()
  if free and raid and card:IsShown() then PlaceUsers() end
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
  card:SetSize(120, 60)
  card:SetFrameStrata("HIGH") -- other addons' bars drew over it in MEDIUM (seen in game, 2026-12-06)
  card:SetClampedToScreen(true)
  card:SetBackdrop({ bgFile = WHITE })
  card:SetBackdropColor(0, 0, 0, 0.4)
  card:SetMovable(true)
  card:RegisterForDrag("LeftButton")
  card:SetScript("OnDragStart", card.StartMoving)
  card:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    ns.DB().hud.point = { point, relPoint, x, y }
  end)
  card.title = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  card.title:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -6)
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
