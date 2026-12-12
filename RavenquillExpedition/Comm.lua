local ADDON, ns = ...
local GS = ns.GS
local SafeCall, Plain = GS.SafeCall, GS.Plain
local W = GS.Wire

local PREFIX = "RQE1"
GS.COMM_PREFIX = PREFIX

local C = {
  MAX_MSG = W.MAX_MSG,
  PREFIX_BURST = 10, PREFIX_RATE = 1,
  GUILD_BURST = 10, GUILD_RATE = 8,
  SLOW_RATE = 1 / 300,
  TICK = 0.1, IDLE_TICK = 5, RETRY = 1, LOCK_PROBE = 2,
  BUSY_HEARD = 20, HEARD_PER_SENDER = 4,
  INTAKE_STATE_PER_MIN = 15, LEGACY_INTAKE_PER_MIN = 15, INTAKE_WINDOW = 60, DELIVERY_SPREAD = 2, INTAKE_ASK_DELAY = 5,
  ECHO_TIMEOUT = 120, SLOW_AFTER_LOSSES = 2, HOLD_THROTTLED = 5,
  QUEUE_MAX = 40, QUEUE_MAX_WAIT = 1800, RECORD_MAX_WAIT = 300, RECORD_MAX_AGE = 600,
  STATE_QUIET = 4, STATE_MAX_60 = 10,
  VERSION_DELAY = 30, VERSION_JITTER = 60, VERSION_RETRY = 60,
  REPLY_JITTER = 60, REPLY_WINDOW = 150, VERSION_ASK_EVERY = 300,
}
C.INTAKE_PER_MIN = C.GUILD_BURST + 60 * C.GUILD_RATE
GS.CommConst = C
local LOCKDOWN = "waiting for the boss fight to end"

local S = {
  q = {}, records = {},
  guild = { tokens = C.GUILD_BURST },
  buckets = {},
  hold = 0,
  heard = {},
  intake = {},
  inflight = {},
  sends = {}, mine = {},
  prefixes = {},
  tags = {},
  sent = 0, received = 0, echoed = 0, lost = 0, foreign = 0, dropped = 0,
}
GS.Comm = S

local function Result(cb, status) if cb then GS:Call(cb, status) end end

local function Fill(bucket, now, burst, rate)
  bucket.tokens = math.min(burst, bucket.tokens + (now - (bucket.at or now)) * rate)
  bucket.at = now
  return bucket
end

local function Take(bucket, floor) bucket.tokens = math.min(bucket.tokens, math.max(floor, bucket.tokens - 1)) end

local function GuildRate() return S.slow and C.SLOW_RATE or C.GUILD_RATE end
local function Refill(now) return Fill(S.guild, now, C.GUILD_BURST, GuildRate()) end

local function PrefixBucket(prefix, now)
  S.buckets[prefix] = S.buckets[prefix] or { tokens = C.PREFIX_BURST }
  return Fill(S.buckets[prefix], now, C.PREFIX_BURST, C.PREFIX_RATE)
end

local function Spend(prefix, now)
  Take(PrefixBucket(prefix, now), -1)
  Take(Refill(now), -1)
end

local function CanSend()
  if not GS.loggedIn then return false, "not logged in" end
  if not Plain(SafeCall(IsInGuild)) then return false, "not in a guild" end
  return true
end

local function CanSendOptional()
  if GS:InInstance() then return false, "instance" end
  if InCombatLockdown and Plain(SafeCall(InCombatLockdown)) then return false, "combat" end
  return CanSend()
end
function GS:CanSend(evenInside) return (evenInside and CanSend or CanSendOptional)() end

local function WireLabel(prefix, text) return prefix == PREFIX and text or (prefix .. " " .. text) end

local function SendResult(ok, res)
  if not ok then return "error" end
  if res == nil or res == true or res == 0 then return "ok" end
  if res == 3 or res == 8 then return "throttled" end
  if res == 11 then return "lockdown" end
  return "error"
end

