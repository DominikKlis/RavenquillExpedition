local ADDON, ns = ...
local GS = RavenquillExpedition
local H = ns.H
local SafeCall, Plain = GS.SafeCall, GS.Plain

H.RAID_LEVEL, H.LIST_LEVEL = GS.RAID_LEVEL, 50

local BURNING, REDRIDGE, STORMWIND, WINTERSPRING = 1428, 1433, 1453, 1452
local BADLANDS, ORGRIMMAR, DESOLACE, WPL, DUSTWALLOW = 1418, 1454, 1443, 1422, 1445

local function Step(quest, name, giver, at, group, news)
  return { quest = quest, name = name, giver = giver, map = type(at) == "number" and at or nil,
    place = type(at) == "string" and at or nil, group = group or "solo", news = news }
end

H.ATTUNEMENTS = {
  { raid = "ony", faction = "Alliance", steps = {
    Step(4182, "Dragonkin Menace", "Helendis Riverhorn", BURNING),
    Step(4183, "The True Masters", "Helendis Riverhorn", BURNING),
    Step(4184, "The True Masters", "Magistrate Solomon", REDRIDGE),
    Step(4185, "The True Masters", "Highlord Bolvar Fordragon", STORMWIND),
    Step(4186, "The True Masters", "Highlord Bolvar Fordragon", STORMWIND),
    Step(4223, "The True Masters", "Magistrate Solomon", REDRIDGE),
    Step(4224, "The True Masters", "Marshal Maxwell", BURNING),
    Step(4241, "Marshal Windsor", "Marshal Maxwell", BURNING, "dungeon"),
    Step(4242, "Abandoned Hope", "Marshal Windsor", "PLACE_BRD"),
    Step(4264, "A Crumpled Up Note", nil, "PLACE_BRD", "dungeon"),
    Step(4282, "A Shred of Hope", "Marshal Windsor", "PLACE_BRD", "dungeon"),
    Step(4322, "Jail Break!", "Marshal Windsor", "PLACE_BRD", "dungeon", true),
    Step(6402, "Stormwind Rendezvous", "Marshal Maxwell", BURNING),
    Step(6403, "The Great Masquerade", "Reginald Windsor", STORMWIND, "solo", true),
    Step(6501, "The Dragon's Eye", "Highlord Bolvar Fordragon", STORMWIND),
    Step(6502, "Drakefire Amulet", "Haleh", WINTERSPRING, "raid", true),
  } },
  { raid = "ony", faction = "Horde", steps = {
    Step(98325, "Blood and Thunder", "Warlord Goretooth", BADLANDS),
    Step(4903, "Warlord's Command", "Warlord Goretooth", BADLANDS, "dungeon"),
    Step(4941, "Eitrigg's Wisdom", "Warlord Goretooth", BADLANDS),
    Step(4974, "For The Horde!", "Thrall", ORGRIMMAR, "raid", true),
    Step(6566, "What the Wind Carries", "Thrall", ORGRIMMAR),
    Step(6567, "The Champion of the Horde", "Thrall", ORGRIMMAR),
    Step(6568, "The Testament of Rexxar", "Rexxar", DESOLACE),
    Step(6569, "Oculus Illusions", "Myranda the Hag", WPL, "raid"),
    Step(6570, "Emberstrife", "Myranda the Hag", WPL),
    Step(6582, "The Test of Skulls, Scryer", "Emberstrife", DUSTWALLOW, "group"),
    Step(6583, "The Test of Skulls, Somnus", "Emberstrife", DUSTWALLOW, "group"),
    Step(6584, "The Test of Skulls, Chronalis", "Emberstrife", DUSTWALLOW, "group"),
    Step(6585, "The Test of Skulls, Axtroz", "Emberstrife", DUSTWALLOW, "group"),
    Step(6601, "Ascension...", "Emberstrife", DUSTWALLOW, "solo", true),
    Step(6602, "Blood of the Black Dragon Champion", "Rexxar", DESOLACE, "raid", true),
  } },
}

