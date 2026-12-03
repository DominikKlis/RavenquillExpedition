local ADDON, ns = ...
local GS = ns.GS
local C = GS.CommConst

local heard, onlineSince, intakeHeardAt, askedAbout = {}, {}, {}, {}
local helloAt
local answer = "idle"
local intakeSaid, intakeAnswerDue, intakeCheckDue = false, false, false

local channel = ns.ModuleProto.NewChannel({ name = "core" }, { tag = "V" })
channel:Define("v", { fields = { { "ver", "text", 24 } } })
channel:Define("p", { fields = {} })
channel:Define("q", { fields = {} })
channel:Define("r", { fields = { { "ver", "text", 24 } } })

local intake = ns.ModuleProto.NewRawChannel({ name = "core" }, { prefix = "RQEIntake1", lane = "state" })

local function AnswerIntake()
  if intakeAnswerDue then return end
  intakeAnswerDue = true
  intake:Send(tostring(C.INTAKE_PER_MIN), { onResult = function() intakeAnswerDue = false end })
end

intake:OnMessage(function(sender, text)
  local perMinute, ask = text:match("^(%d+)(%??)$")
  if not perMinute then return end
  intakeHeardAt[sender] = GetTime()
  GS:NotePeerIntake(sender, math.max(tonumber(perMinute), C.LEGACY_INTAKE_PER_MIN))
  if ask == "?" then AnswerIntake() end
end)

local function SayIntake(ask)
  intake:Send(C.INTAKE_PER_MIN .. (ask and "?" or ""), { onResult = function(status)
    if status == "dropped" then C_Timer.After(C.VERSION_RETRY, function() GS:Call(SayIntake, ask) end) end
  end })
end

local function UnaskedIntakes()
  local fresh = false
  GS:IntakeCap(function(key) if not askedAbout[key] then askedAbout[key], fresh = true, true end end)
  return fresh
end

local function AskUnknownIntakes()
  intakeCheckDue = false
  if UnaskedIntakes() then SayIntake(true) end
end

local SendReply
local function ReplyAfter(delay)
  answer = "due"
  C_Timer.After(delay, function() GS:Call(SendReply) end)
end

SendReply = function()
  if answer ~= "due" then return end
  answer = "sending"
  channel:Send("p", {}, { onResult = function(status)
    if status == "dropped" then ReplyAfter(C.VERSION_RETRY) else answer = "idle" end
  end })
end

channel:On("v", function(sender, msg)
  GS:NotePeerVersion(sender, msg.ver)
  if GetTime() - (intakeHeardAt[sender] or -math.huge) > C.REPLY_WINDOW then GS:NotePeerIntake(sender, nil) end
  if answer == "idle" then ReplyAfter(math.random() * C.REPLY_JITTER) end
  GS:Call(ns.GoalHello)
end)

local askedAt, versionAnswerAt, versionAnswerDue

local function SendVersionAnswer()
  versionAnswerDue = false
  channel:Send("r", { ver = GS.version }, { onResult = function(status)
    if status == "dropped" then versionAnswerAt = nil end
  end })
end

channel:On("q", function()
  if not GS.IsRelease(GS.version) or versionAnswerDue then return end
  local now = GetTime()
  if versionAnswerAt and now - versionAnswerAt < C.VERSION_ASK_EVERY then return end
  versionAnswerAt, versionAnswerDue = now, true
  C_Timer.After(math.random() * C.REPLY_JITTER, function() GS:Call(SendVersionAnswer) end)
end)

channel:On("r", function(sender, msg) GS:NotePeerVersion(sender, msg.ver) end)

function GS:RequestVersions()
  local now = GetTime()
  if askedAt and now - askedAt < C.VERSION_ASK_EVERY then return false end
  askedAt = now
  channel:Send("q", {})
  return true
end

local function Announce()
  channel:Send("v", { ver = GS.version }, { onResult = function(status)
    if status == "dropped" then return C_Timer.After(C.VERSION_RETRY, function() GS:Call(Announce) end) end
    answer = "idle"
    if status == "delivered" then helloAt = GetTime() end
  end })
end

function GS:OnLoginPresence()
  if not GS.IsRelease(self.version) then return end
  answer = "sending"
  C_Timer.After(C.VERSION_DELAY + math.random() * C.VERSION_JITTER, function()
    GS:Call(GS.CheckPeerVersions, GS)
    GS:Call(Announce)
  end)
end

function ns.NoteHeard(key)
  if heard[key] then return end
  heard[key] = true
  if not intakeSaid or intakeCheckDue then return end
  intakeCheckDue = true
  C_Timer.After(C.INTAKE_ASK_DELAY, function() GS:Call(AskUnknownIntakes) end)
end

function ns.ForgetPresence() heard, onlineSince, helloAt = {}, {}, nil end

function ns.NoteOnline(roster)
  local now = GetTime()
  for key, e in pairs(roster) do onlineSince[key] = e.online and (onlineSince[key] or now) or nil end
  if GS.loggedIn and not intakeSaid then intakeSaid = true; SayIntake(UnaskedIntakes()) end
end

local INSTANCE_MAPS = { 30, 33, 34, 36, 43, 47, 48, 70, 90, 109, 129, 189, 209, 229, 230, 249, 289, 309, 329, 349,
  389, 409, 429, 469, 489, 509, 529, 531, 533 }
local instanceZones

local function ReadInstanceZones()
  local names, distinct = {}, 0
  for _, map in ipairs(INSTANCE_MAPS) do
    local name = GS.Plain(GS.SafeCall(GetRealZoneText, map), "string")
    if name and name ~= "" and not names[name] then names[name], distinct = true, distinct + 1 end
  end
  return names, distinct
end

local function InstanceZones()
  if instanceZones then return instanceZones end
  local names, distinct = ReadInstanceZones()
  if distinct < 2 then return {} end
  instanceZones = names
  return names
end

function GS:InInstanceZone(key)
  local e = self:RosterEntry(key)
  return (e and e.zone and InstanceZones()[e.zone]) or false
end

function GS:Presence(key)
  if not key then return "unknown" end
  if heard[key] or self:IsMe(key) then return "confirmed" end
  local since = onlineSince[key]
  if not (helloAt and since) then return "unknown" end
  if GetTime() - math.max(helloAt, since) < C.REPLY_WINDOW or self:IsPeer(key) or self:InInstanceZone(key) then
    return "pending"
  end
  return "absent"
end
