local ADDON, ns = ...
local GS = RavenquillExpedition
local H = ns.H
local SafeCall, Plain, IsSecret = GS.SafeCall, GS.Plain, GS.IsSecret
local Own, Act, MyLevel, Diag = ns.Own, ns.Act, ns.MyLevel, ns.Diag

H.EPIC_MOUNT_SPEED = 13
H.MOUNT_MIN_SPEED = 7.5
H.MOUNT_TIER_LEVEL = { 40, 60 }
H.REP_MILESTONE = 8
H.SKILL_TOP = 300
H.DUEL_SESSION = 7200
H.DUEL_SCORE_MAX = 999
H.PVP_RANK_FACTION = 2800
H.PVP_HK_MILESTONES = { 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000, 50000, 100000 }

local function Store(key)
  local t = H.cdb[key]
  if type(t) ~= "table" then t = {}; H.cdb[key] = t end
  return t
end

local function Report(k, fields, highlight)
  if highlight then H:Add(Own(k, fields), "self") else H:Activity(Act(k, fields)) end
end

local patterns = {}
local function Match(text, global)
  local p = patterns[global]
  if p == nil then
    p = GS.FormatToPattern(_G[global]) or false
    patterns[global] = p
  end
  if p then return text:match(p) end
end

local function FactionStanding(R, i)
  local f = SafeCall(R.GetFactionDataByIndex, i)
  if type(f) ~= "table" or IsSecret(f) or Plain(f.isHeader) then return end
  return Plain(f.name, "string"), Plain(f.reaction, "number")
end

local function CurrentStandings()
  local R = C_Reputation
  local n = R and Plain(SafeCall(R.GetNumFactions), "number") or 0
  if n == 0 then return end
  local out = {}
  for i = 1, n do
    local name, standing = FactionStanding(R, i)
    if name and standing then out[name] = standing end
  end
  return out
end

local function PvpRankTitle(rank)
  local first = Enum and Enum.PvPRanks and Plain(Enum.PvPRanks.Rank_1, "number")
  if not first then return end
  local side = Plain(SafeCall(UnitFactionGroup, "player"), "string") == "Alliance" and 1 or 0
  local key = ("PVP_RANK_%d_%d"):format(first + rank - 1, side)
  return Plain(SafeCall(GetText, key, Plain(SafeCall(UnitSex, "player"), "number")), "string")
end

local function CurrentPvpRank()
  local info = C_MajorFactions and SafeCall(C_MajorFactions.GetMajorFactionProgressionInfo, H.PVP_RANK_FACTION)
  if type(info) ~= "table" or IsSecret(info) then return end
  local rank = Plain(info.renownLevel, "number")
  if not rank then return end
  if rank <= 0 then return 0 end
  return rank, PvpRankTitle(rank)
end

local function CheckPvpRank()
  local number, name = CurrentPvpRank()
  if not number then return end
  local had = H.cdb.pvpRank
  if had ~= nil and number <= had then return end
  H.cdb.pvpRank = number
  if had ~= nil then Report("pvp", { pk = "rank", pr = number, name = name }, true) end
end

local function CrossedMilestone(had, now)
  local reached
  for _, m in ipairs(H.PVP_HK_MILESTONES) do
    if m > had and m <= now then reached = m end
  end
  return reached
end

local function CheckPvpKills()
  local fn = rawget(_G, "GetPVPLifetimeStats")
  local hk = type(fn) == "function" and Plain(SafeCall(fn), "number")
  if not hk then return end
  hk = math.floor(hk)
  local had = H.cdb.pvpHK
  if had == nil then H.cdb.pvpHK = hk return end
  if hk <= had then return end
  local m = CrossedMilestone(had, hk)
  H.cdb.pvpHK = hk
  if m then Report("pvp", { pk = "hk", pr = m }, true) end
end

local mountRecordMadeNow = false

function H:SeedMilestones()
  if type(self.cdb.mount) ~= "table" then
    self.cdb.mount = { tier = 0, base = MyLevel() or 99 }
    mountRecordMadeNow = true
  end
  if type(self.cdb.reps) ~= "table" then self.cdb.reps = CurrentStandings() end
  CheckPvpRank()
  CheckPvpKills()
end

function H:EndMountSeeding()
  local rec = self.cdb.mount
  if rec and not mountRecordMadeNow then rec.base = nil end
end

local function MountTier()
  if not Plain(SafeCall(IsMounted)) or Plain(SafeCall(UnitOnTaxi, "player")) or GS:InInstance() then return end
  local _, run = SafeCall(GetUnitSpeed, "player")
  run = Plain(run, "number")
  if not run or run <= H.MOUNT_MIN_SPEED then return end
  return run >= H.EPIC_MOUNT_SPEED and 2 or 1
end

