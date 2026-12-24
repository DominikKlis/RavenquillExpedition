local ADDON, ns = ...
local L = ns.L
local RQ = RavenquillExpedition
local SafeCall, Plain, IsSecret = RQ.SafeCall, RQ.Plain, RQ.IsSecret

local P = RQ:NewModule("Honor", {
  addon = ADDON, api = 2, slash = "pvp", title = L.TITLE,
  icon = "Interface\\Icons\\INV_BannerPVP_02",
  sv = "RavenquillExpeditionHonorDB", svChar = "RavenquillExpeditionHonorCharDB", dbVersion = 1,
  locale = ns.Locales, openFirst = true,
  defaults = { share = true, announce = true },
  charDefaults = {},
})
ns.P = P

P.C = {
  PVP_RANK_FACTION = 2800,
  WEEK_SEC = 7 * 86400,
  WEEK_DRIFT = 3600,
  SEND_AFTER = 60,
  MAX_ENTRIES = 500,
  MAX_AGE = 90 * 86400,
  MAX_RANK = 30,
  MAX_WEEK_HK = 1000000,
  MAX_TOTAL_HK = 10000000,
}

local shareDue = false
local leaders = { week = nil, rank = nil, ws = nil, ready = false }

local function Clamp(n, max)
  n = math.floor(tonumber(n) or 0)
  if n < 0 then return 0 end
  if n > max then return max end
  return n
end

local function ApiFn(name)
  local dt = C_DateAndTime
  if type(dt) == "table" and type(dt[name]) == "function" then return dt[name] end
  local g = rawget(_G, name)
  if type(g) == "function" then return g end
end

local function ResetStartFromApi(now)
  local startFn = ApiFn("GetWeeklyResetStartTime")
  local start = startFn and Plain(SafeCall(startFn), "number")
  if start and start > 0 then return math.floor(start) end
  local leftFn = ApiFn("GetSecondsUntilWeeklyReset")
  local left = leftFn and Plain(SafeCall(leftFn), "number")
  if left and left >= 0 then return math.floor(now + left - P.C.WEEK_SEC) end
end

local function FallbackWeekStart(now)
  local d = date("*t", now)
  local days = (d.wday - 4) % 7
  return math.floor(now - (days * 86400 + d.hour * 3600 + d.min * 60 + d.sec))
end

function P.CurrentWeekStart(now)
  now = now or RQ:Now()
  return ResetStartFromApi(now) or FallbackWeekStart(now)
end

function P.SameWeek(a, b)
  return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= P.C.WEEK_DRIFT
end

function P.ReadPvpRank()
  local mf = C_MajorFactions
  if not (mf and mf.GetMajorFactionProgressionInfo) then return nil end
  local info = SafeCall(mf.GetMajorFactionProgressionInfo, P.C.PVP_RANK_FACTION)
  if type(info) ~= "table" or IsSecret(info) then return nil end
  local rank = Plain(info.renownLevel, "number")
  if not rank then return nil end
  return Clamp(rank, P.C.MAX_RANK)
end

function P.RankTitle(rank)
  rank = Clamp(rank, P.C.MAX_RANK)
  if rank <= 0 then return L.UNRANKED end
  local first = Enum and Enum.PvPRanks and Plain(Enum.PvPRanks.Rank_1, "number")
  if first then
    local side = Plain(SafeCall(UnitFactionGroup, "player"), "string") == "Alliance" and 1 or 0
    local key = ("PVP_RANK_%d_%d"):format(first + rank - 1, side)
    local title = Plain(SafeCall(GetText, key, Plain(SafeCall(UnitSex, "player"), "number")), "string")
    if title and title ~= "" then return title end
  end
  return L.RANK_FALLBACK:format(rank)
end

local function SafeStat(fn)
  if type(fn) ~= "function" then return 0 end
  local v = Plain(SafeCall(fn), "number")
  if not v or v < 0 then return 0 end
  return math.floor(v)
end

local function SyncWeekBase(cdb, ws, now, totalHK, todayHK, yesterdayHK)
  if not P.SameWeek(cdb.weekStart, ws) then
    local seed = (now - ws < 86400) and todayHK or (todayHK + yesterdayHK)
    cdb.weekStart = ws
    cdb.weekBaseHK = math.max(0, totalHK - math.min(totalHK, seed))
  end
  if totalHK < (cdb.weekBaseHK or 0) then cdb.weekBaseHK = totalHK end
  return Clamp(totalHK - (cdb.weekBaseHK or 0), P.C.MAX_WEEK_HK)
end

