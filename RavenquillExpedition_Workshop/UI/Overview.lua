local ADDON, ns = ...
local GCA, L = ns.GCA, ns.L
local UI = GCA.UI
local P = UI.P
local Label, ProfName, Hex, ClassColor = P.Label, P.ProfName, P.Hex, P.ClassColor
local SetAtlasSafe = P.SetAtlasSafe
local PANEL_TOP, PANEL_BOTTOM = P.PANEL_TOP, P.PANEL_BOTTOM

local O = {
  GAP = 3, COLS = 2, ROWS_SHOWN = 4, MAX_RANK = 300,
  SLOT = 34, ICON = 28, BAR_H = 20, TABLE_TOP = -54, ROW_H = 14, STATUS = 9,
  NAME_X = 31, NAME_W = 150, SPEC_W = 92, RANK_W = 24, COL_GAP = 8,
  FILL_FRAME_W = 428, FILL_FRAME_H = 34, OFFLINE_ALPHA = 0.62, HOVER_ALPHA = 0.28,
  STATUS_ICON = { [true] = "Interface\\FriendsFrame\\StatusIcon-Online", [false] = "Interface\\FriendsFrame\\StatusIcon-Offline" },
  SECONDARY = { Cooking = true, FirstAid = true },
  GENERIC_ART_TC = { 0.04, 0.96, 0.42, 0.95 }, GENERIC_ART_ASPECT = 1.42,
}
UI.OVERVIEW = O

local function ByRank(a, b)
  if a.rank ~= b.rank then return a.rank > b.rank end
  return a.key < b.key
end

function UI.OverviewPeople(roster, prof)
  local out = {}
  for _, e in ipairs(roster) do
    local p = UI.CrafterProf(e, prof)
    if p then
      out[#out + 1] = { key = e.key, class = e.class, online = e.online, rank = p.rank or 0,
        spec = GCA:CrafterSpecialization(e.key, prof) }
    end
  end
  table.sort(out, ByRank)
  return out
end

function UI.OverviewRows(people)
  local n = #people
  if n <= O.ROWS_SHOWN then return people, 0 end
  local shown = {}
  for i = 1, O.ROWS_SHOWN - 1 do shown[i] = people[i] end
  return shown, n - (O.ROWS_SHOWN - 1)
end

local function Slug(prof) return prof:lower() end

local function CardAtlas(prof)
  if O.SECONDARY[prof] then return "Profession-overview-card-generic-" .. Slug(prof) end
  return "Profession-overview-card-" .. Slug(prof)
end
UI.OverviewCardAtlas = CardAtlas

local function FillAtlas(prof) return "Skillbar_Fill_Flipbook_" .. prof end
UI.OverviewFillAtlas = FillAtlas

local Card = {}

function Card.Background(card, prof)
  card.bg = card:CreateTexture(nil, "BACKGROUND")
  card.bg:SetAllPoints(card)
  if not O.SECONDARY[prof] then
    if not SetAtlasSafe(card.bg, CardAtlas(prof)) then UI.Skin(card.bg, "listBg") end
    return
  end
  if not SetAtlasSafe(card.bg, "Profession-overview-Card") then UI.Skin(card.bg, "listBg") end
  card.art = card:CreateTexture(nil, "BACKGROUND", nil, 1)
  card.art:SetPoint("RIGHT", card, "RIGHT", -5, 0)
  if SetAtlasSafe(card.art, CardAtlas(prof)) then
    local tc = O.GENERIC_ART_TC
    card.art:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
  else
    card.art:Hide()
  end
end

function Card.Slot(card, prof)
  local slot = CreateFrame("Frame", nil, card)
  slot:SetSize(O.SLOT, O.SLOT)
  slot:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -11)
  local icon = slot:CreateTexture(nil, "ARTWORK")
  icon:SetSize(O.ICON, O.ICON)
  icon:SetPoint("CENTER")
  icon:SetTexture(GCA.PROF_BY_KEY[prof].icon)
  local frame = slot:CreateTexture(nil, "OVERLAY")
  frame:SetAllPoints(slot)
  if not SetAtlasSafe(frame, "Professions-Slot-Frame") then frame:Hide() end
  card.slot, card.icon = slot, icon
end

