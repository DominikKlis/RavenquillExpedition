local ADDON, ns = ...
local GS = RavenquillExpedition
local H, L = ns.H, ns.L

local V = { rowH = 20, listW = 606, nameX = 8, nameW = 160, levelX = 170, levelW = 40, raidX = 214, raidW = 130,
  pageH = 480, labelH = 30, headH = 34, gap = 4, foot = 40, lowH = 20,
  bar = { w = 120, h = 17, cellW = 84, cellH = 16, inset = 2 },
  quest = { gap = 4, nameX = 10, barY = -23, stepX = 214, boxW = 118 } }
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local CHECK = "|T" .. READY .. ":16:16|t"
local GOLD, DIM, DARK = { 1, 0.82, 0 }, { 0.63, 0.63, 0.63 }, { 0.02, 0.016, 0.012 }
local BAR = { bg = "Professions-skillbar-bg", frame = "Professions-skillbar-frame",
  fill = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", tint = { 0.29, 0.53, 1 } }
local HEAD = { left = "Professions-recipe-header-left", middle = "Professions-recipe-header-middle",
  right = "Professions-recipe-header-right", cap = 14, h = 26, ink = { 0.2, 0.13, 0.07 } }
local OWN = { atlas = "Professions_Recipe_Active", alpha = 0.4 }
local QUEST = {
  open = { h = 44, name = GOLD, edge = { 0.24, 0.19, 0.13 }, fill = { 0.09, 0.07, 0.05 } },
  done = { h = 22, name = DIM, edge = { 0.14, 0.27, 0.12 }, fill = { 0.07, 0.09, 0.04 } },
}
local MAX_STEPS = 0
for _, a in ipairs(H.ATTUNEMENTS) do MAX_STEPS = math.max(MAX_STEPS, #a.steps) end
H.READINESS, H.RAID_ICON = "Readiness", "Interface\\Icons\\INV_Misc_Key_14"

local function Text(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetJustifyH("LEFT")
  return fs
end

local function Cell(parent, font, x, w)
  local fs = Text(parent, font)
  fs:SetPoint("LEFT", x, 0)
  fs:SetWidth(w)
  return fs
end

local function RaidX(i) return V.raidX + (i - 1) * V.raidW end

local function Tip(frame, text)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Paint(t, c, a) t:SetColorTexture(c[1], c[2], c[3], a or 1) end

local function Boxed(parent, layer)
  local box = { edge = parent:CreateTexture(nil, layer), fill = parent:CreateTexture(nil, layer, nil, 1) }
  box.fill:SetPoint("TOPLEFT", box.edge, "TOPLEFT", 1, -1)
  box.fill:SetPoint("BOTTOMRIGHT", box.edge, "BOTTOMRIGHT", -1, 1)
  return box
end

local function PaintBox(box, ink)
  Paint(box.edge, ink.edge)
  Paint(box.fill, ink.fill)
end

local function BarArt(bar)
  bar.bg = bar:CreateTexture(nil, "BORDER")
  bar.bg:SetAllPoints()
  if not GS.SetAtlas(bar.bg, BAR.bg) then Paint(bar.bg, DARK) end
  bar.frame = bar:CreateTexture(nil, "ARTWORK", nil, 2)
  bar.frame:SetAllPoints()
  bar.frame:SetShown(GS.SetAtlas(bar.frame, BAR.frame))
end

local function Bar(parent, w, h)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetSize(w, h)
  bar.inner = w - 2 * V.bar.inset
  BarArt(bar)
  bar.fill = bar:CreateTexture(nil, "ARTWORK")
  bar.fill:SetTexture(BAR.fill)
  bar.fill:SetVertexColor(BAR.tint[1], BAR.tint[2], BAR.tint[3])
  bar.fill:SetPoint("TOPLEFT", V.bar.inset, -V.bar.inset)
  bar.fill:SetPoint("BOTTOMLEFT", V.bar.inset, V.bar.inset + 1)
  bar.ticks = {}
  for i = 1, MAX_STEPS - 1 do
    bar.ticks[i] = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    bar.ticks[i]:SetWidth(1)
    Paint(bar.ticks[i], { 0, 0, 0 }, 0.7)
  end
  bar.text = Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("CENTER", 0, 0)
  return bar
end

local function PlaceTick(tick, x)
  tick:ClearAllPoints()
  tick:SetPoint("TOPLEFT", x, -V.bar.inset - 1)
  tick:SetPoint("BOTTOMLEFT", x, V.bar.inset + 2)
end

local function ShowBar(bar, n, m)
  bar:SetShown(m > 0)
  if m == 0 then return end
  bar.fill:SetShown(n > 0)
  bar.fill:SetWidth(math.max(1, bar.inner * n / m))
  for i, tick in ipairs(bar.ticks) do
    tick:SetShown(i < m)
    PlaceTick(tick, V.bar.inset + math.floor(bar.inner * i / m))
  end
  bar.text:SetText(("%d/%d"):format(n, m))
end

local function HeadArt(head)
  local left, middle, right = head:CreateTexture(nil, "BACKGROUND"), head:CreateTexture(nil, "BACKGROUND"),
    head:CreateTexture(nil, "BACKGROUND")
  local atlas = GS.SetAtlas(left, HEAD.left) and GS.SetAtlas(middle, HEAD.middle) and GS.SetAtlas(right, HEAD.right)
  left:SetPoint("TOPLEFT")
  left:SetSize(HEAD.cap, HEAD.h)
  right:SetPoint("TOPRIGHT")
  right:SetSize(HEAD.cap, HEAD.h)
  middle:SetPoint("TOPLEFT", atlas and HEAD.cap or 0, 0)
  middle:SetPoint("BOTTOMRIGHT", atlas and -HEAD.cap or 0, 0)
  left:SetShown(atlas)
  right:SetShown(atlas)
  if not atlas then Paint(middle, HEAD.ink, 0.95) end
end

local function SectionHead(view, text)
  local head = CreateFrame("Frame", nil, view)
  head:SetSize(V.listW, HEAD.h)
  HeadArt(head)
  local label = Text(head, "GameFontNormal")
  label:SetPoint("LEFT", HEAD.cap, 0)
  label:SetText(text)
  return head, label
end

local function StatusLine(st)
  local name = L["RAID_" .. st.raid]
  if st.state == "done" then return name .. ": " .. (st.declared and L.RAID_TIP_DECLARED or L.RAID_TIP_DONE) end
  local where = st.state == "partial" and L.RAID_PARTIAL:format(st.n, st.m) or L.RAID_TIP_NONE
  return name .. ": " .. where .. " · " .. L.RAID_TIP_NEXT:format(L[st.next.label])
end

local function RowTip(r)
  local row = r.row
  if not row then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  GameTooltip:AddLine(H.ClassColorName(row.who, row.class))
  for _, st in ipairs(row.raids) do GameTooltip:AddLine(StatusLine(st), 1, 1, 1, true) end
  GameTooltip:Show()
end

local function Fill(r, layer, sublevel, c, a)
  local t = r:CreateTexture(nil, layer, nil, sublevel)
  t:SetAllPoints()
  Paint(t, c, a)
  return t
end

local function CreateRow(content)
  local r = CreateFrame("Button", nil, content)
  r:SetHeight(V.rowH)
  r.stripe = Fill(r, "BACKGROUND", 0, { 1, 1, 1 }, 0.04)
  r.own = Fill(r, "BACKGROUND", 1, GOLD, 0.08)
  if GS.SetAtlas(r.own, OWN.atlas) then r.own:SetAlpha(OWN.alpha) end
  Fill(r, "HIGHLIGHT", 0, { 1, 1, 1 }, 0.08)
  r.name = Cell(r, "GameFontHighlight", V.nameX, V.nameW)
  r.level = Cell(r, "GameFontHighlight", V.levelX, V.levelW)
  r.cells = {}
  for i = 1, #H.RAID_KEYS do
    local bar = Bar(r, V.bar.cellW, V.bar.cellH)
    bar:SetPoint("LEFT", RaidX(i), 0)
    r.cells[i] = { check = Cell(r, "GameFontHighlight", RaidX(i), V.raidW - 8), bar = bar }
  end
  r:SetScript("OnEnter", RowTip)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return r
end

local function RenderCell(cell, st)
  local done = st.state == "done"
  cell.check:SetText(done and CHECK or "")
  ShowBar(cell.bar, st.n, done and 0 or st.m)
end

local function RenderRow(r, row)
  r.row = row
  r.name:SetText(H.ClassColorName(row.who, row.class))
  r.level:SetText(tostring(row.level or ""))
  for i, cell in ipairs(r.cells) do RenderCell(cell, row.raids[i]) end
  r.stripe:SetShown(row.odd)
  r.own:SetShown(row.own)
end

local function HeadButton(head, i)
  local b = CreateFrame("Button", nil, head)
  b:SetPoint("TOPLEFT", RaidX(i) - 4, 0)
  b:SetSize(V.raidW, V.headH)
  b.label = Text(b, "GameFontNormal")
  b.label:SetPoint("TOPLEFT", 4, -1)
  b.count = Text(b, "GameFontDisableSmall")
  b.count:SetPoint("BOTTOMLEFT", 4, 4)
  b.sorted = b:CreateTexture(nil, "BACKGROUND")
  b.sorted:SetPoint("TOPLEFT")
  b.sorted:SetPoint("BOTTOMRIGHT", -4, 0)
  Paint(b.sorted, GOLD, 0.06)
  b:SetScript("OnClick", function() GS:Call(H.FocusRaid, H, b.raid) end)
  Tip(b, L.RAID_FOCUS_TIP)
  return b
end

local function BuildHeads(view)
  local head = CreateFrame("Frame", nil, view.body)
  head:SetSize(V.listW, V.headH)
  for _, col in ipairs({ { L.COL_NAME, V.nameX }, { L.COL_LEVEL, V.levelX } }) do
    local fs = Text(head, "GameFontNormal")
    fs:SetPoint("BOTTOMLEFT", col[2], 4)
    fs:SetText(col[1])
  end
  view.head, view.heads = head, {}
  for i = 1, #H.RAID_KEYS do view.heads[i] = HeadButton(head, i) end
end

local function CreateQuest(view)
  local q = CreateFrame("Frame", nil, view)
  q:SetSize(V.listW, QUEST.open.h)
  q.frame = Boxed(q, "BACKGROUND")
  q.frame.edge:SetAllPoints()
  q.name = Text(q, "GameFontNormal")
  q.name:SetPoint("TOPLEFT", V.quest.nameX, -5)
  q.bar = Bar(q, V.bar.w, V.bar.h)
  q.bar:SetPoint("TOPLEFT", V.quest.nameX, V.quest.barY)
  q.tag = Text(q, "GameFontDisableSmall")
  q.tag:SetPoint("LEFT", q.bar, "RIGHT", 7, 0)
  q.tag:SetText(L.RAID_GOAL)
  q.step = Text(q, "GameFontHighlight")
  q.step:SetPoint("LEFT", V.quest.stepX, 0)
  q.step:SetWidth(V.listW - V.quest.boxW - V.quest.stepX - 8)
  q.check, q.checkText = H.CheckBox(q, L.RAID_DONE_BOX)
  q.check:SetPoint("LEFT", V.listW - V.quest.boxW, 0)
  q.check:SetScript("OnClick", function(self) GS:Call(H.TickRaid, H, self) end)
  Tip(q.check, L.RAID_DONE_TIP)
  return q
end

local function BuildMine(view)
  view.mineHead, view.mineLabel = SectionHead(view.body, L.RAID_MINE)
  view.mineHead:SetPoint("TOPLEFT", 0, 0)
  view.low = Text(view.body, "GameFontDisable")
  view.low:SetPoint("TOPLEFT", V.nameX, -V.labelH - 4)
  view.low:SetWidth(V.listW - 2 * V.nameX)
  view.low:SetText(L.RAID_LOW_LEVEL:format(H.RAID_LEVEL))
  view.quests = {}
  for i = 1, #H.RAID_KEYS do view.quests[i] = CreateQuest(view.body) end
end

local function BuildGuild(view)
  view.guildHead, view.guildLabel = SectionHead(view.body, L.RAID_GUILD)
  BuildHeads(view)
  view.list = GS.CreateScrollList(view.body, V.listW, V.pageH,
    { default = { create = CreateRow, update = RenderRow, height = V.rowH } })
  view.empty = Text(view.body, "GameFontDisable")
  view.empty:SetPoint("TOPLEFT", view.list, "TOPLEFT", V.nameX, -6)
  view.empty:SetText(L.RAID_EMPTY:format(H.RAID_LEVEL))
  view.hidden = Text(view.body, "GameFontDisableSmall")
  view.hidden:SetPoint("BOTTOMLEFT", V.nameX, 24)
  view.note = Text(view.body, "GameFontDisableSmall")
  view.note:SetPoint("BOTTOMLEFT", V.nameX, 6)
  view.note:SetText(L.RAID_NOTE)
end

local function Picking(view, on)
  view.body:SetShown(not on)
  view.picker:SetShown(on)
  if on then
    GS.SeedGoalPicker(view.picker)
    GS.RenderGoalPicker(view.picker)
  end
end

local function BuildGoalButton(view)
  local b = CreateFrame("Button", nil, view.guildHead, "UIPanelButtonTemplate")
  b:SetSize(200, 20)
  b:SetPoint("RIGHT", -HEAD.cap, 0)
  b:SetText(GS.OverviewL.GOAL_SET)
  b:SetScript("OnClick", function() Picking(view, true) end)
  view.goalButton = b
  view.picker = GS.BuildGoalPicker(view, function()
    Picking(view, false)
    GS:Call(H.RenderRaid, H, view)
  end)
  view.picker:SetAllPoints()
end

function H:BuildRaidView(page)
  page.body = CreateFrame("Frame", nil, page)
  page.body:SetAllPoints()
  BuildMine(page)
  BuildGuild(page)
  BuildGoalButton(page)
  page.readiness, self.raidPage = true, page
  page:SetScript("OnShow", function()
    Picking(page, false)
    GS:RequestRoster()
    GS:Call(H.Refresh, H)
  end)
  self:AddView(page)
end

H.pages = { { id = H.READINESS, title = L.VIEW_RAID, icon = H.RAID_ICON,
  build = function(page) H:BuildRaidView(page) end, refresh = function() H:Refresh() end } }

local function NextText(st)
  return "|cffffd100" .. L.RAID_NEXT .. "|r " .. L[st.next.label]
end

local function AttunedText(st)
  return "|cff1eff00" .. CHECK .. " " .. L.RAID_ATTUNED .. (st.declared and " " .. L.RAID_BY_HAND or "") .. "|r"
end

local function RenderOpen(q, st, goal)
  ShowBar(q.bar, st.n, st.m)
  q.tag:SetShown(goal)
  q.step:SetText(NextText(st))
  q.check.raid = st.raid
  q.check:SetChecked(false)
end

local function RenderDone(q, st)
  ShowBar(q.bar, 0, 0)
  q.tag:SetShown(false)
  q.step:SetText(AttunedText(st))
end

local function RenderQuest(q, st, goal)
  local done = st.state == "done"
  local look = done and QUEST.done or QUEST.open
  q:SetHeight(look.h)
  PaintBox(q.frame, look)
  q.name:SetText(L["RAID_" .. st.raid])
  q.name:SetTextColor(look.name[1], look.name[2], look.name[3])
  q.check:SetShown(not done)
  q.checkText:SetShown(not done)
  if done then RenderDone(q, st) else RenderOpen(q, st, goal) end
  return look.h
end

local function RenderMine(view, model, goal)
  local ready = H.AtRaidLevel()
  view.low:SetShown(not ready)
  local y = V.labelH
  for i, q in ipairs(view.quests) do
    local st = ready and model.mine[i]
    q:SetShown(st and true or false)
    if st then
      q:SetPoint("TOPLEFT", 0, -y)
      y = y + RenderQuest(q, st, i == goal) + V.quest.gap
    end
  end
  return ready and y or V.labelH + V.lowH
end

local function PlaceGuild(view, top)
  view.guildHead:SetPoint("TOPLEFT", 0, -top)
  view.head:SetPoint("TOPLEFT", 0, -(top + V.labelH))
  local listTop = top + V.labelH + V.headH + 2
  view.list:SetPoint("TOPLEFT", 0, -listTop)
  view.list:Resize(V.listW, math.floor((V.pageH - listTop - V.foot) / V.rowH) * V.rowH)
end

local function RenderHeads(view, model, focus)
  for i, b in ipairs(view.heads) do
    local raid = model.raids[i].raid
    b.raid = raid
    b.label:SetText(L["COL_" .. raid])
    b.count:SetText(L.RAID_OF:format(H.AttunedCount(model, i)))
    b.sorted:SetShown(i == focus)
  end
end

local function Progress(row, col) return row.raids[col].n / row.raids[col].m end

local function Ahead(a, b, col, me)
  if (a.who == me) ~= (b.who == me) then return a.who == me end
  local pa, pb = Progress(a, col), Progress(b, col)
  if pa ~= pb then return pa > pb end
  if a.level ~= b.level then return a.level > b.level end
  return a.who < b.who
end

local function Rows(model, col)
  local me = GS:PlayerKey()
  table.sort(model.rows, function(a, b) return Ahead(a, b, col, me) end)
  for i, row in ipairs(model.rows) do row.odd, row.own = i % 2 == 0, row.who == me end
  return model.rows
end

local function HiddenText(model)
  local parts = {}
  if model.low > 0 then parts[#parts + 1] = L.RAID_LOW:format(model.low, H.RAID_LEVEL) end
  if model.away > 0 then parts[#parts + 1] = L.RAID_AWAY:format(model.away) end
  return parts[1] and L.RAID_HIDDEN:format(table.concat(parts, " · ")) or ""
end

local function GoalColumn(model)
  local goal = GS:Goal()
  return goal and goal.kind == "raid" and H.RaidColumn(model, goal.raid) or nil
end

function H:RenderRaid(view)
  local model = self:ReadinessModel()
  local goal = GoalColumn(model)
  local focus = H.RaidColumn(model, self:Settings().raidFocus) or goal or 1
  PlaceGuild(view, RenderMine(view, model, goal) + V.gap)
  RenderHeads(view, model, focus)
  view.list:SetData(Rows(model, focus))
  view.empty:SetShown(not model.rows[1])
  view.hidden:SetText(HiddenText(model))
  view.goalButton:SetShown(GS:IsOfficer(GS:PlayerKey()) == true)
end

function H:FocusRaid(raid)
  self:Settings().raidFocus = raid
  self:RenderRaid(self.raidPage)
end

function H:TickRaid(box)
  if box:GetChecked() then self:DeclareAttuned(box.raid) end
  self:RenderRaid(self.raidPage)
end

H:RegisterEvent("GUILD_ROSTER_UPDATE", function(self)
  local page = self.raidPage
  if self.db and page and page:IsVisible() then self:RenderRaid(page) end
end)