function P:ReadOwnStats()
  local lifetime = rawget(_G, "GetPVPLifetimeStats")
  local rawHK = type(lifetime) == "function" and Plain(SafeCall(lifetime), "number")
  if rawHK == nil then return nil end
  local totalHK = Clamp(rawHK, P.C.MAX_TOTAL_HK)
  local now = RQ:Now()
  local ws = P.CurrentWeekStart(now)
  local todayHK = SafeStat(rawget(_G, "GetPVPSessionStats"))
  local yesterdayHK = SafeStat(rawget(_G, "GetPVPYesterdayStats"))
  local weeklyHK = SyncWeekBase(self.cdb, ws, now, totalHK, todayHK, yesterdayHK)
  local _, cls = SafeCall(UnitClass, "player")
  local lvl = Plain(SafeCall(UnitLevel, "player"), "number")
  return {
    rank = P.ReadPvpRank() or 0,
    wk = weeklyHK,
    hk = totalHK,
    ws = self.cdb.weekStart,
    cls = Plain(cls, "string"),
    lvl = lvl and math.floor(lvl) or nil,
  }
end

local FIELDS = {
  { "who", "key" },
  { "by", "key" },
  { "t", "time" },
  { "rank", "int", 0, P.C.MAX_RANK },
  { "wk", "int", 0, P.C.MAX_WEEK_HK },
  { "hk", "int", 0, P.C.MAX_TOTAL_HK },
  { "ws", "time" },
  { "cls", "class", opt = true },
  { "lvl", "int", 1, 100, opt = true },
  { "re", "key", opt = true },
}

local function Accept(key, m)
  if m.by ~= key then return nil end
  return {
    by = key,
    t = m.t,
    rank = Clamp(m.rank, P.C.MAX_RANK),
    wk = Clamp(m.wk, P.C.MAX_WEEK_HK),
    hk = Clamp(m.hk, P.C.MAX_TOTAL_HK),
    ws = m.ws,
    cls = Plain(m.cls, "string"),
    lvl = m.lvl,
  }
end

local function Say(text)
  if P.settings and P.settings.share and RQ:GuildKey() then return P:PrintGuild(text) end
  P:Print(text)
end

local function HighlightsAnnouncesChat()
  local hl = RQ.GetModule and RQ:GetModule("Highlights")
  return hl ~= nil and type(hl.Settings) == "function" and hl:Settings().chat == true
end

local function FieldValue(e, field)
  return tonumber(e[field]) or 0
end

local function SoleLeader(entries, field)
  local top, tied, best = nil, false, 0
  for _, e in ipairs(entries) do
    local v = FieldValue(e, field)
    if v > best then
      top, best, tied = e, v, false
    elseif v == best and v > 0 then
      tied = true
    end
  end
  if tied then return nil end
  return top
end

local function SyncLeaders()
  local entries = P:Entries()
  local topWeek = SoleLeader(entries, "weekHK")
  local topRank = SoleLeader(entries, "rank")
  leaders.ws = P.CurrentWeekStart(RQ:Now())
  leaders.week = topWeek and topWeek.key or nil
  leaders.rank = topRank and topRank.key or nil
  leaders.ready = true
end

local function AnnounceRankUp(key, rec, old)
  local prev = old and (tonumber(old.rank) or 0) or 0
  if not old or rec.rank <= prev or HighlightsAnnouncesChat() then return end
  Say(L.ANN_RANK_UP:format(key, rec.rank, P.RankTitle(rec.rank)))
end

local function CheckWeekLeader(entries, ws)
  if not P.SameWeek(leaders.ws, ws) then leaders.week, leaders.ws = nil, ws end
  local top = SoleLeader(entries, "weekHK")
  if not top or top.key == leaders.week then return end
  local prev = leaders.week
  leaders.week = top.key
  if prev then return Say(L.ANN_TOP_WEEK_OVER:format(top.key, top.weekHK, prev)) end
  Say(L.ANN_TOP_WEEK:format(top.key, top.weekHK))
end

local function CheckRankLeader(entries)
  local top = SoleLeader(entries, "rank")
  if not top or top.key == leaders.rank then return end
  leaders.rank = top.key
  Say(L.ANN_TOP_RANK:format(top.key, top.rank, P.RankTitle(top.rank)))
end

local function OnLiveUpdate(key, rec, old)
  if not old or not leaders.ready or not (P.settings and P.settings.announce) then return SyncLeaders() end
  AnnounceRankUp(key, rec, old)
  local entries = P:Entries()
  CheckWeekLeader(entries, P.CurrentWeekStart(RQ:Now()))
  CheckRankLeader(entries)
end

local store = P:NewSyncedStore({
  tag = "PV", version = 1, store = "members", key = "who", max = P.C.MAX_ENTRIES,
  fields = FIELDS, accept = Accept,
  expired = function(rec, now) return rec.t < now - P.C.MAX_AGE end,
  enabled = function() return P.settings and P.settings.share end,
  onChange = function(key, rec, old, _, relayed)
    if relayed then SyncLeaders() else OnLiveUpdate(key, rec, old) end
    P:Changed()
  end,
})
P.store = store

