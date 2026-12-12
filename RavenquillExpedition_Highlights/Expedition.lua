local ADDON, ns = ...
local GS = RavenquillExpedition
local H, L = ns.H, ns.L
local T = GS.NewLocale(ns.NewsLocales)

H.RAID_ENCOUNTERS = { zg = { 784, 793 }, mc = { 663, 672 }, ony = { 1084, 1084 }, bwl = { 610, 617 },
  aq20 = { 718, 723 }, aq40 = { 709, 717 }, naxx = { 1107, 1121 } }

function H:ShowRaid() GS:ShowModulePage(H.READINESS) end

local function MissingStep(model, raid)
  local i = H.RaidColumn(model, raid)
  local mine = i and model.mine[i]
  if mine and mine.state ~= "done" and mine.next and H.AtRaidLevel() then return H.StepTitle(mine.next) end
end

function H:OverviewGoal(goal)
  local raid = self.db and goal and H.ForeverRaid(goal.raid)
  if not raid then return nil end
  local model = self:ReadinessModel()
  local n = H.ReadyCount(model, raid)
  local bar = L.HOME_READY_BAR:format(n, raid.size)
  local missing = raid.attune and MissingStep(model, raid.raid)
  if missing then bar = bar .. " · " .. L.NOW_MISSING:format(missing) end
  local label = raid.attune and L.HOME_READY_ATTUNED or L.HOME_READY_LEVEL:format(H.READY_LEVEL)
  return { count = tostring(n), label = label, fill = n / raid.size, bar = bar }
end

function H:OverviewNews()
  local lead = self.db and self:PaperLead()
  if not lead then return nil end
  local fresh = self:NewSinceLastLook()
  local line = fresh > 0 and T.MASTHEAD .. " · " .. L.HOME_NEWS_FRESH:format(fresh) or T.MASTHEAD
  return { { icon = H.StoryImage(lead), title = lead.head, line = line, action = L.HOME_OPEN_PAPER,
    open = function() self:ShowWindow() end } }
end
