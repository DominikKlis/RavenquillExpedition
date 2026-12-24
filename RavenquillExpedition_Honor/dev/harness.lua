local HERE = (arg[0]:gsub("[^/\\]*$", ""))
local function LoadKit(dir)
  for _ = 1, 4 do
    local path = dir .. "RavenquillExpedition/dev/testkit.lua"
    local f = io.open(path, "rb")
    if f then f:close(); return dofile(path) end
    dir = dir .. "../"
  end
  error("RavenquillExpedition/dev/testkit.lua not found above " .. HERE)
end
local Kit = LoadKit(HERE .. "../")
local check, section = Kit.check, Kit.section

local RANK_TITLES = {
  [1] = { [1] = "Private", [0] = "Scout" },
  [2] = { [1] = "Corporal", [0] = "Grunt" },
  [3] = { [1] = "Sergeant", [0] = "Sergeant" },
  [5] = { [1] = "Sergeant Major", [0] = "First Sergeant" },
}

local function At(day, hour, min)
  return os.time({ year = 2026, month = 11, day = day, hour = hour or 12, min = min or 0, sec = 0 })
end

local WED_START = At(18, 0, 0)
local FRI_NOON = At(20, 12, 0)
local SUN_NOON = At(22, 12, 0)

local function PvpSetup(opts)
  opts = opts or {}
  return function(env, c)
    c.pvpRank = opts.rank or 0
    c.pvpTotal = opts.total or 0
    c.pvpToday = opts.today or 0
    c.pvpYesterday = opts.yesterday or 0
    c.weekStart = opts.weekStart or WED_START
    c.faction = opts.faction or "Alliance"
    c.sounds = {}
    env.RAID_CLASS_COLORS = {
      WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
      ROGUE = { r = 1, g = 0.96, b = 0.41 },
      SHAMAN = { r = 0, g = 0.44, b = 0.87 },
    }
    env.Enum = { PvPRanks = { Rank_1 = 5 } }
    env.C_MajorFactions = {
      GetMajorFactionProgressionInfo = function(id)
        if id == 2800 then return { renownLevel = c.pvpRank } end
      end,
    }
    env.C_DateAndTime = {
      GetWeeklyResetStartTime = function() return c.weekStart end,
    }
    env.UnitFactionGroup = function() return c.faction end
    env.UnitSex = function() return 2 end
    env.GetText = function(key)
      local r, side = key:match("^PVP_RANK_(%d+)_(%d+)$")
      local idx = r and (tonumber(r) - 4)
      return idx and RANK_TITLES[idx] and RANK_TITLES[idx][tonumber(side)] or nil
    end
    env.GetPVPLifetimeStats = function() return c.pvpTotal, 0, 0 end
    env.GetPVPSessionStats = function() return c.pvpToday, 0 end
    env.GetPVPYesterdayStats = function() return c.pvpYesterday, 0, 0 end
    env.PlaySound = function(kit) c.sounds[#c.sounds + 1] = kit end
    env.GameTooltip_Hide = function() env.GameTooltip.lines = {} end
    env.C_Item = { GetItemInfo = function() end, GetDetailedItemLevelInfo = function() end, RequestLoadItemDataByID = function() end }
    env.C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() end }
    env.NUM_BAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS, env.NUM_BANKBAGSLOTS, env.BANK_CONTAINER = 4, 4, 6, -1
    env.GetInventoryItemLink = function() end
    env.C_QuestLog = { GetNumQuestLogEntries = function() return 0 end }
  end
end

local sched = Kit.Scheduler({ start = 0 })
local bus = Kit.Bus(sched)
local anna = Kit.Client(sched, bus, "Anna Stone", {
  locale = "enUS", class = "WARRIOR", level = 60, epoch = FRI_NOON, random = Kit.Random(11),
  addons = { "RavenquillExpedition_Honor" },
  setup = PvpSetup({ rank = 3, total = 120, today = 10, yesterday = 15, faction = "Alliance" }),
})
local bert = Kit.Client(sched, bus, "Bert Hill", {
  locale = "deDE", class = "ROGUE", level = 58, epoch = FRI_NOON, random = Kit.Random(22),
  addons = { "RavenquillExpedition_Honor" },
  setup = PvpSetup({ rank = 5, total = 240, today = 30, yesterday = 20, faction = "Horde" }),
})
anna.login(); bert.login()
sched:advance(120)

