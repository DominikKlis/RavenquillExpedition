local ADDON, ns = ...
local P, L = ns.P, ns.L
local RQ = RavenquillExpedition
local SafeCall = RQ.SafeCall

local Page = { VISIBLE_ROWS = 16, ROW_H = 22, LIST_W = 606, LIST_TOP = 24, HEAD_H = 20, BOTTOM_ROW = 26 }
P.PageView = Page

Page.COLUMNS = {
  { "COL_PLACE", 8, 28 },
  { "COL_NAME", 40, 144, true },
  { "COL_LEVEL", 188, 34, true },
  { "COL_RANK", 226, 166, true },
  { "COL_WEEK_HK", 396, 104, true },
  { "COL_TOTAL_HK", 504, 98, true },
}

local GOLD, WHITE, MUTED = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }

local function Ago(t)
  local age = math.max(0, RQ:Now() - (tonumber(t) or 0))
  if age >= 86400 then return L.DAYS_AGO:format(math.floor(age / 86400)) end
  if age >= 3600 then return L.HOURS_AGO:format(math.floor(age / 3600)) end
  return L.JUST_NOW
end

local function ClassColor(class)
  local c = class and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

local function Cell(parent, font, col)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetPoint("LEFT", col[2], 0)
  fs:SetWidth(col[3])
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

local function RankText(rank)
  if rank > 0 then return L.RANK_CELL:format(rank, P.RankTitle(rank)) end
  return L.UNRANKED
end

local function TipRankLine(rank)
  if rank > 0 then return L.TIP_RANK_NUM:format(rank, P.RankTitle(rank)) end
  return L.TIP_RANK:format(L.UNRANKED)
end

local function ShowRowTip(r)
  local e = r.entry
  if not (GameTooltip and e) then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  GameTooltip:SetText(e.key, ClassColor(e.class))
  GameTooltip:AddLine(TipRankLine(e.rank), GOLD[1], GOLD[2], GOLD[3])
  GameTooltip:AddLine(L.TIP_WEEK_HK:format(e.weekHK), 0.85, 0.85, 0.85)
  GameTooltip:AddLine(L.TIP_TOTAL_HK:format(e.totalHK), 0.85, 0.85, 0.85)
  if e.t > 0 then GameTooltip:AddLine(L.TIP_UPDATED:format(Ago(e.t)), MUTED[1], MUTED[2], MUTED[3]) end
  GameTooltip:Show()
end

local function CreateRow(content)
  local r = CreateFrame("Button", nil, content)
  r:SetHeight(Page.ROW_H)
  local hover = r:CreateTexture(nil, "HIGHLIGHT")
  hover:SetAllPoints()
  hover:SetColorTexture(1, 1, 1, 0.08)
  r.cells = {}
  for c, col in ipairs(Page.COLUMNS) do r.cells[c] = Cell(r, "GameFontHighlightSmall", col) end
  r:SetScript("OnEnter", function(self) RQ:Call(ShowRowTip, self) end)
  r:SetScript("OnLeave", function() SafeCall(GameTooltip_Hide) end)
  return r
end

local function RenderRow(r, e)
  r.entry = e
  r.cells[1]:SetText((e.place or 1) .. ".")
  r.cells[2]:SetText(e.key)
  r.cells[2]:SetTextColor(ClassColor(e.class))
  r.cells[3]:SetText(e.level and tostring(e.level) or "?")
  r.cells[4]:SetText(RankText(e.rank))
  local rc = e.rank > 0 and GOLD or MUTED
  r.cells[4]:SetTextColor(rc[1], rc[2], rc[3])
  r.cells[5]:SetText(tostring(e.weekHK))
  local wc = e.weekHK > 0 and WHITE or MUTED
  r.cells[5]:SetTextColor(wc[1], wc[2], wc[3])
  r.cells[6]:SetText(tostring(e.totalHK))
end

local function Tint(button, color) button.Text:SetTextColor(color[1], color[2], color[3]) end