function Card.Bar(card, prof)
  local bar = CreateFrame("Frame", nil, card)
  bar:SetHeight(O.BAR_H)
  bar:SetPoint("LEFT", card.slot, "RIGHT", 7, 0)
  bar:SetPoint("RIGHT", card, "TOPRIGHT", -16, -11 - O.SLOT / 2)
  bar.bg = bar:CreateTexture(nil, "BACKGROUND")
  bar.bg:SetAllPoints(bar)
  if not SetAtlasSafe(bar.bg, "Profession-ProgressBar-BG") then bar.bg:SetColorTexture(0, 0, 0, 0.5) end
  bar.fill = bar:CreateTexture(nil, "ARTWORK")
  bar.fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 2, -3)
  bar.fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 2, 4)
  bar.fillTC = Card.FillCoords(bar.fill, prof)
  bar.frame = bar:CreateTexture(nil, "OVERLAY")
  bar.frame:SetAllPoints(bar)
  if not SetAtlasSafe(bar.frame, "Profession-ProgressBar-frame") then bar.frame:Hide() end
  bar.text = Label(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
  card.bar = bar
end

local function Coord(info, key, default)
  local v = info[key]
  return type(v) == "number" and v or default
end

function Card.FillCoords(tex, prof)
  local atlas = FillAtlas(prof)
  if not SetAtlasSafe(tex, atlas) then
    UI.Skin(tex, "skillBar")
    return { 0, 1, 0, 1 }
  end
  local info = C_Texture.GetAtlasInfo(atlas)
  local l, r = Coord(info, "leftTexCoord", 0), Coord(info, "rightTexCoord", 1)
  local t, b = Coord(info, "topTexCoord", 0), Coord(info, "bottomTexCoord", 1)
  local fw = (r - l) * math.min(1, O.FILL_FRAME_W / (tonumber(info.width) or O.FILL_FRAME_W))
  local fh = (b - t) * math.min(1, O.FILL_FRAME_H / (tonumber(info.height) or O.FILL_FRAME_H))
  return { l, l + fw, t, t + fh }
end

function Card.PaintBar(card)
  local bar, ratio = card.bar, card.ratio or 0
  local trackW = math.max(1, (card.barW or 0) - 9)
  local tc = bar.fillTC
  bar.fill:SetShown(ratio > 0)
  bar.fill:SetWidth(math.max(1, trackW * ratio))
  bar.fill:SetTexCoord(tc[1], tc[1] + (tc[2] - tc[1]) * math.max(ratio, 0.001), tc[3], tc[4])
end

function Card.Row(card, i)
  local y = O.TABLE_TOP - (i - 1) * O.ROW_H
  local row = {}
  row.status = card:CreateTexture(nil, "ARTWORK")
  row.status:SetSize(O.STATUS, O.STATUS)
  row.status:SetPoint("TOPLEFT", card, "TOPLEFT", 18, y - 2)
  row.name = Label(card, "GameFontHighlightSmall")
  row.name:SetPoint("TOPLEFT", card, "TOPLEFT", O.NAME_X, y)
  row.name:SetWidth(O.NAME_W)
  row.name:SetJustifyH("LEFT")
  P.SingleLine(row.name)
  local specX = O.NAME_X + O.NAME_W + O.COL_GAP
  row.spec = Label(card, "GameFontNormalSmall")
  row.spec:SetPoint("TOPLEFT", card, "TOPLEFT", specX, y)
  row.spec:SetWidth(O.SPEC_W)
  row.spec:SetJustifyH("LEFT")
  P.SingleLine(row.spec)
  row.rank = Label(card, "GameFontHighlightSmall")
  row.rank:SetPoint("TOPLEFT", card, "TOPLEFT", specX + O.SPEC_W + O.COL_GAP, y)
  row.rank:SetWidth(O.RANK_W)
  row.rank:SetJustifyH("RIGHT")
  return row
end

function Card.Highlight(card)
  local hl = card:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", card, "TOPLEFT", 5, -5)
  hl:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -5, 5)
  hl:SetTexture(UI.TEX.iconHL)
  hl:SetBlendMode("ADD")
  hl:SetAlpha(O.HOVER_ALPHA)
  card.highlight = hl
end

local function StatusTag(online) return "|T" .. O.STATUS_ICON[online == true] .. ":0|t " end

