local ADDON, ns = ...
local K, L = ns.K, ns.L
local GS = RavenquillExpedition
local SafeCall, Plain = GS.SafeCall, GS.Plain

local C = { KILL_WINDOW = 10, RECAP_DELAY = 1, RECAP_FRESH = 60, NAMEPLATES = 40, RAID_WARNING_SOUND = 8959 }
local W = { lastAlert = {}, recap = 0, races = nil, offers = {}, offerCount = 0 }
local LINK = "RavenquillRabenfutter"
local ALERT_RED = "|cffff3030"
K.watch = W

local function IsPlayerGUID(guid) return type(guid) == "string" and guid:sub(1, 7) == "Player-" end

local function Banner(text)
  if not K.settings.banner then return end
  local info = ChatTypeInfo and ChatTypeInfo.RAID_WARNING
  SafeCall(RaidNotice_AddMessage, RaidWarningFrame, text, info)
end

local function Sound()
  if not K.settings.sound then return end
  SafeCall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or C.RAID_WARNING_SOUND, "Master")
end

local function ColorHex(class)
  local c = class and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
  if type(c) ~= "table" then return end
  if type(c.colorStr) == "string" then return c.colorStr end
  if not (c.r and c.g and c.b) then return end
  local function Byte(v) return math.floor(v * 255 + 0.5) end
  return ("ff%02x%02x%02x"):format(Byte(c.r), Byte(c.g), Byte(c.b))
end

function K.Author(by)
  if type(by) ~= "string" or by == "" then return end
  local member = GS:RosterEntry(by)
  local hex = ColorHex(member and member.class)
  if not hex then return by end
  return "|c" .. hex .. by .. "|r" .. ALERT_RED
end

function K:Alert(key, e)
  local noted = e.note and e.note ~= ""
  local text = noted and L.ALERT_NOTE:format(key, e.note) or L.ALERT:format(key)
  local who = noted and L.KILLER_WHO:format(key, e.note) or key
  local author = K.Author(K.Owner(e))
  if author then
    text = L.ALERT_BY:format(text, author)
    who = L.ALERT_BY:format(who, author)
  end
  if self:Bounty(key) then text = L.ALERT_BOUNTY:format(text, K.Pennies(self.C.BOUNTY_REWARD)) end
  self:Print(ALERT_RED .. L.ALERT_WHERE:format(who) .. "|r")
  Banner(ALERT_RED .. text .. "|r")
  Sound()
end

function K:Seen(key)
  local e = self:Entry(key)
  if not e or GS:IsMe(key) then return false end
  local now = GetTime()
  local gap = (tonumber(self.settings.gapMin) or 5) * 60
  local last = W.lastAlert[key]
  if last and now - last < gap then return false end
  W.lastAlert[key] = now
  self:Alert(key, e)
  return true
end

local function SeenUnit(unit)
  if not GS.Bool(SafeCall(UnitIsPlayer, unit)) then return end
  local key = GS:UnitKey(unit)
  if not (key and K:IsListed(key)) then return end
  K:SawAlive(key, unit)
  K:Learn(key, K.UnitInfo(unit))
  if K:Seen(key) then K:OfferFocus(key, unit) end
end

ns.On("PLAYER_TARGET_CHANGED", function() SeenUnit("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() SeenUnit("mouseover") end)
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) SeenUnit(unit) end)

local function Named(text)
  text = Plain(text, "string")
  if text and text ~= "" then return text end
end

function K.Place()
  local zone = Named(SafeCall(GetRealZoneText)) or Named(SafeCall(GetZoneText))
  local spot = Named(SafeCall(GetSubZoneText))
  if zone and spot and spot ~= zone then return spot .. ", " .. zone end
  return zone or spot
end

local function Stamp(e) return Plain(e.timestamp, "number") or 0 end

local function Newest(events)
  local newest = 0
  for _, e in ipairs(events) do newest = math.max(newest, Stamp(e)) end
  return newest
end

local function NewRecap()
  local R = C_DeathRecap
  if type(R) ~= "table" or not GS.Bool(SafeCall(R.HasRecapEvents)) then return end
  local events = SafeCall(R.GetRecapEvents)
  if type(events) ~= "table" or not events[1] then return end
  local newest = Newest(events)
  if newest <= W.recap then return end
  W.recap = newest
  return events
end

local function PlayerHit(e, me, newest)
  local guid = Plain(e.sourceGUID, "string")
  if not IsPlayerGUID(guid) or guid == me or GS.Bool(e.hideCaster) then return end
  local t = Stamp(e)
  if newest - t <= C.KILL_WINDOW then return t, Plain(e.sourceName, "string"), guid end
end

local function KillerOf(events)
  local me, newest = Plain(SafeCall(UnitGUID, "player"), "string"), Newest(events)
  local best, name, guid = -1, nil, nil
  for _, e in ipairs(events) do
    local t, who, from = PlayerHit(e, me, newest)
    if t and t > best then best, name, guid = t, who, from end
  end
  return newest, GS:NormName(name), guid
end

local function RaceIds()
  if W.races then return W.races end
  W.races = {}
  local get = C_CreatureInfo and C_CreatureInfo.GetRaceInfo
  for id = 1, K.C.RACE_MAX do
    local info = get and SafeCall(get, id)
    local token = type(info) == "table" and Plain(info.clientFileString, "string")
    if token then W.races[token] = id end
  end
  return W.races
end

