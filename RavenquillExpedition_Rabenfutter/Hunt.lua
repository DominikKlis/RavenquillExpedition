local ADDON, ns = ...
local K, L = ns.K, ns.L
local GS = RavenquillExpedition
local Plain = GS.Plain

local C = { CLAIM_WINDOW = 120, SEND_AFTER = 60, ALIVE_FRESH = 300, RETRY_EVERY = 1, RETRY_FOR = 16, FRESHEN_EVERY = 10,
  AURA_MAX = 40 }
local H = { due = false, sentT = nil, alive = {}, pending = {}, looping = false, freshening = false }
K.hunt = H
K.RANKS = { { 50, "RANK_RAVEN" }, { 10, "RANK_HUNTER" }, { 1, "RANK_TRACKER" } }

function K.HunterTitle(hunts)
  hunts = tonumber(hunts) or 0
  for _, rank in ipairs(K.RANKS) do
    if hunts >= rank[1] then return L[rank[2]] end
  end
end

K.SPIRIT = { [27827] = true }

local function Why(msg) GS:Trace("rf.hunt", msg) end

local function Field(t, k) return t[k] end

local function BuffSpell(unit, i)
  local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
  if get then
    local aura = GS.SafeCall(get, unit, i, "HELPFUL")
    if aura == nil then return false end
    if type(aura) ~= "table" or GS.IsSecret(aura) then return 0 end
    return GS.Plain(GS.SafeCall(Field, aura, "spellId"), "number") or 0
  end
  local name, _, _, _, _, _, _, _, _, id = GS.SafeCall(UnitBuff, unit, i)
  if name == nil then return false end
  return GS.Plain(id, "number") or 0
end

local function InSpirit(unit)
  for i = 1, C.AURA_MAX do
    local id = BuffSpell(unit, i)
    if not id then return false end
    if K.SPIRIT[id] then return true end
  end
  return false
end

local function Dead(unit) return GS.Bool(GS.SafeCall(UnitIsDeadOrGhost, unit)) or InSpirit(unit) end

function K:SawAlive(key, unit)
  if not Dead(unit) then H.alive[key] = GetTime() end
end

function K.HonorAmount(text)
  text = Plain(text, "string")
  return text and tonumber(text:match("(%d+)")) or 0
end

local function Claims() return K:GuildStore("claims") end

local function AcceptPurse(key, m)
  if m.by ~= key then return nil end
  return { by = key, t = m.t, pennies = tonumber(m.pennies) or 0, hunts = tonumber(m.hunts) or 0, prey = m.prey }
end

local purses = K:NewSyncedStore({ tag = "RH", version = 1, store = "hunters", key = "who",
  fields = { { "who", "key" }, { "by", "key" }, { "t", "time" }, { "pennies", "int", 0, K.C.PURSE_MAX },
    { "hunts", "int", 0, K.C.PURSE_MAX }, { "prey", "key", opt = true }, { "re", "key", opt = true } },
  accept = AcceptPurse, enabled = function() return K.settings.share end,
  onChange = function(key, purse, old, _, relayed) K:HeardPurse(key, purse, old, relayed) end })

function K:Hunter(key) return purses:Get(key) end

local function Say(text)
  if K.settings.share and GS:GuildKey() then return K:PrintGuild(text) end
  K:Print(text)
end

local function Earn(pennies, hunts)
  local me = GS:PlayerKey()
  local old = K:Hunter(me) or { pennies = 0, hunts = 0, t = 0 }
  local now = GS:Now()
  local purse = { by = me, pennies = math.min(K.C.PURSE_MAX, (old.pennies or 0) + pennies),
    hunts = math.min(K.C.PURSE_MAX, (old.hunts or 0) + hunts), t = (old.t or 0) >= now and old.t + 1 or now }
  purses:All()[me] = purse
  return purse, old
end

