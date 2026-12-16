-- Biome Trinkets: the raid card. Top left, small and see-through: the bosses likely next, what each is, where
-- it is fought, and the trinkets to wear for it. In combat it stays, fades or hides, as set in the window.
local _, ns = ...

local WIDTH, ICON = 310, 18
local PER_BOSS = 4  -- trinkets shown for a boss
ns.HUD_BOSSES = 3   -- bosses shown at most
local FADED = 0.35
local WHITE = "Interface\\Buttons\\WHITE8x8"

local card
local rows = {}
ns.preview = 2981       -- the window's raid: the one the card shows outside raids, when moved or previewed
ns.previewing = false   -- the window's Preview: the card for that raid, as it looks there
ns.previewFight = nil   -- an encounter ID: the preview shows that boss's fight, in combat

-- An item's icon that shows its tooltip, and a green line under it while you wear it.
function ns.ItemButton(parent, size)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints(button)
  button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  button.worn = button:CreateTexture(nil, "OVERLAY")
  button.worn:SetColorTexture(ns.GREEN[1], ns.GREEN[2], ns.GREEN[3], 1)
  button.worn:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -1)
  button.worn:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -1)
  button.worn:SetHeight(2)
  button.worn:Hide()
  button:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function button:SetItem(itemID, worn)
    self.itemID = itemID
    self.icon:SetTexture(itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID) or nil)
    self.worn:SetShown(worn and true or false)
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

local function Row(index)
  if rows[index] then return rows[index] end
  local row = CreateFrame("Frame", nil, card)
  row:SetSize(WIDTH - 12, 30)
  row:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -18 - (index - 1) * 32)
  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
  row.name:SetWidth(WIDTH - 16 - PER_BOSS * (ICON + 2)) -- the trinkets sit right of the name
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
  row.info:SetWidth(WIDTH - 12)
  row.info:SetJustifyH("LEFT")
  row.info:SetWordWrap(false)
  row.info:SetTextColor(0.7, 0.7, 0.7)
  row.none = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  row.none:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -3)
  row.none:SetText("no trinket fits")
  row.icons = {}
  for slot = 1, PER_BOSS do
    local icon = ns.ItemButton(row, ICON)
    icon:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(slot - 1) * (ICON + 2), 0)
    row.icons[slot] = icon
  end
  rows[index] = row
  return row
end

-- Shown, faded or hidden: in a raid only (or while moved or previewed), and in combat as set.
local function Apply()
  if not card then return end
  local db = ns.DB()
  local raid = ns.Raid()
  local moving = not db.hud.locked
  local preview = raid == nil and ns.previewing
  local fighting = (InCombatLockdown and InCombatLockdown()) or (preview and ns.previewFight ~= nil)
  local show = moving or ((raid ~= nil or preview) and db.hud.mode ~= "off" and not (fighting and db.hud.mode == "hide"))
  card:SetShown(show)
  card:SetAlpha((fighting and db.hud.mode == "fade" and not moving) and FADED or 1)
  card:EnableMouse(moving)
  for _, row in ipairs(rows) do
    for _, icon in ipairs(row.icons) do icon:EnableMouse(not fighting) end -- no clicks caught in a fight
  end
end

local function Update()
  if not card then return end
  local db = ns.DB()
  local raid, engaged = ns.Raid()
  local mapID = raid or ns.preview
  local previewing = not raid and ns.previewing -- in a raid the card is the raid's
  local fight = previewing and ns.previewFight or nil
  local list = ns.Upcoming(mapID, fight)
  local count = math.min(#list, ns.HUD_BOSSES)
  if list[1] and list[1].tier == 0 then count = 1 end -- in a fight only that boss matters
  card.title:SetText(ns.RAIDS[mapID].name .. ((engaged or fight) and "  \194\183  fighting" or "")
    .. (previewing and "  \194\183  preview" or "")
    .. (db.hud.locked and "" or "  \194\183  drag me, then Lock in /biome"))
  for index = 1, math.max(count, #rows) do
    local entry = index <= count and list[index]
    local row = entry and Row(index) or rows[index]
    if entry then
      local boss = entry.boss
      row.name:SetText(boss.shown or boss.name)
      if index == 1 then row.name:SetTextColor(1, 0.82, 0) else row.name:SetTextColor(1, 1, 1) end
      row.info:SetText(ns.BossLine(boss, mapID))
      local items = ns.ForBoss(boss, mapID, PER_BOSS)
      for slot, icon in ipairs(row.icons) do
        local item = items[slot]
        icon:SetItem(item and item.id, item and item.worn)
      end
      row.none:SetShown(#items == 0)
      row:Show()
    elseif row then
      row:Hide()
    end
  end
  if count == 0 then
    card.title:SetText(ns.RAIDS[mapID].name .. "  \194\183  every boss is dead")
  end
  card:SetHeight(22 + count * 32)
  Apply()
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
  card:SetBackdropColor(0, 0, 0, 0.45)
  card:SetMovable(true)
  card:RegisterForDrag("LeftButton")
  card:SetScript("OnDragStart", card.StartMoving)
  card:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    ns.DB().hud.point = { point, relPoint, x, y }
  end)
  card.title = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -4)
  card.title:SetWidth(WIDTH - 12)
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

table.insert(ns.listeners, function()
  if not card then Build() end
  Update()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", Apply)