local function Prune(list, window, now)
  local i = 1
  while list[i] and now - list[i] > window do i = i + 1 end
  if i == 1 then return end
  local n = #list
  for j = i, n do list[j - i + 1] = list[j] end
  for j = n - i + 2, n do list[j] = nil end
end
GS.PruneTimes = Prune

local function Note(list, now, window)
  Prune(list, window or 60, now)
  list[#list + 1] = now
end

local sending = false
local function SendRaw(prefix, msg)
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return "error" end
  sending = true
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, prefix, msg, "GUILD")
  sending = false
  local now = GetTime()
  Note(S.sends, now)
  local r = SendResult(ok, res)
  if r == "lockdown" then S.locked, S.hold = true, math.max(S.hold, now + C.LOCK_PROBE) end
  if r == "ok" then S.locked = false; Note(S.mine, now, C.INTAKE_WINDOW + C.DELIVERY_SPREAD) end
  GS:Trace("comm.tx", r == "ok" and r or (r .. " " .. tostring(res)), WireLabel(prefix, msg))
  return r
end

local function Inflight(prefix, msg, onResult, now)
  local k = prefix .. "\0" .. msg
  local list = S.inflight[k]
  if not list then list = {}; S.inflight[k] = list end
  list[#list + 1] = { t = now, onResult = onResult }
  S.sent = S.sent + 1
  S.firstSent = S.firstSent or now
  S.lastSent = now
end

local Pump

local function Unsendable(msg) return #msg > C.MAX_MSG or msg:find("\0", 1, true) ~= nil end

local function QueueEvent(prefix, msg, onResult, channel)
  if Unsendable(msg) then return false, "too long" end
  local ok, why = CanSend()
  if not ok then return false, why end
  if #S.q >= C.QUEUE_MAX then return false, "queue full" end
  S.q[#S.q + 1] = { prefix = prefix, msg = msg, t = GetTime(), onResult = onResult, channel = channel }
  Pump()
  return true
end

local function QueueRecord(prefix, key, chunks, opts, channel)
  if type(chunks) ~= "table" or not chunks[1] then return false, "empty" end
  for _, c in ipairs(chunks) do
    if type(c) ~= "string" or Unsendable(c) then return false, "too long" end
  end
  for i = #S.records, 1, -1 do
    local r = S.records[i]
    if r.prefix == prefix and r.key == key and not r.started then table.remove(S.records, i) end
  end
  S.records[#S.records + 1] = { prefix = prefix, key = key, chunks = chunks, i = 1, t = GetTime(),
    onDone = opts and opts.onDone, onDrop = opts and opts.onDrop, channel = channel }
  Pump()
  return true
end

local function CancelRecords(prefix, key)
  for i = #S.records, 1, -1 do
    local r = S.records[i]
    if r.prefix == prefix and (key == nil or r.key == key) then table.remove(S.records, i) end
  end
end

local function HoldAfterThrottle(prefix, now)
  PrefixBucket(prefix, now).tokens = 0
  Refill(now).tokens = 0
  S.hold = now + C.HOLD_THROTTLED
end
local function CountSent(channel) if channel then channel.stats.sent = channel.stats.sent + 1 end end

local function LaneBusy(now)
  if now < S.hold then return S.locked and LOCKDOWN or "throttled (hold)" end
  if S.q[1] or S.records[1] then return "Ravenquill Expedition modules are waiting to send" end
  if GS:IntakeWait(S.mine, now) then return "a guildmate's intake limit is reached" end
end

local function StateLaneRefusal(prefix, now)
  Prune(S.sends, 60, now)
  local last = S.sends[#S.sends]
  if last and now - last < C.STATE_QUIET then return ("another addon sent < %d s ago"):format(C.STATE_QUIET) end
  if #S.sends >= C.STATE_MAX_60 then return ("%d+ guild addon messages in 60 s"):format(C.STATE_MAX_60) end
  if Refill(now).tokens < 1 or PrefixBucket(prefix, now).tokens < 1 then return "no send token" end
end

local function TrySend(prefix, msg, opts, channel)
  local now = GetTime()
  if Unsendable(msg) then return false, "too long" end
  local ok, why = CanSendOptional()
  if not ok then return false, why end
  local refusal = LaneBusy(now) or not (opts and opts.starving) and StateLaneRefusal(prefix, now)
  if refusal then return false, refusal end
  local r = SendRaw(prefix, msg)
  if r == "throttled" then HoldAfterThrottle(prefix, now); return false, "throttled" end
  if r ~= "ok" then return false, "send error" end
  Spend(prefix, now)
  Inflight(prefix, msg, nil, now)
  CountSent(channel)
  Pump()
  return true
end

local function SendNow(prefix, msg, channel)
  if Unsendable(msg) then return false end
  local r = SendRaw(prefix, msg)
  Spend(prefix, GetTime())
  if r == "ok" then CountSent(channel) end
  return r == "ok"
end

local PumpOnce
do
  local function ExpireInflight(now)
    for k, list in pairs(S.inflight) do
      while list[1] and now - list[1].t > C.ECHO_TIMEOUT do
        local e = table.remove(list, 1)
        S.lost = S.lost + 1
        S.lostSinceEcho = (S.lostSinceEcho or 0) + 1
        GS:Trace("comm.lost", (k:gsub("%z", " ")))
        Result(e.onResult, "lost")
      end
      if not list[1] then S.inflight[k] = nil end
    end
  end

  local function SlowDownWithoutEcho(now)
    if S.slow or (S.lostSinceEcho or 0) < C.SLOW_AFTER_LOSSES then return end
    local since = S.lastEcho or S.firstSent
    if not since or now - since <= C.ECHO_TIMEOUT then return end
    S.slow = true
    local guild = Refill(now)
    guild.tokens = math.min(guild.tokens, 0)
    GS:Trace("comm.slow", "no echo for " .. C.ECHO_TIMEOUT .. " s")
    if S.slowSaid then return end
    S.slowSaid = true
    GS.Print(nil, GS.OverviewL.SLOW_WARNING)
  end

  local function ExpireQueue(now)
    for i = #S.q, 1, -1 do
      local it = S.q[i]
      if now - it.t > C.QUEUE_MAX_WAIT then table.remove(S.q, i); S.dropped = S.dropped + 1; Result(it.onResult, "deferred") end
    end
  end

  local function RecordExpired(r, now)
    return now - r.t > (r.started and C.RECORD_MAX_AGE or C.RECORD_MAX_WAIT)
  end

  local function ExpireRecords(now)
    for i = #S.records, 1, -1 do
      local r = S.records[i]
      if RecordExpired(r, now) then
        table.remove(S.records, i)
        S.dropped = S.dropped + 1
        if r.onDrop then GS:Call(r.onDrop, "timeout") end
      end
    end
  end

  local function Remove(list, x)
    for i, y in ipairs(list) do if y == x then table.remove(list, i) break end end
  end

  local function ChannelWait(now)
    if not CanSend() or #S.heard >= C.BUSY_HEARD then return C.IDLE_TICK end
    if now < S.hold then return S.hold - now end
    local tokens = Refill(now).tokens
    if tokens < 1 then return (1 - tokens) / GuildRate() end
    return GS:IntakeWait(S.mine, now)
  end

  local function Ready(prefix, retryAt, now, scan)
    if scan.blocked[prefix] then return false end
    local wait = math.max((1 - PrefixBucket(prefix, now).tokens) / C.PREFIX_RATE, (retryAt or now) - now)
    if wait <= 0 then return true end
    scan.blocked[prefix], scan.wait = true, math.min(scan.wait, wait)
    return false
  end

  local function NextRecord(now, scan)
    for _, r in ipairs(S.records) do if r.started and Ready(r.prefix, r.retryAt, now, scan) then return r end end
    for _, r in ipairs(S.records) do if not r.started and Ready(r.prefix, r.retryAt, now, scan) then return r end end
  end

  local function NextToSend(now, scan)
    for _, it in ipairs(S.q) do if Ready(it.prefix, it.retryAt, now, scan) then return it end end
    return nil, NextRecord(now, scan)
  end

  local function SettleQueuedEvent(item, now)
    Remove(S.q, item)
    Inflight(item.prefix, item.msg, item.onResult, now)
    CountSent(item.channel)
  end

  local function SettleRecordChunk(rec, msg, now)
    Inflight(rec.prefix, msg, nil, now)
    CountSent(rec.channel)
    rec.started = true
    rec.i = rec.i + 1
    if rec.i <= #rec.chunks then return end
    Remove(S.records, rec)
    if rec.onDone then GS:Call(rec.onDone) end
  end

  local function Attempt(now, item, rec)
    local target = item or rec
    local msg = item and item.msg or rec.chunks[rec.i]
    local r = SendRaw(target.prefix, msg)
    if r == "lockdown" then return end
    if r == "throttled" then return HoldAfterThrottle(target.prefix, now) end
    Spend(target.prefix, now)
    if r == "error" then target.retryAt = now + C.RETRY return end
    if item then return SettleQueuedEvent(item, now) end
    SettleRecordChunk(rec, msg, now)
  end

  local function SendWhatFits(now, scan)
    while true do
      local hold = ChannelWait(now)
      if hold then scan.wait = math.min(scan.wait, hold) return end
      local item, rec = NextToSend(now, scan)
      if not (item or rec) then return end
      Attempt(now, item, rec)
    end
  end

  PumpOnce = function()
    local now = GetTime()
    Prune(S.heard, 60, now)
    Prune(S.sends, 60, now)
    ExpireInflight(now)
    SlowDownWithoutEcho(now)
    ExpireQueue(now)
    ExpireRecords(now)
    if not (S.q[1] or S.records[1]) then return next(S.inflight) and C.IDLE_TICK or nil end
    local scan = { blocked = {}, wait = C.IDLE_TICK }
    SendWhatFits(now, scan)
    return math.max(C.TICK, scan.wait)
  end
end

Pump = function(delay)
  delay = delay or C.TICK
  local now = GetTime()
  local at = now + delay
  if S.pumpAt and S.pumpAt >= now and S.pumpAt <= at then return end
  S.pumpAt = at
  C_Timer.After(delay, function()
    if S.pumpAt ~= at then return end
    S.pumpAt = nil
    local done, wait = GS:Call(function() return true, PumpOnce() end)
    if not done then wait = C.IDLE_TICK end
    if wait then Pump(wait) end
  end)
end

local STATUS = { echo = "delivered", lost = "lost", deferred = "dropped" }
local Channel = ns.Channel

local function Reject(ch, why, detail)
  ch.stats.rejected[why] = (ch.stats.rejected[why] or 0) + 1
  GS:Trace("comm.reject", ch.name .. ": " .. why .. (detail and (" " .. tostring(detail)) or ""))
end

function Channel:On(typ, fn) self.handlers[typ] = fn end

function Channel:Send(typ, msg, opts)
  local text, why = self:Encode(typ, msg)
  local cb = opts and opts.onResult
  if not text then Reject(self, "encode: " .. tostring(why)); Result(cb, "dropped") return end
  local ok = QueueEvent(PREFIX, text, cb and function(status) cb(STATUS[status] or status) end, self)
  if not ok then Result(cb, "dropped") end
end

function Channel:TrySend(typ, msg, opts)
  local text, why = self:Encode(typ, msg)
  if not text then Reject(self, "encode: " .. tostring(why)); return false, why end
  return TrySend(PREFIX, text, opts, self)
end

function Channel:Receive(sender, body)
  local typ, msg, detail = self:Decode(sender, body)
  if not typ then
    if msg == "version" and (tonumber(detail) or 0) > (tonumber(self.version) or math.huge) then GS:NoteNewer(sender) end
    return Reject(self, msg, detail)
  end
  self.stats.received = self.stats.received + 1
  local h = self.handlers[typ]
  if h then GS:Call(h, sender, msg) end
end

function Channel:Status() return self.stats end

function ns.ModuleProto:NewChannel(spec)
  local tag, version = spec and spec.tag, spec and spec.version or 1
  if type(tag) ~= "string" or tag == "" or tag:find("[;|]") then error("NewChannel: bad tag " .. tostring(tag), 2) end
  if S.tags[tag] then error("NewChannel: tag '" .. tag .. "' is already taken", 2) end
  local ch = setmetatable({ name = (self.name or "?") .. "/" .. tag, tag = tag, version = version, types = {}, handlers = {},
    stats = { sent = 0, received = 0, rejected = {} } }, Channel)
  S.tags[tag] = ch
  return ch
end

local Raw = {}
Raw.__index = Raw

local function RegisterPrefix(prefix)
  if not (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) then return end
  local ok, res = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
  GS:Trace("comm.prefix", prefix .. " " .. tostring(ok) .. " " .. tostring(res))
  return ok and (res == nil or res == true or res == 0 or res == 1) or false
end

function Raw:OnMessage(fn) self.onMessage = fn end
function Raw:OnEcho(fn) self.onEcho = fn end
function Raw:Send(text, opts)
  local cb = opts and opts.onResult
  local ok = QueueEvent(self.prefix, text, cb and function(status) cb(STATUS[status] or status) end, self)
  if not ok then Result(cb, "dropped") end
  return ok
end
function Raw:TrySend(text, opts) return TrySend(self.prefix, text, opts, self) end
function Raw:SendNow(text) return SendNow(self.prefix, text, self) end
function Raw:SendRecord(key, chunks, opts) return QueueRecord(self.prefix, key, chunks, opts, self) end
function Raw:Cancel(key) CancelRecords(self.prefix, key) end
function Raw:Status() return self.stats end

function ns.ModuleProto:NewRawChannel(spec)
  local prefix, lane = spec and spec.prefix, spec and spec.lane or "event"
  if type(prefix) ~= "string" or prefix == "" or #prefix > 16 or prefix == PREFIX then error("NewRawChannel: bad prefix " .. tostring(prefix), 2) end
  if S.prefixes[prefix] then error("NewRawChannel: prefix '" .. prefix .. "' is already taken", 2) end
  assert(lane == "event" or lane == "state" or lane == "record", "NewRawChannel: lane must be event, state or record")
  local raw = setmetatable({ name = (self.name or "?") .. "/" .. prefix, prefix = prefix, lane = lane,
    stats = { sent = 0, received = 0, rejected = {} } }, Raw)
  S.prefixes[prefix] = raw
  if GS.loggedIn then raw.prefixOk = RegisterPrefix(prefix) end
  return raw
end

local OnAddonMessage
do
  local function SettleEcho(prefix, text)
    local k = prefix .. "\0" .. text
    local list = S.inflight[k]
    if not (list and list[1]) then return end
    local e = table.remove(list, 1)
    if not list[1] then S.inflight[k] = nil end
    S.echoed, S.lastEcho, S.lostSinceEcho = S.echoed + 1, GetTime(), 0
    if S.slow then S.slow = false end
    GS:Trace("comm.echo", WireLabel(prefix, text))
    Result(e.onResult, "echo")
  end

  local function IntakeOf(key, now)
    local it = S.intake[key]
    if not it or now - it.t > 60 then it = { t = now, n = 0, ns = 0, h = 0 }; S.intake[key] = it end
    return it
  end

  local function AdmitState(it, raw)
    it.ns = it.ns + 1
    if it.ns <= C.INTAKE_STATE_PER_MIN then return true end
    raw.stats.rejected.intake = (raw.stats.rejected.intake or 0) + 1
    return false
  end

  local function AdmitEvent(it, key, now)
    it.n = it.n + 1
    if it.n > C.INTAKE_PER_MIN then GS:Trace("comm.drop", "intake limit " .. key) return false end
    it.h = it.h + 1
    if it.h <= C.HEARD_PER_SENDER then Note(S.heard, now) end
    return true
  end

  local function Admit(key, raw)
    local now = GetTime()
    local it = IntakeOf(key, now)
    if raw and raw.lane == "state" then return AdmitState(it, raw) end
    return AdmitEvent(it, key, now)
  end

  local function Deliver(key, prefix, text, sender, raw)
    S.received = S.received + 1
    GS:NotePeer(key)
    GS:Trace("comm.rx", key, WireLabel(prefix, text))
    if raw then
      raw.stats.received = raw.stats.received + 1
      if raw.onMessage then GS:Call(raw.onMessage, key, text, sender) end
      return
    end
    local tag, body = text:match("^([^;]+);(.*)$")
    local ch = tag and S.tags[tag]
    if ch then return ch:Receive(key, body) end
  end

  OnAddonMessage = function(prefix, text, chan, sender)
    local raw = S.prefixes[prefix]
    if prefix ~= PREFIX and not raw then return end
    text, chan, sender = Plain(text, "string"), Plain(chan, "string"), Plain(sender, "string")
    if not (text and sender) or chan ~= "GUILD" then return end
    local key = GS:NormName(sender)
    if not key then return end
    if GS:IsMe(key) then
      SettleEcho(prefix, text)
      if raw and raw.onEcho then GS:Call(raw.onEcho, text) end
      return
    end
    if not Admit(key, raw) then return end
    return Deliver(key, prefix, text, sender, raw)
  end
end

function GS:CommState()
  local inflight = 0
  for _, list in pairs(S.inflight) do inflight = inflight + #list end
  local chunks = 0
  for _, r in ipairs(S.records) do chunks = chunks + #r.chunks - r.i + 1 end
  return { tokens = Refill(GetTime()).tokens, slow = S.slow and true or false, hold = math.max(0, S.hold - GetTime()), queued = #S.q,
    records = #S.records, chunks = chunks, inflight = inflight, sent = S.sent, delivered = S.echoed, lost = S.lost,
    received = S.received, foreign = S.foreign, hooked = S.hooked and true or false, lastSent = S.lastSent,
    locked = S.locked and true or false }
end

function GS:CommResume()
  S.slow, S.firstSent, S.lastEcho, S.lostSinceEcho = false, nil, nil, 0
  Pump()
end

function GS:CommStatus()
  local st = self:CommState()
  return ("queue %d, records %d, sent %d, delivered %d, lost %d, waiting for echo %d, received %d, tokens %.1f, foreign %s%s%s"):format(
    st.queued, st.records, st.sent, st.delivered, st.lost, st.inflight, st.received, st.tokens,
    S.hooked and tostring(S.foreign) or "(no hook)", S.slow and ", |cffff8800slow (no echo)|r" or "",
    S.locked and ", |cffff8800" .. LOCKDOWN .. "|r" or "")
end

function GS:OnLoginComm()
  RegisterPrefix(PREFIX)
  for _, raw in pairs(S.prefixes) do raw.prefixOk = RegisterPrefix(raw.prefix) end
end

if hooksecurefunc and C_ChatInfo and C_ChatInfo.SendAddonMessage then
  pcall(hooksecurefunc, C_ChatInfo, "SendAddonMessage", function(prefix, _, chan)
    if sending or Plain(chan, "string") ~= "GUILD" then return end
    local now = GetTime()
    Note(S.sends, now)
    Take(Refill(now), 0)
    S.foreign = S.foreign + 1
    GS:Trace("comm.foreign", Plain(prefix, "string") or "?")
  end)
  S.hooked = true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("ENCOUNTER_END")
frame:SetScript("OnEvent", function(_, event, prefix, ...)
  if event == "CHAT_MSG_ADDON" then
    prefix = Plain(prefix, "string")
    if prefix and (prefix == PREFIX or S.prefixes[prefix]) then GS:Call(OnAddonMessage, prefix, ...) end
    return
  end
  if S.locked then S.locked, S.hold = false, 0 end
  if S.q[1] or S.records[1] then Pump() end
end)
