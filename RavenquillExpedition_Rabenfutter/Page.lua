local ADDON, ns = ...
local K, L = ns.K, ns.L
local GS = RavenquillExpedition
local SafeCall = GS.SafeCall

local Page = { VISIBLE_ROWS = 16, ROW_H = 22, LIST_W = 606, TAB_W = 130, LIST_TOP = 28, HEAD_H = 28, BOTTOM_ROW = 30, PLAIN_TABS_ROOM = 30 }
K.PageView = Page
Page.COLUMNS = { { "COL_NAME", 8, 96 }, { "COL_LEVEL", 108, 22 }, { "COL_WHO", 134, 80 }, { "COL_WHERE", 218, 80 },
  { "COL_KILLS", 302, 34 }, { "COL_NOTE", 340, 106 }, { "COL_BY", 450, 90 }, { "COL_WHEN", 544, 62 } }

function Page.Ago(t)
  local age = math.max(0, GS:Now() - (tonumber(t) or 0))
  if age >= 86400 then return L.DAYS_AGO:format(math.floor(age / 86400)) end
  if age >= 3600 then return L.HOURS_AGO:format(math.floor(age / 3600)) end
  return L.JUST_NOW
end

local function ClassColor(class)
  local c = class and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
  if c then return c.r, c.g, c.b end
  return 1, 0.35, 0.35
end

function Page.RaceName(race)
  local info = race and C_CreatureInfo and SafeCall(C_CreatureInfo.GetRaceInfo, race)
  return type(info) == "table" and GS.Plain(info.raceName, "string") or nil
end

