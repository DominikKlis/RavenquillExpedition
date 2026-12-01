local ADDON, ns = ...
local GS = RavenquillExpedition
local H, L = ns.H, ns.L
local T = GS.NewLocale(ns.NewsLocales)

H.RAID_ENCOUNTERS = { zg = { 784, 793 }, mc = { 663, 672 }, ony = { 1084, 1084 }, bwl = { 610, 617 },
  aq20 = { 718, 723 }, aq40 = { 709, 717 }, naxx = { 1107, 1121 } }

function H:ShowRaid(raid)
  self:Settings().raidFocus = raid
  GS:ShowModulePage(H.READINESS)
end

local function ReadinessLine(model, raid, i)
  local mine = model.mine[i]
  if mine.state ~= "done" and mine.next then return L.NOW_MISSING:format(L[mine.next.label]) end
  local done, total = H.AttunedCount(model, i)
  if total > 0 then return L.NOW_READY:format(done, total, L["RAID_" .. raid]) end
end

local function ReadinessRow(self)
  local goal = GS:Goal()
  if not (goal and goal.kind == "raid" and H.AtRaidLevel()) then return nil end
  local model = self:ReadinessModel()
  local i = H.RaidColumn(model, goal.raid)
  local line = i and ReadinessLine(model, goal.raid, i)
  if not line then return nil end
  return { icon = H.RAID_ICON, title = L.VIEW_RAID, line = line, open = function() self:ShowRaid(goal.raid) end }
end

local function PaperRow(self)
  local lead = self:NewSinceLastLook() > 0 and self:PaperLead()
  if not lead then return nil end
  local section = lead.kicker and lead.kicker ~= "" and T.MASTHEAD .. " · " .. lead.kicker or T.MASTHEAD
  return { icon = H.StoryImage(lead), kicker = section, title = lead.head, open = function() self:ShowWindow() end }
end

function H:OverviewFeed(max)
  if not self.db then return end
  local events, rows = self:ShownLog(), {}
  for i = math.max(1, #events - max + 1), #events do
    local e = events[i]
    rows[#rows + 1] = { t = e.t, text = self:Format(e), highlight = (self.KINDS[e.k] or {}).gold == true }
  end
  return { title = L.HOME_FEED, rows = rows }
end

function H:OverviewNow()
  if not self.db then return end
  local out = {}
  for _, row in ipairs({ ReadinessRow(self) or false, PaperRow(self) or false }) do
    if row then out[#out + 1] = row end
  end
  return out
end
