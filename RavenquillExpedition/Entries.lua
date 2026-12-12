local ADDON, ns = ...
local GS = ns.GS
local L = GS.OverviewL
local Plain = GS.Plain

local CARD = { height = 60, gap = 12, icon = 40, inset = 12, button = 100 }
local ROW = { more = "›" }
local CARD_BACKDROP = { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }

local function Texture(v)
  v = Plain(v)
  if type(v) == "string" or type(v) == "number" then return v end
end

local function Opener(v) return type(v) == "function" and v or nil end

function ns.Entries(raw, icon)
  local out = {}
  if type(raw) ~= "table" then return out end
  for _, e in ipairs(raw) do
    local title = type(e) == "table" and Plain(e.title, "string")
    if title then
      out[#out + 1] = { title = title, line = Plain(e.line, "string") or "", icon = Texture(e.icon) or icon, open = Opener(e.open),
        action = Plain(e.action, "string"), ends = Plain(e.ends, "number"), kicker = Plain(e.kicker, "string") }
    end
  end
  return out
end

local CARD_FILL = { 0.05, 0.035, 0.02, 0.7 }

function ns.CardBackdrop(card, fill)
  if not card.SetBackdrop then return end
  fill = fill or CARD_FILL
  card:SetBackdrop(CARD_BACKDROP)
  card:SetBackdropColor(fill[1], fill[2], fill[3], fill[4])
  card:SetBackdropBorderColor(0.36, 0.28, 0.18, 1)
end

local Backdrop = ns.CardBackdrop

local Card = {}

function Card.Step(list) return list.size.height + list.size.gap end

function Card.New(list, i)
  local size = list.size
  local card = CreateFrame("Frame", nil, list, "BackdropTemplate")
  card:SetHeight(size.height)
  card:SetPoint("TOPLEFT", 0, -(i - 1) * Card.Step(list))
  card:SetPoint("RIGHT", list, "RIGHT", 0, 0)
  Backdrop(card)
  card.icon = ns.Icon(card, size.icon)
  card.icon:SetPoint("LEFT", size.inset, 0)
  card.open = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
  card.open:SetSize(size.button, 22)
  card.open:SetPoint("RIGHT", -size.inset, 0)
  card.open:SetText(L.OPEN)
  card.open:SetScript("OnClick", function(self) GS:Call(self.entry and self.entry.open, self) end)
  card.title = ns.Text(card, "GameFontNormalLarge")
  card.title:SetPoint("BOTTOMLEFT", card.icon, "RIGHT", size.inset, 1)
  card.title:SetPoint("RIGHT", card.open, "LEFT", -size.inset, 0)
  card.line = ns.Text(card, "GameFontHighlight")
  card.line:SetPoint("TOPLEFT", card.icon, "RIGHT", size.inset, -3)
  card.line:SetPoint("RIGHT", card.open, "LEFT", -size.inset, 0)
  card.line:SetMaxLines(1)
  return card
end

function Card.Fill(card, e)
  card.icon:SetTexture(e.icon)
  card.title:SetText(e.title)
  card.line:SetText(e.line)
  card.open.entry = e
  card.open:SetText(e.action or L.OPEN)
  card.open:SetShown(e.open ~= nil)
end

local NowCard = { Step = Card.Step }

function NowCard.New(list, i)
  local size = list.size
  local card = CreateFrame("Button", nil, list, "BackdropTemplate")
  card:SetHeight(size.height)
  card:SetPoint("TOPLEFT", 0, -(i - 1) * NowCard.Step(list))
  card:SetPoint("RIGHT", list, "RIGHT", 0, 0)
  Backdrop(card)
  card.hover = card:CreateTexture(nil, "HIGHLIGHT")
  card.hover:SetAllPoints()
  card.hover:SetColorTexture(ns.GOLD[1], ns.GOLD[2], ns.GOLD[3], 0.1)
  card.icon = ns.Icon(card, size.icon)
  card.icon:SetPoint("LEFT", size.inset, 0)
  card.more = ns.Text(card, "GameFontNormalLarge", "RIGHT")
  card.more:SetPoint("RIGHT", -size.inset, 0)
  card.more:SetText(ROW.more)
  card.kicker = ns.Text(card, "GameFontDisableSmall")
  card.kicker:SetPoint("BOTTOMLEFT", card.icon, "RIGHT", size.inset, 2)
  card.kicker:SetPoint("RIGHT", card.more, "LEFT", -size.inset, 0)
  card.title = ns.Text(card, "GameFontNormalLarge")
  card.title:SetMaxLines(1)
  card.line = ns.Text(card, "GameFontHighlight")
  card.line:SetPoint("TOPLEFT", card.icon, "RIGHT", size.inset, -3)
  card.line:SetPoint("RIGHT", card.more, "LEFT", -size.inset, 0)
  card.line:SetMaxLines(1)
  card.inset = size.inset
  card:SetScript("OnClick", function(self) GS:Call(self.entry and self.entry.open, self) end)
  return card
end

function NowCard.Fill(card, e)
  card.icon:SetTexture(e.icon)
  card.kicker:SetText(e.kicker or "")
  card.title:SetText(e.title)
  card.line:SetText(e.kicker and "" or e.line)
  card.title:ClearAllPoints()
  if e.kicker then card.title:SetPoint("TOPLEFT", card.icon, "RIGHT", card.inset, -1)
  else card.title:SetPoint("BOTTOMLEFT", card.icon, "RIGHT", card.inset, 1) end
  card.title:SetPoint("RIGHT", card.more, "LEFT", -card.inset, 0)
end

local function EntryList(parent, style, size)
  local list = CreateFrame("Frame", nil, parent)
  list.style, list.size, list.items = style, size, {}
  return list
end

function ns.EntryCards(parent, size) return EntryList(parent, Card, size or CARD) end
function ns.NowCards(parent, size) return EntryList(parent, NowCard, size) end

function ns.RenderEntries(list, entries)
  local style, items = list.style, list.items
  for i, e in ipairs(entries) do
    items[i] = items[i] or style.New(list, i)
    items[i].entry = e
    style.Fill(items[i], e)
    items[i]:Show()
  end
  for i = #entries + 1, #items do
    items[i].entry = nil
    items[i]:Hide()
  end
  list:SetHeight(math.max(1, #entries * style.Step(list)))
end