function Page.Who(e)
  local class = e.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.class]
  local parts = {}
  for _, part in ipairs({ Page.RaceName(e.race) or false, class or false }) do
    if part then parts[#parts + 1] = part end
  end
  return table.concat(parts, " ")
end

function Page.Level(e) return e.level and tostring(e.level) or "?" end

function Page.Kills(e)
  local kills = tonumber(e.kills) or 0
  return kills > 0 and tostring(kills) or ""
end

local function Cell(parent, font, col)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetPoint("LEFT", col[2], 0)
  fs:SetWidth(col[3])
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

function Page.DaysLeft(e)
  return math.max(0, math.ceil(((tonumber(e.bounty) or 0) + K.C.BOUNTY_DAYS * 86400 - GS:Now()) / 86400))
end

function Page.BountyLine(e)
  if not K:Bounty(e.key) then return end
  return L.TIP_BOUNTY:format(K.Pennies(K.C.BOUNTY_REWARD), tostring(e.bountyBy or "?"), Page.DaysLeft(e))
end

local function ShowRowTip(r)
  if not (GameTooltip and r.entry) then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  GameTooltip:SetText(r.entry.key, ClassColor(r.entry.class))
  GameTooltip:AddLine(L.TIP_WHO:format(Page.Level(r.entry), Page.Who(r.entry)), 0.85, 0.85, 0.85)
  if r.entry.place then GameTooltip:AddLine(L.TIP_WHERE:format(r.entry.place), 0.85, 0.85, 0.85, true) end
  if r.entry.note ~= "" then GameTooltip:AddLine(r.entry.note, 1, 1, 1, true) end
  if (tonumber(r.entry.kills) or 0) > 0 then GameTooltip:AddLine(L.TIP_KILLS:format(r.entry.kills), 0.85, 0.85, 0.85) end
  local bounty = Page.BountyLine(r.entry)
  if bounty then GameTooltip:AddLine(bounty, 1, 0.82, 0, true) end
  GameTooltip:AddLine(L.PAGE_HINT, 0.6, 0.6, 0.6, true)
  GameTooltip:Show()
end

function Page.Click(r, button)
  local e = r.entry
  if not e then return end
  if button ~= "RightButton" then return K:AskNote(e.key) end
  if MenuUtil and MenuUtil.CreateContextMenu then
    return GS:Call(MenuUtil.CreateContextMenu, r, function(_, root)
      root:CreateTitle(e.key)
      K.FillMenu(root, e.key)
    end)
  end
  K:Unmark(e.key)
end

local function RowMaker(columns)
  return function(content)
    local r = CreateFrame("Button", nil, content)
    r:SetHeight(Page.ROW_H)
    local hover = r:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
    r.cells = {}
    for c, col in ipairs(columns) do r.cells[c] = Cell(r, "GameFontHighlightSmall", col) end
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r:SetScript("OnClick", function(self, button) GS:Call(Page.Click, self, button) end)
    r:SetScript("OnEnter", function(self) GS:Call(ShowRowTip, self) end)
    r:SetScript("OnLeave", function() SafeCall(GameTooltip_Hide) end)
    return r
  end
end

Page.CreateRow = RowMaker(Page.COLUMNS)

function Page.RenderRow(r, e)
  r.entry = e
  r.cells[1]:SetText(e.key)
  r.cells[1]:SetTextColor(ClassColor(e.class))
  r.cells[2]:SetText(Page.Level(e))
  r.cells[3]:SetText(Page.Who(e))
  r.cells[3]:SetTextColor(ClassColor(e.class))
  r.cells[4]:SetText(e.place or "")
  r.cells[5]:SetText(Page.Kills(e))
  r.cells[6]:SetText(e.note or "")
  r.cells[7]:SetText(tostring(e.owner or e.by or ""))
  r.cells[8]:SetText(Page.Ago(e.t))
end

Page.BOUNTY_COLUMNS = { { "COL_NAME", 8, 130 }, { "COL_LEVEL", 142, 28 }, { "COL_WHO", 174, 124 },
  { "COL_SETTER", 302, 110 }, { "COL_LEFT", 416, 56 }, { "COL_NOTE", 476, 130 } }

function Page.BountyCells(e)
  return { e.key, Page.Level(e), Page.Who(e), tostring(e.bountyBy or "?"), L.DAYS_LEFT:format(Page.DaysLeft(e)), e.note or "" }
end

function Page.RenderBountyRow(r, e)
  r.entry = e
  for c, text in ipairs(Page.BountyCells(e)) do r.cells[c]:SetText(text) end
  r.cells[1]:SetTextColor(ClassColor(e.class))
  r.cells[3]:SetTextColor(ClassColor(e.class))
end

Page.HUNTER_COLUMNS = { { "COL_PLACE", 8, 30 }, { "COL_NAME", 42, 200 }, { "COL_HUNTS", 250, 80 },
  { "COL_PENNIES", 338, 140 } }

function Page.HunterCells(row, place)
  return { place .. ".", row.key, tostring(row.hunts), tostring(row.pennies) }
end

function Page.CreateHunterRow(content)
  local r = CreateFrame("Frame", nil, content)
  r:SetHeight(Page.ROW_H)
  r.cells = {}
  for c, col in ipairs(Page.HUNTER_COLUMNS) do r.cells[c] = Cell(r, "GameFontHighlightSmall", col) end
  return r
end

function Page.RenderHunterRow(r, row)
  local cells = Page.HunterCells(row, row.place or 1)
  for c, text in ipairs(cells) do r.cells[c]:SetText(text) end
  if GS:IsMe(row.key) then r.cells[2]:SetTextColor(0.25, 1, 0.25) else r.cells[2]:SetTextColor(1, 1, 1) end
end

local function RankedHunters()
  local rows = K:Hunters()
  for i, row in ipairs(rows) do row.place = i end
  return rows
end

Page.VIEWS = {
  { key = "list", label = "SHOW_LIST", columns = Page.COLUMNS, create = Page.CreateRow, update = Page.RenderRow,
    rows = function() return K:Entries() end, hint = "PAGE_HINT", empty = "PAGE_EMPTY", sortable = true },
  { key = "bounties", label = "SHOW_BOUNTIES", columns = Page.BOUNTY_COLUMNS, create = RowMaker(Page.BOUNTY_COLUMNS),
    update = Page.RenderBountyRow, rows = function() return K:OpenBounties() end, hint = "BOUNTIES_HINT", empty = "BOUNTIES_EMPTY" },
  { key = "hunters", label = "SHOW_HUNTERS", columns = Page.HUNTER_COLUMNS, create = Page.CreateHunterRow,
    update = Page.RenderHunterRow, rows = RankedHunters, hint = "HUNTERS_HINT", empty = "HUNTERS_EMPTY" },
  { key = "info", label = "SHOW_INFO", info = true },
}

Page.INFO = { { "INFO_LIST_HEAD", "INFO_LIST" }, { "INFO_BOUNTY_HEAD", "INFO_BOUNTY" },
  { "INFO_PENNIES_HEAD", "INFO_PENNIES" } }

function Page.BuildInfo(parent)
  local info = CreateFrame("Frame", nil, parent)
  info:SetPoint("TOPLEFT", 8, -8)
  info:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
  info:SetHeight(1)
  local above
  for _, part in ipairs(Page.INFO) do
    local head = info:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if above then head:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -20) else head:SetPoint("TOPLEFT") end
    head:SetText(L[part[1]])
    local body = info:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
    body:SetPoint("RIGHT", info, "RIGHT")
    body:SetJustifyH("LEFT")
    body:SetText(L[part[2]])
    above = body
  end
  return info