function P:Changed()
  if self.RefreshPage then RQ:Call(self.RefreshPage, self) end
  RQ:RefreshOverview()
end

local function StatsChanged(old, stats)
  if not old then return true end
  if old.rank ~= stats.rank or old.wk ~= stats.wk or old.hk ~= stats.hk then return true end
  if old.cls ~= stats.cls or old.lvl ~= stats.lvl then return true end
  return not P.SameWeek(old.ws, stats.ws)
end

local function ScheduleShare(me, immediate)
  if immediate then
    shareDue = false
    return store:Share(me)
  end
  if shareDue then return end
  shareDue = true
  P:After(P.C.SEND_AFTER, function()
    shareDue = false
    store:Share(me)
  end)
end

function P:RecordOwn(immediate, silent)
  local stats = self:ReadOwnStats()
  local me = RQ:PlayerKey()
  if not (stats and me) then return false end
  local old = store:Get(me)
  if not StatsChanged(old, stats) then return false end
  local now = RQ:Now()
  local t = (old and old.t >= now) and (old.t + 1) or now
  local rec = {
    by = me, t = t, rank = stats.rank, wk = stats.wk, hk = stats.hk, ws = stats.ws,
    cls = stats.cls, lvl = stats.lvl,
  }
  store:All()[me] = rec
  if silent then SyncLeaders() else OnLiveUpdate(me, rec, old) end
  self:Changed()
  ScheduleShare(me, immediate)
  return true
end

function P.CompareEntries(a, b)
  if a.rank ~= b.rank then return a.rank > b.rank end
  if a.weekHK ~= b.weekHK then return a.weekHK > b.weekHK end
  if a.totalHK ~= b.totalHK then return a.totalHK > b.totalHK end
  return a.key < b.key
end

local function WeekHKFor(rec, ws)
  if P.SameWeek(rec.ws, ws) then return tonumber(rec.wk) or 0 end
  return 0
end

local function BuildEntry(key, rec, ws)
  local roster = RQ:RosterEntry(key)
  return {
    key = key,
    rank = tonumber(rec.rank) or 0,
    weekHK = WeekHKFor(rec, ws),
    totalHK = tonumber(rec.hk) or 0,
    class = rec.cls or (roster and roster.class),
    level = rec.lvl or (roster and roster.level),
    t = tonumber(rec.t) or 0,
  }
end

function P:Entries()
  local ws, out = P.CurrentWeekStart(RQ:Now()), {}
  for key, rec in pairs(store:All()) do
    if type(rec) == "table" then out[#out + 1] = BuildEntry(key, rec, ws) end
  end
  table.sort(out, P.CompareEntries)
  return out
end

function P:WeekSummary()
  local total, byPlayer = 0, {}
  for _, e in ipairs(self:Entries()) do
    if e.weekHK > 0 then
      total = total + e.weekHK
      byPlayer[e.key] = { hk = e.weekHK, rank = e.rank }
    end
  end
  return { day = date("%Y-%m-%d", RQ:Now()), totalHK = total, byPlayer = byPlayer }
end

function P:OverviewStatus()
  local entries = self:Entries()
  if not entries[1] then return L.OV_STATUS_EMPTY end
  local total = 0
  for _, e in ipairs(entries) do total = total + e.weekHK end
  return L.OV_STATUS:format(#entries, total)
end

local EVENTS = {
  PLAYER_ENTERING_WORLD = false,
  PLAYER_PVP_KILLS_CHANGED = false,
  CHAT_MSG_COMBAT_HONOR_GAIN = false,
  PLAYER_PVP_RANK_CHANGED = true,
  MAJOR_FACTION_RENOWN_LEVEL_CHANGED = true,
}

for event, immediate in pairs(EVENTS) do
  P:RegisterEvent(event, function(self)
    local silent = event == "PLAYER_ENTERING_WORLD" and not leaders.ready
    self:RecordOwn(immediate, silent)
  end)
end

function P:OnLogin() self:RecordOwn(true, true); SyncLeaders() end
function P:OnGuildChanged() self:RecordOwn(true, true); SyncLeaders(); self:Changed() end
function P:Open() RQ:ShowModulePage("Honor") end

P:SetOptions({
  { type = "header", label = L.HEADER_GUILD },
  { type = "toggle", key = "share", label = L.SETTING_SHARE, tooltip = L.TT_SHARE },
  { type = "toggle", key = "announce", label = L.SETTING_ANNOUNCE, tooltip = L.TT_ANNOUNCE },
})
