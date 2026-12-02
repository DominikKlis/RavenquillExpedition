local ADDON, ns = ...
local GS = RavenquillExpedition
local H, L = ns.H, ns.L
local P = ns.RaidParts
local OL = GS.OverviewL
local Text, Cell, Tip = P.Text, P.Cell, P.Tip
local GOLD, DIM, GREEN, CHECK = P.GOLD, P.DIM, P.GREEN, P.CHECK

local V = { listW = 606, pageH = 480, rowH = 20, gap = 6, foot = 24, colH = 20,
  card = { h = 62, gap = 6, pad = 8 }, next = { h = 58, pad = 10, boxW = 118 },
  track = { h = 12, gap = 2, legend = 16 },
  col = { nameX = 8, nameW = 150, levelX = 162, levelW = 36, barX = 204, barW = 88, barH = 16, atX = 302, atW = 296 } }
local CARD = { edge = { 0.24, 0.19, 0.13 }, fill = { 0.08, 0.06, 0.04 }, goal = GOLD, goalFill = { 0.15, 0.11, 0.05 } }
local NEXT = { edge = { 0.35, 0.29, 0.19 }, fill = { 0.11, 0.08, 0.05 } }
local SEG = { done = { 0.29, 0.53, 1 }, cur = GOLD, todo = { 0.09, 0.07, 0.05 }, edge = { 0.24, 0.19, 0.13 } }
local OWN = { atlas = "Professions_Recipe_Active", alpha = 0.4 }
local MAX_STEPS = 0
for _, a in ipairs(H.ATTUNEMENTS) do MAX_STEPS = math.max(MAX_STEPS, #a.steps) end
H.READINESS, H.RAID_ICON = "Readiness", "Interface\\Icons\\INV_Misc_Key_14"

local function IsOfficer() return GS:IsOfficer(GS:PlayerKey()) == true end

local function CardLines(card)
  local r = card.raid
  local lines = { L["RAID_" .. r.raid] }
  local need = r.attune and L.RAID_CARD_TIP_ONY or L.RAID_CARD_TIP_FREE
  lines[2] = need:format(H.READY_LEVEL)
  if IsOfficer() then lines[3] = L.RAID_CARD_PLAN end
  return lines
end

local function CreateCard(view, i)
  local w = (V.listW - 2 * V.card.gap) / 3
  local c = CreateFrame("Button", nil, view.body)
  c:SetSize(w, V.card.h)
  c:SetPoint("TOPLEFT", (i - 1) * (w + V.card.gap), 0)
  c.box = P.Boxed(c)
  c.name = Text(c, "GameFontNormal")
  c.name:SetPoint("TOPLEFT", V.card.pad, -6)
  c.tag = Text(c, "GameFontHighlightSmall")
  c.tag:SetPoint("TOPRIGHT", -V.card.pad, -6)
  c.tag:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  c.size = Text(c, "GameFontDisableSmall")
  c.size:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
  c.ready = Text(c, "GameFontHighlightSmall")
  c.ready:SetPoint("TOPLEFT", c.size, "BOTTOMLEFT", 0, -2)
  c.when = Text(c, "GameFontHighlightSmall")
  c.when:SetPoint("TOPLEFT", c.ready, "BOTTOMLEFT", 0, -2)
  c.when:SetPoint("RIGHT", -V.card.pad, 0)
  c.when:SetWordWrap(false)
  P.Fill(c, "HIGHLIGHT", 0, { 1, 1, 1 }, 0.05)
  c:SetScript("OnClick", function(self) if IsOfficer() then GS:Call(H.PlanRaid, H, view, self.raid.raid) end end)
  Tip(c, CardLines)
  return c
end

local function BuildNext(view)
  local q = CreateFrame("Frame", nil, view.body)
  q:SetSize(V.listW, V.next.h)
  q.box = P.Boxed(q)
  P.PaintBox(q.box, NEXT.edge, NEXT.fill)
  q.kicker = Text(q, "GameFontNormalSmall")
  q.kicker:SetPoint("TOPLEFT", V.next.pad, -6)
  q.title = Text(q, "GameFontHighlight")
  q.title:SetPoint("TOPLEFT", q.kicker, "BOTTOMLEFT", 0, -3)
  q.where = Text(q, "GameFontDisableSmall")
  q.where:SetPoint("TOPLEFT", q.title, "BOTTOMLEFT", 0, -3)
  q.where:SetPoint("RIGHT", -(V.next.boxW + 8), 0)
  q.where:SetWordWrap(false)
  q.check, q.checkText = H.CheckBox(q, L.RAID_DONE_BOX)
  q.check:SetPoint("RIGHT", -(V.next.boxW - 24), 0)
  q.check:SetScript("OnClick", function(self) GS:Call(H.TickRaid, H, self) end)
  Tip(q.check, function() return { L.RAID_DONE_BOX, L.RAID_DONE_TIP } end)
  view.next = q
end

local function SegmentLines(seg)
  local step, st = seg.step, seg.state
  if not step then return nil end
  local lines = { ("%d. %s"):format(seg.index, H.StepTitle(step)) }
  if step.giver then lines[#lines + 1] = L.RAID_STEP_TIP_GIVER:format(step.giver) end
  lines[#lines + 1] = L.RAID_STEP_TIP_WHERE:format(H.StepPlace(step))
  lines[#lines + 1] = L.RAID_STEP_TIP_GROUP:format(L["GROUP_" .. step.group])
  if st == "done" then lines[#lines + 1] = "|cff1eff00" .. L.RAID_STEP_DONE .. "|r" end
  return lines
end

local function BuildTrack(view)
  local t = CreateFrame("Frame", nil, view.body)
  t:SetSize(V.listW, V.track.h)
  t.segs = {}
  for i = 1, MAX_STEPS do
    local s = CreateFrame("Frame", nil, t)
    s:EnableMouse(true)
    s.box = P.Boxed(s)
    s.index = i
    Tip(s, SegmentLines)
    t.segs[i] = s
  end
  t.route = Text(view.body, "GameFontDisableSmall")
  t.route:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -3)
  view.track = t
end

local function CreateRow(content)
  local r = CreateFrame("Button", nil, content)
  r:SetHeight(V.rowH)
  r.stripe = P.Fill(r, "BACKGROUND", 0, { 1, 1, 1 }, 0.04)
  r.own = P.Fill(r, "BACKGROUND", 1, GOLD, 0.08)
  if GS.SetAtlas(r.own, OWN.atlas) then r.own:SetAlpha(OWN.alpha) end
  P.Fill(r, "HIGHLIGHT", 0, { 1, 1, 1 }, 0.08)
  local c = V.col
  r.name = Cell(r, "GameFontHighlight", c.nameX, c.nameW)
  r.level = Cell(r, "GameFontHighlight", c.levelX, c.levelW)
  r.bar = P.Bar(r, c.barW, c.barH)
  r.bar:SetPoint("LEFT", c.barX, 0)
  r.check = Cell(r, "GameFontHighlightSmall", c.barX, c.barW + 10)
  r.at = Cell(r, "GameFontHighlightSmall", c.atX, c.atW)
  return r
end

local function AtText(row)
  local st = row.raids[1]
  if not st or st.state == "done" or not st.next then return "" end
  local text = H.StepTitle(st.next) .. " |cff808080· " .. H.StepPlace(st.next) .. "|r"
  if row.same then text = text .. "  |cffffd100" .. L.RAID_SAME .. "|r" end
  return text
end

local function RenderRow(r, row)
  local st = row.raids[1]
  local done = st and st.state == "done"
  r.row = row
  r.name:SetText(H.ClassColorName(row.who, row.class))
  r.level:SetText(tostring(row.level or ""))
  P.ShowBar(r.bar, st and st.n or 0, (st and not done) and st.m or 0)
  r.check:SetText(done and "|cff1eff00" .. CHECK .. " " .. L.RAID_ATTUNED .. "|r" or "")
  r.at:SetText(AtText(row))
  r.stripe:SetShown(row.odd)
  r.own:SetShown(row.own)
end

local function BuildGuild(view)
  view.guildHead, view.guildLabel = P.SectionHead(view.body, V.listW, L.RAID_GUILD)
  local head = CreateFrame("Frame", nil, view.body)
  head:SetSize(V.listW, V.colH)
  local c = V.col
  for _, col in ipairs({ { L.COL_NAME, c.nameX }, { L.COL_LEVEL, c.levelX }, { L.COL_ony, c.barX }, { L.COL_AT, c.atX } }) do
    local fs = Text(head, "GameFontNormal")
    fs:SetPoint("BOTTOMLEFT", col[2], 3)
    fs:SetText(col[1])
  end
  view.head = head
  view.list = GS.CreateScrollList(view.body, V.listW, V.pageH,
    { default = { create = CreateRow, update = RenderRow, height = V.rowH } })
  view.empty = Text(view.body, "GameFontDisable")
  view.empty:SetPoint("TOPLEFT", view.list, "TOPLEFT", c.nameX, -6)
  view.empty:SetText(L.RAID_EMPTY:format(H.RAID_LEVEL))
  view.hidden = Text(view.body, "GameFontDisableSmall")
  view.hidden:SetPoint("BOTTOMLEFT", c.nameX, 6)
end

local function Picking(view, on, raid)
  view.body:SetShown(not on)
  view.picker:SetShown(on)
  if on then
    GS.SeedGoalPicker(view.picker, raid)
    GS.RenderGoalPicker(view.picker)
  end
end

function H:PlanRaid(view, raid) Picking(view, true, raid) end

local function BuildPicker(view)
  view.picker = GS.BuildGoalPicker(view, function()
    Picking(view, false)
    GS:Call(H.RenderRaid, H, view)
  end)
  view.picker:SetAllPoints()
end

function H:BuildRaidView(page)
  page.body = CreateFrame("Frame", nil, page)
  page.body:SetAllPoints()
  page.cards = {}
  for i = 1, #H.FOREVER_RAIDS do page.cards[i] = CreateCard(page, i) end
  page.mineHead, page.mineLabel = P.SectionHead(page.body, V.listW, "")
  BuildNext(page)
  BuildTrack(page)
  BuildGuild(page)
  BuildPicker(page)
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

local function Ready(row, raid)
  if (row.level or 0) < H.READY_LEVEL then return false end
  return not raid.attune or (row.raids[1] and row.raids[1].state == "done")
end

local function ReadyCount(model, raid)
  local n = 0
  for _, row in ipairs(model.rows) do if Ready(row, raid) then n = n + 1 end end
  return n, #model.rows
end

local function CardWhen(goal)
  local away = GS.GoalDaysAway(goal)
  return (GS.GoalWhen(goal) or OL.GOAL_NO_DATE) .. (away and " |cffa0a0a0· " .. away .. "|r" or "")
end

local function CardSize(raid)
  local size = L.RAID_CARD_SIZE:format(raid.size, H.READY_LEVEL)
  if raid.attune then size = size .. L.RAID_CARD_AMULET end
  return size
end

local function RenderCard(c, raid, model, goal)
  c.raid = raid
  local isGoal = goal ~= nil and goal.raid == raid.raid
  if isGoal then P.PaintBox(c.box, CARD.goal, CARD.goalFill) else P.PaintBox(c.box, CARD.edge, CARD.fill) end
  c.name:SetText(L["RAID_" .. raid.raid])
  c.tag:SetText(isGoal and L.RAID_CARD_NEXT or "")
  c.size:SetText(CardSize(raid))
  c.ready:SetText(L.RAID_CARD_READY:format(ReadyCount(model, raid)))
  c.when:SetText(isGoal and CardWhen(goal) or "")
end

local function UntilText(st, goal)
  if not (goal and goal.raid == "ony" and goal.at and GS.GoalDaysAway(goal)) then return "" end
  return "  |cffffd100" .. L.RAID_UNTIL:format(st.m - st.n, GS.GoalWhen(goal)) .. "|r"
end

local function WhereText(step)
  local place = H.StepPlace(step)
  local where = step.giver and L.RAID_STEP_AT:format(step.giver, place) or L.RAID_STEP_DROP:format(place)
  return where .. " · " .. L["GROUP_" .. step.group]
end

local function RenderOpen(q, st, goal)
  q.kicker:SetText(L.RAID_STEP_OF:format(st.n + 1, st.m) .. UntilText(st, goal))
  q.title:SetText(H.StepTitle(st.next))
  q.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  q.where:SetText(WhereText(st.next))
  q.check.raid = st.raid
  q.check:SetChecked(false)
end

local function RenderDone(q, st)
  q.kicker:SetText("")
  q.title:SetText(CHECK .. " " .. L.RAID_ATTUNED .. (st.declared and " " .. L.RAID_BY_HAND or ""))
  q.title:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
  q.where:SetText("")
end

local function RenderLow(q)
  q.kicker:SetText("")
  q.title:SetText(L.RAID_LOW_LEVEL:format(H.RAID_LEVEL))
  q.title:SetTextColor(DIM[1], DIM[2], DIM[3])
  q.where:SetText("")
end

local function RenderNext(view, st, goal)
  local q = view.next
  local open = st and st.state ~= "done"
  q.check:SetShown(open and true or false)
  q.checkText:SetShown(open and true or false)
  if not st then return RenderLow(q) end
  if open then return RenderOpen(q, st, goal) end
  RenderDone(q, st)
end

local function SegState(i, n, low)
  if i <= n then return "done" end
  if i == n + 1 and not low then return "cur" end
  return "todo"
end

local function RenderTrack(view, a, st)
  local t, m = view.track, #a.steps
  local w = (V.listW - (m - 1) * V.track.gap) / m
  local n = st and st.n or 0
  for i, s in ipairs(t.segs) do
    s:SetShown(i <= m)
    s.step = a.steps[i]
    if i <= m then
      s.state = SegState(i, n, not st or st.state == "done")
      s:SetSize(w, V.track.h)
      s:SetPoint("TOPLEFT", (i - 1) * (w + V.track.gap), 0)
      P.PaintBox(s.box, SEG.edge, SEG[s.state])
    end
  end
  t.route:SetText(L.RAID_ROUTE:format(H.StepPlace(a.steps[1]), H.StepPlace(a.steps[m])))
end

local function Place(frame, y)
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", 0, -y)
  return y + frame:GetHeight()
end

local function Layout(view)
  local y = V.card.h + V.gap
  y = Place(view.mineHead, y) + 4
  y = Place(view.next, y) + V.gap
  y = Place(view.track, y) + V.track.legend + V.gap
  y = Place(view.guildHead, y) + 2
  y = Place(view.head, y)
  view.list:SetPoint("TOPLEFT", 0, -y)
  view.list:Resize(V.listW, math.floor((V.pageH - y - V.foot) / V.rowH) * V.rowH)
end

local function Progress(row)
  local st = row.raids[1]
  return st and st.n / st.m or 0
end

local function Ahead(a, b, me)
  if (a.who == me) ~= (b.who == me) then return a.who == me end
  local pa, pb = Progress(a), Progress(b)
  if pa ~= pb then return pa > pb end
  if a.level ~= b.level then return (a.level or 0) > (b.level or 0) end
  return a.who < b.who
end

local function SameStep(row, mine)
  local st = row.raids[1]
  return mine and st and st.state ~= "done" and mine.state ~= "done" and st.n == mine.n or false
end

local function Rows(model)
  local me = GS:PlayerKey()
  local mine = H.AtRaidLevel() and model.mine[1]
  table.sort(model.rows, function(a, b) return Ahead(a, b, me) end)
  for i, row in ipairs(model.rows) do
    row.odd, row.own = i % 2 == 0, row.who == me
    row.same = not row.own and SameStep(row, mine)
  end
  return model.rows
end

local function HiddenText(model)
  local parts = {}
  if model.low > 0 then parts[#parts + 1] = L.RAID_LOW:format(model.low, H.RAID_LEVEL) end
  if model.away > 0 then parts[#parts + 1] = L.RAID_AWAY:format(model.away) end
  return parts[1] and L.RAID_HIDDEN:format(table.concat(parts, " · ")) or ""
end

function H:RenderRaid(view)
  local model, goal = self:ReadinessModel(), GS:Goal()
  goal = goal and goal.kind == "raid" and goal or nil
  for i, c in ipairs(view.cards) do RenderCard(c, H.FOREVER_RAIDS[i], model, goal) end
  local a = model.raids[1]
  view.mineLabel:SetText(L.RAID_MINE_ONY:format(L.RAID_ony))
  local st = H.AtRaidLevel() and model.mine[1] or nil
  RenderNext(view, st, goal)
  RenderTrack(view, a, st)
  Layout(view)
  view.list:SetData(Rows(model))
  view.empty:SetShown(not model.rows[1])
  view.hidden:SetText(HiddenText(model))
end

function H:TickRaid(box)
  if box:GetChecked() then self:DeclareAttuned(box.raid) end
  self:RenderRaid(self.raidPage)
end

H:RegisterEvent("GUILD_ROSTER_UPDATE", function(self)
  local page = self.raidPage
  if self.db and page and page:IsVisible() then self:RenderRaid(page) end
end)