function K.GUIDInfo(guid)
  local _, class, _, race = SafeCall(GetPlayerInfoByGUID, guid)
  race = Plain(race, "string")
  return K.CleanInfo({ class = class, race = race and RaceIds()[race] })
end

local VISIBLE = { "target", "focus", "mouseover", "targettarget" }
local IN_SIGHT = { "target", "focus", "mouseover", "targettarget", "party1target", "party2target", "party3target",
  "party4target" }
for i = 1, C.NAMEPLATES do IN_SIGHT[#IN_SIGHT + 1] = "nameplate" .. i end
K.IN_SIGHT = IN_SIGHT

function K.UnitByGUID(guid)
  for _, unit in ipairs(VISIBLE) do
    if Plain(SafeCall(UnitGUID, unit), "string") == guid then return unit end
  end
  for i = 1, C.NAMEPLATES do
    local unit = "nameplate" .. i
    if Plain(SafeCall(UnitGUID, unit), "string") == guid then return unit end
  end
end

function K.KillerInfo(guid)
  local info = K.GUIDInfo(guid)
  local unit = K.UnitByGUID(guid)
  if not unit then return info end
  local seen = K.UnitInfo(unit)
  for f, v in pairs(info) do seen[f] = seen[f] or v end
  return seen
end

local function Why(msg) GS:Trace("rf.death", msg) end

local function Shown(v)
  if GS.IsSecret(v) then return "<secret>" end
  return tostring(v)
end

local function RecapEvent(i, e)
  return ("event %d: %s %s %s%s"):format(i, Shown(e.timestamp), Shown(e.sourceName), Shown(e.sourceGUID),
    GS.Bool(e.hideCaster) and " hidden" or "")
end

local function TraceRecap(events)
  Why(("recap of %.1f, now %d, %d events"):format(W.recap, GS:Now(), #events))
  for i, e in ipairs(events) do Why(RecapEvent(i, e)) end
end

local function SkipReason(key, newest)
  if not key then return "no player hit in the last seconds" end
  if GS:Now() - newest > C.RECAP_FRESH then return "recap too old" end
  if GS:IsMe(key) then return "killed by myself" end
  if GS:IsGuildMember(key) then return "killer is in the guild" end
end

function K:ReadRecap()
  local events = NewRecap()
  if not events then return Why(("no new death recap since the one of %.1f"):format(W.recap)) end
  local newest, key, guid = KillerOf(events)
  TraceRecap(events)
  local skip = SkipReason(key, newest)
  if skip then return Why("skip: " .. skip) end
  Why("killer: " .. key)
  local info = K.KillerInfo(guid)
  if not self:IsListed(key) then
    info.place = K.Place()
    return self:OfferKiller(key, info, L.NOTE_KILLED)
  end
  self:Learn(key, info)
  local links = self:OfferLinks(key, info, L.NOTE_KILLED)
  local text = L.KILLED_BY_LISTED:format(key)
  self:Print(links ~= "" and text .. " " .. links or text)
end

local function Described(key, info)
  local Page = K.PageView
  local level = info.level and tostring(info.level)
  local who = Page and Page.Who(info) or ""
  local text = level and (who ~= "" and level .. " " .. who or level) or who
  if text == "" then return key end
  return L.KILLER_WHO:format(key, text)
end

local function Link(id, label, kind)
  return ("|cff71d5ff|Haddon:%s:%d%s|h[%s]|h|r"):format(LINK, id, kind and ":" .. kind or "", label)
end

function K:OfferLinks(key, info, note)
  W.offerCount = W.offerCount + 1
  local id = W.offerCount
  W.offers[id] = { key = key, info = info, note = note, taken = {} }
  local links = {}
  if self.settings.killers and not self:IsListed(key) then links[#links + 1] = Link(id, L.LINK_ADD) end
  if self.settings.bounties and not self:Bounty(key) then links[#links + 1] = Link(id, L.LINK_BOUNTY, "b") end
  return table.concat(links, " ")
end

function K:OfferKiller(key, info, note)
  local links = self:OfferLinks(key, info, note)
  if links ~= "" then self:Print(L.KILLED_BY_OFFER:format(Described(key, info), links)) end
end

local function ParseLink(link)
  if type(link) ~= "string" then return end
  local id = link:match("^addon:" .. LINK .. ":(%d+)$")
  if id then return tonumber(id), "list" end
  id = link:match("^addon:" .. LINK .. ":(%d+):b$")
  if id then return tonumber(id), "bounty" end
end

function K:TakeOffer(link)
  local id, kind = ParseLink(link)
  local offer = id and W.offers[id]
  if not offer or offer.taken[kind] then return false end
  offer.taken[kind] = true
  if kind == "bounty" then return self:SetBounty(offer.key, offer.note, offer.info) ~= nil end
  if self:IsListed(offer.key) then
    self:Print(L.OFFER_GONE:format(offer.key))
    return false
  end
  self:Mark(offer.key, offer.note, offer.info)
  return true
end

if type(EventRegistry) == "table" and EventRegistry.RegisterCallback then
  EventRegistry:RegisterCallback("SetItemRef", function(_, link) GS:Call(K.TakeOffer, K, link) end, K)
end

function K:OnDeath()
  if not (self.settings.killers or self.settings.bounties) then return Why("skip: killer offers are off") end
  if GS:InInstance() then return Why("skip: in an instance") end
  self:After(C.RECAP_DELAY, self.ReadRecap)
end

ns.On("PLAYER_DEAD", function() K:OnDeath() end)
