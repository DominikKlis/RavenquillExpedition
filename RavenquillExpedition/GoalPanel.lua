local ADDON, ns = ...
local GS = ns.GS
local L = GS.OverviewL
local Text = ns.Text

local HEIGHT = 56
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

function ns.GoalLabel(goal)
  local when = GS.GoalWhen(goal)
  return L["RAID_" .. goal.raid] .. (when and " · " .. when or "")
end

local function BuildRaid(s)
  s.label = Text(s, "GameFontHighlightMedium")
  s.label:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 12, -10)
  s.about = CreateFrame("Frame", nil, s)
  s.about:SetAllPoints(s.label)
  s.about:EnableMouse(true)
  ns.Tip(s.about, L.GOAL_TITLE, function() return { s.goal and L.GOAL_SET_BY:format(s.goal.setBy) } end)
end

function ns.BuildGoalSection(parent)
  local s = CreateFrame("Frame", nil, parent)
  s.title = Text(s, "GameFontNormalLarge")
  s.title:SetPoint("TOPLEFT", 0, 0)
  s.title:SetText(L.GOAL_TITLE)
  BuildRaid(s)
  s:SetHeight(HEIGHT)
  local rule = s:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(1)
  rule:SetPoint("BOTTOMLEFT", 0, 0)
  rule:SetPoint("BOTTOMRIGHT", 0, 0)
  rule:SetColorTexture(ns.GOLD[1], ns.GOLD[2], ns.GOLD[3], 0.25)
  return s
end

function ns.RenderGoalSection(s)
  local goal = GS:Goal()
  if goal and goal.kind == "raid" and not GS:AtRaidLevel() then goal = nil end
  s.goal = goal
  s:SetShown(goal ~= nil)
  if not goal then return nil end
  s.label:SetText(ns.GoalLabel(goal))
  return HEIGHT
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
