local ADDON, ns = ...
local GS = RavenquillExpedition
local H, L = ns.H, ns.L
local ch = H.channel
local W = GS.Wire

local C = {
  DAY = 86400, RECENT = 14, WEEKS = 10, KEYS_PER_MSG = 28, FP_MOD = 60466176, FP_STEP = 7919,
  WAIT_MIN = 2, WAIT_JITTER = 18, LEAD = 900, QUIET = 60, OPEN = 900, PARTS_WAIT = 120, CROSSING = 2,
  SUMMARY_QUIET = 60, RELAY_CAP = 60, RELAY_WINDOW = 600, LOGIN_MIN = 20, LOGIN_JITTER = 20, LOGIN_RETRY = 10, LOGIN_TRIES = 60,
  LEGACY_PAGE = 20, LEGACY_MIN = 5, LEGACY_JITTER = 25,
}
C.BUCKETS = C.RECENT + C.WEEKS
C.STATUS = C.BUCKETS + 1
H.SYNC = C

local COUNTERS = { "digests", "keyLists", "wants", "relayed", "accepted", "declined", "rejected" }

ch:Define("D", { from = "guild", fields = { { "today", "int", 0, 999999 }, { "ask", "flag" }, { "fp", "text", 200 } } })
ch:Define("K", { from = "guild", fields = { { "today", "int", 0, 999999 }, { "b", "int", 1, 99 }, { "part", "int", 1, 99 },
  { "of", "int", 1, 99 }, { "keys", "text", 210 } } })
ch:Define("W", { from = "guild", fields = { { "keys", "text", 210 } } })
local STATUS_FIELDS = { { "who", "key" }, { "t", "int", 1, 4102444800 }, { "q", "text", 80 }, { "d", "text", 40 } }
ch:Define("A", { from = "guild", fields = STATUS_FIELDS })
ch:Define("RA", { from = "guild", fields = STATUS_FIELDS })
ch:Define("r", { from = "guild", fields = { { "since", "int", 0, 4102444800 }, { "before", "int", 0, 4102444800, opt = true } } })

local S = { queued = {}, heard = {}, wanted = {}, open = {}, parts = {}, relayers = {}, heardDigest = {}, ledAt = -math.huge,
  caught = 0, caughtAt = 0, relayQueue = {}, offered = {}, relaying = false }
local keyOf = setmetatable({}, { __mode = "k" })

local function Counts()
  local d = H.db.diag
  if type(d.sync) ~= "table" then d.sync = {} end
  return d.sync
end

local function Count(key, n)
  local c = Counts()
  c[key] = (c[key] or 0) + (n or 1)
end

local function Key(id) return W.b36(ns.News.Hash(id)) end

local function EventKey(e)
  local k = keyOf[e]
  if not k then k = Key(e.id); keyOf[e] = k end
  return k
end

local function Today() return math.floor(GS:Now() / C.DAY) end
local function Fresh(at, span) return at ~= nil and GetTime() - at < span end

function H.SyncBucket(t, today)
  local age = math.max(0, today - math.floor(t / C.DAY))
  if age < C.RECENT then return age + 1 end
  local week = math.floor((age - C.RECENT) / 7)
  if week < C.WEEKS then return C.RECENT + week + 1 end
end
local Bucket = H.SyncBucket

local function Syncable(e) return not (e.test or e.act or e.held or H.cdb.outbox[e.id]) end

local function Declined(gkey)
  gkey = gkey or H:GuildKey()
  H:Log(gkey)
  local g = H.db.guilds[gkey]
  if type(g.declined) ~= "table" then g.declined = {} end
  return g.declined
end

function H:Decline(id, t, gkey)
  if type(id) ~= "string" or type(t) ~= "number" or not Bucket(t, Today()) then return end
  Declined(gkey)[id] = t
  Count("declined")
end

local function IsStatus(item) return type(item) == "table" and item.k == nil end

local function StatusKey(rec) return Key(rec.who) .. "." .. W.b36(rec.t) end

local function ItemId(item)
  if IsStatus(item) then return "S#" .. StatusKey(item) end
  return item.id
end

local function RelayOf(item)
  if IsStatus(item) then return "RA", H.StatusMessage(item) end
  return H.RelayMessage(item)
end

local function Into(buckets, b, key, value)
  if not b then return end
  local list = buckets[b] or {}
  buckets[b] = list
  if list[key] == nil or list[key] == true then list[key] = value end
end

local function Known(today)
  local buckets = {}
  for _, e in ipairs((H:Log())) do
    if Syncable(e) then Into(buckets, Bucket(e.t, today), EventKey(e), e) end
  end
  for id, t in pairs(Declined()) do Into(buckets, Bucket(t, today), Key(id), true) end
  for _, rec in pairs(H:Statuses()) do Into(buckets, C.STATUS, StatusKey(rec), rec) end
  return buckets
