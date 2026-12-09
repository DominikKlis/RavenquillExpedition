local ADDON, ns = ...
local K, L = ns.K, ns.L
local GS = RavenquillExpedition
local Plain = GS.Plain

local C = { CLAIM_WINDOW = 120, SEND_AFTER = 60, LOGIN_DELAY = 40, LOGIN_JITTER = 20, ALIVE_FRESH = 300 }
local H = { due = false, sentT = nil, alive = {} }
K.hunt = H
K.RANKS = { { 50, "RANK_RAVEN" }, { 10, "RANK_HUNTER" }, { 1, "RANK_TRACKER" } }

function K.HunterTitle(hunts)
  hunts = tonumber(hunts) or 0
  for _, rank in ipairs(K.RANKS) do
    if hunts >= rank[1] then return L[rank[2]] end
  end
end

local function Dead(unit) return GS.Bool(GS.SafeCall(UnitIsDeadOrGhost, unit)) end

function K:SawAlive(key, unit)
  if not Dead(unit) then H.alive[key] = GetTime() end
end

function K.HonorAmount(text)
  text = Plain(text, "string")
  return text and tonumber(text:match("(%d+)")) or 0
end

local function Purses() return K:GuildStore("hunters") end
local function Claims() return K:GuildStore("claims") end

function K:Hunter(key)
  local purse = key and Purses()[key]
  if type(purse) == "table" then return purse end
end

local function Say(text)
  if K.settings.share and GS:GuildKey() then return K:PrintGuild(text) end
  K:Print(text)
end

local function Earn(pennies, hunts)
  local me = GS:PlayerKey()
  local old = K:Hunter(me) or { pennies = 0, hunts = 0, t = 0 }
  local now = GS:Now()
  local purse = { pennies = math.min(K.C.PURSE_MAX, (old.pennies or 0) + pennies),
    hunts = math.min(K.C.PURSE_MAX, (old.hunts or 0) + hunts), t = (old.t or 0) >= now and old.t + 1 or now }
  Purses()[me] = purse
  return purse, old
end

function K:SharePurse(prey)
  local me = GS:PlayerKey()
  local purse = self:Hunter(me)
  if not purse or not self.settings.share or not GS:GuildKey() then return end
  if not prey and H.sentT == purse.t then return end
  H.sentT = purse.t
  self:SendPurse(me, purse, prey)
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
  if not K:BountyLive(e) then return false end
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

local function JustFell(key, unit)
  local alive = H.alive[key]
  return alive and GetTime() - alive <= C.ALIVE_FRESH and Dead(unit)
end

local function FallenBountyTarget()
  for _, unit in ipairs(K.IN_SIGHT) do
    local key = GS.Bool(GS.SafeCall(UnitIsPlayer, unit)) and GS:UnitKey(unit)
    if key and not GS:IsMe(key) and Claimable(key, K:Entry(key)) and JustFell(key, unit) then return key end
  end
end

function K:HonorKill(text)
  if GS:InInstance() or K.HonorAmount(text) <= 0 then return end
  local key = FallenBountyTarget()
  local purse, old = Earn(1 + (key and self.C.BOUNTY_REWARD or 0), key and 1 or 0)
  self:Print(L.PENNY_KILL:format(K.Pennies(1), K.Pennies(purse.pennies)))
  if key then return Claim(key, self:Entry(key), purse, old) end
  SendLater()
end

function K:HeardPurse(m)
  local old = self:Hunter(m.who)
  if old and (old.t or 0) >= m.t then return end
  Purses()[m.who] = { pennies = m.pennies, hunts = m.hunts, t = m.t }
  if not m.prey or not self.settings.announce then return end
  self:PrintGuild(L.BOUNTY_CLAIMED:format(m.who, m.prey, K.Pennies(self.C.BOUNTY_REWARD)))
  local title = AnnounceTitle(m.who, old and old.hunts or m.hunts - 1, m.hunts)
  if title then self:PrintGuild(title) end
end

function K:Hunters()
  local out = {}
  for key, purse in pairs(Purses()) do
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
  self:After(C.LOGIN_DELAY + math.random(0, C.LOGIN_JITTER), function()
    H.sentT = nil
    self:SharePurse()
  end)
end

ns.On("CHAT_MSG_COMBAT_HONOR_GAIN", function(text) K:HonorKill(text) end)
