-- Biome Trinkets: the window and the minimap button.
--
-- One window, three pages. Everything on it is a chip you click: lit means on.
--   Plan: what to wear against each boss of a dungeon or raid (Setups.lua draws it).
--   Mappings: your own corrections, for the place you are in, for an item you
--     drop on the page, or for a boss. A chip with a * differs from the
--     built-in lists.
--   Settings: the mark's style, size, pulse and colour, and what is shown at all.
local ADDON, ns = ...

local WIDTH, PAD, ROW = 500, 14, 22
local HEAD = PAD + 34                 -- the title and the pages' chips: a page starts this far down
local LABEL = 56                      -- width of the row labels on the left
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local ICON = 134413                   -- Briarwood Reed's icon
local PREVIEW_ICONS = { 134413, 133712, 135229 } -- a pink, a grey and a green icon to judge the mark on
local PAGES = { "plan", "mappings", "settings" }
local PAGE_NAMES = { plan = "Plan", mappings = "Mappings", settings = "Settings" }
local BIOME_ORDER = { "forest", "marsh", "wasteland", "desert", "snowy", "mountain", "haunted", "cavern", "city",
  "volcanic" }
-- The game's creature types first, then the kinds it has no type for, by name.
local KIND_ORDER = { "beast", "demon", "dragonkin", "elemental", "giant", "humanoid", "mechanical", "undead" }
do
  local narrow = {}
  for kind in pairs(ns.KIND_WITHIN) do narrow[#narrow + 1] = kind end
  table.sort(narrow, function(a, b) return ns.KIND_NAMES[a] < ns.KIND_NAMES[b] end)
  for _, kind in ipairs(narrow) do KIND_ORDER[#KIND_ORDER + 1] = kind end
end

-- The flat pieces, the measures and the order of the kinds, for the plan's page (Setups.lua).
ns.UI = { KIND_ORDER = KIND_ORDER, WIDTH = WIDTH, PAD = PAD, ROW = ROW }

local panel
local page = "plan"    -- which page shows
local tab = "places"   -- on Mappings. "places": the place you are in. "items": an item you picked. "bosses".
local placeIndex = 1   -- which of the names of where you are (dungeon or zone first, then subzone)
local pickedItem       -- item ID
local editBoss         -- a boss picked to correct, wherever its dungeon is (from the plan, or from its list here)

-------------------------------------------------------------------------------
-- Small flat widgets
-------------------------------------------------------------------------------
local function Text(parent, size, r, g, b)
  local text = parent:CreateFontString(nil, "OVERLAY")
  text:SetFont(FONT, size, "")
  text:SetTextColor(r or 0.85, g or 0.85, b or 0.85)
  return text
end

-- A chip: a flat button that is lit when on. `changed` adds a * to its text.
local function Chip(parent, label, width, onClick)
  local chip = CreateFrame("Button", nil, parent)
  chip:SetSize(width, ROW - 4)
  chip.fill = chip:CreateTexture(nil, "BACKGROUND")
  chip.fill:SetAllPoints(chip)
  chip.text = Text(chip, 10)
  chip.text:SetPoint("CENTER", chip, "CENTER", 0, 0)
  chip.label = label
  function chip:SetState(on, changed)
    local color = ns.Accent()
    self.on = on and true or false
    if on then
      self.fill:SetColorTexture(color[1], color[2], color[3], 0.9)
      self.text:SetTextColor(0.05, 0.05, 0.05)
    else
      self.fill:SetColorTexture(1, 1, 1, 0.07)
      self.text:SetTextColor(0.7, 0.7, 0.7)
    end
    self.text:SetText(self.label .. (changed and " *" or ""))
  end
  chip:SetScript("OnClick", function(self) onClick(self) end)
  chip:SetState(false)
  return chip
end

ns.UI.Chip, ns.UI.Text = Chip, Text

-------------------------------------------------------------------------------
-- What the Mappings page is about
-------------------------------------------------------------------------------
-- The place, item or boss the chips edit: subject, id, name. Nothing when none is picked.
local function Subject()
  if tab == "bosses" then -- the boss picked to correct; else the one in effect: targeted, being fought, or picked
    local key = editBoss or ns.Boss()
    if not key then return nil end
    return "bosses", key, ns.BossName(key)
  end
  if tab == "items" then
    if not pickedItem then return nil end
    return "items", pickedItem, ns.ItemName(pickedItem)
  end
  local seen = ns.Seen()
  if #seen == 0 then return nil end
  if placeIndex > #seen then placeIndex = 1 end
  return "places", seen[placeIndex].key, seen[placeIndex].name
end

local function PickFromCursor()
  local kind, itemID = GetCursorInfo()
  if kind == "item" and type(itemID) == "number" then
    pickedItem = itemID
    ClearCursor()
    return true
  end
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------
local Update

-- The bosses of a dungeon, two to a row, where the biome chips are on the other tabs. Returns the height
-- they take. In the dungeon you are in a click says "this one is next"; in another it picks the boss to
-- correct. The one the chips below are about is lit.
local function ShowBosses(bosses, current, here)
  local mappings = panel.pages.mappings
  local width = (WIDTH - 2 * PAD - 4) / 2
  for index, entry in ipairs(bosses) do
    local chip = panel.bossChips[index]
    if not chip then
      chip = Chip(mappings, "", width, function(self)
        if self.here then
          editBoss = nil
          ns.PickBoss(self.bossKey)
        else
          editBoss = self.bossKey
          Update()
        end
      end)
      chip:SetPoint("TOPLEFT", mappings, "TOPLEFT", PAD + ((index - 1) % 2) * (width + 4),
        panel.upperTop - 16 - math.floor((index - 1) / 2) * ROW)
      panel.bossChips[index] = chip
    end
    chip.bossKey, chip.here = entry.key, here
    chip.label = entry.name .. (next(ns.Effective("bosses", entry.key, "kinds")) and "" or " ?")
    chip:SetState(entry.key == current, ns.HasOwn("bosses", entry.key))
    chip:SetAlpha(entry.dead and 0.35 or 1) -- dead in this run: no longer counted
    chip:Show()
  end
  for index = #bosses + 1, #panel.bossChips do panel.bossChips[index]:Hide() end
  return 16 + math.ceil(#bosses / 2) * ROW + 8
end

local function UpdateSettings()
  local db = ns.DB()
  for style, chip in pairs(panel.styles) do chip:SetState(db.style == style) end
  for size, chip in pairs(panel.sizes) do chip:SetState(db.size == size) end
  for name, swatch in pairs(panel.colors) do swatch.ring:SetShown(db.color == name) end
  panel.pulse:SetState(db.pulse)
  panel.tooltip:SetState(db.tooltip)
  panel.creature:SetState(db.creature)
  panel.minimap:SetState(not db.minimap.hide)
  panel.card:SetState(type(db.setups) == "table" and type(db.setups.card) == "table" and db.setups.card.show)
end

-- Returns the height the page takes.
local function UpdateMappings()
  panel.tabs.places:SetState(tab == "places")
  panel.tabs.items:SetState(tab == "items")
  panel.tabs.bosses:SetState(tab == "bosses")

  local subject, id, name = Subject()
  local isItem, isBoss = tab == "items", tab == "bosses"
  local upper = panel.biomeHeight -- how tall the part between the name and the kinds is
  panel.slot:SetShown(isItem)
  panel.pick13:SetShown(isItem)
  panel.pick14:SetShown(isItem)
  panel.name:ClearAllPoints()
  panel.name:SetPoint("LEFT", isItem and panel.slot or panel.subjectRow, isItem and "RIGHT" or "LEFT", isItem and 8 or 0, 0)
  panel.name:SetWidth(WIDTH - 2 * PAD - (isItem and 30 + 8 + 22 + 4 + 22 + 8 or 0))
  if isItem then
    panel.slot.icon:SetTexture(pickedItem and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(pickedItem) or nil)
    for slotID, pick in pairs({ [13] = panel.pick13, [14] = panel.pick14 }) do
      pick.itemID = GetInventoryItemID("player", slotID)
      pick.icon:SetTexture(pick.itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(pick.itemID) or nil)
    end
    panel.name:SetText(name or "Drop an item on the square,\nor click one of your trinkets")
    panel.kindsLabel:SetText("STRONGER AGAINST")
  elseif isBoss then
    -- The dungeon of the boss picked to correct, else the one you are in.
    local _, _, here = ns.Instance()
    local instance, bosses, viewed = ns.Instance(editBoss and ns.BossInstance(editBoss) or nil)
    local key, how = ns.Boss()
    if editBoss then key, how = editBoss, "edit" end
    local why = { target = "your target", fight = "this fight", picked = "picked: until it dies or you leave",
      edit = "picked to correct" }
    panel.name:SetText(not instance and "No boss list for this place"
      or key and (name .. "  |cff808080(" .. why[how] .. ")|r")
      or "Every boss still alive counts.\nClick the one you are about to fight to narrow it.")
    panel.kindsLabel:SetText("THIS BOSS IS")
    panel.biomesLabel:SetText(instance and ("BOSSES OF " .. instance:upper()) or "BOSSES")
    upper = ShowBosses(bosses or {}, key, viewed == here)
  else
    local more = #ns.Seen() > 1 and "  |cff808080(click: zone / subzone)|r" or ""
    panel.name:SetText(name and (name .. more) or "No place name here")
    panel.kindsLabel:SetText("ENEMIES HERE ARE MOSTLY")
  end
  if not isBoss then
    ShowBosses({}, nil)
    panel.biomesLabel:SetText(isItem and "STRONGER IN" or "BIOMES OF THIS PLACE")
  end

  local biomes = subject and ns.Effective(subject, id, "biomes") or {}
  local kinds = subject and ns.Effective(subject, id, "kinds") or {}
  for biome, chip in pairs(panel.biomes) do
    chip:SetState(biomes[biome], subject and ns.Changed(subject, id, "biomes", biome))
    chip:SetAlpha(subject and 1 or 0.4)
    chip:SetShown(not isBoss) -- a boss has no biome: its dungeon's bosses are listed there instead
  end
  for kind, chip in pairs(panel.kinds) do
    chip:SetState(kinds[kind], subject and ns.Changed(subject, id, "kinds", kind))
    chip:SetAlpha(subject and 1 or 0.4)
  end
  local own = subject and ns.HasOwn(subject, id)
  panel.reset:SetShown(own and true or false)
  panel.reset:SetState(false)
  local count = ns.CountOwn()
  panel.note:SetText(own and "* changed by you" or (count > 0 and (count .. " of your own mappings in use") or "Built-in lists in use"))
  -- The kinds and what is under them hang below whatever the part above them takes.
  panel.lower:ClearAllPoints()
  panel.lower:SetPoint("TOPLEFT", panel.pages.mappings, "TOPLEFT", 0, panel.upperTop - upper)
  return upper - panel.upperTop + panel.lowerHeight
end

-- The page in view decides how tall the window is. The plan is drawn only while it shows: it reads every
-- trinket you own against every boss.
function Update()
  if not panel or not panel:IsShown() then return end
  local color = ns.Accent()
  panel.title:SetTextColor(color[1], color[2], color[3])
  for _, name in ipairs(PAGES) do
    panel.nav[name]:SetState(name == page)
    if panel.pages[name] then panel.pages[name]:SetShown(name == page) end
  end
  UpdateSettings()
  local height = UpdateMappings()
  if page == "settings" then
    height = panel.settingsHeight
  elseif page == "plan" then
    height = ns.UpdatePlan and ns.UpdatePlan() or 0
  end
  panel:SetHeight(HEAD + height + PAD)
end

local function BuildSettings(parent)
  local y = 0
  local function rowLabel(text)
    local label = Text(parent, 10, 0.7, 0.7, 0.7)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y - 4)
    label:SetText(text)
  end
  -- Chips side by side from the labels' edge, each `width` wide.
  local function place(chip, column, width)
    chip:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD + LABEL + column * (width + 4), y)
  end
  local function setting(key, value)
    return function()
      ns.DB()[key] = value
      ns.Restyle()
      ns.Refresh()
    end
  end

  local heading = Text(parent, 9, 0.5, 0.5, 0.5)
  heading:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
  heading:SetText("THE MARK ON AN ITEM WHOSE BONUS IS ACTIVE")
  y = y - 16
  rowLabel("Style")
  panel.styles = {}
  for index, style in ipairs(ns.STYLE_ORDER) do
    panel.styles[style] = Chip(parent, ns.STYLE_NAMES[style], 62, setting("style", style))
    place(panel.styles[style], index - 1, 62)
  end
  y = y - ROW
  rowLabel("Size")
  panel.sizes = {}
  for size = 1, ns.MAX_SIZE do
    panel.sizes[size] = Chip(parent, tostring(size), 30, setting("size", size))
    place(panel.sizes[size], size - 1, 30)
  end
  panel.pulse = Chip(parent, "Pulse", 58, function()
    ns.DB().pulse = not ns.DB().pulse
    ns.Restyle()
    ns.Refresh()
  end)
  panel.pulse:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD + LABEL + ns.MAX_SIZE * 34 + 12, y)
  y = y - ROW
  rowLabel("Colour")
  panel.colors = {}
  for index, name in ipairs(ns.COLOR_ORDER) do
    local rgb = ns.COLORS[name]
    local swatch = CreateFrame("Button", nil, parent)
    swatch:SetSize(ROW - 4, ROW - 4)
    swatch.ring = swatch:CreateTexture(nil, "BACKGROUND")
    swatch.ring:SetPoint("TOPLEFT", swatch, "TOPLEFT", -2, 2)
    swatch.ring:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", 2, -2)
    swatch.ring:SetColorTexture(1, 1, 1, 0.9)
    local fill = swatch:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints(swatch)
    fill:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
    swatch:SetScript("OnClick", setting("color", name))
    place(swatch, index - 1, ROW - 4 + 4)
    panel.colors[name] = swatch
  end
  y = y - ROW
  -- The mark as it is drawn on an item, on three icons of different colours: what you pick above shows here.
  rowLabel("Preview")
  panel.previews = {}
  for index, icon in ipairs(PREVIEW_ICONS) do
    local sample = CreateFrame("Frame", nil, parent)
    sample:SetSize(36, 36)
    sample:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD + LABEL + (index - 1) * 48 + 6, y - 4)
    local picture = sample:CreateTexture(nil, "ARTWORK")
    picture:SetAllPoints(sample)
    picture:SetTexture(icon)
    picture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ns.Preview(sample)
    panel.previews[index] = sample
  end
  y = y - 36 - 16
  rowLabel("Show")
  local function toggle(read, write)
    return function()
      write(not read())
      if ns.ApplyMinimap then ns.ApplyMinimap() end
      ns.Refresh()
    end
  end
  local db = ns.DB()
  panel.tooltip = Chip(parent, "Tooltip line", 84, toggle(function() return db.tooltip end, function(on) db.tooltip = on end))
  panel.creature = Chip(parent, "Enemy bonuses", 92, toggle(function() return db.creature end, function(on) db.creature = on end))
  panel.minimap = Chip(parent, "Minimap button", 96,
    toggle(function() return not db.minimap.hide end, function(on) db.minimap.hide = not on end))
  -- The card that offers the next boss's trinkets inside dungeons and raids (Setups.lua).
  panel.card = Chip(parent, "Next-boss card", 96, function()
    if ns.ToggleCard then ns.ToggleCard() end
  end)
  panel.tooltip:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD + LABEL, y)
  panel.creature:SetPoint("LEFT", panel.tooltip, "RIGHT", 4, 0)
  panel.minimap:SetPoint("LEFT", panel.creature, "RIGHT", 4, 0)
  panel.card:SetPoint("LEFT", panel.minimap, "RIGHT", 4, 0)
  y = y - ROW
  -- The card can be dragged anywhere; this brings it back when it is lost under something or off screen.
  rowLabel("Card")
  panel.cardPlace = Chip(parent, "Put it back at its first place", 180, function()
    if ns.ResetCard then ns.ResetCard() end
  end)
  panel.cardPlace:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD + LABEL, y)
  y = y - ROW
  panel.settingsHeight = -y
