local HERE = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(HERE .. "testkit.lua")
local check, section = Kit.check, Kit.section

local FIELDS = { { "who", "key" }, { "by", "key" }, { "t", "time" }, { "re", "key", opt = true }, { "text", "text", 60 } }
local DAY = 86400

local sched, bus = Kit.Setup()

local function Notes(name, over)
  local c = Kit.Client(sched, bus, name, { random = Kit.Random(#name * 7) })
  c.log, c.sharing = {}, true
  local mod = c.RQ:NewModule("Notes", { addon = "Notes", sv = "RQNotesDB" })
  c.addons[#c.addons + 1] = "Notes"
  local spec = { tag = "SS", version = 1, store = "notes", key = "who", fields = FIELDS, max = 60,
    accept = function(_, m)
      if m.text == "nope" then return nil end
      return { by = m.by, t = m.t, text = m.text }
    end,
    onChange = function(key, rec, old, sender, relayed)
      c.log[#c.log + 1] = { key = key, text = rec.text, old = old and old.text, sender = sender, relayed = relayed }
    end,
    enabled = function() return c.sharing end,
    expired = function(rec, now) return rec.t < now - 30 * DAY end }
  for k, v in pairs(over or {}) do spec[k] = v end
  c.mod, c.store = mod, mod:NewSyncedStore(spec)
  c.login()
  return c
end

local function Write(c, key, text)
  local old = c.store:Get(key)
  local t = math.max(c.RQ:Now(), old and old.t + 1 or 0)
  return c.store:Put(key, { by = c.RQ:PlayerKey(), t = t, text = text })
end

local function StoreSends(who) return #bus:sentBy(who, function(e) return e.msg:find("^SS;") ~= nil end) end

local function Count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

local function WithinGameLimits(who)
  local over, busiest = bus:overGameLimits(who)
  return over == 0 and busiest <= Kit.GAME.CHANNEL_PER_SECOND, over, busiest
end

section("A store needs the fields its sync relies on")
do
  local probe = Kit.Client(Kit.Scheduler(), nil, "Probe Solo").newModule("Probe")
  local ok, err = pcall(probe.NewSyncedStore, probe, { tag = "P1", store = "x", key = "who",
    fields = { { "who", "key" }, { "by", "key" }, { "re", "key", opt = true } } })
  check(not ok and tostring(err):find("'t'", 1, true) ~= nil, "no time field: refused with the field named (" .. tostring(err) .. ")")
  ok = pcall(probe.NewSyncedStore, probe, { tag = "P2", store = "x", key = "who",
    fields = { { "who", "key" }, { "by", "key" }, { "t", "time" } } })
  check(not ok, "no relay field: refused")
end

local A = Notes("Anna Stone")
local B = Notes("Bert Hill")
sched:advance(60)

section("A write reaches the guild")
local mark = #bus.log
Write(A, "Red Rex", "camps the mailbox")
sched:advance(10)
local got = B.store:Get("Red Rex")
check(got and got.text == "camps the mailbox" and got.by == "Anna Stone", "Bert stored Anna's entry")
local sent = bus.log[mark + 1]
check(sent and sent.msg == ("SS;1;e;Red Rex;Anna Stone;%d;;camps the mailbox"):format(got.t),
  "one message, the entry's fields in schema order: " .. tostring(sent and sent.msg))
local last = B.log[#B.log]
check(last and last.key == "Red Rex" and last.sender == "Anna Stone" and last.relayed == false and last.old == nil,
  "Bert's module heard a live change from Anna")
check(A.log[#A.log].sender == "Anna Stone" and A.log[#A.log].relayed == false, "Anna's own write went through the same change hook")
Write(A, "Red Rex", "camps the mailbox again")
sched:advance(10)
check(B.store:Get("Red Rex").text == "camps the mailbox again" and B.log[#B.log].old == "camps the mailbox",
  "a newer version replaces the old one and the hook sees both")

section("Messages that change nothing")
local before, logged = B.store:Get("Red Rex"), #B.log
local now = B.RQ:Now()
B.fire("CHAT_MSG_ADDON", "RQE1", ("SS;1;e;Red Rex;Anna Stone;%d;;forged"):format(now), "GUILD", "Cora Vale-Realm")
check(B.store:Get("Red Rex") == before, "a live message in someone else's name is rejected")
B.fire("CHAT_MSG_ADDON", "RQE1", ("SS;1;e;Red Rex;Anna Stone;%d;Bert Hill;older"):format(before.t - 5), "GUILD", "Cora Vale-Realm")
check(B.store:Get("Red Rex") == before, "an older relayed version loses")
B.fire("CHAT_MSG_ADDON", "RQE1", ("SS;1;e;Red Rex;Anna Stone;%d;;%s"):format(before.t, before.text), "GUILD", "Anna Stone-Realm")
check(#B.log == logged, "the same version again changes nothing and calls no hook")
B.fire("CHAT_MSG_ADDON", "RQE1", ("SS;1;e;Grey Gus;Anna Stone;%d;;nope"):format(now), "GUILD", "Anna Stone-Realm")
check(B.store:Get("Grey Gus") == nil, "the module's accept hook can refuse an entry")
B.fire("CHAT_MSG_ADDON", "RQE1", ("SS;1;e;Grey Gus;Anna Stone;%d;;far ahead"):format(now + 3600), "GUILD", "Anna Stone-Realm")
check(B.store:Get("Grey Gus") == nil and #B.errors == 0, "a time an hour ahead never decodes")

section("Two writers in the same second end on the same version everywhere")
local t0 = A.RQ:Now() + 1
A.store:Put("Tie Tom", { by = "Anna Stone", t = t0, text = "from Anna" })
B.store:Put("Tie Tom", { by = "Bert Hill", t = t0, text = "from Bert" })
sched:advance(20)
check(A.store:Get("Tie Tom").text == "from Bert" and B.store:Get("Tie Tom").text == "from Bert",
  "same t: the default tiebreak (higher writer name) wins on both clients")

section("A guildmate who was offline catches up on login")
for i = 1, 45 do Write(A, "Mob" .. i, "wave " .. i); sched:advance(1) end
sched:advance(600)
check(B.store:Get("Mob45") ~= nil, "Bert has all 45 new entries")
local C = Notes("Cora Vale")
sched:advance(1500)
check(Count(C.store:All()) == Count(A.store:All()) and C.store:Get("Mob1") and C.store:Get("Mob45") and C.store:Get("Red Rex"),
  ("Cora got all %d entries"):format(Count(C.store:All())))
local relayedOnly = true
for _, e in ipairs(C.log) do if not e.relayed then relayedOnly = false end end
check(#C.log > 0 and relayedOnly, "every caught-up entry reached her module as relayed")
check(bus:count(function(e) return e.msg:find("^SS;1;done;Cora Vale;40;") end) >= 1, "the first answer stopped after a page of 40")
local st = C.store:State()
check(st.ready == true and type(st.upto) == "number" and st.upto > 0 and C.mod:GuildStore("notesSync") == st,
  "Cora is caught up, may answer others, and keeps that in the guild's notesSync table")
local relays = bus:count(function(e) return e.msg:find("^SS;1;e;") and e.msg:find(";Cora Vale;", 1, true) end)
check(relays <= Count(A.store:All()) + 2, ("one guildmate answered (%d relays for %d entries)"):format(relays, Count(A.store:All())))
check(WithinGameLimits("Anna Stone") and WithinGameLimits("Bert Hill"), "within the game's send limits (per prefix and per second)")

section("Logging in again asks only for what is new")
local asks = bus:count(function(e) return e.sender == "Cora Vale" and e.msg:find("^SS;1;ask;") end)
C.online = false
Write(A, "Late Lou", "while Cora was away")
sched:advance(30)
C.online = true
mark = #bus.log
C.login()
sched:advance(600)
check(C.store:Get("Late Lou") ~= nil, "Cora got the entry she missed")
local again = 0
for i = mark + 1, #bus.log do
  local e = bus.log[i]
  if e.msg:find("^SS;1;e;") and e.msg:find(";Cora Vale;", 1, true) then again = again + 1 end
end
check(again < 10, ("a short catch-up, not the whole store again (%d relays)"):format(again))
check(bus:count(function(e) return e.sender == "Cora Vale" and e.msg:find("^SS;1;ask;") end) > asks, "she asked once more")

section("Alone in the guild")
do
  local s2, b2 = Kit.Setup()
  local d = Kit.Client(s2, b2, "Dora Lone", { random = Kit.Random(5) })
  local mod = d.RQ:NewModule("Notes", { addon = "Notes", sv = "RQNotesDB" })
  d.addons[#d.addons + 1] = "Notes"
  local store = mod:NewSyncedStore({ tag = "SS", version = 1, store = "notes", key = "who", fields = FIELDS })
  d.login()
  s2:advance(600)
  check(store:State().ready == true and (store:State().upto or 0) == 0,
    "nobody answers: ready to answer later, but still asks from the start next time")
end

section("Sharing off")
B.sharing = false
local sentByBert = StoreSends("Bert Hill")
Write(B, "Quiet Quin", "kept to myself")
sched:advance(30)
check(B.store:Get("Quiet Quin") ~= nil and A.store:Get("Quiet Quin") == nil and StoreSends("Bert Hill") == sentByBert,
  "a write is stored but not sent")
local E = Notes("Emil Brook")
sched:advance(900)
check(StoreSends("Bert Hill") == sentByBert, "and Bert answers nobody's catch-up")
B.sharing = true
Write(B, "Loud Lea", "shared again")
sched:advance(30)
check(A.store:Get("Loud Lea") ~= nil and A.store:Get("Quiet Quin") == nil, "sharing on: the next write goes out, the quiet one stays home")

section("Pruning: expired and over the cap go, and nothing old comes back")
for i = 46, 70 do Write(A, "Mob" .. i, "wave " .. i); sched:advance(1) end
sched:advance(120)
local notes = A.store:All()
local nowA = A.RQ:Now()
notes["Old Ozzy"] = { by = "Anna Stone", t = nowA - 40 * DAY, text = "long ago" }
notes["Broken"] = "not a table"
notes["No Time"] = { by = "Anna Stone", text = "?" }
notes["Refused"] = { by = "Anna Stone", t = nowA, text = "nope" }
B.online, C.online, E.online = false, false, false
local F = Notes("Finn Moor")
sched:advance(1500)
B.online, C.online, E.online = true, true, true
local sentOld = bus:count(function(e) return e.sender == "Anna Stone" and e.msg:find("^SS;1;e;Old Ozzy;.*;Finn Moor;") ~= nil end)
check(sentOld == 1 and F.store:Get("Old Ozzy") == nil and F.store:Get("Mob1") ~= nil,
  "an entry past the expiry that Anna still sends is not taken up by a newcomer")
A.store:Prune()
check(notes["Old Ozzy"] == nil and notes["Broken"] == nil and notes["No Time"] == nil and notes["Refused"] == nil,
  "Anna's own prune drops expired and damaged entries and those the accept hook refuses")
local n = Count(notes)
check(n == 60 and notes["Red Rex"] == nil and notes["Mob1"] == nil and notes["Mob70"] ~= nil and notes["Loud Lea"] ~= nil,
  ("over the cap of 60: the oldest go first (%d left)"):format(n))
notes["Old Again"] = { by = "Anna Stone", t = nowA - 40 * DAY, text = "long ago" }
A.store:Restart()
sched:advance(60)
check(notes["Old Again"] == nil, "a new session prunes before its catch-up ask")

section("A new guild starts a new session")
local function AsksBy(who) return bus:count(function(e) return e.sender == who and e.msg:find("^SS;1;ask;") ~= nil end) end
local asksBefore = AsksBy("Anna Stone")
A.guild = "Andere Gilde"
A.fire("PLAYER_GUILD_UPDATE")
sched:advance(60)
check(AsksBy("Anna Stone") == asksBefore + 1 and next(A.store:All()) == nil,
  "switching guilds: an empty store for the new guild, and Anna asks its members to catch her up")
A.guild = "Testgilde"
A.fire("PLAYER_GUILD_UPDATE")
sched:advance(120)
check(A.store:Get("Mob70") ~= nil and AsksBy("Anna Stone") >= asksBefore + 2, "back in the old guild: its entries are there, and she asks again")

section("Rabenfutter fits on the store with its current wire bytes")
do
  local RF_FIELDS = { { "who", "key" }, { "by", "key" }, { "t", "time" }, { "on", "flag" }, { "class", "class", opt = true },
    { "race", "int", 1, 255, opt = true }, { "level", "int", 1, 100, opt = true }, { "re", "key", opt = true }, { "note", "text", 120 } }
  local function Newer(a, b)
    if a.t ~= b.t then return a.t > b.t end
    if a.on ~= b.on then return not a.on end
    return tostring(a.by) > tostring(b.by)
  end
  local function World(env)
    env.StaticPopupDialogs = {}
    env.UnitRace = function() end
  end
  local s3, b3 = Kit.Setup()
  local R = Kit.Client(s3, b3, "Rita Raven", { addons = { "RavenquillExpedition_Rabenfutter" }, setup = World, random = Kit.Random(3) })
  R.login()
  local N = Kit.Client(s3, b3, "Nils Store", { random = Kit.Random(4) })
  local mod = N.RQ:NewModule("RavenStore", { addon = "RavenStore", sv = "RQRavenDB" })
  N.addons[#N.addons + 1] = "RavenStore"
  local store = mod:NewSyncedStore({ tag = "RF", version = 1, store = "list", state = "sync", key = "who", fields = RF_FIELDS,
    newer = Newer, accept = function(_, m)
      return { t = m.t, by = m.by, on = m.on, note = m.on and m.note or "", class = m.class, race = m.race, level = m.level }
    end })
  N.login()
  s3:advance(120)
  local K = R.module("Rabenfutter")
  local m0 = #b3.log
  K:Mark("Evil Guy", "camps the flight master", { class = "ROGUE", level = 30 })
  s3:advance(20)
  local fromRF = b3.log[m0 + 1]
  local e = store:Get("Evil Guy")
  check(e and e.on and e.note == "camps the flight master" and e.class == "ROGUE" and e.level == 30 and e.by == "Rita Raven",
    "a mark from the Rabenfutter addon lands in the store")
  check(fromRF and store.channel:Encode("e", store:Wire("Evil Guy", e)) == fromRF.msg,
    "the store encodes that entry to the very bytes Rabenfutter sent: " .. tostring(fromRF and fromRF.msg))
  store:Put("Sly Sam", { t = N.RQ:Now(), by = "Nils Store", on = true, note = "ganks herbalists" })
  s3:advance(20)
  local rs = K:Entry("Sly Sam")
  check(rs and rs.note == "ganks herbalists" and rs.by == "Nils Store", "and an entry from the store lands in Rabenfutter's list")
  s3:advance(600)
  local function RelaysTo(target, from)
    return b3:count(function(x) return x.sender == from and x.msg:find("^RF;1;e;") and x.msg:find(";" .. target .. ";", 1, true) end)
  end
  local R2 = Kit.Client(s3, b3, "Rolf Raven", { addons = { "RavenquillExpedition_Rabenfutter" }, setup = World, random = Kit.Random(6) })
  R.online = false
  R2.login()
  s3:advance(900)
  local K2 = R2.module("Rabenfutter")
  check(K2:Entry("Evil Guy") and K2:Entry("Sly Sam") and K2:GuildStore("sync").ready == true and RelaysTo("Rolf Raven", "Nils Store") == 2,
    "a Rabenfutter client logging in later catches up from the store")
  R2.online, N.online, R.online = false, false, true
  local N2 = Kit.Client(s3, b3, "Nora Store", { random = Kit.Random(8) })
  local mod2 = N2.RQ:NewModule("RavenStore", { addon = "RavenStore", sv = "RQRavenDB" })
  N2.addons[#N2.addons + 1] = "RavenStore"
  local store2 = mod2:NewSyncedStore({ tag = "RF", version = 1, store = "list", state = "sync", key = "who", fields = RF_FIELDS,
    newer = Newer })
  N2.login()
  s3:advance(900)
  check(store2:Get("Evil Guy") and store2:Get("Sly Sam") and store2:State().ready == true and RelaysTo("Nora Store", "Rita Raven") == 2,
    "and a store client catches up from Rabenfutter the same way (asks, pages, done)")
  check(#R.errors == 0 and #N.errors == 0 and #R2.errors == 0 and #N2.errors == 0, "no Lua errors on either side")
end

check(#A.errors == 0 and #B.errors == 0 and #C.errors == 0 and #E.errors == 0 and #F.errors == 0, "no Lua errors")
Kit.finish()