end

local function Fingerprint(list)
  local n, sum = 0, 0
  for key in pairs(list or {}) do n, sum = n + 1, (sum + ns.News.Hash(key)) % C.FP_MOD end
  return W.b36((sum + n * C.FP_STEP) % C.FP_MOD)
end

local function Digest(buckets)
  local out = {}
  for b = 1, C.STATUS do out[b] = Fingerprint(buckets[b]) end
  return out
end

local function Differing(theirs, today)
  local mine, out = Digest(Known(today)), {}
  for b = 1, C.STATUS do
    if (theirs[b] or "0") ~= mine[b] then out[#out + 1] = b end
  end
  return out
end

local function Ready() return H.db and H:GuildKey() ~= "-" and H:Settings().share and GS:CanSend() end

local function Later(key, fn)
  if S.queued[key] then return end
  S.queued[key] = true
  C_Timer.After(C.WAIT_MIN + math.random() * C.WAIT_JITTER, function()
    S.queued[key] = nil
    if Ready() then GS:Call(fn) end
  end)
end

local function SendDigest(ask)
  local today = Today()
  local fp = table.concat(Digest(Known(today)), ",")
  if not ask and Fresh(S.heardDigest[fp], C.QUIET) then return end
  if ask then S.ledAt = GetTime() end
  Count("digests")
  ch:Send("D", { today = today, ask = ask, fp = fp })
end

local legacy

local function Handle(fn)
  return function(sender, m)
    if H.db and not GS:IsMe(sender) and H:GuildKey() ~= "-" then fn(sender, m) end
  end
end

do
  local function Chunks(keys)
    local out, cur = {}, {}
    for _, key in ipairs(keys) do
      cur[#cur + 1] = key
      if #cur == C.KEYS_PER_MSG then out[#out + 1], cur = cur, {} end
    end
    if cur[1] or not out[1] then out[#out + 1] = cur end
    return out
  end

  local function SortedKeys(list)
    local keys = {}
    for key in pairs(list or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
  end

  local function Open(b, today) S.open[today .. "#" .. b] = { b = b, today = today, at = GetTime() } end

  local function SendKeys(b, today)
    local chunks = Chunks(SortedKeys(Known(today)[b]))
    Open(b, today)
    for i, part in ipairs(chunks) do
      Count("keyLists")
      ch:Send("K", { today = today, b = b, part = i, of = #chunks, keys = table.concat(part, ",") })
    end
  end

  local function NextRelay()
    table.sort(S.relayQueue, function(a, b) return ItemId(a) < ItemId(b) end)
    while S.relayQueue[1] do
      local item = table.remove(S.relayQueue, math.random(#S.relayQueue))
      local id = ItemId(item)
      local offeredAt = S.offered[id]
      S.offered[id] = nil
      local typ, m = RelayOf(item)
      if typ and not (S.heard[id] and S.heard[id] + C.CROSSING >= offeredAt) then return id, typ, m end
    end
  end

  local function PumpRelays()
    if S.relaying then return end
    local id, typ, m = NextRelay()
    if not id then return end
    S.relaying, S.heard[id] = true, GetTime()
    Count("relayed")
    ch:Send(typ, m, { onResult = function()
      S.relaying = false
      Later("relay", PumpRelays)
    end })
  end

  local function Offer(item)
    local id = ItemId(item)
    if S.offered[id] then return end
    S.offered[id] = GetTime()
    S.relayQueue[#S.relayQueue + 1] = item
    Later("relay", PumpRelays)
  end

  local function Want(keys)
    local still = {}
    for _, key in ipairs(keys) do
      if S.wanted[key] and S.wanted[key] ~= "asked" then still[#still + 1] = key end
    end
    table.sort(still)
    for _, part in ipairs(Chunks(still)) do
      if part[1] then
        for _, key in ipairs(part) do S.wanted[key] = "asked" end
        Count("wants")
        ch:Send("W", { keys = table.concat(part, ",") })
      end
    end
  end

  local function Split(s)
    local out = {}
    for key in (s or ""):gmatch("[0-9a-z%.]+") do out[#out + 1] = key end
    return out
  end

  local function Set(list)
    local out = {}
    for _, key in ipairs(list) do out[key] = true end
    return out
  end

  local Compare
  do
    local function Newest(keys)
      local out = {}
      for key in pairs(keys) do
        local who, t = key:match("^(%w+)%.(%w+)$")
        if who then out[who] = math.max(out[who] or 0, W.n36(t) or 0) end
      end
      return out
    end

    local function StatusDiff(mine, theirs)
      local mineAt, theirAt, offers, wants = Newest(mine), Newest(theirs), {}, {}
      for key, rec in pairs(mine) do
        if (theirAt[key:match("^(%w+)%.")] or -1) < rec.t then offers[#offers + 1] = rec end
      end
      for key in pairs(theirs) do
        local who, t = key:match("^(%w+)%.(%w+)$")
        if who and (mineAt[who] or -1) < (W.n36(t) or 0) then wants[#wants + 1] = key end
      end
      return offers, wants
    end

    local function SetDiff(mine, theirs)
      local offers, wants = {}, {}
      for key, item in pairs(mine) do
        if item ~= true and not theirs[key] then offers[#offers + 1] = item end
      end
      for key in pairs(theirs) do
        if mine[key] == nil then wants[#wants + 1] = key end
      end
      return offers, wants
    end

    function Compare(keys, b, today)
      local mine, theirs, missing = Known(today)[b] or {}, Set(keys), {}
      Open(b, today)
      local offers, wants = (b == C.STATUS and StatusDiff or SetDiff)(mine, theirs)
      for _, item in ipairs(offers) do Offer(item) end
      for _, key in ipairs(wants) do
        if not S.wanted[key] then
          S.wanted[key] = "new"
          missing[#missing + 1] = key
        end
      end
      if missing[1] then Later("w" .. b, function() Want(missing) end) end
    end
  end

  local function Collect(sender, m)
    local id = sender .. "#" .. m.today .. "#" .. m.b
    local p = S.parts[id]
    if not p or GetTime() - p.at > C.PARTS_WAIT or p.of ~= m.of then p = { at = GetTime(), of = m.of, got = 0, keys = {} }; S.parts[id] = p end
    if p[m.part] then return end
    p[m.part], p.got = true, p.got + 1
    for _, key in ipairs(Split(m.keys)) do p.keys[#p.keys + 1] = key end
    if p.got < p.of then return end
    S.parts[id] = nil
    return p.keys
  end

  local function OnDigest(sender, m)
    local theirs = {}
    for b, fp in ipairs(W.Split(m.fp, ",")) do theirs[b] = fp end
    local differ = Differing(theirs, m.today)
    S.heardDigest[m.fp] = GetTime()
    if not differ[1] then return end
    if m.ask then return Later("d", function() SendDigest(false) end) end
    if GetTime() - S.ledAt > C.LEAD then return end
    for _, b in ipairs(differ) do Later("k" .. m.today .. "#" .. b, function() SendKeys(b, m.today) end) end
  end

  local function OnKeys(sender, m)
    local keys = Collect(sender, m)
    if keys then Compare(keys, m.b, m.today) end
  end

  local function OnWant(sender, m)
    local wanted, today = Set(Split(m.keys)), Today()
    for key in pairs(wanted) do
      if S.wanted[key] == "new" then S.wanted[key] = "asked" end
    end
    for _, list in pairs(Known(today)) do
      for key, item in pairs(list) do
        if wanted[key] and item ~= true then Offer(item) end
      end
    end
  end

  local Asked
  do
    local function InBucket(item, o)
      if IsStatus(item) then return o.b == C.STATUS end
      return Bucket(item.t, o.today) == o.b
    end

    local function Opened(item)
      for id, o in pairs(S.open) do
        if not Fresh(o.at, C.OPEN) then S.open[id] = nil
        elseif InBucket(item, o) then return true end
      end
      return false
    end

    local function UnderCap(sender)
      local r = S.relayers[sender]
      if not r or GetTime() - r.at > C.RELAY_WINDOW then r = { at = GetTime(), n = 0 }; S.relayers[sender] = r end
      r.n = r.n + 1
      return r.n <= C.RELAY_CAP
    end

    function Asked(sender, e, key) return (S.wanted[key] ~= nil or Fresh(S.loginAt, C.OPEN) or Opened(e)) and UnderCap(sender) end
  end

  local function Summarize(at)
    if S.caughtAt ~= at or S.caught == 0 then return end
    if H:Settings().chat then H:Print(L.CAUGHT_UP:format(S.caught)) end
    S.caught = 0
  end

  local function Caught()
    local at = GetTime()
    S.caught, S.caughtAt = S.caught + 1, at
    C_Timer.After(C.SUMMARY_QUIET, function() GS:Call(Summarize, at) end)
  end

  function H:OnRelay(sender, e)
    if not e then return Count("rejected") end
    S.heard[e.id] = GetTime()
    if legacy then legacy.Heard(sender, e) end
    if GS:IsMe(sender) then return end
    local key = EventKey(e)
    local _, idx = self:Log()
    if idx[e.id] or Declined()[e.id] then S.wanted[key] = nil return end
    if not Asked(sender, e, key) then return Count("rejected") end
    S.wanted[key] = nil
    local member = GS:IsGuildMember(e.who)
    if member ~= true then
      if member == false then self:Decline(e.id, e.t) end
      return Count("rejected")
    end
    Count("accepted")
    if self:Add(e, "relay") then Caught() else self:Decline(e.id, e.t) end
  end

  local function OnStatus(sender, m)
    local rec = H.StatusRecord(m)
    if rec and rec.who == sender and GS:IsGuildMember(rec.who) == true then H:StoreStatus(rec) end
  end

  local function OnStatusRelay(sender, m)
    local rec = H.StatusRecord(m)
    if not rec then return Count("rejected") end
    local key = StatusKey(rec)
    S.heard[ItemId(rec)] = GetTime()
    if not Asked(sender, rec, key) or GS:IsGuildMember(rec.who) ~= true then return Count("rejected") end
    S.wanted[key] = nil
    Count("accepted")
    H:StoreStatus(rec)
  end

  ch:On("D", Handle(OnDigest))
  ch:On("K", Handle(OnKeys))
  ch:On("W", Handle(OnWant))
  ch:On("A", Handle(OnStatus))
  ch:On("RA", Handle(OnStatusRelay))
end

function H:ShareStatus()
  local rec = self:RefreshOwnStatus()
  if rec and Ready() then ch:Send("A", H.StatusMessage(rec)) end
end

local function PruneDeclined()
  local declined, today = Declined(), Today()
  for id, t in pairs(declined) do
    if type(t) ~= "number" or not Bucket(t, today) then declined[id] = nil end
  end
end

local tries = 0
local function LoginDigest()
  if not H.db then return end
  if Ready() and GS:RosterComplete() and GS:OnlineCount() > 1 then return SendDigest(true) end
  tries = tries + 1
  if tries < C.LOGIN_TRIES then C_Timer.After(C.LOGIN_RETRY, function() GS:Call(LoginDigest) end) end
end

function H:OnLoginSync()
  S.loginAt = GetTime()
  PruneDeclined()
  tries = 0
  C_Timer.After(C.LOGIN_MIN, function() GS:Call(H.ShareStatus, H) end)
  C_Timer.After(C.LOGIN_MIN + math.random() * C.LOGIN_JITTER, function() GS:Call(LoginDigest) end)
end

function H:SyncNow() SendDigest(true) end

legacy = {}
do
  local IDLE = { state = "idle" }
  local round = IDLE

  local function Page(since, before)
    local events, out = H:Log(), {}
    for i = #events, 1, -1 do
      local e = events[i]
      if e.t <= since or #out >= C.LEGACY_PAGE then break end
      if (not before or e.t <= before) and Syncable(e) then out[#out + 1] = e end
    end
    return out
  end

  local function Next(r)
    local list = Page(r.since, r.before)
    for i = #list, 1, -1 do
      local e = list[i]
      if not r.seen[e.id] then
        r.seen[e.id] = true
        local typ, m = H.RelayMessage(e)
        if typ then return typ, m end
      end
    end
  end

  local function Stop(r) if round == r then round = IDLE end end

  local function Step(r)
    if round ~= r then return end
    local typ, m
    if r.sent < C.LEGACY_PAGE and H:Settings().share then typ, m = Next(r) end
    if not typ then return Stop(r) end
    r.sent = r.sent + 1
    Count("relayed")
    ch:Send(typ, m, { onResult = function(status)
      if status == "dropped" then Stop(r) else Step(r) end
    end })
  end

  local function Start(r)
    if round ~= r then return end
    r.state = "streaming"
    Step(r)
  end

  local function Offered(since, before)
    if not Page(since, before)[1] then return end
    if round ~= IDLE then
      round.since = math.min(round.since, since)
      round.before = round.before and before and math.max(round.before, before) or nil
      return
    end
    local r = { state = "waiting", since = since, before = before, seen = {}, sent = 0 }
    round = r
    C_Timer.After(C.LEGACY_MIN + math.random() * C.LEGACY_JITTER, function() GS:Call(Start, r) end)
  end

  function legacy.Heard(sender, e)
    if round == IDLE then return end
    round.seen[e.id] = true
    if round.state == "waiting" or sender < (GS:PlayerKey() or "") then round = IDLE end
  end

  function legacy.State() return round.state end

  ch:On("r", Handle(function(_, m) Offered(m.since, m.before) end))
end

function H:SyncLine()
  local c, parts = Counts(), {}
  for _, k in ipairs(COUNTERS) do parts[#parts + 1] = ("%s %d"):format(k, c[k] or 0) end
  local open = 0
  for _ in pairs(S.open) do open = open + 1 end
  return ("sync: %s · open buckets %d · answering 0.9 %s"):format(table.concat(parts, ", "), open, legacy.State())
end