end

local COLUMN_TABS = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"
local TAB_HIGHLIGHT = "Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight"

local function TabPiece(button, left, right, width)
  local piece = button:CreateTexture(nil, "BACKGROUND")
  piece:SetTexture(COLUMN_TABS)
  piece:SetTexCoord(left, right, 0, 0.75)
  piece:SetSize(width, Page.HEAD_H)
  return piece
end

function Page.HeaderSpan(col) return col[2] - 8, col[3] + 6 end

local function HeaderButton(head, col)
  local button = CreateFrame("Button", nil, head)
  local left, width = Page.HeaderSpan(col)
  button:SetSize(width, Page.HEAD_H)
  button:SetPoint("TOPLEFT", left, 0)
  local leftEdge = TabPiece(button, 0, 0.078125, 5)
  leftEdge:SetPoint("TOPLEFT")
  local middle = TabPiece(button, 0.078125, 0.90625, width - 9)
  middle:SetPoint("LEFT", leftEdge, "RIGHT")
  local right = TabPiece(button, 0.90625, 0.96875, 4)
  right:SetPoint("LEFT", middle, "RIGHT")
  local glow = button:CreateTexture(nil, "HIGHLIGHT")
  glow:SetTexture(TAB_HIGHLIGHT)
  glow:SetBlendMode("ADD")
  glow:SetPoint("TOPLEFT", leftEdge, "TOPLEFT", -2, 5)
  glow:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 2, -7)
  button.Text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  button.Text:SetPoint("LEFT", 8, 0)
  button.Text:SetPoint("RIGHT", -2, 0)
  button.Text:SetJustifyH("LEFT")
  if button.Text.SetWordWrap then button.Text:SetWordWrap(false) end
  button.Text:SetText(L[col[1]])
  return button
end

Page.SORT = {
  COL_NAME = function(e) return e.key:lower() end,
  COL_LEVEL = function(e) return tonumber(e.level) or 0 end,
  COL_WHO = function(e) return Page.Who(e):lower() end,
  COL_WHERE = function(e) return (e.place or ""):lower() end,
  COL_KILLS = function(e) return tonumber(e.kills) or 0 end,
  COL_NOTE = function(e) return (e.note or ""):lower() end,
  COL_BY = function(e) return tostring(e.owner or e.by or ""):lower() end,
  COL_WHEN = function(e) return tonumber(e.t) or 0 end,
}
Page.DESC_FIRST = { COL_LEVEL = true, COL_KILLS = true, COL_WHEN = true }

function Page.Sorted(rows, sort)
  local value = Page.SORT[sort.column]
  if not value then return rows end
  table.sort(rows, function(a, b)
    local va, vb = value(a), value(b)
    if va == vb then return a.key < b.key end
    if va == "" or vb == "" then return vb == "" end
    if sort.desc then return va > vb end
    return va < vb
  end)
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
  GS:Call(K.RenderPage, K)
end

local function Header(parent, view)
  local head = CreateFrame("Frame", nil, parent)
  head:SetHeight(Page.HEAD_H)
  head:SetPoint("TOPLEFT")
  head:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  head.buttons = {}
  for _, col in ipairs(view.columns or {}) do
    local button = HeaderButton(head, col)
    if view.sortable then
      button:SetScript("OnClick", function() GS:Call(Page.SortBy, parent, col[1]) end)
    else
      button:EnableMouse(false)
    end
    head.buttons[col[1]] = button
  end
  return head
end

local function List(parent, view)
  local list = GS.CreateScrollList(parent, Page.LIST_W, Page.VISIBLE_ROWS * Page.ROW_H,
    { default = { create = view.create, update = view.update, height = Page.ROW_H } })
  list:SetPoint("TOPLEFT", 0, -Page.LIST_TOP)
  return list
end

local function OverviewWindow(page)
  local frame, up = page, page:GetParent()
  while up and up ~= UIParent do frame, up = up, up:GetParent() end
  return frame
end