local function CardTip(card)
  GameTooltip:SetOwner(card, "ANCHOR_RIGHT")
  GameTooltip:SetText(ProfName(card.prof), 1, 1, 1)
  local people = card.people or {}
  if not people[1] then GameTooltip:AddLine(L.OVERVIEW_NOBODY, 0.6, 0.6, 0.6, true) end
  for _, c in ipairs(people) do
    GameTooltip:AddDoubleLine(StatusTag(c.online) .. Hex(ClassColor(c.class)) .. c.key .. "|r", tostring(c.rank), 1, 1, 1, 1, 1, 1)
  end
  if people[1] then GameTooltip:AddLine(L.OVERVIEW_CLICK, 0.1, 1, 0.1) end
  GameTooltip:Show()
end

local function NewCard(page, prof)
  local card = CreateFrame("Button", nil, page)
  card.prof = prof
  Card.Background(card, prof)
  Card.Slot(card, prof)
  Card.Bar(card, prof)
  card.rows = {}
  for i = 1, O.ROWS_SHOWN do card.rows[i] = Card.Row(card, i) end
  card.more = Label(card, "GameFontDisableSmall")
  card.more:SetPoint("TOPLEFT", card, "TOPLEFT", O.NAME_X, O.TABLE_TOP - (O.ROWS_SHOWN - 1) * O.ROW_H)
  card.empty = Label(card, "GameFontDisableSmall")
  card.empty:SetPoint("TOPLEFT", card, "TOPLEFT", 18, O.TABLE_TOP)
  card.empty:SetText(L.OVERVIEW_NOBODY)
  Card.Highlight(card)
  card:SetScript("OnClick", function(self) UI:SelectCommissionTab(self.prof) end)
  P.SetTip(card, "overview card", CardTip)
  card:SetScript("OnLeave", GameTooltip_Hide)
  return card
end

function UI.CreateOverview(parent)
  local page = CreateFrame("Frame", nil, parent)
  page:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, PANEL_TOP)
  page.cards = {}
  for i, p in ipairs(GCA.PROFESSIONS) do page.cards[i] = NewCard(page, p.key) end
  page:Hide()
  return page
end

function UI:LayoutOverview(w, h)
  local page = self.overviewPage
  if not page then return end
  local pageW, pageH = w - 22, h + PANEL_TOP - PANEL_BOTTOM
  local rows = math.ceil(#page.cards / O.COLS)
  local cardW = math.floor((pageW - (O.COLS - 1) * O.GAP) / O.COLS)
  local cardH = math.floor((pageH - (rows - 1) * O.GAP) / rows)
  page:SetSize(pageW, pageH)
  for i, card in ipairs(page.cards) do
    local col, row = (i - 1) % O.COLS, math.floor((i - 1) / O.COLS)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", page, "TOPLEFT", col * (cardW + O.GAP), -row * (cardH + O.GAP))
    card:SetSize(cardW, cardH)
    card.barW = cardW - 14 - 16 - O.SLOT - 7
    if card.art then card.art:SetSize((cardH - 10) * O.GENERIC_ART_ASPECT, cardH - 10) end
    Card.PaintBar(card)
  end
end

local function PaintRow(row, c)
  row.status:SetShown(c ~= nil)
  if not c then
    row.name:SetText(""); row.spec:SetText(""); row.rank:SetText("")
    return
  end
  row.status:SetTexture(O.STATUS_ICON[c.online == true])
  row.name:SetText(c.key)
  row.name:SetTextColor(ClassColor(c.class))
  row.name:SetAlpha(c.online and 1 or O.OFFLINE_ALPHA)
  row.spec:SetText(c.spec or "")
  row.rank:SetText(tostring(c.rank))
end

local function PaintCard(card, roster)
  local people = UI.OverviewPeople(roster, card.prof)
  local shown, more = UI.OverviewRows(people)
  card.people, card.shown, card.moreCount = people, shown, more
  local best = people[1] and people[1].rank or 0
  card.ratio = math.max(0, math.min(1, best / O.MAX_RANK))
  card.bar.text:SetText(string.format(L.PROF_SKILL, ProfName(card.prof), best, O.MAX_RANK))
  Card.PaintBar(card)
  for i, row in ipairs(card.rows) do PaintRow(row, shown[i]) end
  card.more:SetShown(more > 0)
  card.more:SetText(more > 0 and string.format(L.OVERVIEW_MORE, more) or "")
  card.empty:SetShown(people[1] == nil)
  card:SetEnabled(people[1] ~= nil)
end

function UI:RefreshOverview(roster)
  for _, card in ipairs(self.overviewPage.cards) do PaintCard(card, roster) end
end
