local ADDON, ns = ...
local GS = RavenquillExpedition
local H = ns.H
local SafeCall, Plain = GS.SafeCall, GS.Plain

H.RAID_LEVEL = 55

H.ATTUNEMENTS = {
  { raid = "mc", steps = { { quest = 7848, label = "STEP_CORE_FRAGMENT" } } },
  { raid = "ony", faction = "Alliance", steps = { { quest = 4322, label = "STEP_WINDSOR" },
    { quest = 6403, label = "STEP_MASQUERADE" }, { quest = 6502, label = "STEP_AMULET" } } },
  { raid = "ony", faction = "Horde", steps = { { quest = 4974, label = "STEP_REND" },
    { quest = 6601, label = "STEP_SKULLS" }, { quest = 6602, label = "STEP_BLOOD" } } },
  { raid = "bwl", steps = { { quest = 4743, label = "STEP_SEAL" }, { quest = 7761, label = "STEP_ORB" } } },
}

H.RAID_KEYS, H.ATTUNEMENT_QUESTS = {}, {}
local RAID = {}
for _, a in ipairs(H.ATTUNEMENTS) do
  if not RAID[a.raid] then H.RAID_KEYS[#H.RAID_KEYS + 1] = a.raid end
  RAID[a.raid] = true
  for _, step in ipairs(a.steps) do H.ATTUNEMENT_QUESTS[step.quest] = true end
end

function H.RaidsFor(faction)
  local out, seen = {}, {}
  for _, a in ipairs(H.ATTUNEMENTS) do
    local ours = not (a.faction and faction) or a.faction == faction
    if ours and not seen[a.raid] then out[#out + 1] = a end
    seen[a.raid] = seen[a.raid] or ours
  end
  return out
end

local function StepsDone(a, facts)
  local done = 0
  for i, step in ipairs(a.steps) do
    if facts[step.quest] then done = i end
  end
  return done
end

function H.RaidStatus(a, facts)
  local m = #a.steps
  if facts[a.raid] then return { raid = a.raid, state = "done", n = m, m = m, declared = true } end
  local n = StepsDone(a, facts)
  local state = (n == m and "done") or (n == 0 and "none") or "partial"
  return { raid = a.raid, state = state, n = n, m = m, next = a.steps[n + 1] }
end

function H.Readiness(facts, raids)
  local out = {}
  for i, a in ipairs(raids) do out[i] = H.RaidStatus(a, facts or {}) end
  return out
end

local FACT = {
  quest = function(e) return H.ATTUNEMENT_QUESTS[e.qid] and e.qid or nil end,
  attune = function(e) return RAID[e.raid] and e.raid or nil end,
}

local function FactOf(e)
  local of = FACT[e.k]
  return of and of(e)
end

local function Note(facts, e)
  local fact = FactOf(e)
  if not fact then return end
  local own = facts[e.who] or {}
  facts[e.who] = own
  own[fact] = own[fact] or e.t
end

function H:KeepAttunement(gkey, e)
  if e.test or not FactOf(e) then return end
  local g = self.db.guilds[gkey]
  if type(g.attuned) ~= "table" then g.attuned = {} end
  Note(g.attuned, e)
end

local function CopyKept(kept)
  local out = {}
  for who, facts in pairs(type(kept) == "table" and kept or {}) do
    if type(facts) == "table" then
      out[who] = {}
      for fact, t in pairs(facts) do out[who][fact] = t end
    end
  end
  return out
end

function H:Statuses(gkey)
  gkey = gkey or self:GuildKey()
  self:Log(gkey)
  local g = self.db.guilds[gkey]
  if type(g.status) ~= "table" then g.status = {} end
  return g.status
end

local function NoteStatus(facts, rec)
  local own = facts[rec.who] or {}
  facts[rec.who] = own
  for qid in pairs(rec.q or {}) do own[qid] = own[qid] or rec.t end
  for raid in pairs(rec.d or {}) do own[raid] = own[raid] or rec.t end
end

function H:AttunementFacts()
  local events = self:Log()
  local facts = CopyKept(self.db.guilds[self:GuildKey()].attuned)
  for _, e in ipairs(events) do Note(facts, e) end
  for _, rec in pairs(self:Statuses()) do NoteStatus(facts, rec) end
  return facts
end

local function Joined(set, encode)
  local out = {}
  for v in pairs(set or {}) do out[#out + 1] = encode(v) end
  table.sort(out)
  return table.concat(out, ",")
end

function H.StatusMessage(rec)
  return { who = rec.who, t = rec.t, q = Joined(rec.q, GS.Wire.b36), d = Joined(rec.d, tostring) }
end

local function Parsed(s, decode, known)
  local out = {}
  for _, part in ipairs(GS.Wire.Split(s or "", ",")) do
    local v = decode(part)
    if v ~= nil and known[v] then out[v] = true end
  end
  return out
end

local function Same(s) return s end

function H.StatusRecord(m)
  if type(m.who) ~= "string" or m.who == "" or type(m.t) ~= "number" then return end
  return { who = m.who, t = m.t, q = Parsed(m.q, GS.Wire.n36, H.ATTUNEMENT_QUESTS), d = Parsed(m.d, Same, RAID) }
end

function H:StoreStatus(rec)
  local list = self:Statuses()
  local old = list[rec.who]
  if old and old.t >= rec.t then return false end
  list[rec.who] = rec
  self:RefreshSoon()
  return true
end

local function QuestDone(qid)
  local QL = C_QuestLog
  if not (QL and QL.IsQuestFlaggedCompleted) then return false end
  return Plain(SafeCall(QL.IsQuestFlaggedCompleted, qid), "boolean") == true
end

local function SameSet(a, b)
  for k in pairs(a or {}) do if not (b and b[k]) then return false end end
  for k in pairs(b or {}) do if not (a and a[k]) then return false end end
  return true
end

local function OwnFacts(self, me)
  local q, d = {}, {}
  for qid in pairs(H.ATTUNEMENT_QUESTS) do if QuestDone(qid) then q[qid] = true end end
  for fact in pairs(self:AttunementFacts()[me] or {}) do
    if type(fact) == "number" then q[fact] = true elseif RAID[fact] then d[fact] = true end
  end
  return q, d
end

local function Unchanged(old, q, d)
  if not old then return next(q) == nil and next(d) == nil end
  return SameSet(old.q, q) and SameSet(old.d, d)
end

function H:RefreshOwnStatus()
  local me = GS:PlayerKey()
  if not (self.db and me) or self:GuildKey() == "-" then return end
  local q, d = OwnFacts(self, me)
  local old = self:Statuses()[me]
  if Unchanged(old, q, d) then return end
  local rec = { who = me, t = math.max(GS:Now(), old and old.t + 1 or 0), q = q, d = d }
  self:Statuses()[me] = rec
  self:RefreshSoon()
  return rec
end

function H.MyFaction() return Plain(SafeCall(UnitFactionGroup, "player"), "string") end

function H:MyRaidStatus(raid)
  local mine = self:AttunementFacts()[GS:PlayerKey() or ""] or {}
  for _, a in ipairs(H.RaidsFor(H.MyFaction())) do
    if a.raid == raid then return H.RaidStatus(a, mine) end
  end
end

local function StepRaids(qid)
  local out = {}
  for _, a in ipairs(H.RaidsFor(H.MyFaction())) do
    for _, step in ipairs(a.steps) do if step.quest == qid then out[#out + 1] = a.raid end end
  end
  return out
end

function H:CompleteStep(e)
  local raids, before = StepRaids(e and e.qid), {}
  for _, raid in ipairs(raids) do before[raid] = self:MyRaidStatus(raid).state end
  self:Add(e, "self")
  for _, raid in ipairs(raids) do
    if before[raid] ~= "done" and self:MyRaidStatus(raid).state == "done" then self:Add(ns.Own("ready", { raid = raid }), "self") end
  end
  self:ShareStatus()
end

function H:DeclareAttuned(raid)
  local status = self.db and self:MyRaidStatus(raid)
  if not status or status.state == "done" then return end
  local e = self:Add(ns.Own("attune", { raid = raid }), "self")
  self:ShareStatus()
  return e
end

local function Listing(key, member, facts)
  if (member.level or 0) < H.RAID_LEVEL then return "low" end
  if not (facts[key] or GS:IsPeer(key)) then return "away" end
  return "rows"
end

function H:ReadinessModel()
  local raids, facts = H.RaidsFor(H.MyFaction()), self:AttunementFacts()
  local model = { raids = raids, rows = {}, low = 0, away = 0, mine = H.Readiness(facts[GS:PlayerKey() or ""], raids) }
  for key, member in GS:EachMember() do
    local list = Listing(key, member, facts)
    if list == "rows" then
      model.rows[#model.rows + 1] = { who = key, class = member.class, level = member.level, raids = H.Readiness(facts[key], raids) }
    else
      model[list] = model[list] + 1
    end
  end
  return model
end

function H.RaidColumn(model, raid)
  for i, a in ipairs(model.raids) do
    if a.raid == raid then return i end
  end
end

function H.AttunedCount(model, col)
  local done = 0
  for _, row in ipairs(model.rows) do
    if row.raids[col].state == "done" then done = done + 1 end
  end
  return done, #model.rows
end

function H.AtRaidLevel() return (Plain(SafeCall(UnitLevel, "player"), "number") or 0) >= H.RAID_LEVEL end