local function CreateTemplatedTabs(page)
  local tabs = {}
  for i, view in ipairs(Page.VIEWS) do
    local ok, tab = pcall(CreateFrame, "Button", "RavenquillExpeditionRabenfutterTab" .. i, page, "PanelTabButtonTemplate")
    if not (ok and tab) then
      for _, made in ipairs(tabs) do made:Hide() end
      return nil
    end
    if tab.SetID then tab:SetID(i) end
    tab:SetText(L[view.label])
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
    if i == 1 then tab:SetPoint("TOPLEFT", OverviewWindow(page), "BOTTOMLEFT", 12, 2) else tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", 3, 0) end
    tabs[i] = tab
  end
  return tabs
end

local function CreatePlainTabs(page)
  local tabs = {}
  for i, view in ipairs(Page.VIEWS) do
    local tab = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    tab:SetSize(Page.TAB_W, 22)
    tab:SetText(L[view.label])
    if i == 1 then tab:SetPoint("BOTTOMLEFT", 8, 4) else tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", 4, 0) end
    tabs[i] = tab
  end
  return tabs
end

local function CreateTabs(page)
  local tabs = CreateTemplatedTabs(page)
  page.tabsTemplated = tabs ~= nil
  tabs = tabs or CreatePlainTabs(page)
  for i, tab in ipairs(tabs) do
    tab.view = Page.VIEWS[i].key
    tab:SetScript("OnClick", function(self)
      page.view = self.view
      GS:Call(K.RenderPage, K)
    end)
    page.tabs[tab.view] = tab
  end
end

local function PaintTab(page, tab, on)
  tab.selected = on
  if page.tabsTemplated then
    local look = on and PanelTemplates_SelectTab or PanelTemplates_DeselectTab
    if type(look) == "function" then pcall(look, tab) end
  elseif on then
    tab:LockHighlight()
  else
    tab:UnlockHighlight()
  end
end

function Page.FitLists(page)
  local h = page:GetHeight()
  if type(h) ~= "number" or h <= 0 then return end
  local room = Page.BOTTOM_ROW + (page.tabsTemplated and 0 or Page.PLAIN_TABS_ROOM)
  local rows = math.max(1, math.floor((h - Page.LIST_TOP - room) / Page.ROW_H))
  for _, view in ipairs(Page.VIEWS) do
    if not view.info then page[view.key]:Resize(Page.LIST_W, rows * Page.ROW_H) end
  end
end

function K:BuildPage(parent)
  parent.heads, parent.tabs = {}, {}
  for _, view in ipairs(Page.VIEWS) do
    parent.heads[view.key] = Header(parent, view)
    parent[view.key] = view.info and Page.BuildInfo(parent) or List(parent, view)
  end
  CreateTabs(parent)
  parent.note = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  parent.add = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  parent.add:SetSize(140, 22)
  parent.add:SetPoint("BOTTOMRIGHT", -8, 4)
  parent.add:SetText(L.ADD_BUTTON)
  local above = parent.tabsTemplated and 0 or Page.PLAIN_TABS_ROOM
  parent.note:SetPoint("BOTTOMLEFT", 8, 4 + above)
  parent.note:SetPoint("BOTTOMRIGHT", parent.add, "BOTTOMLEFT", -12, above)
  parent.note:SetHeight(Page.BOTTOM_ROW - 4)
  parent.note:SetJustifyH("LEFT")
  parent.note:SetJustifyV("MIDDLE")
  parent.add:SetScript("OnClick", function() K:AskName() end)
  parent.view = "list"
  parent.sort = { column = "COL_WHEN", desc = true }
  parent:SetScript("OnShow", function(frame)
    GS:Call(Page.FitLists, frame)
    GS:Call(K.RenderPage, K)
  end)
  parent:SetScript("OnSizeChanged", function(frame) GS:Call(Page.FitLists, frame) end)
  self.page = parent
end

function K:RenderPage()
  local page = self.page
  if not (page and page:IsVisible()) then return end
  local current = Page.VIEWS[1]
  for _, view in ipairs(Page.VIEWS) do
    local on = page.view == view.key
    page.heads[view.key]:SetShown(on)
    page[view.key]:SetShown(on)
    PaintTab(page, page.tabs[view.key], on)
    if on then current = view end
  end
  page.add:SetShown(current.key == "list")
  if current.info then return page.note:SetText("") end
  local rows = current.rows()
  if current.sortable then rows = Page.Sorted(rows, page.sort) end
  page[current.key]:SetData(rows)
  page.note:SetText(L[rows[1] and current.hint or current.empty])
end

function K:RefreshPage() self:RenderPage() end
