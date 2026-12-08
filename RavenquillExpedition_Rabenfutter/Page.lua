local ADDON, ns = ...
local K, L = ns.K, ns.L
local GS = RavenquillExpedition
local SafeCall = GS.SafeCall

local Page = { VISIBLE_ROWS = 16, ROW_H = 22, LIST_W = 606 }
K.PageView = Page
Page.COLUMNS = { { "COL_NAME", 8, 130 }, { "COL_LEVEL", 142, 28 }, { "COL_WHO", 174, 124 }, { "COL_NOTE", 302, 162 },
  { "COL_BY", 468, 84 }, { "COL_WHEN", 556, 50 } }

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

local function Cell(parent, font, col)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetPoint("LEFT", col[2], 0)
  fs:SetWidth(col[3])
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

function Page.BountyLine(e)
  if not K:Bounty(e.key) then return end
  local left = math.ceil((e.bounty + K.C.BOUNTY_DAYS * 86400 - GS:Now()) / 86400)
  return L.TIP_BOUNTY:format(K.Pennies(K.C.BOUNTY_REWARD), tostring(e.bountyBy or "?"), left)
end

local function ShowRowTip(r)
  if not (GameTooltip and r.entry) then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  GameTooltip:SetText(r.entry.key, ClassColor(r.entry.class))
  GameTooltip:AddLine(L.TIP_WHO:format(Page.Level(r.entry), Page.Who(r.entry)), 0.85, 0.85, 0.85)
  if r.entry.note ~= "" then GameTooltip:AddLine(r.entry.note, 1, 1, 1, true) end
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

function Page.CreateRow(content)
  local r = CreateFrame("Button", nil, content)
  r:SetHeight(Page.ROW_H)
  local hover = r:CreateTexture(nil, "HIGHLIGHT")
  hover:SetAllPoints()
  hover:SetColorTexture(1, 1, 1, 0.08)
  r.cells = {}
  for c, col in ipairs(Page.COLUMNS) do r.cells[c] = Cell(r, "GameFontHighlightSmall", col) end
  if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  r:SetScript("OnClick", function(self, button) GS:Call(Page.Click, self, button) end)
  r:SetScript("OnEnter", function(self) GS:Call(ShowRowTip, self) end)
  r:SetScript("OnLeave", function() SafeCall(GameTooltip_Hide) end)
  return r
end

function Page.RenderRow(r, e)
  r.entry = e
  r.cells[1]:SetText(e.key)
  r.cells[1]:SetTextColor(ClassColor(e.class))
  r.cells[2]:SetText(Page.Level(e))
  r.cells[3]:SetText(Page.Who(e))
  r.cells[3]:SetTextColor(ClassColor(e.class))
  r.cells[4]:SetText(e.note or "")
  r.cells[5]:SetText(tostring(e.by or ""))
  r.cells[6]:SetText(Page.Ago(e.t))
end

Page.HUNTER_COLUMNS = { { "COL_PLACE", 8, 30 }, { "COL_NAME", 42, 150 }, { "COL_TITLE", 196, 170 },
  { "COL_HUNTS", 370, 80 }, { "COL_PENNIES", 454, 140 } }

function Page.HunterCells(row, place)
  return { place .. ".", row.key, K.HunterTitle(row.hunts) or "", tostring(row.hunts), tostring(row.pennies) }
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

local function Header(parent, columns)
  local head = CreateFrame("Frame", nil, parent)
  head:SetHeight(20)
  head:SetPoint("TOPLEFT")
  head:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  for _, col in ipairs(columns) do Cell(head, "GameFontNormalSmall", col):SetText(L[col[1]]) end
  return head
end

local function List(parent, create, update)
  local list = GS.CreateScrollList(parent, Page.LIST_W, Page.VISIBLE_ROWS * Page.ROW_H,
    { default = { create = create, update = update, height = Page.ROW_H } })
  list:SetPoint("TOPLEFT", 0, -24)
  return list
end

function K:BuildPage(parent)
  parent.listHead = Header(parent, Page.COLUMNS)
  parent.list = List(parent, Page.CreateRow, Page.RenderRow)
  parent.huntersHead = Header(parent, Page.HUNTER_COLUMNS)
  parent.hunters = List(parent, Page.CreateHunterRow, Page.RenderHunterRow)
  parent.note = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  parent.note:SetPoint("BOTTOMLEFT", 8, 8)
  parent.add = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  parent.add:SetSize(140, 22)
  parent.add:SetPoint("BOTTOMRIGHT", -8, 4)
  parent.add:SetText(L.ADD_BUTTON)
  parent.add:SetScript("OnClick", function() K:AskName() end)
  parent.toggle = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  parent.toggle:SetSize(140, 22)
  parent.toggle:SetPoint("RIGHT", parent.add, "LEFT", -6, 0)
  parent.toggle:SetScript("OnClick", function()
    parent.view = parent.view == "hunters" and "list" or "hunters"
    GS:Call(K.RenderPage, K)
  end)
  parent.view = "list"
  parent:SetScript("OnShow", function() GS:Call(K.RenderPage, K) end)
  self.page = parent
end

local function ShowView(page, hunters)
  for _, part in ipairs({ page.listHead, page.list, page.add }) do part:SetShown(not hunters) end
  for _, part in ipairs({ page.huntersHead, page.hunters }) do part:SetShown(hunters) end
  page.toggle:SetText(hunters and L.SHOW_LIST or L.SHOW_HUNTERS)
end

function K:RenderPage()
  local page = self.page
  if not (page and page:IsVisible()) then return end
  local hunters = page.view == "hunters"
  ShowView(page, hunters)
  if hunters then
    local rows = self:Hunters()
    for i, row in ipairs(rows) do row.place = i end
    page.hunters:SetData(rows)
    page.note:SetText(rows[1] and L.HUNTERS_HINT or L.HUNTERS_EMPTY)
    return
  end
  local rows = self:Entries()
  page.list:SetData(rows)
  page.note:SetText(rows[1] and L.PAGE_HINT or L.PAGE_EMPTY)
end

function K:RefreshPage() self:RenderPage() end
