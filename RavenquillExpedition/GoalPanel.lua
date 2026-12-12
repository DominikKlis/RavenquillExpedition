local ADDON, ns = ...
local GS = ns.GS
local L = GS.OverviewL
local Text = ns.Text

local CARD = { height = 94, icon = 56, inset = 12, count = 120, bar = 16, gap = 4, barGap = 7 }
local BAR = { bg = "Professions-skillbar-bg", frame = "Professions-skillbar-frame",
  fill = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", tint = { 0.12, 0.7, 0.12 }, inset = 2 }
local RAID_ICONS = { zg = "Achievement_Boss_Hakkar", mc = "Achievement_Boss_Ragnaros", ony = "Achievement_Boss_Onyxia",
  bwl = "Achievement_Boss_Nefarion", aq40 = "Achievement_Boss_CThun", naxx = "Achievement_Boss_KelThuzad_01",
  barrow = "Spell_Shadow_RaiseDead" }
local FALLBACK_ICON = "INV_Misc_Key_14"
local CARD_TINT = { 0.2, 0.05, 0.03, 0.75 }
local RAIDS = GS.GOAL_PICK
local DAY = 86400
local PICK = { days = 28, firstHour = 16, slots = 16, slotMin = 30, defaultSlot = 9 }

local function Midnight(t)
  local d = date("*t", t)
  return time({ year = d.year, month = d.month, day = d.day, hour = 0, min = 0, sec = 0 })
end

local function DaysFromToday(t)
  return math.floor((Midnight(t) - Midnight(GS:Now())) / DAY + 0.5)
end

local function DateText(t)
  local d = date("*t", t)
  return L.GOAL_DATE:format(L.WEEKDAYS[d.wday], d.day, L.MONTHS[d.month])
end

local function TimeText(t)
  local d = date("*t", t)
  return L.GOAL_TIME:format(d.hour, d.min)
end

local function AwayText(days)
  if days == 0 then return L.GOAL_TODAY end
  if days == 1 then return L.GOAL_TOMORROW end
  return L.GOAL_IN_DAYS:format(days)
end

function GS.GoalWhen(goal)
  if not (goal and goal.at) then return nil end
  return DateText(goal.at) .. " · " .. TimeText(goal.at)
end

function GS.GoalDaysAway(goal)
  local days = goal and goal.at and DaysFromToday(goal.at)
  if not days or days < 0 then return nil end
  return AwayText(days)
end

function GS.GoalRaidIcon(raid) return "Interface\\Icons\\" .. (RAID_ICONS[raid] or FALLBACK_ICON) end

local function ApplyFill(bar)
  local inner = math.max(0, (bar:GetWidth() or 0) - 2 * BAR.inset)
  bar.fill:SetShown(bar.value > 0)
  bar.fill:SetWidth(math.max(1, inner * bar.value))
end

local function BuildBar(s)
  local bar = CreateFrame("Frame", nil, s)
  bar:SetHeight(CARD.bar)
  bar.value = 0
  bar.bg = bar:CreateTexture(nil, "BACKGROUND")
  bar.bg:SetAllPoints()
  if not ns.SetAtlas(bar.bg, BAR.bg) then bar.bg:SetColorTexture(0, 0, 0, 0.6) end
  bar.fill = bar:CreateTexture(nil, "ARTWORK")
  bar.fill:SetTexture(BAR.fill)
  bar.fill:SetVertexColor(BAR.tint[1], BAR.tint[2], BAR.tint[3])
  bar.fill:SetPoint("TOPLEFT", BAR.inset, -BAR.inset)
  bar.fill:SetPoint("BOTTOMLEFT", BAR.inset, BAR.inset)
  bar.frame = bar:CreateTexture(nil, "OVERLAY")
  bar.frame:SetAllPoints()
  bar.frame:SetShown(ns.SetAtlas(bar.frame, BAR.frame))
  bar.text = Text(bar, "GameFontHighlightSmall", "CENTER")
  bar.text:SetPoint("CENTER", 0, 0)
  bar:SetScript("OnSizeChanged", ApplyFill)
  return bar
end

local function BuildCard(s)
  s.icon = ns.Icon(s, CARD.icon)
  s.icon:SetPoint("TOPLEFT", CARD.inset, -CARD.inset)
  s.count = Text(s, "GameFontHighlightHuge", "RIGHT")
  s.count:SetPoint("TOPRIGHT", -CARD.inset, -CARD.inset)
  s.countLabel = Text(s, "GameFontDisableSmall", "RIGHT")
  s.countLabel:SetPoint("TOPRIGHT", s.count, "BOTTOMRIGHT", 0, -2)
  s.title = Text(s, "GameFontDisableSmall")
  s.title:SetPoint("TOPLEFT", s.icon, "TOPRIGHT", CARD.inset, 0)
  s.title:SetText(L.GOAL_TITLE)
  s.label = Text(s, "GameFontNormalLarge")
  s.label:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 0, -CARD.gap)
  s.label:SetPoint("RIGHT", s, "RIGHT", -(CARD.count + CARD.inset), 0)
  s.label:SetMaxLines(1)
  s.when = Text(s, "GameFontHighlight")
  s.when:SetPoint("TOPLEFT", s.label, "BOTTOMLEFT", 0, -CARD.gap)
  s.bar = BuildBar(s)
  s.bar:SetPoint("TOPLEFT", s.when, "BOTTOMLEFT", 0, -CARD.barGap)
  s.bar:SetPoint("RIGHT", s, "RIGHT", -CARD.inset, 0)
  s.about = CreateFrame("Frame", nil, s)
  s.about:SetPoint("TOPLEFT", s.title, "TOPLEFT")
  s.about:SetPoint("BOTTOMRIGHT", s.when, "BOTTOMRIGHT")
  s.about:EnableMouse(true)
  ns.Tip(s.about, L.GOAL_TITLE, function() return { s.goal and L.GOAL_SET_BY:format(s.goal.setBy) } end)
