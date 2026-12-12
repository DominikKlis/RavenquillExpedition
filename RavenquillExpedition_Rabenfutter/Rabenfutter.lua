local ADDON, ns = ...
local L = ns.L
local GS = RavenquillExpedition
local SafeCall, Plain = GS.SafeCall, GS.Plain

local function TablesIn(t) return pairs(type(t) == "table" and t or {}) end

local PLACE_MAX = 60

local function Clean(text, max)
  text = Plain(text, "string") or ""
  text = text:gsub("[|%c]", " "):gsub("^%s+", ""):gsub("%s+$", "")
  return GS.Cut(text, max)
end

local function CleanPlace(place)
  local clean = Clean(place, PLACE_MAX)
  if clean ~= "" then return clean end
end

local function KillPattern(format)
  local escaped = format:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
  return "^" .. escaped:gsub("%%s", "(.+)") .. "$"
end

local function SplitKillNote(note, place)
  for _, locale in pairs(ns.Locales) do
    local where = type(note) == "string" and locale.NOTE_KILLED_IN and note:match(KillPattern(locale.NOTE_KILLED_IN))
    if where then return locale.NOTE_KILLED, place or CleanPlace(where) end
  end
  return note, place
end

local function KillNotesGetPlace(db)
  for _, guild in TablesIn(db.guilds) do
    for _, e in TablesIn(type(guild) == "table" and guild.list) do
      if type(e) == "table" then e.note, e.place = SplitKillNote(e.note, CleanPlace(e.place)) end
    end
  end
end

local function PursesNameTheirHunter(db)
  for _, guild in TablesIn(db.guilds) do
    for key, purse in TablesIn(type(guild) == "table" and guild.hunters) do
      if type(purse) == "table" and purse.by == nil then purse.by = key end
    end
  end
end

local K = GS:NewModule("Rabenfutter", {
  addon = ADDON, api = 2, slash = "futter", title = L.TITLE, icon = "Interface\\Icons\\Ability_Rogue_FeignDeath",
  sv = "RavenquillExpeditionRabenfutterDB", dbVersion = 3,
  migrations = { [2] = PursesNameTheirHunter, [3] = KillNotesGetPlace }, locale = ns.Locales,
  defaults = { share = true, announce = true, banner = true, sound = true, gapMin = 5, killers = true, focusButton = true,
    bounties = true, skull = true },
})
ns.K = K

K.C = { NOTE_MAX = 120, PLACE_MAX = PLACE_MAX, MAX_ENTRIES = 500, TOMBSTONE_DAYS = 90, LEVEL_MAX = 100, RACE_MAX = 255,
  BOUNTY_DAYS = 30, BOUNTY_REWARD = 1, PURSE_MAX = 1000000, KILLS_MAX = 100000, KILL_SAME = 120 }
K.INFO = { "class", "race", "level" }