function K:SharePurse(prey)
  local me = GS:PlayerKey()
  local purse = self:Hunter(me)
  if not purse or not GS:GuildKey() then return end
  if not prey and H.sentT == purse.t then return end
  H.sentT = purse.t
  if prey then purse.prey = prey end
  purses:Share(me)
end

local function SendLater()
  if H.due then return end
  H.due = true
  K:After(C.SEND_AFTER, function()
    H.due = false
    K:SharePurse()
  end)
end

local function Claimable(key, e)
  if not K:BountyLive(e) or K.Withdrawn(e) then return false end
  if e.hunted and GS:Now() - e.hunted > C.CLAIM_WINDOW then return false end
  return Claims()[key] ~= e.bounty
end

local function AnnounceTitle(who, before, after)
  local title = K.HunterTitle(after)
  if title and title ~= K.HunterTitle(before) then return L.TITLE_EARNED:format(who, title) end
end

local function Claim(key, e, purse, old)
  Claims()[key] = e.bounty
  K:Write(key, true, e.note, nil, { bounty = e.bounty, bountyBy = e.bountyBy, hunted = e.hunted or GS:Now() })
  local me = GS:PlayerKey()
  Say(L.BOUNTY_CLAIMED:format(me, key, K.Pennies(K.C.BOUNTY_REWARD)))
  local title = AnnounceTitle(me, old.hunts, purse.hunts)
  if title then Say(title) end
  K:SharePurse(key)
end

local function Miss(key, unit)
  local alive = H.alive[key]
  if not alive then return "never seen alive" end
  local ago = GetTime() - alive
  if ago > C.ALIVE_FRESH then return ("last seen alive %d s ago"):format(math.floor(ago)) end
  if not Dead(unit) then return "not dead" end
end

local function BountyUnit(unit)
  local key = GS.Bool(GS.SafeCall(UnitIsPlayer, unit)) and GS:UnitKey(unit)
  if key and not GS:IsMe(key) then return key end
end

local function Countable(_, e)
  return e ~= nil and not (e.killed and GS:Now() - e.killed < K.C.KILL_SAME)
end

local function Fallen(wanted, trace)
  local seen = false
  for _, unit in ipairs(K.IN_SIGHT) do
    local key = BountyUnit(unit)
    if key and wanted(key, K:Entry(key)) then
      local miss = Miss(key, unit)
      if not miss then return key end
      seen = true
      if trace then Why(("%s as %s: %s"):format(key, unit, miss)) end
    end
  end
  if trace and not seen then Why("no bounty target in sight") end
end

local function FallenBountyTarget(trace) return Fallen(Claimable, trace) end

local function CountFallen()
  local key = Fallen(Countable, false)
  return key ~= nil and K:CountKill(key)
end

local function LateClaim(since)
  CountFallen()
  local key = FallenBountyTarget(false)
  if not key then return false end
  Why(("claim %d s after the honor message: %s"):format(math.floor(GetTime() - since), key))
  local purse, old = Earn(K.C.BOUNTY_REWARD, 1)
  Claim(key, K:Entry(key), purse, old)
  return true
end

local Loop

local function Retry()
  H.looping = false
  local open = H.pending
  if GS:InInstance() then
    H.pending = {}
    return
  end
  while open[1] and GetTime() - open[1] >= C.RETRY_FOR do
    table.remove(open, 1)
    Why("no bounty for a kill, after looking again for " .. C.RETRY_FOR .. " s:")
    FallenBountyTarget(true)
  end
  while open[1] and LateClaim(open[1]) do table.remove(open, 1) end
  if open[1] then Loop() end
end

Loop = function()
  if H.looping then return end
  H.looping = true
  K:After(C.RETRY_EVERY, Retry)
end