H.FOREVER_RAIDS = { { raid = "barrow", size = 10 }, { raid = "hyjal", size = 20 }, { raid = "ony", size = 40, attune = true } }
H.READY_LEVEL = 60
H.RAID_KEYS = { "mc", "ony", "bwl" }
H.ATTUNEMENT_QUESTS, H.NEWS_QUESTS = { [7848] = true, [4743] = true, [7761] = true }, {}
local RAID = {}
for _, raid in ipairs(H.RAID_KEYS) do RAID[raid] = true end
for _, a in ipairs(H.ATTUNEMENTS) do
  for _, step in ipairs(a.steps) do
    H.ATTUNEMENT_QUESTS[step.quest] = true
    H.NEWS_QUESTS[step.quest] = step.news
  end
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

function H.TooLowToAttune(level) return type(level) == "number" and level < GS.RAID_LEVEL end

local FACT = {
  quest = function(e) return H.ATTUNEMENT_QUESTS[e.qid] and e.qid or nil end,
  attune = function(e) return RAID[e.raid] and not H.TooLowToAttune(e.lvl) and e.raid or nil end,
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

local function LowDeclarations(events)
  local out = {}
  for _, e in ipairs(events) do
    if e.k == "attune" and H.TooLowToAttune(e.lvl) then out[tostring(e.who) .. "#" .. tostring(e.raid) .. "#" .. tostring(e.t)] = true end
  end
  return out
end

local function CopyKept(kept, low)
  local out = {}
  for who, facts in pairs(type(kept) == "table" and kept or {}) do
    if type(facts) == "table" then
      out[who] = {}
      for fact, t in pairs(facts) do
        if not low[tostring(who) .. "#" .. tostring(fact) .. "#" .. tostring(t)] then out[who][fact] = t end
      end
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

function H:AttunementFacts(without)
  local events = self:Log()
  local facts = CopyKept(self.db.guilds[self:GuildKey()].attuned, LowDeclarations(events))
  for _, e in ipairs(events) do Note(facts, e) end
  for who, rec in pairs(self:Statuses()) do if who ~= without then NoteStatus(facts, rec) end end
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
  for qid in pairs(H.ATTUNEMENT_QUESTS) do if QuestDone(qid) or (H.cdb and H.cdb.quests or {})[qid] then q[qid] = true end end
  for fact in pairs(self:AttunementFacts(me)[me] or {}) do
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
  if H.TooLowToAttune(GS:PlayerLevel()) then return end
  local status = self.db and self:MyRaidStatus(raid)
  if not status or status.state == "done" then return end
  local e = self:Add(ns.Own("attune", { raid = raid }), "self")
  self:ShareStatus()
  return e
end

local function LevelOf(key, member)
  if GS.previewLevel and key == GS:PlayerKey() then return GS.previewLevel end
  return member.level
end

local function Row(key, member, facts, raids)
  local known = (facts[key] or GS:IsPeer(key)) and true or false
  return { who = key, class = member.class, level = LevelOf(key, member), known = known,
    raids = H.Readiness(known and facts[key] or nil, raids) }
end

function H:ReadinessModel()
  local raids, facts = H.RaidsFor(H.MyFaction()), self:AttunementFacts()
  local model = { raids = raids, rows = {}, low = 0, mine = H.Readiness(facts[GS:PlayerKey() or ""], raids) }
  for key, member in GS:EachMember() do
    if (LevelOf(key, member) or 0) >= H.LIST_LEVEL then
      model.rows[#model.rows + 1] = Row(key, member, facts, raids)
    else
      model.low = model.low + 1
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

function H.AtRaidLevel() return GS:AtRaidLevel() end

local function ClientTitle(qid)
  local QL = C_QuestLog
  local get = QL and (QL.GetTitleForQuestID or QL.GetQuestInfo)
  local title = get and Plain(SafeCall(get, qid), "string")
  if title and title ~= "" then return title end
end

function H.StepTitle(step) return ClientTitle(step.quest) or step.name end

local function MapName(id)
  local info = C_Map and C_Map.GetMapInfo and SafeCall(C_Map.GetMapInfo, id)
  return type(info) == "table" and Plain(info.name, "string") or nil
end

function H.StepPlace(step)
  if step.place then return ns.L[step.place] end
  return MapName(step.map) or "?"
end