end

local function BuildMappings(parent)
  local y = 0
  local inner = WIDTH - 2 * PAD
  -- Things are hung on `at`, `base` below the page's top: the page itself, until the part that moves.
  local at, base = parent, 0
  local function heading(text)
    local label = Text(at, 9, 0.5, 0.5, 0.5)
    label:SetPoint("TOPLEFT", at, "TOPLEFT", PAD, y - base)
    label:SetText(text)
    y = y - 16
    return label
  end

  heading("YOUR OWN CORRECTIONS TO WHAT THE BUILT-IN LISTS SAY")
  local function subTab(name, label, column)
    panel.tabs[name] = Chip(parent, label, 80, function()
      tab, editBoss = name, nil
      Update()
    end)
    panel.tabs[name]:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD + column * 84, y)
  end
  panel.tabs = {}
  subTab("places", "This place", 0)
  subTab("items", "An item", 1)
  subTab("bosses", "Bosses", 2)
  y = y - ROW - 6

  -- The subject: a place's name (click: the next of its names), or an item.
  panel.subjectRow = CreateFrame("Button", nil, parent)
  panel.subjectRow:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
  panel.subjectRow:SetSize(inner, 30)
  panel.subjectRow:SetScript("OnClick", function()
    if PickFromCursor() then tab = "items" elseif tab == "places" then placeIndex = placeIndex + 1 end
    Update()
  end)
  local function itemButton(size, onClick)
    local button = CreateFrame("Button", nil, panel.subjectRow)
    button:SetSize(size, size)
    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(button)
    back:SetColorTexture(1, 1, 1, 0.07)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnReceiveDrag", onClick)
    return button
  end
  panel.slot = itemButton(30, function()
    PickFromCursor()
    Update()
  end)
  panel.slot:SetPoint("LEFT", panel.subjectRow, "LEFT", 0, 0)
  local function quickPick(self)
    if not PickFromCursor() and self.itemID then pickedItem = self.itemID end
    Update()
  end
  panel.pick14 = itemButton(22, quickPick)
  panel.pick14:SetPoint("RIGHT", panel.subjectRow, "RIGHT", 0, 0)
  panel.pick13 = itemButton(22, quickPick)
  panel.pick13:SetPoint("RIGHT", panel.pick14, "LEFT", -4, 0)
  panel.name = Text(panel.subjectRow, 12, 1, 1, 1)
  panel.name:SetJustifyH("LEFT")
  y = y - 30 - 8

  local function chips(order, names, field, columns)
    local width = (inner - (columns - 1) * 4) / columns
    local made = {}
    for index, value in ipairs(order) do
      local chip = Chip(at, names[value], width, function()
        local subject, id, name = Subject()
        if subject then ns.Toggle(subject, id, field, value, name) end
      end)
      chip:SetPoint("TOPLEFT", at, "TOPLEFT", PAD + ((index - 1) % columns) * (width + 4),
        y - base - math.floor((index - 1) / columns) * ROW)
      made[value] = chip
    end
    y = y - math.ceil(#order / columns) * ROW - 8
    return made
  end
  panel.upperTop = y
  panel.biomesLabel = heading("")
  panel.biomes = chips(BIOME_ORDER, ns.BIOME_NAMES, "biomes", 3)
  panel.biomeHeight = panel.upperTop - y
  panel.bossChips = {}
  -- From here down everything hangs on one frame that Update moves: the Bosses tab's list is taller.
  panel.lower = CreateFrame("Frame", nil, parent)
  panel.lower:SetSize(WIDTH, 10)
  at, base = panel.lower, y
  panel.kindsLabel = heading("")
  panel.kinds = chips(KIND_ORDER, ns.KIND_NAMES, "kinds", 5)

  panel.note = Text(at, 10, 0.5, 0.5, 0.5)
  panel.note:SetPoint("TOPLEFT", at, "TOPLEFT", PAD, y - base - 4)
  panel.reset = Chip(at, "Reset this one", 96, function()
    local subject, id = Subject()
    if subject then ns.Reset(subject, id) end
  end)
  panel.reset:SetPoint("TOPRIGHT", at, "TOPRIGHT", -PAD, y - base)
  y = y - ROW
  panel.lowerHeight = base - y
end

local function Build()
  panel = CreateFrame("Frame", "BiomeTrinketsOptions", UIParent, "BackdropTemplate")
  panel:SetFrameStrata("DIALOG")
  panel:SetClampedToScreen(true)
  panel:SetPoint("TOP", UIParent, "TOP", -60, -60) -- held by its top: a taller page grows it downwards
  panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  panel:SetBackdropColor(0.04, 0.04, 0.05, 0.95)
  panel:SetBackdropBorderColor(0, 0, 0, 1)
  panel:EnableMouse(true)
  panel:SetMovable(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left, top = self.GetLeft and self:GetLeft(), self.GetTop and self:GetTop()
    if left and top then -- the game holds a dragged frame by whichever corner is nearest: back to the top
      self:ClearAllPoints()
      self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
  end)
  panel:SetScript("OnShow", Update)
  -- An item dropped anywhere on the Mappings page is the one to map.
  local function drop()
    if page == "mappings" and PickFromCursor() then
      tab, editBoss = "items", nil
      Update()
    end
  end
  panel:SetScript("OnReceiveDrag", drop)
  panel:SetScript("OnMouseUp", drop)
  UISpecialFrames = UISpecialFrames or {}
  table.insert(UISpecialFrames, "BiomeTrinketsOptions") -- Escape closes it

  panel.title = Text(panel, 13)
  panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -PAD)
  panel.title:SetText("Biome Trinkets")
  local close = Chip(panel, "x", 20, function() panel:Hide() end)
  close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD + 4, -PAD + 3)
  -- The pages' chips, beside the title.
  panel.nav, panel.pages = {}, {}
  for index, name in ipairs(PAGES) do
    panel.nav[name] = Chip(panel, PAGE_NAMES[name], 72, function() ns.Open(name, true) end)
    panel.nav[name]:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + 126 + (index - 1) * 76, -PAD + 3)
  end
  local rule = panel:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(1, 1, 1, 0.08)
  rule:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -PAD - 24)
  rule:SetSize(WIDTH - 2 * PAD, 1)

  local function newPage(name)
    local frame = CreateFrame("Frame", nil, panel)
    frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -HEAD)
    frame:SetSize(WIDTH, 10)
    panel.pages[name] = frame
    return frame
  end
  BuildSettings(newPage("settings"))
  BuildMappings(newPage("mappings"))
  if ns.BuildPlan then panel.pages.plan = ns.BuildPlan(panel, HEAD) end

  panel:SetSize(WIDTH, HEAD + PAD) -- Update sets the height again, by what the page shows
  panel:Hide()
