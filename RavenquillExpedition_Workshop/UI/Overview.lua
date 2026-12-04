local ADDON, ns = ...
local GCA, L = ns.GCA, ns.L
local UI = GCA.UI
local P = UI.P
local Label, ProfName, ClassColor, NativeFont = P.Label, P.ProfName, P.ClassColor, P.NativeFont
local SetAtlasSafe = P.SetAtlasSafe
local PANEL_TOP, PANEL_BOTTOM = P.PANEL_TOP, P.PANEL_BOTTOM

local O = {
  GAP = 3, COLS = 2, ROWS_SHOWN = 4, MAX_RANK = 300,
  SLOT = 34, ICON = 28, BAR_H = 23, FILL_H = 18, FILL_LEFT = 2, FILL_TOP = -3, FILL_RIGHT = 7, TABLE_TOP = -54, ROW_H = 14, STATUS = 9,
  NAME_X = 31, NAME_W = 150, SPEC_W = 92, RANK_W = 24, COL_GAP = 8,
  OFFLINE_ALPHA = 0.62, HOVER_ALPHA = 0.15,
  STATUS_ICON = { [true] = "Interface\\FriendsFrame\\StatusIcon-Online", [false] = "Interface\\FriendsFrame\\StatusIcon-Offline" },
  SECONDARY = { Cooking = true, FirstAid = true },
  GENERIC_ART = { w = 225, h = 275, left = 0.14, right = 0.94, top = 0.40, bottom = 0.94, fadeLeft = 0.28, fadeRight = 0.15,
    inset = 5, rightGap = 0.24 },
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
  card.bgAtlas = O.SECONDARY[prof] and "Profession-overview-Card" or CardAtlas(prof)
  if not SetAtlasSafe(card.bg, card.bgAtlas) then
    card.bgAtlas = nil
    UI.Skin(card.bg, "listBg")
  end
  if not O.SECONDARY[prof] then return end
  Card.GenericArt(card, prof)
end

local function Fade(tex, from, to)
  if tex.SetGradient and CreateColor then
    tex:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, from), CreateColor(1, 1, 1, to))
  elseif tex.SetGradientAlpha then
    tex:SetGradientAlpha("HORIZONTAL", 1, 1, 1, from, 1, 1, 1, to)
  end
end

local function ArtCuts()
  local A = O.GENERIC_ART
  local span = A.right - A.left
  local a, b = A.left + span * A.fadeLeft, A.right - span * A.fadeRight
  return { { A.left, a, 0, 1 }, { a, b }, { b, A.right, 1, 0 } }
end

function Card.GenericArt(card, prof)
  local A = O.GENERIC_ART
  local pieces = {}
  for i, cut in ipairs(ArtCuts()) do
    local tex = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    if not SetAtlasSafe(tex, CardAtlas(prof)) then
      tex:Hide()
      for _, t in ipairs(pieces) do t:Hide() end
      return
    end
    tex:SetTexCoord(cut[1], cut[2], A.top, A.bottom)
    if cut[3] then Fade(tex, cut[3], cut[4]) end
    if i == 1 then
      tex:SetPoint("TOP", card, "TOP", 0, -A.inset)
      tex:SetPoint("BOTTOM", card, "BOTTOM", 0, A.inset)
    else
      tex:SetPoint("TOPLEFT", pieces[i - 1], "TOPRIGHT")
      tex:SetPoint("BOTTOMLEFT", pieces[i - 1], "BOTTOMRIGHT")
    end
    pieces[i] = tex
  end
  card.artPieces = pieces
end

function Card.SizeArt(card, cardW, cardH)
  if not card.artPieces then return end
  local A = O.GENERIC_ART
  local h = cardH - 2 * A.inset
  local perU = h * A.w / (A.h * (A.bottom - A.top))
  local total = 0
  for i, cut in ipairs(ArtCuts()) do
    local w = perU * (cut[2] - cut[1])
    card.artPieces[i]:SetWidth(w)
    total = total + w
  end
  local first = card.artPieces[1]
  first:ClearAllPoints()
  local x = cardW - A.inset - cardH * A.rightGap - total
  first:SetPoint("TOPLEFT", card, "TOPLEFT", x, -A.inset)
  first:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", x, A.inset)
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
  bar.track = CreateFrame("Frame", nil, bar)
  bar.track:SetPoint("TOPLEFT", bar, "TOPLEFT", O.FILL_LEFT, O.FILL_TOP)
  bar.track:SetSize(1, O.FILL_H)
  UI.BuildRankFill(bar, bar.track, 1, prof)
  local top = CreateFrame("Frame", nil, bar)
  top:SetAllPoints(bar)
  if top.SetFrameLevel and bar.GetFrameLevel then top:SetFrameLevel((bar:GetFrameLevel() or 0) + 3) end
  bar.frame = top:CreateTexture(nil, "ARTWORK")
  bar.frame:SetAllPoints(bar)
  if not SetAtlasSafe(bar.frame, "Profession-ProgressBar-frame") then bar.frame:Hide() end
  bar.text = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  NativeFont(bar.text, "Number12FontOutline")
  bar.text:SetPoint("CENTER", bar.track, "CENTER", 0, 0)
  card.bar = bar
end

local function TrackWidth(card)
  return math.max(1, (card.barW or 0) - O.FILL_LEFT - O.FILL_RIGHT)
end

function Card.PaintBar(card)
  if not card.barW then return end
  local bar, trackW = card.bar, TrackWidth(card)
  bar.track:SetWidth(trackW)
  if bar.clip then
    bar.fill:SetWidth(trackW)
    bar.fill:GetParent():SetWidth(trackW)
  end
  UI.PaintRankFill(bar, card.ratio or 0, card.best or 0, O.MAX_RANK, card.prof, trackW)
end

function Card.Replay(card)
  card.bar.animKey = nil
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
  hl:SetAllPoints(card.bg)
  if not (card.bgAtlas and SetAtlasSafe(hl, card.bgAtlas)) then hl:SetColorTexture(1, 1, 1, 0.5) end
  hl:SetBlendMode("ADD")
  hl:SetAlpha(O.HOVER_ALPHA)
  card.highlight = hl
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
  return card
end

function UI.CreateOverview(parent)
  local page = CreateFrame("Frame", nil, parent)
  page:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, PANEL_TOP)
  page.cards = {}
  for i, p in ipairs(GCA.PROFESSIONS) do page.cards[i] = NewCard(page, p.key) end
  page:Hide()
  page:SetScript("OnShow", function(self)
    for _, card in ipairs(self.cards) do Card.Replay(card) end
  end)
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
    Card.SizeArt(card, cardW, cardH)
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
  card.best = best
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
