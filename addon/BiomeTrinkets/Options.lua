-- Biome Trinkets: the window (/biome). How the raid card behaves, and for each boss of a raid what it is and
-- the trinkets you wear for it: click one of yours to choose it, click a chosen one to take it out.
local _, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8x8"
local WIDTH, ROW, ICON = 830, 30, 22
local NAME_W, KIND_W, BIOME_W = 180, 100, 250 -- five biomes fit (seen in game, 2026-12-16)
local window
local modeChips, raidChips = {}, {}
local rows = {}

local function RaidOrder()
  local list = {}
  for mapID in pairs(ns.RAIDS) do list[#list + 1] = mapID end
  table.sort(list)
  return list
end

local function Chip(parent, text, onClick)
  local chip = CreateFrame("Button", nil, parent, "BackdropTemplate")
  chip:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  chip.label = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  chip.label:SetPoint("CENTER", chip, "CENTER", 0, 0)
  chip.label:SetText(text)
  chip:SetSize(math.max(40, chip.label:GetStringWidth() + 18), 20)
  chip:SetScript("OnClick", onClick)
  function chip:SetOn(on)
    if on then
      self:SetBackdropColor(0.1, 0.35, 0.15, 1)
      self:SetBackdropBorderColor(ns.GREEN[1], ns.GREEN[2], ns.GREEN[3], 1)
    else
      self:SetBackdropColor(0.08, 0.08, 0.09, 1)
      self:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
    end
  end
  chip:SetOn(false)
  return chip
end

local function Text(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  if width then text:SetWidth(width) end
  return text
end

-- A slot for a chosen trinket: dark when empty.
local function Slot(parent)
  local slot = ns.ItemButton(parent, ICON)
  slot.empty = parent:CreateTexture(nil, "BACKGROUND")
  slot.empty:SetColorTexture(1, 1, 1, 0.08)
  slot.empty:SetAllPoints(slot)
  return slot
end

-- The preview shows the fight of the boss clicked; the same boss again ends it.
local function PreviewFight(id)
  ns.previewing = true
  ns.previewFight = ns.previewFight ~= id and id or nil
  ns.Refresh()
end

local function Row(index)
  if rows[index] then return rows[index] end
  local row = CreateFrame("Frame", nil, window)
  row:SetSize(WIDTH - 24, ROW)
  row:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -112 - (index - 1) * ROW)
  row.stripe = row:CreateTexture(nil, "BACKGROUND")
  row.stripe:SetAllPoints(row)
  row.stripe:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.03 or 0)
  row.name = Text(row, "GameFontHighlight", NAME_W)
  row.name:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.pick = CreateFrame("Button", nil, row) -- the name: a click previews the card during this boss's fight
  row.pick:SetPoint("LEFT", row, "LEFT", 0, 0)
  row.pick:SetSize(NAME_W, ROW)
  row.pick:SetScript("OnClick", function() PreviewFight(row.bossID) end)
  row.kinds = Text(row, nil, KIND_W)
  row.kinds:SetPoint("LEFT", row, "LEFT", 4 + NAME_W, 0)
  row.biomes = Text(row, nil, BIOME_W)
  row.biomes:SetPoint("LEFT", row, "LEFT", 4 + NAME_W + KIND_W, 0)
  local left = 4 + NAME_W + KIND_W + BIOME_W
  row.slots = {}
  for slot = 1, ns.PRESET_MAX do
    local button = Slot(row)
    button:SetPoint("LEFT", row, "LEFT", left + (slot - 1) * (ICON + 4), 0)
    button:SetScript("OnClick", function(self)
      if self.itemID then ns.TogglePreset(row.bossID, self.itemID) end
    end)
    row.slots[slot] = button
  end
  row.mine = {}
  row.mineLeft = left + ns.PRESET_MAX * (ICON + 4) + 14
  rows[index] = row
  return row
end

-- Your trinkets with a bonus, in a row's last column: lit where they fit the boss.
local function Mine(row, index)
  if row.mine[index] then return row.mine[index] end
  local button = ns.ItemButton(row, ICON)
  button:SetPoint("LEFT", row, "LEFT", row.mineLeft + (index - 1) * (ICON + 3), 0)
  button:SetScript("OnClick", function(self)
    if self.itemID then ns.TogglePreset(row.bossID, self.itemID) end
  end)
  row.mine[index] = button
  return button
end