end

-- Opens the window on a page. With no page, or on the page it already shows: opens or closes it, unless
-- told to stay open.
function ns.Open(name, stay)
  if not panel then Build() end
  if name and (stay or name ~= page or not panel:IsShown()) then
    page = name
    panel:Show()
  else
    panel:SetShown(not panel:IsShown())
  end
  Update()
end

function ns.ToggleOptions()
  ns.Open()
end

-- From the plan: the Mappings page, on this boss, to say what it is.
function ns.EditBoss(key)
  tab, editBoss = "bosses", key
  ns.Open("mappings", true)
end

-- Which page shows, or nothing with the window closed.
function ns.UI.Page()
  return panel and panel:IsShown() and page or nil
end

function ns.UI.Update()
  Update()
end

-- The window follows the game while it is open: a new zone, a new target.
function ns.OnRefresh()
  Update()
end

function BiomeTrinkets_OnAddonCompartmentClick()
  ns.Open()
end

-------------------------------------------------------------------------------
-- The minimap button
-------------------------------------------------------------------------------
local NAME = "BiomeTrinkets"
local button -- our own button, when LibDBIcon is not there to make one

local function FillTooltip(tooltip)
  local color = ns.Accent()
  local here, biomes, fighting = ns.Summary()
  tooltip:AddLine("Biome Trinkets", color[1], color[2], color[3])
  tooltip:AddLine(here, 1, 1, 1)
  tooltip:AddLine("Biomes: " .. biomes, 0.85, 0.85, 0.85, true)
  if fighting then tooltip:AddLine("Enemies: " .. fighting, 0.85, 0.85, 0.85, true) end
  tooltip:AddLine("Click: the window. Right-click: list your items in chat.", 0.5, 0.5, 0.5, true)
