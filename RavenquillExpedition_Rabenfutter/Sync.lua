local ADDON, ns = ...
local K = ns.K
local GS = RavenquillExpedition

local C = { ASK_DELAY = 15, ASK_JITTER = 20, ASK_WAIT = 180, NEXT_PAGE = 5, ANSWER_MIN = 3, ANSWER_JITTER = 20,
  MARGIN = 300, PAGE = 40, RETRY = 60 }
K.SyncC = C
local MAX_T = 2147483647

local ch = K:NewChannel({ tag = "RF", version = 1 })
K.channel = ch
ch:Define("e", { fields = { { "who", "key" }, { "by", "key" }, { "t", "time" }, { "on", "flag" },
  { "class", "class", opt = true }, { "race", "int", 1, K.C.RACE_MAX, opt = true },
  { "level", "int", 1, K.C.LEVEL_MAX, opt = true }, { "re", "key", opt = true }, { "note", "text", K.C.NOTE_MAX },
  { "place", "text", K.C.PLACE_MAX, opt = true, tail = true }, { "owner", "key", opt = true, tail = true },
  { "kills", "int", 1, K.C.KILLS_MAX, opt = true, tail = true }, { "killed", "time", opt = true, tail = true } } })
ch:Define("b", { fields = { { "who", "key" }, { "setter", "key" }, { "at", "time" }, { "hunted", "time", opt = true },
  { "re", "key", opt = true } } })
ch:Define("ask", { fields = { { "since", "int", 0, MAX_T } } })
ch:Define("done", { fields = { { "re", "key" }, { "n", "int", 0, 1000 }, { "upto", "int", 0, MAX_T } } })

local S = { pending = {}, answers = {} }
K.sync = S

local function State() return K:GuildStore("sync") end

local function Message(key, e, re)
  local m = { who = key, by = e.by, t = e.t, on = e.on, class = e.class, race = e.race, level = e.level, re = re,
    note = e.note or "" }
  if e.on and e.owner and e.owner ~= e.by then m.owner = e.owner end
  if e.on and e.kills then m.kills, m.killed = e.kills, e.killed end
  local room = GS.Wire.MAX_MSG - #(ch:Encode("e", m) or "") - 1
  if e.place and room > 0 then m.place = GS.Cut(e.place, room) end
  return m
end

local function SendEntry(key, e, re, onResult)
  ch:Send("e", Message(key, e, re), { onResult = function(status)
    if status ~= "delivered" or not (e.bounty and e.bountyBy) then return onResult(status) end
    ch:Send("b", { who = key, setter = e.bountyBy, at = e.bounty, hunted = e.hunted, re = re }, { onResult = onResult })
  end })
end

local function NextPending()
  local store = K:Store()
  for key in pairs(S.pending) do
    if store[key] then return key, store[key] end
    S.pending[key] = nil
  end
end

local function Flush()
  if S.sending or not K.settings.share then return end
  local key, e = NextPending()
  if not key then return end
  S.sending = true
  SendEntry(key, e, nil, function(status)
    S.sending = false
    if status ~= "delivered" then return end
    if K:Store()[key] == e then S.pending[key] = nil end
    Flush()
  end)
end

function K:Share(key)
  if not self.settings.share then return end
  S.pending[key] = true
  Flush()
end

local function WaitForDone(ask)
  K:After(C.ASK_WAIT, function()
    if S.ask ~= ask then return end
    if GetTime() - ask.heard < C.ASK_WAIT then return WaitForDone(ask) end
    S.ask = nil
    State().ready = true
  end)
end

local function Ask(since)
  if S.ask then return end
  S.wantAsk = nil
  local ask = { at = GS:Now(), heard = GetTime() }
  S.ask = ask
  if not since then since = math.max(0, (tonumber(State().upto) or 0) - C.MARGIN) end
  ch:Send("ask", { since = since }, { onResult = function(status)
    if S.ask ~= ask then return end
    if status == "dropped" then S.ask, S.wantAsk = nil, true return end
    ask.heard = GetTime()
    WaitForDone(ask)
  end })
end

local function HeardAnswer(target, from)
  if GS:IsMe(target) then
    if S.ask then S.ask.heard = GetTime() end
    return
  end
  local a = S.answers[target]
  if not a or GS:IsMe(from) then return end
  if not a.started or tostring(from) < tostring(GS:PlayerKey()) then S.answers[target] = nil end
end

local Step
local function Finish(target, a)
  local last = a.list[#a.list]
  local upto = (a.more and last) and last.e.t or 0
  ch:Send("done", { re = target, n = #a.list, upto = upto }, { onResult = function()
    if S.answers[target] == a then S.answers[target] = nil end
  end })
end

Step = function(target, a)
  if S.answers[target] ~= a then return end
  a.i = a.i + 1
  local item = a.list[a.i]
  if not item then return Finish(target, a) end
  SendEntry(item.key, item.e, target, function(status)
    if status == "dropped" then S.answers[target] = nil else Step(target, a) end
  end)
end

local function Answer(target, a)
  if S.answers[target] ~= a then return end
  a.started, a.i = true, 0
  a.list, a.more = K:Since(a.since, C.PAGE)
  Step(target, a)
end

ch:On("ask", function(sender, m)
  if not K.settings.share or not State().ready or S.answers[sender] then return end
  local a = { since = m.since }
  S.answers[sender] = a
  K:After(C.ANSWER_MIN + math.random(0, C.ANSWER_JITTER), function() Answer(sender, a) end)
end)

local function Announce(sender, m)
  if K.settings.announce then K:GuildAdded(sender, m.who, m.note) end
end

ch:On("e", function(sender, m)
  if m.re then HeardAnswer(m.re, sender) elseif m.by ~= sender then return end
  local _, added = K:Apply(m.who, m)
  if added and not m.re then Announce(sender, m) end
end)

ch:On("b", function(sender, m)
  if m.re then HeardAnswer(m.re, sender) end
  local kind = K:ApplyBounty(m.who, m.at, m.setter, m.hunted)
  if kind == "new" and not (m.hunted or m.re) and K.settings.announce then K:GuildBounty(m.setter, m.who) end
end)

ch:On("done", function(sender, m)
  if not GS:IsMe(m.re) then return HeardAnswer(m.re, sender) end
  if not S.ask then return end
  local st = State()
  st.ready = true
  S.ask = nil
  if m.upto > 0 then
    st.upto = m.upto
    K:After(C.NEXT_PAGE, function() Ask(m.upto) end)
  else
    st.upto = GS:Now()
  end
end)

local function Retry()
  if S.wantAsk then Ask() end
  Flush()
end

function K:SyncLogin()
  self:After(C.ASK_DELAY + math.random(0, C.ASK_JITTER), function()
    S.wantAsk = true
    Retry()
  end)
  if not S.ticker then S.ticker = self:Every(C.RETRY, Retry) end
end

function K:OnGuildChanged()
  S.pending, S.answers, S.ask, S.sending = {}, {}, nil, nil
  self:SyncLogin()
  self:Changed()
end

ns.On("PLAYER_ENTERING_WORLD", Retry)
ns.On("PLAYER_REGEN_ENABLED", Retry)
