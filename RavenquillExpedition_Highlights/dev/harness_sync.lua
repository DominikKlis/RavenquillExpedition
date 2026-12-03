local DEV = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(DEV .. "../../RavenquillExpedition/dev/testkit.lua")
local check = Kit.check
local TocFiles = dofile(Kit.ADDONS .. "RavenquillExpedition/dev/toc.lua")
local HL = "RavenquillExpedition_Highlights"

local EPOCH = 1800000000
local DAY = 86400
local SV_NAMES = { "RavenquillExpeditionDB", "RavenquillExpeditionHighlightsDB", "RavenquillExpeditionHighlightsCharDB" }

local function Copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = Copy(x) end
  return out
end

local function Stubs(env, done)
  env.RAID_CLASS_COLORS = {}
  env.Enum = { QuestTag = {} }
  env.C_Item = { GetItemInfo = function() end, GetDetailedItemLevelInfo = function() end, RequestLoadItemDataByID = function() end }
  env.C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() end }
  env.NUM_BAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS, env.NUM_BANKBAGSLOTS, env.BANK_CONTAINER = 4, 4, 6, -1
  env.C_AddOns = { IsAddOnLoaded = function() return false end, GetAddOnInfo = function(n) return n, nil, nil, false, "MISSING" end }
  function env.GetInventoryItemLink() end
  env.C_QuestLog = { GetNumQuestLogEntries = function() return 0 end,
    IsQuestFlaggedCompleted = function(qid) return (done or {})[qid] == true end }
  env.LOOT_ITEM_SELF, env.LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
  env.LOOT_ITEM, env.LOOT_ITEM_MULTIPLE = "%s receives loot: %s.", "%s receives loot: %sx%d."
end

