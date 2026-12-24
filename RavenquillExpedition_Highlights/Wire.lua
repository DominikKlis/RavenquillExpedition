local ADDON, ns = ...
local GS = RavenquillExpedition
local H = ns.H

local KIND_CODE, CODE_KIND = {}, {}
for k, kind in pairs(H.KINDS) do
  if kind.code then KIND_CODE[k], CODE_KIND[kind.code] = kind.code, k end
end
local CLASSES, CLASS_IDX = GS.Wire.CLASSES, GS.Wire.CLASS_IDX
local QUEST_TAGS = H.QUEST_TAGS

H.PUMP_EVERY = 15
H.RETRY_AFTER = 600
H.MAX_TRIES = 3

local ch = H:NewChannel({ tag = "H", version = 1 })
H.channel = ch
local RELAY = "R"
local HEAD = { { "t", "int", 1, 4102444800 }, { "seq", "word", 5 }, { "who", "key" }, { "lvl", "int", 1, 200, opt = true },
  { "cls", "int", 0, 99 } }
local function Fields(extra)
  local out = {}
  for _, x in ipairs(HEAD) do out[#out + 1] = x end
  for _, x in ipairs(extra) do out[#out + 1] = x end
  return out
end
local KIND_FIELDS = {
  g = Fields({ { "item", "int", 1, 9999999 }, { "il", "int", 0, 2000, opt = true }, { "q", "int", 0, 8, opt = true },
    { "oil", "int", 0, 2000, opt = true }, { "slot", "int", 0, 19, opt = true } }),
  l = Fields({ { "item", "int", 1, 9999999 }, { "q", "int", 0, 8, opt = true }, { "src", "word", 3 } }),
  b = Fields({ { "enc", "int", 0, 9999999, opt = true }, { "first", "flag" }, { "raid", "flag" }, { "boss", "text", 48 },
    { "inst", "text", 48 }, { "n", "int", 1, 80, opt = true } }),
  d = Fields({ { "first", "flag" }, { "n", "int", 1, 99 }, { "nf", "int", 1, 99 }, { "boss", "text", 48 }, { "inst", "text", 48 } }),
  q = Fields({ { "qid", "int", 1, 9999999 }, { "ql", "int", 0, 200, opt = true }, { "tag", "word", 8 }, { "title", "text", 64 } }),
  v = Fields({}),
  m = Fields({ { "epic", "flag" } }),
  f = Fields({ { "st", "int", 1, 8 }, { "fac", "text", 48 } }),
  s = Fields({ { "rank", "int", 1, 999 }, { "skill", "text", 48 } }),
  p = Fields({ { "pk", "enum", { "rank", "win", "hk" } }, { "pr", "int", 0, 1000000, opt = true }, { "name", "text", 48 } }),
  u = Fields({ { "foe", "key" }, { "w", "int", 0, 999, opt = true }, { "l", "int", 0, 999, opt = true } }),
  a = Fields({ { "raid", "enum", H.RAID_KEYS } }),
  o = Fields({ { "inst", "text", 48 }, { "with", "text", H.GROUP_NAMES_MAX } }),
  c = Fields({ { "enc", "int", 0, 9999999, opt = true }, { "n", "int", 1, 80, opt = true }, { "inst", "text", 48 } }),
  y = Fields({ { "raid", "enum", H.RAID_KEYS } }),
  t = Fields({ { "what", "enum", { "level", "boss" } }, { "enc", "int", 0, 9999999, opt = true }, { "n", "int", 1, 80, opt = true },
    { "boss", "text", 48 }, { "inst", "text", 48 } }),
}
for code, fields in pairs(KIND_FIELDS) do
  ch:Define(code, { from = "guild", fields = fields })
  ch:Define(RELAY .. code, { from = "guild", fields = fields })
end
ch:Define("r", { from = "guild", fields = { { "since", "int", 0, 4102444800 }, { "before", "int", 0, 4102444800, opt = true } } })

local function Num(v) return (type(v) == "number" and v == v) and math.floor(v) or nil end

local function SplitNames(s, who)
  local out = {}
  for key in (s or ""):gmatch("[^,]+") do
    key = key:match("^%s*(.-)%s*$")
    if key ~= "" and key ~= who then out[#out + 1] = key end
  end
  return out
end

local function Flag(v) return v and true or false end
local function WireQuestTag(tag) return QUEST_TAGS[tag or ""] and tag or "hard" end
local LOOT_SRC_CODE, LOOT_SRC = { bag = "bag", craft = "cr", quest = "qr" }, { bag = "bag", cr = "craft", qr = "quest" }

local MessageFields = {
  gear = function(m, e) m.item, m.il, m.q, m.oil, m.slot = Num(e.item), Num(e.il), Num(e.q), Num(e.oil), Num(e.slot) end,
  loot = function(m, e) m.item, m.q, m.src = Num(e.item), Num(e.q), LOOT_SRC_CODE[e.src or ""] or "" end,
  boss = function(m, e)
    m.enc, m.first, m.raid, m.boss, m.inst = Num(e.enc), Flag(e.first), Flag(e.raid), e.boss or "", e.inst or ""
    m.n = e.grp and Num(e.n or 1) or nil
  end,
  run = function(m, e) m.first, m.n, m.nf, m.boss, m.inst = Flag(e.first), Num(e.n), Num(e.nf), e.boss or "", e.inst or "" end,
  quest = function(m, e) m.qid, m.ql, m.tag, m.title = Num(e.qid), Num(e.ql), WireQuestTag(e.tag), e.title or "" end,
  mount = function(m, e) m.epic = Flag(e.epic) end,
  rep = function(m, e) m.st, m.fac = Num(e.st), e.fac or "" end,
  skill = function(m, e) m.rank, m.skill = Num(e.rank), e.skill or "" end,
  pvp = function(m, e) m.pk, m.pr, m.name = e.pk, Num(e.pr), e.name or "" end,
  duel = function(m, e) m.foe, m.w, m.l = e.foe, Num(e.w), Num(e.l) end,
  attune = function(m, e) m.raid = e.raid end,
  group = function(m, e) m.inst, m.with = e.inst or "", table.concat(e.with or {}, ",") end,
  clear = function(m, e) m.enc, m.n, m.inst = Num(e.enc), Num(e.n), e.inst or "" end,
  ready = function(m, e) m.raid = e.raid end,
  first = function(m, e)
    m.what, m.enc, m.n, m.boss, m.inst = e.what, Num(e.enc), e.grp and Num(e.n) or nil, e.boss or "", e.inst or ""
  end,
}

local function WireSeq(e)
  local id = e.id or ""
  if e.k == "loot" and ((e.by and e.by ~= e.who) or id:sub(1, 2) == "W#") then return "w" end
  return id:match("#(%d+)$") or "0"
end

local function ToMessage(e)
  local code = KIND_CODE[e.k]
  if not code or type(e.who) ~= "string" or e.who:find("[;|%c]") then return end
  local m = { t = Num(e.t), seq = WireSeq(e), who = e.who, lvl = Num(e.lvl), cls = CLASS_IDX[e.cls or ""] or 0 }
  local fill = MessageFields[e.k]
  if fill then fill(m, e) end
  return code, m
end

H.ToMessage = ToMessage

function H.Encode(e)
  local code, m = ToMessage(e)
  if not code then return end
  local text = ch:Encode(code, m)
  return text and text:sub(3)
end

function H.RelayMessage(e)
  local code, m = ToMessage(e)
  local typ = code and RELAY .. code
  if typ and ch:Encode(typ, m) then return typ, m end
end

local function Str(v) return (v ~= nil and v ~= "") and v or nil end

local EntryFields = {
  gear = function(e, m) e.item, e.il, e.q, e.oil, e.slot = m.item, m.il, m.q, m.oil, m.slot end,
  loot = function(e, m) e.item, e.q, e.src = m.item, m.q, LOOT_SRC[m.src] end,
  boss = function(e, m)
    e.enc, e.first, e.raid, e.boss, e.inst = m.enc, m.first or nil, m.raid or nil, Str(m.boss), Str(m.inst)
    if m.n then e.grp, e.n = true, m.n end
  end,
  run = function(e, m) e.first, e.n, e.nf, e.boss, e.inst = m.first or nil, m.n, m.nf, Str(m.boss), Str(m.inst) end,
  quest = function(e, m) e.qid, e.ql, e.tag, e.title = m.qid, m.ql, WireQuestTag(m.tag), Str(m.title) end,
  mount = function(e, m) e.epic = m.epic or nil end,
  rep = function(e, m) e.st, e.fac = m.st, Str(m.fac) end,
  skill = function(e, m) e.rank, e.skill = m.rank, Str(m.skill) end,
  pvp = function(e, m) e.pk, e.pr, e.name = m.pk, m.pr, Str(m.name) end,
  duel = function(e, m) e.foe, e.w, e.l = m.foe, m.w, m.l end,
  attune = function(e, m) e.raid = m.raid end,
  group = function(e, m) e.inst, e.with, e.grp = Str(m.inst), SplitNames(m.with, m.who), true end,
  clear = function(e, m) e.enc, e.n, e.inst, e.grp = m.enc, m.n, Str(m.inst), true end,
  ready = function(e, m) e.raid = m.raid end,
  first = function(e, m)
    e.what, e.enc, e.boss, e.inst = m.what, m.enc, Str(m.boss), Str(m.inst)
    if m.n then e.grp, e.n = true, m.n end
  end,
}

local function OwnEntryId(m)
  local seq = tonumber(m.seq)
  if not seq or not m.seq:match("^%d+$") or seq > 99999 then return nil end
  return ("%s#%d#%d"):format(m.who, m.t, seq)
end

local function Vouched(sender, k, m, relayed)
  if relayed then return m.seq ~= "w" or k == "loot" end
  return m.who == sender or (m.seq == "w" and k == "loot")
end

local function ToEntry(sender, code, m, relayed)
  local k = CODE_KIND[code]
  if not Vouched(sender, k, m, relayed) then return end
  local witnessed = m.seq == "w"
  local e = { k = k, t = m.t, who = m.who, lvl = m.lvl, cls = CLASSES[m.cls] }
  if witnessed then
    e.by = not relayed and sender or nil
  else
    e.id = OwnEntryId(m)
    if not e.id then return end
  end
  local fill = EntryFields[k]
  if fill then fill(e, m) end
  if witnessed then e.id = H.WitnessID(m.who, e.item, m.t) end
  return e
end

function H.Decode(sender, body)
  local code, m = ch:Decode(sender, body)
  if not code then return end
  return ToEntry(sender, code, m)
end

local inflight = {}

local function Delay(rank) return 10 + (rank or 0) * 45 + math.random() * 20 end

function H:CapOk()
  local now, log = GS:Now(), self.cdb.shareLog
  for i = #log, 1, -1 do if now - log[i] > 3600 then table.remove(log, i) end end
  return #log < self.SHARE_CAP
end

local function Charge(self, o)
  if o.shared then return true end
  if not self:CapOk() then return false end
  table.insert(self.cdb.shareLog, GS:Now())
  o.shared = true
  return true
end

function H:Share(e, opts)
  opts = opts or {}
  if not self:Settings().share then return end
  local gkey = self:GuildKey()
  if gkey == "-" then return end
  local o ={ g = gkey, t = e.t, nb = GS:Now() + (opts.group and Delay(opts.rank) or 0) }
  if opts.group then o.grp, o.rank = true, opts.rank or 0 end
  o.after = opts.after
  self.cdb.outbox[e.id] = o
  self:SchedulePump(1)
  return true
end

local function SameMoment(self, o, e)
  local kind = o.k == e.k and self.KINDS[e.k]
  return kind and kind.same ~= nil and kind.same(self, o, e) or false
end

local function MyGroupReport(self, o, e)
  return o.grp and o.who == GS:PlayerKey() and SameMoment(self, o, e)
end

function H:Reported(e)
  if not e.grp then return false end
  local events = self:Log()
  for i = #events, 1, -1 do
    local o = events[i]
    if o.who ~= e.who and SameMoment(self, o, e) then return true end
  end
  return false
end

function H:StillWanted(e)
  if e.k == "loot" and e.by then
    return not (self:LootReportedByOthers(e) or GS:IsPeer(e.who))
  end
  return not self:Reported(e)
end

function H:WasThere(r)
  for _, o in ipairs(self:Log()) do
    if MyGroupReport(self, o, r) then return true end
  end
  return false
end

function H:Supersede(r)
  local events = self:Log()
  for i = #events, 1, -1 do
    local o = events[i]
    if MyGroupReport(self, o, r) and self.cdb.outbox[o.id] and not inflight[o.id] then
      if self:WasTold(o.id) then self:MarkTold(r.id) end
      self:Remove(o.id)
    end
  end
end

function H:Send(e)
  local code, m = ToMessage(e)
  if not code or not ch:Encode(code, m) then self.cdb.outbox[e.id] = nil return end
  local id = e.id
  inflight[id] = true
  ch:Send(code, m, { onResult = function(status)
    inflight[id] = nil
    local box = self.cdb.outbox[id]
    if not box then return end
    if status == "delivered" then
      self.cdb.outbox[id] = nil
    elseif status == "lost" then
      box.tries = (box.tries or 0) + 1
      box.nb = GS:Now() + self.RETRY_AFTER
      if box.tries >= self.MAX_TRIES then box.hold = true end
    else
      box.nb = GS:Now() + 60
    end
    self:SchedulePump(5)
  end })
end

local function Waiting(self, id, o)
  local before = o.after and self.cdb.outbox[o.after]
  return inflight[id] or (type(before) == "table" and not before.hold)
end

local function CollectDue(self, now, gkey)
  local due, pending = {}, false
  for id, o in pairs(self.cdb.outbox) do
    if type(o) ~= "table" or now - (o.t or 0) > self.OUTBOX_MAX_AGE then
      self.cdb.outbox[id] = nil
    elseif o.g == gkey and Waiting(self, id, o) then
      pending = true
    elseif o.g == gkey and not o.hold then
      if now >= (o.nb or 0) then due[#due + 1] = id else pending = true end
    end
  end
  return due, pending
end

local function SendDue(self, due, idx)
  local outbox = self.cdb.outbox
  table.sort(due, function(a, b) return (outbox[a].t or 0) < (outbox[b].t or 0) end)
  local busy = false
  for _, id in ipairs(due) do
    local e = idx[id]
    if not (e and self:StillWanted(e)) then
      outbox[id] = nil
    elseif Charge(self, outbox[id]) then
      self:Send(e)
    end
    busy = busy or outbox[id] ~= nil
  end
  return busy
end

local function PumpDue(self)
  local now, gkey = GS:Now(), self:GuildKey()
  local _, idx = self:Log(gkey)
  local due, pending = CollectDue(self, now, gkey)
  local sent = SendDue(self, due, idx)
  return pending or sent
end

local function HasUnheldOutbox(self)
  for _, o in pairs(self.cdb.outbox) do if type(o) == "table" and not o.hold then return true end end
  return false
end

function H:OutboxPump()
  if not (self.db and self:Settings().share) then return end
  local any
  if GS:CanSend(true) then any = PumpDue(self) else any = HasUnheldOutbox(self) end
  if any then self:SchedulePump(self.PUMP_EVERY) end
end

function H:SchedulePump(delay)
  delay = delay or self.PUMP_EVERY
  local at = GetTime() + delay
  if self.pumpAt and self.pumpAt <= at then return end
  self.pumpAt = at
  C_Timer.After(delay, function()
    if self.pumpAt ~= at then return end
    self.pumpAt = nil
    GS:Call(H.OutboxPump, H)
  end)
end

function H:OnLeftInstance()
  local now = GS:Now()
  for _, o in pairs(self.cdb.outbox) do
    if type(o) == "table" then
      o.nb = math.max(o.nb or 0, now + (o.grp and Delay(o.rank) or (5 + math.random() * 15)))
    end
  end
  self:SchedulePump(5)
end

function H:OnLoginOutbox()
  for _, o in pairs(self.cdb.outbox) do
    if type(o) == "table" then o.tries, o.hold = nil, nil end
  end
  self.pumpAt = nil
  self:SchedulePump(30 + math.random() * 30)
end

for code in pairs(CODE_KIND) do
  ch:On(code, function(sender, m)
    if not H.db then return end
    local e = ToEntry(sender, code, m)
    if not e then
      H.db.diag.badMsg = (H.db.diag.badMsg or 0) + 1
      return
    end
    if e.by and GS:IsGuildMember(e.who) ~= true then return end
    if not H:Admit(sender, GetTime()) then return end
    H:Add(e, "wire")
  end)
  ch:On(RELAY .. code, function(sender, m)
    if H.db then H:OnRelay(sender, ToEntry(sender, code, m, true)) end
  end)
end