local listeners = {}
function ns.On(event, fn)
  local list = listeners[event]
  if not list then
    list = {}
    listeners[event] = list
    K:RegisterEvent(event, function(_, ...)
      for _, f in ipairs(list) do GS:Call(f, ...) end
    end)
  end
  list[#list + 1] = fn
end

function K:Store()
  local guild = GS.guildKey or false
  if self.storeFor ~= guild or not self.storeCache then
    self.storeFor, self.storeCache = guild, self:GuildStore("list")
  end
  return self.storeCache
end

function K:Entry(key)
  local e = key and self:Store()[key]
  if e and e.on then return e end
end

function K:IsListed(key) return self:Entry(key) ~= nil end

function K.CleanNote(note) return Clean(note, K.C.NOTE_MAX) end

local function Newer(a, b)
  if not b then return true end
  if a.t ~= b.t then return a.t > b.t end
  if a.on ~= b.on then return not a.on end
  return tostring(a.by) > tostring(b.by)
end

local function NextTime(old)
  local now = GS:Now()
  if old and old.t >= now then return old.t + 1 end
  return now
end

function K:Changed(key)
  if self.RefreshPage then GS:Call(self.RefreshPage, self) end
  if self.OnEntryChanged then GS:Call(self.OnEntryChanged, self, key) end
end

local function InRange(n, max)
  n = Plain(n, "number")
  if n and n >= 1 and n <= max then return math.floor(n) end
end

function K.CleanInfo(info)
  info = type(info) == "table" and info or {}
  return { class = Plain(info.class, "string"), race = InRange(info.race, K.C.RACE_MAX),
    level = InRange(info.level, K.C.LEVEL_MAX) }
end

function K.UnitInfo(unit)
  local _, class = SafeCall(UnitClass, unit)
  local _, _, race = SafeCall(UnitRace, unit)
  return K.CleanInfo({ class = class, race = race, level = SafeCall(UnitLevel, unit) })
end

local function EarlierHunt(a, b)
  if a and b then return math.min(a, b) end
  return a or b
end

local function NewestBounty(...)
  local best
  for i = 1, select("#", ...) do
    local from = select(i, ...)
    local at = type(from) == "table" and Plain(from.bounty, "number")
    local hunted = at and Plain(from.hunted, "number")
    if at and best and at == best.bounty then best.hunted = EarlierHunt(best.hunted, hunted) end
    if at and (not best or at > best.bounty) then
      best = { bounty = at, bountyBy = Plain(from.bountyBy, "string"), hunted = hunted }
    end
  end
  return best
end

local function KillsOf(from)
  local n = type(from) == "table" and InRange(from.kills, K.C.KILLS_MAX)
  if n then return { kills = n, killed = Plain(from.killed, "number") } end
end

local function MoreKills(a, b)
  if a.kills ~= b.kills then return a.kills > b.kills end
  return (a.killed or 0) > (b.killed or 0)
end

local function MostKills(...)
  local best
  for i = 1, select("#", ...) do
    local kills = KillsOf(select(i, ...))
    if kills and (not best or MoreKills(kills, best)) then best = kills end
  end
  return best
end

local function PlaceOf(info, old)
  return CleanPlace(type(info) == "table" and info.place) or (old and old.place)
end

function K.Owner(e)
  if type(e) ~= "table" then return end
  return e.owner or e.by
end

local function OwnerOf(by, on, info, old)
  if not on then return end
  local named = type(info) == "table" and Plain(info.owner, "string")
  if named and named ~= "" then return named end
  if old and old.on then return K.Owner(old) end
  return by
end

local function CarryOver(e, info, old, bounty)
  local kept = NewestBounty(bounty, old)
  if kept then e.bounty, e.bountyBy, e.hunted = kept.bounty, kept.bountyBy, kept.hunted end
  local killed = MostKills(info, bounty, old)
  if killed then e.kills, e.killed = killed.kills, killed.killed end
end

local function NewEntry(t, by, on, note, info, old, bounty)
  on = on and true or false
  local e = { t = t, by = by, on = on, note = on and K.CleanNote(note) or "", owner = OwnerOf(by, on, info, old) }
  e.note, e.place = SplitKillNote(e.note, PlaceOf(info, old))
  local known = K.CleanInfo(info)
  for _, f in ipairs(K.INFO) do e[f] = known[f] or (old and old[f]) end
  if on then CarryOver(e, info, old, bounty) end
  return e
end

function K:BountyLive(e)
  return e and e.bounty and GS:Now() - e.bounty < self.C.BOUNTY_DAYS * 86400 or false
end

function K:Bounty(key)
  local e = self:Entry(key)
  if self:BountyLive(e) and not e.hunted then return e end
end

function K.Pennies(n)
  if n == 1 then return L.PENNY_ONE end
  return L.PENNIES:format(n)
end

function K:Learn(key, info)
  local e = self:Entry(key)
  if not e then return false end
  local changed = false
  for f, v in pairs(K.CleanInfo(info)) do
    if e[f] ~= v then e[f], changed = v, true end
  end
  if changed then self:Changed(key) end
  return changed
end

function K:Write(key, on, note, info, bounty)
  local store = self:Store()
  local old = store[key]
  local e = NewEntry(NextTime(old), GS:PlayerKey(), on, note, info, old, bounty)
  store[key] = e
  self:Changed(key)
  if self.Share then self:Share(key) end
  return e
end

function K:Mark(key, note, info)
  key = GS:NormName(key)
  if not key or GS:IsMe(key) then return end
  local fresh = not self:IsListed(key)
  local e = self:Write(key, true, note, info)
  if fresh and self.settings.share and GS:GuildKey() then self:GuildAdded(GS:PlayerKey(), key, e.note) else self:Print(L.ADDED:format(key)) end
  return e
end

function K:GuildAdded(by, key, note)
  if note ~= "" then return self:PrintGuild(L.GUILD_ADDED:format(by, key, note)) end
  self:PrintGuild(L.GUILD_ADDED_PLAIN:format(by, key))
end

function K:SetBounty(key, note, info)
  key = GS:NormName(key)
  if not key or GS:IsMe(key) then return end
  if self:Bounty(key) then return self:Print(L.BOUNTY_GONE:format(key)) end
  local old = self:Entry(key)
  local me = GS:PlayerKey()
  local e = self:Write(key, true, old and old.note or note, info, { bounty = GS:Now(), bountyBy = me })
  local text = L.BOUNTY_SET:format(me, key, K.Pennies(self.C.BOUNTY_REWARD))
  if self.settings.share and GS:GuildKey() then self:PrintGuild(text) else self:Print(text) end
  return e
end

function K.Withdrawn(e)
  return e and e.bounty ~= nil and e.hunted == e.bounty or false
end

function K:CanWithdraw(key)
  local e = self:Bounty(key)
  return e and GS:IsMe(e.bountyBy) and true or false
end

function K:WithdrawBounty(key)
  if not self:CanWithdraw(key) then return false end
  local e = self:Entry(key)
  local me = GS:PlayerKey()
  self:Write(key, true, e.note, nil, { bounty = e.bounty, bountyBy = e.bountyBy, hunted = e.bounty })
  local text = L.BOUNTY_WITHDRAWN:format(me, key)
  if self.settings.share and GS:GuildKey() then self:PrintGuild(text) else self:Print(text) end
  return true
end

function K:CountKill(key)
  local e = self:Entry(key)
  if not e or (e.killed and GS:Now() - e.killed < self.C.KILL_SAME) then return false end
  self:Write(key, true, e.note, nil, { kills = math.min(self.C.KILLS_MAX, (e.kills or 0) + 1), killed = GS:Now() })
  return true
end

function K:GuildBounty(by, key) self:PrintGuild(L.BOUNTY_SET:format(by, key, K.Pennies(self.C.BOUNTY_REWARD))) end

K.REMOVERS = { ["Melee Ampere"] = true, ["Shabobs Botten"] = true, ["Ängis Aschenbach"] = true,
  ["Ängis Eisenbach"] = true, ["Ängis Goldbach"] = true, ["Ängis Himmelbach"] = true, ["Ängis Waldbach"] = true }

local function MayRemove(who, e)
  return who ~= nil and (who == K.Owner(e) or K.REMOVERS[who] == true)
end

function K:CanRemove(key)
  local e = self:Entry(key)
  return e ~= nil and MayRemove(GS:PlayerKey(), e)
end

function K:Unmark(key)
  local e = self:Entry(key)
  if not e then return end
  if not self:CanRemove(key) then return self:Print(L.REMOVE_DENIED:format(K.Owner(e) or "?", key)) end
  self:Write(key, false)
  self:Print(L.REMOVED:format(key))
end

function K:Apply(key, incoming)
  if not key or GS:IsMe(key) then return false end
  local store = self:Store()
  local old = store[key]
  if not Newer(incoming, old) then return false end
  if old and old.on and not incoming.on and not MayRemove(incoming.by, old) then return false end
  local e = NewEntry(incoming.t, incoming.by, incoming.on, incoming.note, incoming, old)
  store[key] = e
  self:Changed(key)
  return true, e.on and not (old and old.on)
end

function K:ApplyBounty(key, at, setter, hunted)
  local e = self:Entry(key)
  if not e or GS:IsMe(key) or (e.bounty and e.bounty > at) then return false end
  if not e.bounty or at > e.bounty then
    e.bounty, e.bountyBy, e.hunted = at, setter, hunted
    self:Changed(key)
    return "new"
  end
  if not hunted or (e.hunted and e.hunted <= hunted) then return false end
  e.hunted = hunted
  self:Changed(key)
  return "hunted"
end

function K:Entries()
  local out = {}
  for key, e in pairs(self:Store()) do
    if e.on then
      out[#out + 1] = { key = key, t = e.t, by = e.by, owner = K.Owner(e), note = e.note, place = e.place, class = e.class, race = e.race,
        level = e.level, bounty = e.bounty, bountyBy = e.bountyBy, hunted = e.hunted, kills = e.kills or 0, killed = e.killed }
    end
  end
  table.sort(out, function(a, b)
    if a.t ~= b.t then return a.t > b.t end
    return a.key < b.key
  end)
  return out
end

function K:Since(since, limit)
  local out = {}
  for key, e in pairs(self:Store()) do
    if type(e.t) == "number" and e.t > since then out[#out + 1] = { key = key, e = e } end
  end
  table.sort(out, function(a, b)
    if a.e.t ~= b.e.t then return a.e.t < b.e.t end
    return a.key < b.key
  end)
  local keep = math.min(#out, limit)
  while out[keep + 1] and out[keep + 1].e.t == out[keep].e.t do keep = keep + 1 end
  local more = #out > keep
  for i = #out, keep + 1, -1 do out[i] = nil end
  return out, more
end

local function DropOldest(store, keep)
  local list = {}
  for key, e in pairs(store) do list[#list + 1] = { key = key, t = tonumber(e.t) or 0, on = e.on } end
  table.sort(list, function(a, b)
    if a.on ~= b.on then return not a.on end
    return a.t < b.t
  end)
  for i = 1, #list - keep do store[list[i].key] = nil end
end

function K:Prune()
  local store = self:Store()
  local cutoff = GS:Now() - self.C.TOMBSTONE_DAYS * 86400
  for key, e in pairs(store) do
    if type(e) ~= "table" or type(e.t) ~= "number" or (not e.on and e.t < cutoff) then store[key] = nil end
  end
  DropOldest(store, self.C.MAX_ENTRIES)
end

function K:Count() return #self:Entries() end

function K:OverviewStatus()
  local status = L.OV_STATUS:format(self:Count())
  local purse = self.Hunter and self:Hunter(GS:PlayerKey())
  local pennies = purse and tonumber(purse.pennies) or 0
  if pennies > 0 then return status .. " · " .. K.Pennies(pennies) end
  return status
end

function K:OnLogin()
  self:Prune()
  self:SyncLogin()
  self:HuntLogin()
end

K:SetOptions({
  { type = "header", label = L.HEADER_GUILD },
  { type = "toggle", key = "share", label = L.SETTING_SHARE, tooltip = L.TT_SHARE },
  { type = "toggle", key = "announce", label = L.SETTING_ANNOUNCE },
  { type = "header", label = L.HEADER_ALERT },
  { type = "toggle", key = "banner", label = L.SETTING_BANNER },
  { type = "toggle", key = "sound", label = L.SETTING_SOUND },
  { type = "toggle", key = "focusButton", label = L.SETTING_FOCUS, tooltip = L.TT_FOCUS },
  { type = "toggle", key = "skull", label = L.SETTING_SKULL, tooltip = L.TT_SKULL },
  { type = "range", key = "gapMin", label = L.SETTING_GAP, tooltip = L.TT_GAP, min = 1, max = 30, step = 1,
    format = L.GAP_FORMAT, valueWidth = 60 },
  { type = "header", label = L.HEADER_DEATH },
  { type = "toggle", key = "killers", label = L.SETTING_KILLERS, tooltip = L.TT_KILLERS },
  { type = "toggle", key = "bounties", label = L.SETTING_BOUNTY, tooltip = L.TT_BOUNTY },
})