local function WithCatchupOf09()
  local list = {}
  for _, f in ipairs(TocFiles(Kit.ADDONS .. HL)) do
    list[#list + 1] = { f == "Sync.lua" and (DEV .. "fixtures/compat_0.9.1/Catchup.lua") or (Kit.ADDONS .. HL .. "/" .. f), HL }
  end
  return list
end

local function NewWorld(salt)
  local sched, bus = Kit.Setup()
  local w = { sched = sched, bus = bus, seed = 0 }

  function w.join(name, sv, v09, done)
    w.seed = w.seed + 1
    local c = Kit.Client(sched, bus, name, { guild = "Die Gilde", realm = "Forever", class = "MAGE", level = 40, epoch = EPOCH,
      random = Kit.Random(w.seed * 7919 + (salt or 0)), addons = not v09 and { HL } or nil, files = v09 and WithCatchupOf09() or nil,
      setup = function(env)
        Stubs(env, done)
        for k, v in pairs(sv or {}) do env[k] = Copy(v) end
      end })
    c.H = c.ns[HL].H
    if v09 then c.H.OnLoginSync, c.H.SyncLine = c.H.OnLoginCatchup, c.H.CatchupLine end
    bus:setOnline(name, true)
    c.login()
    c.H.db.settings.chat = true
    return c
  end

  function w.leave(c)
    c.fire("PLAYER_LOGOUT")
    c.online = false
    bus:setOnline(c.name, false)
  end

  function w.count(pattern, sender, after)
    return bus:count(function(x)
      return x.msg:find(pattern) ~= nil and (not sender or x.sender == sender) and x.t >= (after or 0)
    end)
  end

  function w.relays(sender, after)
    local out = {}
    for _, x in ipairs(bus.log) do
      local t, seq, who = x.msg:match("^H;1;R%a;(%d+);([^;]*);([^;]*);")
      if t and (not sender or x.sender == sender) and x.t >= (after or 0) then
        out[#out + 1] = ("%s#%s#%s"):format(who, t, seq)
      end
    end
    return out
  end

  function w.longest()
    local n = 0
    for _, x in ipairs(bus.log) do n = math.max(n, #x.msg) end
    return n
  end

  return w
end

local function Saved(c)
  local out = {}
  for _, k in ipairs(SV_NAMES) do out[k] = c.env[k] end
  return out
end

local function Entry(who, t, n, fields)
  local e = { k = "level", t = t, who = who, lvl = 10 + n, cls = "WARRIOR", id = ("%s#%d#%d"):format(who, t, n) }
  for k, v in pairs(fields or {}) do e[k] = v end
  return e
end

local function Series(who, from, n, step)
  local out = {}
  for i = 1, n do out[i] = Entry(who, from + i * (step or 60), i) end
  return out
end

local function Hold(c, list)
  for _, e in ipairs(list) do c.H:Add(Copy(e), "wire") end
end

local function Author(c, fields, opts)
  local t = c.env.time()
  local e = { k = "level", t = t, who = c.RQ:PlayerKey(), lvl = 40, cls = "MAGE" }
  for k, v in pairs(fields) do e[k] = v end
  e.id = e.id or c.H:NextID(e.who, t)
  return c.H:Add(e, "self", opts)
end

local function Inject(c, e)
  local typ, m = c.H.RelayMessage(e)
  c.H.channel:Send(typ, m)
end

local function Ids(c)
  local out = {}
  for _, e in ipairs((c.H:Log())) do out[#out + 1] = e.id end
  return out
end

local function IdsOf(list)
  local out = {}
  for i, e in ipairs(list) do out[i] = e.id end
  return out
end

local function Sorted(list)
  local a = Copy(list)
  table.sort(a)
  return table.concat(a, ", ")
end

local function Same(got, want) return Sorted(got) == Sorted(want), Sorted(got) end

local function Union(...)
  local seen, out = {}, {}
  for _, list in ipairs({ ... }) do
    for _, id in ipairs(list) do
      if not seen[id] then seen[id], out[#out + 1] = true, id end
    end
  end
  return out
end

local function Has(c, id)
  local _, idx = c.H:Log()
  return idx[id] ~= nil
end

local function Lines(c, needle)
  local n = 0
  for _, p in ipairs(c.printed) do if p.text:find(needle, 1, true) then n = n + 1 end end
  return n
end

local function EachOnce(list)
  local seen = {}
  for _, id in ipairs(list) do
    if seen[id] then return false end
    seen[id] = true
  end
  return true
end

local function Spread(who, n, days)
  local out = {}
  for i = 1, n do out[i] = Entry(who, EPOCH - (i % days) * DAY - i * 61, i) end
  return out
end

local function Pick(list, keep)
  local out = {}
  for i, e in ipairs(list) do if keep(i) then out[#out + 1] = e end end
  return out
end

local function Errors(...)
  for _, c in ipairs({ ... }) do if c.errors[1] then return c.errors[1] end end
  return nil
end

local function FourMembers(salt)
  local w = NewWorld(salt)
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local all = Spread("Dave Rook", 60, 40)
  local bert = w.join("Bert Hill")
  local cara = w.join("Cara Moss")
  local dora = w.join("Dora Dunn")
  Hold(bert, Pick(all, function(i) return i % 3 ~= 0 end))
  Hold(cara, Pick(all, function(i) return i % 4 ~= 1 end))
  Hold(dora, Pick(all, function(i) return i <= 30 end))
  w.sched:advance(60)
  local joined = w.sched.t
  local anna = w.join("Anna Stone")
  w.sched:advance(3600)
  return w, { anna, bert, cara, dora }, #w.relays(nil, joined)
end

Kit.section("Four members with different gaps: after one login all four hold the same log, the union")
do
  local w, members, relays = FourMembers()
  local anna, bert, cara, dora = members[1], members[2], members[3], members[4]
  local want = Union(Ids(bert), Ids(cara), Ids(dora))
  check(#want == 57, "setup: three of the 60 entries are held by nobody (" .. #want .. ")")
  for _, c in ipairs(members) do
    local ok, got = Same(Ids(c), want)
    check(ok, c.name .. " holds the 57 entries anyone holds, from 40 days back to today (" .. #Ids(c) .. ")" .. (ok and "" or ": " .. got))
  end
  check(relays <= 57 + 6, ("each entry went out about once from Anna's login on (%d relays for 57 entries Anna lacked)"):format(relays))
  check(w.longest() <= 250, ("no message over the 250-character limit (longest %d)"):format(w.longest()))
  check(not Errors(anna, bert, cara, dora), "no Lua errors (" .. tostring(Errors(anna, bert, cara, dora)) .. ")")
end

Kit.section("The same four members under twelve other timings: each run ends complete with each entry sent about once")
do
  local counts, most, short = {}, 0, {}
  for run = 1, 12 do
    local _, members, relays = FourMembers(run * 101)
    local want = Union(Ids(members[2]), Ids(members[3]), Ids(members[4]))
    for _, c in ipairs(members) do
      if not Same(Ids(c), want) then short[#short + 1] = ("%s in run %d"):format(c.name, run) end
    end
    counts[run], most = relays, math.max(most, relays)
  end
  check(not short[1], "every member holds the 57 entries after every run (" .. (short[1] and table.concat(short, ", ") or "all") .. ")")
  check(most <= 57 + 6, ("no run sends more than 63 relays from Anna's login on for the 57 entries she lacked (most %d: %s)")
    :format(most, table.concat(counts, ", ")))
end

Kit.section("A busy day of 70 entries: the key list goes out in parts under 250 characters, and all 70 arrive")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local day = Series("Dave Rook", EPOCH - 3 * 3600, 70, 30)
  local bert = w.join("Bert Hill")
  Hold(bert, day)
  local anna = w.join("Anna Stone")
  Hold(anna, Pick(day, function(i) return i % 2 == 0 end))
  w.sched:advance(3600)
  check(Same(Ids(anna), IdsOf(day)) and Same(Ids(bert), IdsOf(day)), ("both hold all 70 (%d, %d)"):format(#Ids(anna), #Ids(bert)))
  check(w.count("^H;1;K;[^;]*;1;2;3;") >= 1, "a key list came in three parts")
  check(w.longest() <= 250, ("no message over 250 characters (longest %d)"):format(w.longest()))
end

Kit.section("Logs already equal: a login costs one digest and nothing else")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local all = Spread("Dave Rook", 40, 30)
  local bert = w.join("Bert Hill")
  local cara = w.join("Cara Moss")
  Hold(bert, all); Hold(cara, all)
  local anna = w.join("Anna Stone")
  Hold(anna, all)
  w.sched:advance(60)
  local saved = Saved(anna)
  w.leave(anna)
  w.sched:advance(60)
  local back = w.sched.t
  w.join("Anna Stone", saved)
  w.sched:advance(1800)
  check(w.count("^H;1;D;", nil, back) == 1 and w.count("^H;1;[KWR]", nil, back) == 0,
    ("one digest from Anna, no answer, no key list, no relay (%d digests, %d others)"):format(w.count("^H;1;D;", nil, back),
      w.count("^H;1;[KWR]", nil, back)))
end

Kit.section("An entry older than everything a member already holds still arrives: there is no 'since' that skips it")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local bert = w.join("Bert Hill")
  local anna = w.join("Anna Stone")
  local fresh = Entry("Dave Rook", EPOCH - 600, 1)
  Hold(anna, { fresh }); Hold(bert, { fresh })
  local old = Entry("Dave Rook", EPOCH - 20 * DAY, 2)
  Hold(bert, { old })
  w.sched:advance(60)
  local saved = Saved(anna)
  w.leave(anna)
  local anna2 = w.join("Anna Stone", saved)
  w.sched:advance(1800)
  check(Has(anna2, old.id), "Anna gets the 20-day-old entry Bert learned late")
end

Kit.section("A relay that answered an earlier login does not hold back the answer to the next one")
do
  local function Relogin(awayUntilAnswered)
    local w = NewWorld()
    w.bus:member("Dave Rook", "WARRIOR", 50, false)
    local bert = w.join("Bert Hill")
    local anna = w.join("Anna Stone")
    local fresh = Entry("Dave Rook", EPOCH - 600, 1)
    Hold(anna, { fresh }); Hold(bert, { fresh })
    local old = Entry("Dave Rook", EPOCH - 20 * DAY, 2)
    Hold(bert, { old })
    local waited = 0
    while w.count("^H;1;W;", "Anna Stone") == 0 and waited < 600 do w.sched:advance(1); waited = waited + 1 end
    local saved = Saved(anna)
    w.leave(anna)
    local left = w.sched.t
    if awayUntilAnswered then
      while #w.relays("Bert Hill", left) == 0 and w.sched.t - left < 600 do w.sched:advance(1) end
      w.sched:advance(5)
    end
    local anna2 = w.join("Anna Stone", saved)
    w.sched:advance(1800)
    return waited < 600 and Has(anna2, old.id), #w.relays("Bert Hill", left)
  end
  local got, relays = Relogin(false)
  check(got and relays == 1, ("Anna logs out right after asking and straight back in: the new login keeps Bert's answer (%d relays)")
    :format(relays))
  got, relays = Relogin(true)
  check(got and relays >= 2, ("Anna stays away until Bert's answer went out: her next round gets it sent again (%d relays)"):format(relays))
end

Kit.section("Everyone listening fills their gaps from someone else's login")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local all = Spread("Dave Rook", 20, 10)
  local bert = w.join("Bert Hill")
  local cara = w.join("Cara Moss")
  Hold(bert, all)
  Hold(cara, Pick(all, function(i) return i <= 5 end))
  local anna = w.join("Anna Stone")
  Hold(anna, Pick(all, function(i) return i <= 10 end))
  w.sched:advance(3600)
  check(Same(Ids(cara), IdsOf(all)) and Same(Ids(anna), IdsOf(all)), ("Cara and Anna both end with all 20 (%d, %d)")
    :format(#Ids(cara), #Ids(anna)))
end

Kit.section("Entries a member declines (a stranger's) are not fetched again at the next login")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local bert = w.join("Bert Hill")
  local anna = w.join("Anna Stone")
  local stranger = Entry("Olaf Fremd", EPOCH - 3600, 1)
  bert.H:Add(Copy(stranger), "self")
  bert.H.cdb.outbox[stranger.id] = nil
  w.sched:advance(1800)
  check(not Has(anna, stranger.id), "setup: Anna does not store an entry about someone outside the guild")
  local saved = Saved(anna)
  w.leave(anna)
  w.sched:advance(60)
  local back = w.sched.t
  w.join("Anna Stone", saved)
  w.sched:advance(1800)
  check(#w.relays(nil, back) == 0 and w.count("^H;1;K;", nil, back) == 0,
    ("after the next login nobody relays it again (%d relays, %d key lists)"):format(#w.relays(nil, back), w.count("^H;1;K;", nil, back)))
end

Kit.section("Relays nobody asked for, or about strangers, are not stored")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local anna = w.join("Anna Stone")
  local eve = w.join("Eve Liar")
  w.sched:advance(1800)
  Inject(eve, Entry("Dave Rook", EPOCH - 600, 7))
  Inject(eve, Entry("Olaf Fremd", EPOCH - 600, 8))
  w.sched:advance(60)
  check(#Ids(anna) == 0, "an unasked relay is not stored (" .. Sorted(Ids(anna)) .. ")")
end

Kit.section("A member back from offline gets what was shared meanwhile, with one summary line")
do
  local w = NewWorld()
  local bert = w.join("Bert Hill")
  local cara = w.join("Cara Moss")
  local anna = w.join("Anna Stone")
  w.sched:advance(60)
  local e0 = Author(cara, { lvl = 20 })
  w.sched:advance(60)
  local saved = Saved(anna)
  w.leave(anna)
  w.sched:advance(600)
  local e1 = Author(cara, { lvl = 21 })
  w.sched:advance(300)
  local e2 = Author(cara, { k = "boss", enc = 1084, boss = "Onyxia", inst = "Onyxias Hort", first = true })
  w.sched:advance(300)
  w.leave(cara)
  w.sched:advance(600)
  local anna2 = w.join("Anna Stone", saved)
  w.sched:advance(1800)
  local ok, got = Same(Ids(anna2), { e0.id, e1.id, e2.id })
  check(ok, "Anna has what she missed from Cara, who has logged off: " .. got)
  check(Lines(anna2, "|cffc69cff[Ravenquill] [Highlights]:|r Caught up on 2 highlights from while you were away.") == 1,
    "one summary line counts the 2 new entries, purple: only Anna sees it")
  check(Lines(anna2, "Cara Moss") == 0, "no chat line per relayed entry")
  check(not Errors(anna2, bert), "no Lua errors (" .. tostring(Errors(anna2, bert)) .. ")")
end

Kit.section("A holder who does not share sends nothing")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local bert = w.join("Bert Hill")
  Hold(bert, Series("Dave Rook", EPOCH - 3600, 3))
  for _, o in ipairs(bert.H.options) do if o.key == "share" then o.set(false) end end
  w.sched:advance(60)
  local anna = w.join("Anna Stone")
  w.sched:advance(1800)
  check(w.count("^H;1;", "Bert Hill") == 0 and #Ids(anna) == 0, "Bert sends nothing, Anna stores nothing")
end

Kit.section("Own entries kept local or still waiting, and test entries, are never synced")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local bert = w.join("Bert Hill")
  w.sched:advance(60)
  local heard = Entry("Dave Rook", EPOCH - 600, 1)
  Hold(bert, { heard })
  local s = bert.H.db.settings
  s.share = false
  local kept = Author(bert, { lvl = 50 })
  s.share = true
  local local1 = Author(bert, { lvl = 51 }, { localOnly = true })
  bert.H:AddTests()
  w.sched:advance(120)
  local anna = w.join("Anna Stone")
  w.sched:advance(1800)
  check(Has(anna, heard.id) and not Has(anna, kept.id) and not Has(anna, local1.id), "Anna gets the shared entry, not the kept ones")
  local tests = 0
  for _, id in ipairs(Ids(anna)) do if id:find("TEST", 1, true) then tests = tests + 1 end end
  check(tests == 0, "no test entry reaches Anna")
end

local function Steps(c, who)
  local facts, out = c.H:AttunementFacts()[who] or {}, {}
  for fact in pairs(facts) do if type(fact) == "number" then out[#out + 1] = fact end end
  table.sort(out)
  return table.concat(out, ",")
end

local function Readies(c)
  local n = 0
  for _, e in ipairs((c.H:Log())) do if e.k == "ready" then n = n + 1 end end
  return n
end

Kit.section("Steps done before the install count: the game knows them, the guild hears them once, no news line")
do
  local w = NewWorld()
  local bert = w.join("Bert Hill")
  local mira = w.join("Mira Sturmfeder", nil, nil, { [7848] = true, [4322] = true })
  w.sched:advance(600)
  check(Steps(mira, "Mira Sturmfeder") == "4322,7848", "Mira's own readiness has both steps from the game (" .. Steps(mira, "Mira Sturmfeder") .. ")")
  check(Steps(bert, "Mira Sturmfeder") == "4322,7848", "Bert sees them too (" .. Steps(bert, "Mira Sturmfeder") .. ")")
  check(w.count("^H;1;A;Mira Sturmfeder;") == 1, "one status message from Mira")
  check(Readies(mira) == 0 and Readies(bert) == 0, "an attunement from before the install makes no 'ready' highlight")
  check(w.count("^H;1;A;Bert Hill;") == 0, "Bert, with no step done, sends no status")
end

Kit.section("A member who logs in later gets an offline member's status from whoever is online")
do
  local w = NewWorld()
  local bert = w.join("Bert Hill")
  local mira = w.join("Mira Sturmfeder", nil, nil, { [7848] = true })
  w.sched:advance(600)
  w.leave(mira)
  w.sched:advance(60)
  local anna = w.join("Anna Stone")
  w.sched:advance(1800)
  check(Steps(anna, "Mira Sturmfeder") == "7848", "Anna sees Mira's Molten Core step (" .. Steps(anna, "Mira Sturmfeder") .. ")")
  check(w.count("^H;1;RA;Mira Sturmfeder;", "Bert Hill") == 1, "Bert relayed Mira's status once")
  check(not Errors(anna, bert), "no Lua errors (" .. tostring(Errors(anna, bert)) .. ")")
end

Kit.section("A newer status replaces an older one everywhere, and then the logins are quiet again")
do
  local w = NewWorld()
  local done = { [7848] = true }
  local bert = w.join("Bert Hill")
  local anna = w.join("Anna Stone")
  local mira = w.join("Mira Sturmfeder", nil, nil, done)
  w.sched:advance(600)
  check(Steps(anna, "Mira Sturmfeder") == "7848", "setup: Anna knows Mira's first step")
  local saved = Saved(anna)
  w.leave(anna)
  done[4322] = true
  mira.fire("QUEST_TURNED_IN", 4322, 1000, 500)
  w.sched:advance(300)
  check(Steps(bert, "Mira Sturmfeder") == "4322,7848", "setup: Bert hears Mira's new step (" .. Steps(bert, "Mira Sturmfeder") .. ")")
  w.leave(mira)
  w.sched:advance(60)
  local anna2 = w.join("Anna Stone", saved)
  w.sched:advance(1800)
  local rec = anna2.H:Statuses()["Mira Sturmfeder"]
  check(rec and rec.q[4322] and rec.q[7848], "Anna holds Mira's newer status record, not just the quest entry")
  local saved2 = Saved(anna2)
  w.leave(anna2)
  w.sched:advance(60)
  local back = w.sched.t
  w.join("Anna Stone", saved2)
  w.sched:advance(1800)
  check(w.count("^H;1;D;", nil, back) == 1 and w.count("^H;1;[KWR]", nil, back) == 0,
    ("the next login costs one digest (%d digests, %d others)"):format(w.count("^H;1;D;", nil, back), w.count("^H;1;[KWR]", nil, back)))
end

Kit.section("A 0.9 member asking this version gets the newest 20, as before")
do
  local w = NewWorld()
  w.bus:member("Dave Rook", "WARRIOR", 50, false)
  local missing = Series("Dave Rook", EPOCH - 7200, 30)
  local bert = w.join("Bert Hill")
  w.sched:advance(700)
  Hold(bert, missing)
  local asked = w.sched.t
  local anna = w.join("Anna Stone", nil, true)
  w.sched:advance(600)
  local newest = {}
  for i = 11, 30 do newest[#newest + 1] = missing[i].id end
  local ok, got = Same(Ids(anna), newest)
  check(ok, "the 0.9 member has the newest 20: " .. got)
  check(EachOnce(w.relays(nil, asked)), "each relayed once")
  check(not Errors(anna, bert), "no Lua errors on either side (" .. tostring(Errors(anna, bert)) .. ")")
end

Kit.finish()