local PA, PB = anna.module("Honor"), bert.module("Honor")

section("Module registration, locale, and options")
check(PA ~= nil and PA.L.TITLE == "Hall of Honor" and PB.L.TITLE == "Ehrenhalle", "English and German titles")
check(PA:Option("share").get() == true, "share default enabled")
check(PA.ReadPvpRank() == 3 and PA.RankTitle(3) == "Sergeant" and PA.RankTitle(0) == "Unranked",
  "Alliance rank reading and unranked fallback")
check(PB.ReadPvpRank() == 5 and PB.RankTitle(5) == "First Sergeant",
  "Horde rank reading from C_MajorFactions and Enum.PvPRanks")
check(PA:OverviewStatus() == "2 in hall · 75 HKs this week", "overview status sums weekly HKs: " .. PA:OverviewStatus())

section("Weekly HK seeding, relog idempotence, debounced rapid kills, and anti-spoofing")
local ownA = PA.store:Get("Anna Stone")
check(ownA.rank == 3 and ownA.wk == 25 and ownA.hk == 120 and ownA.ws == WED_START,
  "mid-week seed uses today + yesterday (10 + 15 = 25)")
check(PA:RecordOwn(true) == false, "unchanged stats on relog do not rewrite or resend")

local sentBefore = #anna.sent
anna.pvpTotal, anna.pvpToday = 121, 11
anna.fire("PLAYER_PVP_KILLS_CHANGED")
anna.pvpTotal, anna.pvpToday = 122, 12
anna.fire("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 15 honor points.")
anna.pvpTotal, anna.pvpToday = 123, 13
anna.fire("PLAYER_PVP_KILLS_CHANGED")
check(#anna.sent == sentBefore, "rapid kills debounce before SEND_AFTER")
sched:advance(PA.C.SEND_AFTER + 10)
check(#anna.sent == sentBefore + 1, "debounced rapid kills send one combined update")
local bertView = PB.store:Get("Anna Stone")
check(bertView and bertView.wk == 28 and bertView.hk == 123, "Bert receives Anna's updated weekly and total HKs")

local fakeStore = PA.store
local spoofed = fakeStore:Apply("Bert Hill", { who = "Bert Hill", by = "Anna Stone", t = bertView.t + 100,
  rank = 14, wk = 999, hk = 9999, ws = WED_START }, "Anna Stone", false)
check(spoofed == nil and PA.store:Get("Bert Hill").rank == 5, "spoofed record with m.by ~= key is rejected")

section("Late joiner catch-up and weekly reset")
local cora = Kit.Client(sched, bus, "Cora Vale", {
  locale = "enUS", class = "SHAMAN", level = 55, epoch = FRI_NOON, random = Kit.Random(33),
  addons = { "RavenquillExpedition_Honor" },
  setup = PvpSetup({ rank = 0, total = 40, today = 5, yesterday = 0, faction = "Alliance" }),
})
cora.login()
sched:advance(400)
local PC = cora.module("Honor")
check(#PC:Entries() == 3, "late joiner catches up on all guild PvP entries (" .. #PC:Entries() .. ")")

local nextWed = WED_START + 7 * 86400
anna.weekStart, bert.weekStart, cora.weekStart = nextWed, nextWed, nextWed
anna.pvpToday, anna.pvpYesterday = 2, 0
anna.pvpTotal = 125
check(PA:RecordOwn(true) == true, "new week re-seeds weekly base on Anna")
local entriesAfterReset = PA:Entries()
local byKey = {}
for _, e in ipairs(entriesAfterReset) do byKey[e.key] = e end
check(byKey["Anna Stone"].weekHK == 2 and byKey["Anna Stone"].totalHK == 125 and byKey["Anna Stone"].rank == 3,
  "Anna shows 2 HKs in the new week with rank and total preserved")
check(byKey["Bert Hill"].weekHK == 0 and byKey["Bert Hill"].totalHK == 240 and byKey["Bert Hill"].rank == 5,
  "stale guildmate's weekly HKs display as 0 after weekly reset while rank and total stay")

section("/rq Hall of Honor page UI, sorting, tooltips, and overview states")
anna.weekStart, bert.weekStart, cora.weekStart = WED_START, WED_START, WED_START
PA.cdb.weekStart, PA.cdb.weekBaseHK = WED_START, 95
PA:RecordOwn(true)
anna.RQ:ShowModulePage("Honor")
local page = PA.page
check(page ~= nil and page:IsVisible(), "Honor page opens inside /rq")
local function RowNames()
  local out = {}
  for i, e in ipairs(page.list.data or {}) do out[i] = e.key end
  return table.concat(out, ",")
end
check(RowNames() == "Bert Hill,Anna Stone,Cora Vale", "default sort is PvP rank desc: " .. RowNames())
local function ClickHead(col)
  local btn = page.head.buttons[col]
  btn:GetScript("OnClick")(btn)
end
ClickHead("COL_NAME")
check(RowNames() == "Anna Stone,Bert Hill,Cora Vale" and page.head.buttons.COL_NAME.Arrow._rotation == math.pi,
  "name sorts ascending with upward arrow")
ClickHead("COL_NAME")
check(RowNames() == "Cora Vale,Bert Hill,Anna Stone" and page.head.buttons.COL_NAME.Arrow._rotation == 0,
  "second click flips to descending with downward arrow")
ClickHead("COL_WEEK_HK")
check(RowNames() == "Bert Hill,Anna Stone,Cora Vale", "Week HKs sorts highest first")
ClickHead("COL_TOTAL_HK")
check(RowNames() == "Bert Hill,Anna Stone,Cora Vale", "Total HKs sorts highest first")
ClickHead("COL_LEVEL")
check(RowNames() == "Anna Stone,Bert Hill,Cora Vale", "Level sorts highest first")

local firstRow
for _, r in ipairs(page.list.pools.default) do
  if r.entry and r.entry.key == "Anna Stone" then firstRow = r end
end
check(firstRow ~= nil and firstRow.cells[4]:GetText() == "3 · Sergeant" and firstRow.cells[5]:GetText() == "30"
  and firstRow.cells[6]:GetText() == "125", "row cells show rank, weekly HKs, and total HKs")
if firstRow then firstRow:GetScript("OnEnter")(firstRow) end
local tipText = table.concat(anna.tip.lines, " | ")
check(tipText:find("PvP Rank 3: Sergeant", 1, true) and tipText:find("This week: 30 honorable kills", 1, true)
  and tipText:find("Lifetime: 125 honorable kills", 1, true), "row tooltip shows rank, weekly HKs, and total HKs")

do
  local state = "DISABLED"
  local off = Kit.Client(sched, nil, "Fina Frost", {
    locale = "enUS", random = Kit.Random(44), setup = function(env)
      env.C_AddOns = {
        GetAddOnMetadata = function() return "dev" end,
        IsAddOnLoaded = function(n) return n == "RavenquillExpedition" end,
        GetAddOnInfo = function(n)
          if n == "RavenquillExpedition_Honor" and state == "DISABLED" then
            return n, "Ravenquill Expedition: Hall of Honor", "", false, "DISABLED"
          end
          return n, nil, nil, false, "MISSING"
        end,
      }
    end,
  })
  off.login()
  local function HonorRow()
    for _, r in ipairs(off.RQ:OverviewRows()) do if r.slash == "/rq pvp" then return r end end
  end
  local row = HonorRow()
  check(row ~= nil and row.state == "disabled" and row.status == off.RQ.OverviewL.ENABLE_HINT,
    "disabled Honor addon appears in OverviewRows")
  state = "MISSING"
  row = HonorRow()
  check(row ~= nil and row.state == "missing" and row.status == off.RQ.OverviewL.MISSING,
    "missing Honor addon appears in OverviewRows")
  check(#off.errors == 0, "no Lua errors on core-only overview")
end

section("Cross-module Rabenblatt Sunday edition integration")
do
  local s2, b2 = Kit.Setup()
  local sun = Kit.Client(s2, b2, "Lyra Distelbach", {
    locale = "deDE", class = "WARRIOR", level = 60, epoch = SUN_NOON, random = Kit.Random(55),
    addons = { "RavenquillExpedition_Honor", "RavenquillExpedition_Highlights" },
    setup = PvpSetup({ rank = 4, total = 88, today = 12, yesterday = 18, faction = "Alliance" }),
  })
  sun.login()
  s2:advance(10)
  local H = sun.module("Highlights")
  H:Add({ k = "level", t = At(15, 12), who = "Lyra Distelbach", lvl = 50, id = "prev#1" }, "wire")
  H:Add({ k = "level", t = At(22, 10), who = "Lyra Distelbach", lvl = 60, id = "curr#1" }, "wire")
  local days = H:Issues()
  local News = sun.ns.RavenquillExpedition_Highlights.News
  local T = sun.RQ.NewLocale(sun.ns.RavenquillExpedition_Highlights.NewsLocales)
  local ctx = H:NewsContext()
  local prevEd = News.Edition(days, 1, T, ctx)
  local currEd = News.Edition(days, 2, T, ctx)
  local function HasCount(ed, key, n)
    for _, c in ipairs(ed.week and ed.week.counts or {}) do
      if c.key == key and c.n == n then return true end
    end
    return false
  end
  local function HasHonor(ed, key, who)
    for _, h in ipairs(ed.week and ed.week.honors or {}) do
      if h.key == key and h.who == who then return true end
    end
    return false
  end
  check(HasCount(currEd, "hks", 30) and HasHonor(currEd, "pvp", "Lyra Distelbach"),
    "current Sunday edition includes weekly HK count and Blade of the week")
  check(not HasCount(prevEd, "hks", 30), "previous Sunday edition does not pull in current week's HKs")
  check(#sun.errors == 0, "no Lua errors in cross-module Sunday edition")
end

section("PvP rank-up and guild #1 ladder announcements")
do
  local function CountMatch(c, needle)
    local n = 0
    for _, line in ipairs(c.printed) do
      if line.text:find(needle, 1, true) then n = n + 1 end
    end
    return n
  end
  local s3, b3 = Kit.Setup()
  local a3 = Kit.Client(s3, b3, "Anna Stone", {
    locale = "enUS", class = "WARRIOR", level = 60, epoch = FRI_NOON, random = Kit.Random(61),
    addons = { "RavenquillExpedition_Honor" },
    setup = PvpSetup({ rank = 3, total = 100, today = 10, yesterday = 0, faction = "Alliance" }),
  })
  local bt3 = Kit.Client(s3, b3, "Bert Hill", {
    locale = "deDE", class = "ROGUE", level = 60, epoch = FRI_NOON, random = Kit.Random(62),
    addons = { "RavenquillExpedition_Honor" },
    setup = PvpSetup({ rank = 4, total = 200, today = 12, yesterday = 0, faction = "Horde" }),
  })
  a3.login(); bt3.login()
  s3:advance(120)
  local PA3, PB3 = a3.module("Honor"), bt3.module("Honor")
  check(PA3:Option("announce").get() == true, "announce option defaults to enabled")
  check(CountMatch(a3, "PvP Rank") == 0 and CountMatch(a3, "weekly HKs") == 0,
    "login and initial sync produce no announcements")

  local c3 = Kit.Client(s3, b3, "Cora Vale", {
    locale = "enUS", class = "SHAMAN", level = 55, epoch = FRI_NOON, random = Kit.Random(63),
    addons = { "RavenquillExpedition_Honor" },
    setup = PvpSetup({ rank = 1, total = 20, today = 5, yesterday = 0, faction = "Alliance" }),
  })
  c3.login()
  s3:advance(400)
  check(CountMatch(c3, "PvP Rank") == 0 and CountMatch(c3, "weekly HKs") == 0,
    "late-joiner catch-up produces no announcements")

  a3.pvpTotal, a3.pvpToday = 102, 12
  a3.fire("PLAYER_PVP_KILLS_CHANGED")
  s3:advance(PA3.C.SEND_AFTER + 10)
  check(CountMatch(a3, "took #1 in weekly HKs") == 0, "tying #1 in weekly HKs does not announce")

  a3.pvpTotal, a3.pvpToday = 103, 13
  a3.fire("PLAYER_PVP_KILLS_CHANGED")
  s3:advance(PA3.C.SEND_AFTER + 10)
  check(CountMatch(a3, "Anna Stone took #1 in weekly HKs (13, ahead of Bert Hill)!") == 1
    and CountMatch(bt3, "Anna Stone übernimmt Platz 1 bei den Wochen-ES (13, vor Bert Hill)!") == 1,
    "taking sole #1 in weekly HKs announces on both EN and DE clients")

  a3.pvpTotal, a3.pvpToday = 104, 14
  a3.fire("PLAYER_PVP_KILLS_CHANGED")
  s3:advance(PA3.C.SEND_AFTER + 10)
  check(CountMatch(a3, "took #1 in weekly HKs") == 1, "staying #1 on the next kill does not spam")

  a3.pvpRank = 5
  a3.fire("PLAYER_PVP_RANK_CHANGED")
  s3:advance(10)
  check(CountMatch(a3, "Anna Stone reached PvP Rank 5 (Sergeant Major)!") == 1
    and CountMatch(a3, "Anna Stone now holds the highest PvP rank in the guild: Rank 5 (Sergeant Major)!") == 1
    and CountMatch(bt3, "Anna Stone hat PvP-Rang 5 (First Sergeant) erreicht!") == 1
    and CountMatch(bt3, "Anna Stone hält jetzt den höchsten PvP-Rang der Gilde: Rang 5 (First Sergeant)!") == 1,
    "rank-up and new highest guild PvP rank announce on both EN and DE clients")

  local origGet = a3.RQ.GetModule
  a3.RQ.GetModule = function(self, name)
    if name == "Highlights" then return { Settings = function() return { chat = true } end } end
    return origGet(self, name)
  end
  bt3.pvpRank = 6
  bt3.fire("PLAYER_PVP_RANK_CHANGED")
  s3:advance(10)
  a3.RQ.GetModule = origGet
  check(CountMatch(a3, "Bert Hill reached PvP Rank 6") == 1,
    "rank-up from a guildmate without Highlights still announces even when Highlights chat is on")

  PB3:Option("announce").set(false)
  local beforeOff = #bt3.printed
  a3.pvpTotal, a3.pvpToday = 105, 15
  a3.pvpRank = 7
  a3.fire("PLAYER_PVP_RANK_CHANGED")
  s3:advance(10)
  check(#bt3.printed == beforeOff, "turning announce off suppresses Honor announcements")
  check(#a3.errors + #bt3.errors + #c3.errors == 0, "no Lua errors in announcements test")
end

local overA, busA = bus:overGameLimits("Anna Stone")
local overB, busB = bus:overGameLimits("Bert Hill")
check(overA == 0 and overB == 0 and busA <= Kit.GAME.CHANNEL_PER_SECOND and busB <= Kit.GAME.CHANNEL_PER_SECOND,
  "sync traffic stays within game send limits")
check(#anna.errors == 0 and #bert.errors == 0 and #cora.errors == 0,
  "no Lua errors (" .. tostring(anna.errors[1] or bert.errors[1] or cora.errors[1]) .. ")")
Kit.finish()