local function CheckMount()
  local rec = H.cdb.mount
  local tier = MountTier()
  if not tier or tier <= rec.tier then return end
  local seeding = rec.tier == 0 and (rec.base or 0) >= H.MOUNT_TIER_LEVEL[tier]
  rec.tier = tier
  Report("mount", { epic = tier == 2 or nil }, not seeding)
end

local mountArmed = false
local function OnAura(unit)
  if unit ~= "player" or mountArmed or H.cdb.mount.tier >= 2 then return end
  mountArmed = true
  C_Timer.After(1, function() mountArmed = false; GS:Call(CheckMount) end)
end

local standings
local function StandingOf(label)
  if not standings then
    standings = {}
    for i = 1, 8 do
      for _, suffix in ipairs({ "", "_FEMALE" }) do
        local text = Plain(_G["FACTION_STANDING_LABEL" .. i .. suffix], "string")
        if text then standings[text] = i end
      end
    end
  end
  return standings[label]
end

local function OnStanding(text)
  local a, b = Match(text, "FACTION_STANDING_CHANGED")
  if not a then return false end
  local standing, faction = StandingOf(a), b
  if not standing then standing, faction = StandingOf(b), a end
  if not standing or standing < H.REP_MILESTONE then return true end
  local reps = Store("reps")
  if standing <= (reps[faction] or 0) then return true end
  reps[faction] = standing
  Report("rep", { st = standing, fac = faction }, true)
  return true
end

local function WinnerFirst(global)
  local f = Plain(_G[global], "string") or ""
  local one, two = f:find("%%1%$s"), f:find("%%2%$s")
  return not (one and two and two < one)
end

local function Series(foe, now)
  local all = Store("duelSeries")
  local s = all[foe]
  if type(s) ~= "table" or now - (tonumber(s.at) or 0) > H.DUEL_SESSION then
    s = { w = 0, l = 0 }
    all[foe] = s
  end
  s.at = now
  return s
end

local function DuelEnded(winner, loser)
  local me = GS:PlayerKey()
  local won = winner == me
  local foe = won and loser or winner
  if not (won or loser == me) or GS:IsGuildMember(foe) ~= true then return end
  local s = Series(foe, GS:Now())
  if not won then s.l = math.min(s.l + 1, H.DUEL_SCORE_MAX) return end
  s.w = math.min(s.w + 1, H.DUEL_SCORE_MAX)
  Report("duel", { foe = foe, w = s.w, l = s.l }, true)
end

local function OnDuel(text)
  for _, global in ipairs({ "DUEL_WINNER_KNOCKOUT", "DUEL_WINNER", "DUEL_WINNER_RETREAT" }) do
    local a, b = Match(text, global)
    if a and b then
      local swap = not WinnerFirst(global)
      if swap then a, b = b, a end
      GS:Trace("hl.duel", ("%s swap=%s winner=%s loser=%s: %s"):format(global, tostring(swap), a, b, text))
      return DuelEnded(GS:NormName(a), GS:NormName(b))
    end
  end
  if text:find("[Dd]uel") then GS:Trace("hl.duel", "no pattern: " .. text) end
end

local function OnSystem(text)
  text = Plain(text, "string")
  if not text or OnStanding(text) then return end
  OnDuel(text)
end

local PROFESSION_SLOTS = 6

local function IsProfession(name)
  local slots = { SafeCall(GetProfessions) }
  for i = 1, PROFESSION_SLOTS do
    local index = Plain(slots[i], "number")
    if index and Plain(SafeCall(GetProfessionInfo, index), "string") == name then return true end
  end
  return false
end

local function OnSkill(text)
  text = Plain(text, "string")
  local name, rank = Match(text or "", "SKILL_RANK_UP")
  rank = tonumber(rank)
  if rank ~= H.SKILL_TOP or not IsProfession(name) then return end
  local skills = Store("skills")
  if (skills[name] or 0) >= rank then return end
  skills[name] = rank
  Report("skill", { skill = name, rank = rank }, true)
end

local HANDLERS = {
  UNIT_AURA = OnAura,
  CHAT_MSG_SYSTEM = OnSystem,
  CHAT_MSG_COMBAT_FACTION_CHANGE = OnSystem,
  CHAT_MSG_SKILL = OnSkill,
  PLAYER_PVP_RANK_CHANGED = CheckPvpRank,
  MAJOR_FACTION_RENOWN_LEVEL_CHANGED = CheckPvpRank,
  PLAYER_PVP_KILLS_CHANGED = CheckPvpKills,
  CHAT_MSG_COMBAT_HONOR_GAIN = CheckPvpKills,
}
local NOISY = { UNIT_AURA = true, CHAT_MSG_SYSTEM = true, CHAT_MSG_COMBAT_HONOR_GAIN = true }

for event, handle in pairs(HANDLERS) do
  H:RegisterEvent(event, function(_, ...)
    if not (H.db and H.cdb.mount) then return end
    if not NOISY[event] then Diag(event, ...) end
    handle(...)
  end)
end