local function HeaderButton(head, col)
  local button = CreateFrame("Button", nil, head)
  button:SetSize(col[3], Page.HEAD_H)
  button:SetPoint("TOPLEFT", col[2], 0)
  button.Text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  button.Text:SetPoint("LEFT")
  button.Text:SetJustifyH("LEFT")
  if button.Text.SetWordWrap then button.Text:SetWordWrap(false) end
  button.Text:SetText(L[col[1]])
  Tint(button, GOLD)
  button.Arrow = button:CreateTexture(nil, "OVERLAY")
  button.Arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
  button.Arrow:SetPoint("LEFT", button.Text, "RIGHT", 3, 0)
  button.Arrow:Hide()
  button:SetScript("OnEnter", function(self) Tint(self, WHITE) end)
  button:SetScript("OnLeave", function(self) Tint(self, GOLD) end)
  return button
end

function Page.ShowSortArrow(head, sort)
  for column, button in pairs(head.buttons) do
    local on = column == sort.column
    button.Arrow:SetShown(on)
    if on then SafeCall(button.Arrow.SetRotation, button.Arrow, sort.desc and 0 or math.pi) end
  end
end

Page.SORT = {
  COL_NAME = function(e) return e.key:lower() end,
  COL_LEVEL = function(e) return tonumber(e.level) or 0 end,
  COL_RANK = function(e) return tonumber(e.rank) or 0 end,
  COL_WEEK_HK = function(e) return tonumber(e.weekHK) or 0 end,
  COL_TOTAL_HK = function(e) return tonumber(e.totalHK) or 0 end,
}
Page.DESC_FIRST = { COL_LEVEL = true, COL_RANK = true, COL_WEEK_HK = true, COL_TOTAL_HK = true }

function Page.Sorted(rows, sort)
  local value = Page.SORT[sort.column]
  if value then
    table.sort(rows, function(a, b)
      local va, vb = value(a), value(b)
      if va == vb then return P.CompareEntries(a, b) end
      if sort.desc then return va > vb end
      return va < vb
    end)
  end
  for i, row in ipairs(rows) do row.place = i end
  return rows
end

function Page.SortBy(page, column)
  local sort = page.sort
  if sort.column == column then
    sort.desc = not sort.desc
  else
    sort.column, sort.desc = column, Page.DESC_FIRST[column] == true
  end
  SafeCall(PlaySound, SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
  RQ:Call(P.RenderPage, P)
end

local function Header(parent)
  local head = CreateFrame("Frame", nil, parent)
  head:SetHeight(Page.HEAD_H)
  head:SetPoint("TOPLEFT")
  head:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  head.buttons = {}
  for _, col in ipairs(Page.COLUMNS) do
    local button = HeaderButton(head, col)
    if col[4] then
      button:SetScript("OnClick", function() RQ:Call(Page.SortBy, parent, col[1]) end)
    else
      button:EnableMouse(false)
    end
    head.buttons[col[1]] = button
  end
  return head
end

function Page.FitList(page)
  local h = page:GetHeight()
  if type(h) ~= "number" or h <= 0 then return end
  local rows = math.max(1, math.floor((h - Page.LIST_TOP - Page.BOTTOM_ROW) / Page.ROW_H))
  page.list:Resize(Page.LIST_W, rows * Page.ROW_H)
end

function P:BuildPage(parent)
  parent.head = Header(parent)
  parent.list = RQ.CreateScrollList(parent, Page.LIST_W, Page.VISIBLE_ROWS * Page.ROW_H, {
    default = { create = CreateRow, update = RenderRow, height = Page.ROW_H },
  })
  parent.list:SetPoint("TOPLEFT", 0, -Page.LIST_TOP)
  parent.note = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  parent.note:SetPoint("BOTTOMLEFT", 8, 4)
  parent.note:SetPoint("BOTTOMRIGHT", -8, 4)
  parent.note:SetHeight(Page.BOTTOM_ROW - 4)
  parent.note:SetJustifyH("LEFT")
  parent.note:SetJustifyV("MIDDLE")
  parent.sort = { column = "COL_RANK", desc = true }
  parent:SetScript("OnShow", function(frame)
    RQ:Call(Page.FitList, frame)
    RQ:Call(P.RenderPage, P)
  end)
  parent:SetScript("OnSizeChanged", function(frame) RQ:Call(Page.FitList, frame) end)
  self.page = parent
end

function P:RenderPage()
  local page = self.page
  if not (page and page:IsVisible()) then return end
  local rows = Page.Sorted(self:Entries(), page.sort)
  Page.ShowSortArrow(page.head, page.sort)
  page.list:SetData(rows)
  page.note:SetText(rows[1] and L.PAGE_HINT or L.PAGE_EMPTY)
end

function P:RefreshPage() self:RenderPage() end