local function Update()
  if not (window and window:IsShown()) then return end
  local db = ns.DB()
  for mode, chip in pairs(modeChips) do chip:SetOn(db.hud.mode == mode) end
  window.move.label:SetText(db.hud.locked and "Move the card" or "Lock the card")
  window.move:SetOn(not db.hud.locked)
  for mapID, chip in pairs(raidChips) do chip:SetOn(mapID == ns.preview) end
  window.preview.label:SetText(ns.previewing and "End the preview" or "Preview the card")
  window.preview:SetOn(ns.previewing)

  local mapID = ns.preview
  local owned = ns.Owned()
  local count = 0
  for index, entry in ipairs(ns.Bosses(mapID)) do
    count = index
    local boss, row = entry.boss, Row(index)
    row.bossID = boss.id
    row.name:SetText((boss.shown or boss.name) .. (entry.dead and "  (dead)" or ""))
    if boss.id == ns.previewFight then
      row.name:SetTextColor(1, 0.82, 0)
    elseif entry.dead then
      row.name:SetTextColor(0.5, 0.5, 0.5)
    else
      row.name:SetTextColor(1, 1, 1)
    end
    local _, kinds, biomes = ns.BossLine(boss, mapID)
    row.kinds:SetText(kinds)
    row.biomes:SetText(biomes)
    local chosen = ns.Preset(boss.id)
    local worn = {}
    for _, item in ipairs(owned) do worn[item.id] = item.worn end
    for slot, button in ipairs(row.slots) do
      button:SetItem(chosen[slot], chosen[slot] and worn[chosen[slot]])
      button:Show() -- an empty slot stays, dark
    end
    -- Those that fit the boss first, as many as the row holds.
    local fitting, other = {}, {}
    for _, item in ipairs(owned) do
      table.insert(ns.Fits(item.id, boss, mapID) and fitting or other, item)
    end
    for _, item in ipairs(other) do fitting[#fitting + 1] = item end
    local shown = 0
    for _, item in ipairs(fitting) do
      if row.mineLeft + (shown + 1) * (ICON + 3) > WIDTH - 24 then break end
      shown = shown + 1
      local button = Mine(row, shown)
      button:SetItem(item.id, item.worn)
      button:SetAlpha(ns.Fits(item.id, boss, mapID) and 1 or 0.3)
    end
    for index2 = shown + 1, #row.mine do row.mine[index2]:Hide() end
    row:Show()
  end
  for index = count + 1, #rows do rows[index]:Hide() end
  -- One line for the last column's heading: what it holds, or that you carry nothing for it. Two texts on that
  -- line printed over each other (seen in game, 2026-12-16).
  window.mineHead:SetText(#owned == 0 and "You carry no trinket with a biome or creature bonus"
    or "Your trinkets with a bonus (bright: fits this boss)")
  window.footer:ClearAllPoints()
  window.footer:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -118 - count * ROW)
  window:SetHeight(164 + count * ROW)
end

local function Build()
  window = CreateFrame("Frame", "BiomeTrinketsWindow", UIParent, "BackdropTemplate")
  window:SetSize(WIDTH, 400)
  window:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  window:SetFrameStrata("DIALOG")
  window:SetClampedToScreen(true)
  window:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  window:SetBackdropColor(0.04, 0.04, 0.05, 0.95)
  window:SetBackdropBorderColor(0, 0, 0, 1)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  window:SetScript("OnShow", Update)
  window:SetScript("OnHide", function() -- the preview lasts only as long as the window
    ns.previewing, ns.previewFight = false, nil
    ns.Refresh()
  end)
  UISpecialFrames = UISpecialFrames or {}
  table.insert(UISpecialFrames, "BiomeTrinketsWindow") -- Escape closes it

  local title = Text(window, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -12)
  title:SetText("Biome Trinkets")
  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", 0, 0)

  local cardLabel = Text(window)
  cardLabel:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -44)
  cardLabel:SetText("Raid card in combat:")
  local left = 14 + cardLabel:GetStringWidth() + 10
  for _, mode in ipairs({ { "show", "Stays" }, { "fade", "Fades" }, { "hide", "Hides" }, { "off", "Card off" } }) do
    local chip = Chip(window, mode[2], function()
      ns.DB().hud.mode = mode[1]
      ns.Refresh()
    end)
    chip:SetPoint("TOPLEFT", window, "TOPLEFT", left, -40)
    left = left + chip:GetWidth() + 6
    modeChips[mode[1]] = chip
  end
  window.move = Chip(window, "Lock the card", function()
    local hud = ns.DB().hud
    hud.locked = not hud.locked
    ns.Refresh()
  end)
  window.move:SetWidth(110)
  window.move:SetPoint("TOPLEFT", window, "TOPLEFT", left + 14, -40)
  local reset = Chip(window, "Put it back", function() ns.ResetCard() end)
  reset:SetPoint("LEFT", window.move, "RIGHT", 6, 0)

  left = 14
  for _, mapID in ipairs(RaidOrder()) do
    local chip = Chip(window, ns.RAIDS[mapID].name, function()
      ns.preview, ns.previewFight = mapID, nil
      ns.Refresh()
    end)
    chip:SetPoint("TOPLEFT", window, "TOPLEFT", left, -68)
    left = left + chip:GetWidth() + 6
    raidChips[mapID] = chip
  end
  window.preview = Chip(window, "Preview the card", function()
    ns.previewing, ns.previewFight = not ns.previewing, nil
    ns.Refresh()
  end)
  window.preview:SetWidth(120)
  window.preview:SetPoint("TOPLEFT", window, "TOPLEFT", left + 14, -68)

  local heads = { { "Boss", 0 }, { "Is", NAME_W }, { "Biomes", NAME_W + KIND_W }, { "Wear", NAME_W + KIND_W + BIOME_W },
    { "", NAME_W + KIND_W + BIOME_W + ns.PRESET_MAX * (ICON + 4) + 14 } }
  for _, head in ipairs(heads) do
    local text = Text(window, "GameFontDisableSmall")
    text:SetPoint("TOPLEFT", window, "TOPLEFT", 16 + head[2], -96)
    text:SetText(head[1])
    window.mineHead = text -- the last
  end

  window.footer = Text(window, "GameFontDisableSmall", WIDTH - 28)
  window.footer:SetWordWrap(true)
  window.footer:SetText("Click one of your trinkets to wear it for that boss (two at most); click a chosen one to take it out. "
    .. "Without a choice the card shows those that fit. \"+?\": the subzone of that fight is not known yet; "
    .. "its biomes are added once the boss is pulled. Preview the card: as it looks in the raid in view. "
    .. "Then click a boss's name to see its fight, in combat as set above.")
  window:Hide()
end

-- Opens the window on the raid you are in, or on the last one looked at.
function ns.Open()
  if not window then Build() end
  local raid = ns.Raid()
  if raid then ns.preview = raid end
  if window:IsShown() then
    window:Hide()
  else
    window:Show()
    Update()
  end
end

function ns.Window() return window end

table.insert(ns.listeners, Update)

function BiomeTrinkets_OnAddonCompartmentClick()
  ns.Open()
end
