local ADDON, ns = ...
local GS = ns.GS

local MAX_T = 2147483647
local DEFAULTS = { ASK_DELAY = 15, ASK_JITTER = 20, ASK_WAIT = 180, NEXT_PAGE = 5, ANSWER_MIN = 3, ANSWER_JITTER = 20,
  MARGIN = 300, PAGE = 40, RETRY = 60 }
local REQUIRED = { by = "key", t = "time", re = "key" }

local stores = {}
local Store = {}
Store.__index = Store

local function NewerByTime(a, b)
  if a.t ~= b.t then return a.t > b.t end
  return tostring(a.by) > tostring(b.by)
end

local function OlderFirst(a, b, ka, kb)
  if a.t ~= b.t then return a.t < b.t end
  return ka < kb
end

local function ByTime(a, b)
  if a.rec.t ~= b.rec.t then return a.rec.t < b.rec.t end
  return a.key < b.key
end

function Store:All() return self.mod:GuildStore(self.spec.store) end

function Store:State() return self.mod:GuildStore(self.spec.state) end

function Store:Get(key)
  local rec = key ~= nil and self:All()[key]
  return type(rec) == "table" and rec or nil
end

function Store:Enabled() return not self.spec.enabled or self.spec.enabled() end

function Store:KeyOf(m)
  local key = self.spec.key
  if type(key) == "function" then return key(m) end
  return m[key]
end

function Store:Wire(key, rec, re)
  local m = {}
  for _, f in ipairs(self.spec.fields) do m[f[1]] = rec[f[1]] end
  if type(self.spec.key) == "string" then m[self.spec.key] = key end
  m.re = re
  return m
end

function Store:Record(m)
  local rec = {}
  for k, v in pairs(m) do rec[k] = v end
  rec.re = nil
  if type(self.spec.key) == "string" then rec[self.spec.key] = nil end
  return rec
end

function Store:Apply(key, m, sender, relayed)
  if key == nil then return nil end
  local spec, old = self.spec, self:Get(key)
  if old and not spec.newer(m, old) then return nil end
  if spec.expired and spec.expired(m, GS:Now()) then return nil end
  local rec = spec.accept(key, m, old, sender)
  if not rec then return nil end
  self:All()[key] = rec
  if spec.onChange then GS:Call(spec.onChange, key, rec, old, sender, relayed) end
  return rec
end

function Store:Put(key, rec)
  local stored = self:Apply(key, rec, GS:PlayerKey(), false)
  if stored then self:Share(key) end
  return stored
end

