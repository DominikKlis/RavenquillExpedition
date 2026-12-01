local ADDON, ns = ...
local GS = ns.GS
local L = GS.OverviewL
local Text = ns.Text

local HEIGHT = 56
local RAIDS = GS.GOAL_RAIDS

local function IAmOfficer() return GS:IsOfficer(GS:PlayerKey()) == true end

function ns.GoalLabel(goal) return L["RAID_" .. goal.raid] end

local function BuildRaid(s)
  s.label = Text(s, "GameFontHighlightMedium")
  s.label:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 12, -10)
  s.about = CreateFrame("Frame", nil, s)
  s.about:SetAllPoints(s.label)
  s.about:EnableMouse(true)
  ns.Tip(s.about, L.GOAL_TITLE, function() return { s.goal and L.GOAL_SET_BY:format(s.goal.setBy) } end)
end

local function BuildEmpty(s, onPick)
  s.none = Text(s, "GameFontHighlight")
  s.none:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 12, -10)
  s.set = CreateFrame("Button", nil, s, "UIPanelButtonTemplate")
  s.set:SetSize(150, 22)
  s.set:SetPoint("TOPRIGHT", 0, -2)
  s.set:SetText(L.GOAL_SET)
  s.set:SetScript("OnClick", onPick)
end

function ns.BuildGoalSection(parent, onPick)
  local s = CreateFrame("Frame", nil, parent)
  s.title = Text(s, "GameFontNormalLarge")
  s.title:SetPoint("TOPLEFT", 0, 0)
  s.title:SetText(L.GOAL_TITLE)
  s.change = ns.TextLink(s, L.GOAL_CHANGE, onPick)
  s.change.text:SetPoint("TOPRIGHT", -4, -3)
  BuildRaid(s)
  BuildEmpty(s, onPick)
  s.none:SetText(L.GOAL_NONE)
  local rule = s:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(1)
  rule:SetPoint("BOTTOMLEFT", 0, 0)
  rule:SetPoint("BOTTOMRIGHT", 0, 0)
  rule:SetColorTexture(ns.GOLD[1], ns.GOLD[2], ns.GOLD[3], 0.25)
  return s
end

local function ShowParts(s, goal, officer)
  for _, part in ipairs({ s.label, s.about }) do part:SetShown(goal ~= nil) end
  s.none:SetShown(goal == nil)
  s.set:SetShown(goal == nil)
  s.change:SetShown(goal ~= nil and officer)
  s.change.text:SetShown(goal ~= nil and officer)
  s:SetHeight(HEIGHT)
end

function ns.RenderGoalSection(s)
  local goal, officer = GS:Goal(), IAmOfficer()
  s.goal = goal
  s:SetShown(goal ~= nil or officer)
  if not (goal or officer) then return nil end
  ShowParts(s, goal, officer)
  if goal then s.label:SetText(ns.GoalLabel(goal)) end
  return HEIGHT
end

local function IndexOf(list, v)
  for i, x in ipairs(list) do if x == v then return i end end
end

local function PickerOptions(pick, onDone)
  return {
    { type = "range", label = L.GOAL_RAID_LABEL, min = 1, max = #RAIDS, step = 1, valueWidth = 170,
      display = function(i) return L["RAID_" .. RAIDS[i]] end,
      get = function() return pick.raid end, set = function(v) pick.raid = v end },
    { type = "button", label = L.GOAL_APPLY, func = function()
      if GS:SetGoal({ kind = "raid", raid = RAIDS[pick.raid] }) then onDone() end
    end },
  }
end

function ns.BuildGoalPicker(parent, onDone)
  local p = CreateFrame("Frame", nil, parent)
  p.title = Text(p, "GameFontNormalLarge")
  p.title:SetPoint("TOPLEFT", 16, -14)
  p.title:SetText(L.GOAL_PICK_TITLE)
  p.back = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.back:SetSize(110, 22)
  p.back:SetPoint("TOPRIGHT", -20, -12)
  p.back:SetText(L.BACK)
  p.back:SetScript("OnClick", onDone)
  p.hint = Text(p, "GameFontHighlightSmall")
  p.hint:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -8)
  p.hint:SetPoint("RIGHT", p, "RIGHT", -20, 0)
  p.hint:SetTextColor(0.8, 0.8, 0.8)
  p.hint:SetText(L.GOAL_PICK_HINT)
  p.pick = {}
  p.panel = ns.BuildPanel(p, PickerOptions(p.pick, onDone))
  p.panel:SetPoint("TOPLEFT", p.hint, "BOTTOMLEFT", -4, -10)
  p.panel:Show()
  p:Hide()
  return p
end

function ns.SeedGoalPicker(p)
  local goal = GS:Goal()
  p.pick.raid = IndexOf(RAIDS, goal and goal.raid or "mc")
end

function ns.RenderGoalPicker(p) p.panel.refreshAll() end