end

function ns.BuildGoalSection(parent)
  local s = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  s:SetHeight(CARD.height)
  ns.CardBackdrop(s, CARD_TINT)
  BuildCard(s)
  return s
end

local function Readiness(goal)
  for _, name in ipairs(GS.moduleOrder) do
    local mod = GS.modules[name]
    local r = mod and mod.OverviewGoal and GS:Call(mod.OverviewGoal, mod, goal)
    if type(r) == "table" then return r end
  end
end

local function WhenText(goal)
  local away = GS.GoalDaysAway(goal)
  return (GS.GoalWhen(goal) or L.GOAL_NO_DATE) .. (away and " |cffa0a0a0· " .. away .. "|r" or "")
end

local function RenderReadiness(s, r)
  local count, label = r and GS.Plain(r.count, "string"), r and GS.Plain(r.label, "string")
  local fill, bar = r and GS.Plain(r.fill, "number"), r and GS.Plain(r.bar, "string")
  s.count:SetText(count or "")
  s.countLabel:SetText(count and label or "")
  s.bar:SetShown(fill ~= nil)
  if not fill then return end
  s.bar.value = math.max(0, math.min(1, fill))
  ApplyFill(s.bar)
  s.bar.text:SetText(bar or "")
end

function ns.RenderGoalSection(s)
  local goal = GS:Goal()
  s.goal = goal
  s:SetShown(goal ~= nil)
  if not goal then return nil end
  s.icon:SetTexture(GS.GoalRaidIcon(goal.raid))
  s.label:SetText(L["RAID_" .. goal.raid])
  s.when:SetText(WhenText(goal))
  RenderReadiness(s, Readiness(goal))
  return CARD.height
end

local function IndexOf(list, v)
  for i, x in ipairs(list) do if x == v then return i end end
end

local function DayLabel(i)
  if i == 0 then return L.GOAL_NO_DATE end
  return DateText(GS:Now() + (i - 1) * DAY) .. " (" .. AwayText(i - 1) .. ")"
end

local function SlotTime(i)
  local mins = (i - 1) * PICK.slotMin
  return PICK.firstHour + math.floor(mins / 60), mins % 60
end

local function SlotLabel(i)
  local h, m = SlotTime(i)
  return L.GOAL_TIME:format(h, m)
end

function GS.GoalPickAt(day, slot)
  if not day or day < 1 then return nil end
  local d = date("*t", GS:Now())
  local h, m = SlotTime(slot or PICK.defaultSlot)
  return time({ year = d.year, month = d.month, day = d.day + day - 1, hour = h, min = m, sec = 0 })
end

local function PickFor(at)
  local days = at and DaysFromToday(at)
  if not days or days < 0 or days > PICK.days then return 0, PICK.defaultSlot end
  local d = date("*t", at)
  local slot = math.floor(((d.hour - PICK.firstHour) * 60 + d.min) / PICK.slotMin) + 1
  return days + 1, math.max(1, math.min(PICK.slots, slot))
end

local function Apply(pick, onDone)
  local spec = { kind = "raid", raid = RAIDS[pick.raid], at = GS.GoalPickAt(pick.day, pick.slot) }
  if GS:SetGoal(spec) then onDone() end
end

local function Range(label, max, min, display, pick, key)
  return { type = "range", label = label, min = min, max = max, step = 1, valueWidth = 190, display = display,
    get = function() return pick[key] end, set = function(v) pick[key] = v end }
end

local function PickerOptions(pick, onDone)
  local slot = Range(L.GOAL_TIME_LABEL, PICK.slots, 1, SlotLabel, pick, "slot")
  slot.disabled = function() return (pick.day or 0) < 1 end
  return {
    Range(L.GOAL_RAID_LABEL, #RAIDS, 1, function(i) return L["RAID_" .. RAIDS[i]] end, pick, "raid"),
    Range(L.GOAL_DAY_LABEL, PICK.days + 1, 0, DayLabel, pick, "day"),
    slot,
    { type = "button", label = L.GOAL_APPLY_DATE, func = function() Apply(pick, onDone) end },
  }
end

function GS.BuildGoalPicker(parent, onDone)
  local p = CreateFrame("Frame", nil, parent)
  p.title = Text(p, "GameFontNormalLarge")
  p.title:SetPoint("TOPLEFT", 16, -14)
  p.title:SetText(L.GOAL_PICK_TITLE_DATE)
  p.back = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.back:SetSize(110, 22)
  p.back:SetPoint("TOPRIGHT", -20, -12)
  p.back:SetText(L.BACK)
  p.back:SetScript("OnClick", onDone)
  p.hint = Text(p, "GameFontHighlightSmall")
  p.hint:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -8)
  p.hint:SetPoint("RIGHT", p, "RIGHT", -20, 0)
  p.hint:SetTextColor(0.8, 0.8, 0.8)
  p.hint:SetText(L.GOAL_PICK_HINT_DATE)
  p.pick = {}
  p.panel = ns.BuildPanel(p, PickerOptions(p.pick, onDone))
  p.panel:SetPoint("TOPLEFT", p.hint, "BOTTOMLEFT", -4, -10)
  p.panel:Show()
  p:Hide()
  return p
end

function GS.SeedGoalPicker(p, raid)
  local goal = GS:Goal()
  p.pick.raid = IndexOf(RAIDS, raid or goal and goal.raid) or #RAIDS
  p.pick.day, p.pick.slot = PickFor(goal and goal.at)
end

function GS.RenderGoalPicker(p) p.panel.refreshAll() end