end

local function Click(_, mouseButton)
  if mouseButton == "RightButton" then SlashCmdList.BIOMETRINKETS("") else ns.ToggleOptions() end
end

local function PlaceButton()
  local angle = math.rad(ns.DB().minimap.minimapPos or 215)
  local radius = math.min(Minimap:GetWidth(), Minimap:GetHeight()) / 2 + 5
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function ns.ApplyMinimap()
  local hide = ns.DB().minimap.hide and true or false
  local icons = LibStub and LibStub("LibDBIcon-1.0", true)
  if icons and icons.IsRegistered and icons:IsRegistered(NAME) then
    if hide then icons:Hide(NAME) else icons:Show(NAME) end
  elseif button then
    button:SetShown(not hide)
  end
end

-- With LibDataBroker and LibDBIcon loaded (another addon brings them) the
-- button is theirs, and sits with the others wherever your minimap addon puts
-- them. Without them it is a plain round button of our own.
function ns.OnLogin()
  local broker = LibStub and LibStub("LibDataBroker-1.1", true)
  local icons = LibStub and LibStub("LibDBIcon-1.0", true)
  if broker and icons then
    local object = broker:GetDataObjectByName(NAME) or broker:NewDataObject(NAME, {
      type = "launcher", text = "Biome Trinkets", icon = ICON, OnClick = Click, OnTooltipShow = FillTooltip,
    })
    if not icons:IsRegistered(NAME) then icons:Register(NAME, object, ns.DB().minimap) end
    ns.ApplyMinimap()
    return
  end

  button = CreateFrame("Button", "LibDBIcon10_" .. NAME, Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  local icon = button:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", button, "CENTER", 0, 1)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local dragging = false
  button:RegisterForDrag("LeftButton")
  button:SetScript("OnDragStart", function(self)
    dragging = true
    self:SetScript("OnUpdate", function()
      local mapX, mapY = Minimap:GetCenter()
      local x, y = GetCursorPosition()
      local scale = UIParent:GetEffectiveScale()
      ns.DB().minimap.minimapPos = math.deg(math.atan2(y / scale - mapY, x / scale - mapX)) % 360
      PlaceButton()
    end)
  end)
  button:SetScript("OnDragStop", function(self)
    dragging = false
    self:SetScript("OnUpdate", nil)
  end)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(self, mouseButton)
    if not dragging then Click(self, mouseButton) end
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    FillTooltip(GameTooltip)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Something else showing the button (a minimap button collector) does not undo "hidden".
  button:HookScript("OnShow", function(self)
    if ns.DB().minimap.hide then self:Hide() end
  end)
  PlaceButton()
  if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", PlaceButton) end
  ns.ApplyMinimap()
end