function Store:Since(since, limit)
  local out = {}
  for key, rec in pairs(self:All()) do
    if type(rec) == "table" and type(rec.t) == "number" and rec.t > since then out[#out + 1] = { key = key, rec = rec } end
  end
  table.sort(out, ByTime)
  local keep = math.min(#out, limit)
  while out[keep + 1] and out[keep + 1].rec.t == out[keep].rec.t do keep = keep + 1 end
  local more = #out > keep
  for i = #out, keep + 1, -1 do out[i] = nil end
  return out, more
end

local function DropBeyond(entries, max, first)
  local list = {}
  for key, rec in pairs(entries) do list[#list + 1] = { key = key, rec = rec } end
  if #list <= max then return end
  table.sort(list, function(a, b) return first(a.rec, b.rec, a.key, b.key) end)
  for i = 1, #list - max do entries[list[i].key] = nil end
end

function Store:Keeps(key, rec, now)
  if type(rec) ~= "table" or type(rec.t) ~= "number" then return false end
  if self.spec.expired and self.spec.expired(rec, now) then return false end
  return self.spec.accept(key, rec, nil, rec.by) ~= nil
end

function Store:Prune()
  local spec, entries, now = self.spec, self:All(), GS:Now()
  for key, rec in pairs(entries) do
    if not self:Keeps(key, rec, now) then entries[key] = nil end
  end
  if spec.max then DropBeyond(entries, spec.max, spec.evictFirst or OlderFirst) end
end

local function NextPending(self)
  local entries = self:All()
  for key in pairs(self.S.pending) do
    if type(entries[key]) == "table" then return key, entries[key] end
    self.S.pending[key] = nil
  end
end

function Store:Flush()
  local S = self.S
  if S.sending or not self:Enabled() then return end
  local key, rec = NextPending(self)
  if not key then return end
  S.sending = true
  self.channel:Send("e", self:Wire(key, rec), { onResult = function(status)
    S.sending = false
    if status ~= "delivered" then return end
    if self:All()[key] == rec then S.pending[key] = nil end
    self:Flush()
  end })
end

function Store:Share(key)
  if not self:Enabled() then return end
  self.S.pending[key] = true
  self:Flush()
end

function Store:WaitForDone(ask)
  self.mod:After(self.C.ASK_WAIT, function()
    if self.S.ask ~= ask then return end
    if GetTime() - ask.heard < self.C.ASK_WAIT then return self:WaitForDone(ask) end
    self.S.ask = nil
    self:State().ready = true
  end)
end

function Store:Ask(since)
  local S = self.S
  if S.ask then return end
  S.wantAsk = nil
  local ask = { at = GS:Now(), heard = GetTime() }
  S.ask = ask
  if not since then since = math.max(0, (tonumber(self:State().upto) or 0) - self.C.MARGIN) end
  self.channel:Send("ask", { since = since }, { onResult = function(status)
    if S.ask ~= ask then return end
    if status == "dropped" then S.ask, S.wantAsk = nil, true return end
    ask.heard = GetTime()
    self:WaitForDone(ask)
  end })
end

function Store:HeardAnswer(target, from)
  local S = self.S
  if GS:IsMe(target) then
    if S.ask then S.ask.heard = GetTime() end
    return
  end
  local a = S.answers[target]
  if not a or GS:IsMe(from) then return end
  if not a.started or tostring(from) < tostring(GS:PlayerKey()) then S.answers[target] = nil end
end

function Store:Finish(target, a)
  local last = a.list[#a.list]
  local upto = (a.more and last) and last.rec.t or 0
  self.channel:Send("done", { re = target, n = #a.list, upto = upto }, { onResult = function()
    if self.S.answers[target] == a then self.S.answers[target] = nil end
  end })
end

function Store:Step(target, a)
  if self.S.answers[target] ~= a then return end
  a.i = a.i + 1
  local item = a.list[a.i]
  if not item then return self:Finish(target, a) end
  self.channel:Send("e", self:Wire(item.key, item.rec, target), { onResult = function(status)
    if status == "dropped" then self.S.answers[target] = nil else self:Step(target, a) end
  end })
end

function Store:Answer(target, a)
  if self.S.answers[target] ~= a then return end
  a.started, a.i = true, 0
  a.list, a.more = self:Since(a.since, self.C.PAGE)
  self:Step(target, a)
end

function Store:OnAsk(sender, m)
  local S = self.S
  if not self:Enabled() or not self:State().ready or S.answers[sender] then return end
  local a = { since = m.since }
  S.answers[sender] = a
  self.mod:After(self.C.ANSWER_MIN + math.random(0, self.C.ANSWER_JITTER), function() self:Answer(sender, a) end)
end

function Store:OnEntry(sender, m)
  if m.re then self:HeardAnswer(m.re, sender) elseif m.by ~= sender then return end
  self:Apply(self:KeyOf(m), m, sender, m.re ~= nil)
end

function Store:OnDone(sender, m)
  if not GS:IsMe(m.re) then return self:HeardAnswer(m.re, sender) end
  local S = self.S
  if not S.ask then return end
  local st = self:State()
  st.ready = true
  S.ask = nil
  if m.upto > 0 then
    st.upto = m.upto
    self.mod:After(self.C.NEXT_PAGE, function() self:Ask(m.upto) end)
  else
    st.upto = GS:Now()
  end
end

function Store:Retry()
  if self.S.wantAsk then self:Ask() end
  self:Flush()
end

function Store:Login()
  self.mod:After(self.C.ASK_DELAY + math.random(0, self.C.ASK_JITTER), function()
    self:Prune()
    self.S.wantAsk = true
    self:Retry()
  end)
  if not self.S.ticker then self.S.ticker = self.mod:Every(self.C.RETRY, function() self:Retry() end) end
end

function Store:Restart()
  local S = self.S
  S.pending, S.answers, S.ask, S.sending = {}, {}, nil, nil
  self:Login()
end

local function CheckFields(fields)
  local kinds = {}
  for _, f in ipairs(fields) do kinds[f[1]] = f[2] end
  for name, kind in pairs(REQUIRED) do
    if kinds[name] ~= kind then error("NewSyncedStore: needs the field '" .. name .. "' of kind " .. kind, 3) end
  end
end

local function Constants(over)
  local C = {}
  for k, v in pairs(DEFAULTS) do C[k] = v end
  for k, v in pairs(over or {}) do C[k] = v end
  return C
end

local function Listen(store)
  local ch = store.channel
  ch:Define("e", { fields = store.spec.fields })
  ch:Define("ask", { fields = { { "since", "int", 0, MAX_T } } })
  ch:Define("done", { fields = { { "re", "key" }, { "n", "int", 0, 1000 }, { "upto", "int", 0, MAX_T } } })
  ch:On("e", function(sender, m) store:OnEntry(sender, m) end)
  ch:On("ask", function(sender, m) store:OnAsk(sender, m) end)
  ch:On("done", function(sender, m) store:OnDone(sender, m) end)
end

function ns.ModuleProto:NewSyncedStore(spec)
  assert(type(spec) == "table" and type(spec.store) == "string" and spec.key ~= nil, "NewSyncedStore: store and key needed")
  CheckFields(spec.fields or {})
  local store = setmetatable({ mod = self, spec = spec, C = Constants(spec.const),
    S = { pending = {}, answers = {} } }, Store)
  spec.state = spec.state or (spec.store .. "Sync")
  spec.newer = spec.newer or NewerByTime
  spec.accept = spec.accept or function(_, m) return store:Record(m) end
  store.channel = self:NewChannel({ tag = spec.tag, version = spec.version })
  Listen(store)
  rawset(self, "syncedStores", rawget(self, "syncedStores") or {})
  table.insert(self.syncedStores, store)
  stores[#stores + 1] = store
  if GS.loggedIn then store:Login() end
  return store
end

local EVENTS = {
  PLAYER_LOGIN = function(store) store:Login() end,
  PLAYER_ENTERING_WORLD = function(store) store:Retry() end,
  PLAYER_REGEN_ENABLED = function(store) store:Retry() end,
}

local frame = CreateFrame("Frame")
for event in pairs(EVENTS) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(_, event)
  for _, store in ipairs(stores) do GS:Call(EVENTS[event], store) end
end)
