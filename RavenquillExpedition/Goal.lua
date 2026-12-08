local ADDON, ns = ...
local GS = ns.GS

local DAY = 86400
local C = { ANSWER_AFTER = 5, ANSWER_SLOT = 3, RETRY = 60, TARGET_MAX = 999, WEEK_MAX = 999999, AT_MAX = 4102444800 }
GS.GoalConst = C

local WIRE_KINDS = { "raid", "runs", "levels" }
GS.GOAL_RAIDS = { "zg", "mc", "ony", "bwl", "aq20", "aq40", "naxx", "barrow", "hyjal" }
GS.GOAL_PICK = { "barrow", "hyjal", "ony" }
GS.RAID_LEVEL = 55

function GS:PlayerLevel()
  return self.previewLevel or GS.Plain(GS.SafeCall(UnitLevel, "player"), "number") or 0
end

function GS:AtRaidLevel() return self:PlayerLevel() >= GS.RAID_LEVEL end
local RAID = {}
for _, r in ipairs(GS.GOAL_RAIDS) do RAID[r] = true end

local function WeekId(t)
  local d = date("*t", t)
  local into = (d.wday + 5) % 7
  local midnight = t - d.hour * 3600 - d.min * 60 - d.sec
  return math.floor((midnight + DAY / 2) / DAY) - into
end

local function BadAt(at)
  if at == nil then return false end
  return type(at) ~= "number" or at ~= math.floor(at) or at < 1 or at > C.AT_MAX
end

local function Problem(g)
  if type(g) ~= "table" or g.kind ~= "raid" then return "kind" end
  if type(g.setBy) ~= "string" or type(g.version) ~= "number" then return "record" end
  if not RAID[g.raid] or g.target ~= nil then return "raid" end
  if BadAt(g.at) then return "at" end
end

local function Newer(a, b)
  if not b then return true end
  if a.version ~= b.version then return a.version > b.version end
  return a.setBy > b.setBy
end

local function Store() return ns.GuildTable(GS, "goals") end

local function Keep(g)
  local store = Store()
  if not store or Problem(g) or GS:IsOfficer(g.setBy) == false then return false end
  if not Newer(g, store[g.setBy]) then return false end
  store[g.setBy] = g
  return true
end

function GS:Goal()
  local best
  for by, g in pairs(Store() or {}) do
    if g.setBy == by and self:IsOfficer(by) and Newer(g, best) then best = g end
  end
  return best
end

function GS:OnLoginGoal()
  local store = Store()
  for by, g in pairs(store or {}) do
    if Problem(g) or g.setBy ~= by then store[by] = nil end
  end
end

local channel = ns.ModuleProto.NewChannel({ name = "core" }, { tag = "G" })
channel:Define("g", { fields = { { "kind", "enum", WIRE_KINDS }, { "target", "int", 1, C.TARGET_MAX, opt = true },
  { "raid", "enum", GS.GOAL_RAIDS, opt = true }, { "by", "key" }, { "week", "int", 1, C.WEEK_MAX }, { "ver", "time" },
  { "at", "int", 1, C.AT_MAX, opt = true, tail = true } } })

local function ToMessage(g)
  return { kind = g.kind, raid = g.raid, by = g.setBy, week = WeekId(GS:Now()), ver = g.version, at = g.at }
end

local function FromMessage(m)
  return { kind = m.kind, target = m.target, raid = m.raid, setBy = m.by, version = m.ver, at = m.at }
end

local onWire, answering = {}, false
local function WireId(g) return g.setBy .. "#" .. g.version end
local function NoteWire(g) onWire[WireId(g)] = GetTime() end

local function SendGoal(g, retry)
  channel:Send("g", ToMessage(g), { onResult = function(status)
    if status ~= "dropped" then return NoteWire(g) end
    if retry then C_Timer.After(C.RETRY, function() GS:Call(retry, g) end) end
  end })
end

local function Publish(g)
  if GS:Goal() == g then SendGoal(g, Publish) end
end

function GS:SetGoal(spec)
  local me = self:PlayerKey()
  if type(spec) ~= "table" or not (me and self:IsOfficer(me)) then return false end
  local mine = (Store() or {})[me]
  local g = { kind = spec.kind, target = spec.target, raid = spec.raid, at = spec.at, setBy = me,
    version = math.max(self:Now(), mine and mine.version + 1 or 0) }
  if not Keep(g) then return false end
  Publish(g)
  self:RefreshOverview()
  return true
end

local function OnlineKeys()
  local out = {}
  for key, e in GS:EachMember() do if e.online then out[#out + 1] = key end end
  return out
end

local function Answer(since)
  answering = false
  local g = GS:Goal()
  if g and (onWire[WireId(g)] or -math.huge) < since then SendGoal(g) end
end

function ns.GoalHello()
  if answering or not GS:Goal() then return end
  answering = true
  local since = GetTime()
  local delay = C.ANSWER_AFTER + GS:ElectionRank(OnlineKeys()) * C.ANSWER_SLOT + math.random()
  C_Timer.After(delay, function() GS:Call(Answer, since) end)
end

channel:On("g", function(_, m)
  local g = FromMessage(m)
  NoteWire(g)
  if Keep(g) then GS:RefreshOverview() end
  local mine = GS:Goal()
  if mine and Newer(mine, g) then ns.GoalHello() end
end)