local function LookAgain()
  H.pending[#H.pending + 1] = GetTime()
  Loop()
end

function K:HonorKill(text)
  if GS:InInstance() or K.HonorAmount(text) <= 0 then return end
  CountFallen()
  Why("honor message, looking for a fallen bounty target:")
  local key = FallenBountyTarget(true)
  local purse, old = Earn(1 + (key and self.C.BOUNTY_REWARD or 0), key and 1 or 0)
  self:Print(L.PENNY_KILL:format(K.Pennies(1), K.Pennies(purse.pennies)))
  if key then
    Why("claim at the honor message: " .. key)
    return Claim(key, self:Entry(key), purse, old)
  end
  SendLater()
  LookAgain()
end

local function Freshen()
  for _, unit in ipairs(K.IN_SIGHT) do
    local key = BountyUnit(unit)
    if key and K:IsListed(key) then K:SawAlive(key, unit) end
  end
end

function K:HeardPurse(who, purse, old, relayed)
  if relayed or not purse.prey or not self.settings.announce then return end
  self:PrintGuild(L.BOUNTY_CLAIMED:format(who, purse.prey, K.Pennies(self.C.BOUNTY_REWARD)))
  local title = AnnounceTitle(who, old and old.hunts or purse.hunts - 1, purse.hunts)
  if title then self:PrintGuild(title) end
end

function K:Hunters()
  local out = {}
  for key, purse in pairs(purses:All()) do
    if type(purse) == "table" then
      out[#out + 1] = { key = key, hunts = tonumber(purse.hunts) or 0, pennies = tonumber(purse.pennies) or 0 }
    end
  end
  table.sort(out, function(a, b)
    if a.hunts ~= b.hunts then return a.hunts > b.hunts end
    if a.pennies ~= b.pennies then return a.pennies > b.pennies end
    return a.key < b.key
  end)
  return out
end

function K:OpenBounties()
  local out = {}
  for _, e in ipairs(self:Entries()) do
    if self:Bounty(e.key) then out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if a.bounty ~= b.bounty then return a.bounty > b.bounty end
    return a.key < b.key
  end)
  return out
end

local function Hunts(n)
  if n == 1 then return L.HUNTS_ONE end
  return L.HUNTS:format(n)
end

function K.PurseLine(purse)
  if type(purse) ~= "table" then return end
  local hunts, pennies = tonumber(purse.hunts) or 0, K.Pennies(tonumber(purse.pennies) or 0)
  local title = K.HunterTitle(hunts)
  if not title then return pennies end
  return table.concat({ title, Hunts(hunts), pennies }, " · ")
end

function K:TooltipLine(key)
  if self:Bounty(key) then return L.TIP_BOUNTY_SHORT:format(K.Pennies(self.C.BOUNTY_REWARD)) end
  return K.PurseLine(self:Hunter(key))
end

local function OnUnitTooltip(tooltip)
  if type(tooltip) ~= "table" or type(tooltip.GetUnit) ~= "function" then return end
  local _, unit = GS.SafeCall(tooltip.GetUnit, tooltip)
  unit = Plain(unit, "string")
  if not unit or not GS.Bool(GS.SafeCall(UnitIsPlayer, unit)) then return end
  local line = K:TooltipLine(GS:UnitKey(unit))
  if line then tooltip:AddLine(line, 1, 0.82, 0) end
end

local function HookTooltips()
  local processor = TooltipDataProcessor
  local kinds = Enum and Enum.TooltipDataType
  if type(processor) == "table" and processor.AddTooltipPostCall and kinds and kinds.Unit then
    return processor.AddTooltipPostCall(kinds.Unit, function(tooltip) GS:Call(OnUnitTooltip, tooltip) end)
  end
  if GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetUnit", function(tooltip) GS:Call(OnUnitTooltip, tooltip) end)
  end
end

HookTooltips()

function K:HuntLogin()
  if not H.freshening then
    H.freshening = true
    self:Every(C.FRESHEN_EVERY, Freshen)
  end
end

ns.On("CHAT_MSG_COMBAT_HONOR_GAIN", function(text) K:HonorKill(text) end)
