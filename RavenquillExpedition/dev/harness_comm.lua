local DEV = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(DEV .. "testkit.lua")
local check, section = Kit.check, Kit.section

local lanes = setmetatable({}, { __mode = "k" })
local function Lane(c, prefix)
  lanes[c] = lanes[c] or {}
  if not lanes[c][prefix] then
    lanes[c][prefix] = c.newModule("Lane" .. prefix):NewRawChannel({ prefix = prefix, lane = "event" })
    c.prefixes[prefix] = true
  end
  return lanes[c][prefix]
end
local function SendOn(c, prefix, text, cb)
  for _, x in ipairs(c.bus.clients) do Lane(x, prefix) end
  return Lane(c, prefix):Send(text, cb and { onResult = cb })
end
local function Send(c, text, cb) return SendOn(c, "TstEvt", text, cb) end
local function OnPrefix(...)
  local wanted = {}
  for _, p in ipairs({ ... }) do wanted[p] = true end
  return function(e) return wanted[e.prefix] == true end
end
local GAME = Kit.GAME
local INSTANT = 0.15

section("Event lane: as fast as the game allows, in order, echo results")
local sched, bus, a, b = Kit.Two()
local C = a.RQ.CommConst
local function ownEvt() return bus:sentBy("Anna Stone", function(e) return e.prefix == "TstEvt" end) end
local function SentSince(t0) return bus:sentBy("Anna Stone", function(e) return e.t >= t0 end) end
local function WithinGameLimits(label)
  local over, busiest = bus:overGameLimits("Anna Stone")
  check(over == 0 and busiest <= GAME.CHANNEL_PER_SECOND,
    ("%s: never over the game's %d per prefix (+1/s) or %d per second on the channel (%d over, busiest second %d)")
      :format(label, GAME.PREFIX_BURST, GAME.CHANNEL_PER_SECOND, over, busiest))
end
local results = {}
local N = 20
for i = 1, N do Send(a, "m" .. i, function(s) results[i] = s end) end
sched:advance(INSTANT)
check(#ownEvt() == GAME.PREFIX_BURST, ("%d queued on one prefix: the first %d go out within %.2f s (%d)")
  :format(N, GAME.PREFIX_BURST, INSTANT, #ownEvt()))
sched:advance(N - GAME.PREFIX_BURST + 1)
local sends = ownEvt()
check(#sends == N and sends[1].msg == "m1" and sends[N].msg == "m" .. N, "then one per second, all " .. N .. " in order (" .. #sends .. ")")
sched:advance(5)
check(results[1] == "delivered" and results[N] == "delivered", "every message reports its echo (delivered)")
sched:advance(60)
check(math.abs(a.RQ:CommState().tokens - C.GUILD_BURST) < 1e-9, "idle: the shared bucket refills to its burst (" .. a.RQ:CommState().tokens .. ")")
local P4 = { "TstA", "TstB", "TstC", "TstD" }
local t0 = sched.t
for i = 1, C.GUILD_BURST + 1 do SendOn(a, P4[(i - 1) % #P4 + 1], "s" .. i) end
sched:advance(INSTANT)
check(#SentSince(t0) == C.GUILD_BURST, ("%d queued at once on %d prefixes: %d go out within %.2f s (%d)")
  :format(C.GUILD_BURST + 1, #P4, C.GUILD_BURST, INSTANT, #SentSince(t0)))
sched:advance(1 / C.GUILD_RATE + C.TICK)
local burst = SentSince(t0)
local refillGap = burst[C.GUILD_BURST + 1] and burst[C.GUILD_BURST + 1].t - burst[C.GUILD_BURST].t
check(refillGap and burst[C.GUILD_BURST + 1].msg == "s" .. (C.GUILD_BURST + 1) and refillGap >= 1 / C.GUILD_RATE - 1e-9,
  ("the next one waits for the shared bucket to refill (%s s later, one token per %.3f s)"):format(tostring(refillGap), 1 / C.GUILD_RATE))
sched:advance(30)
t0 = sched.t
for i = 1, GAME.PREFIX_BURST + 1 do SendOn(a, "TstOne", "o" .. i) end
sched:advance(INSTANT)
check(#SentSince(t0) == GAME.PREFIX_BURST, ("%d on one prefix: %d go out at once (%d)"):format(GAME.PREFIX_BURST + 1, GAME.PREFIX_BURST, #SentSince(t0)))
sched:advance(1.5)
local one = SentSince(t0)
local prefixGap = one[GAME.PREFIX_BURST + 1] and one[GAME.PREFIX_BURST + 1].t - one[GAME.PREFIX_BURST].t
check(prefixGap and prefixGap >= 1 / GAME.PREFIX_RATE - 1e-9 and prefixGap <= 1 / GAME.PREFIX_RATE + INSTANT,
  ("the %dth about 1 s later, when the prefix refills (%s s)"):format(GAME.PREFIX_BURST + 1, tostring(prefixGap)))
sched:advance(30)
local P10, heard = {}, 0
for i = 1, 10 do
  P10[i] = "TstS" .. i
  Lane(a, P10[i])
  Lane(b, P10[i]):OnMessage(function() heard = heard + 1 end)
end
t0 = sched.t
local steady, longest = 60 * GAME.SAFE_RATE, 0
for i = 1, steady do sched:at(t0 + (i - 1) / GAME.SAFE_RATE, function() SendOn(a, P10[(i - 1) % #P10 + 1], "u" .. i) end) end
for _ = 1, steady + GAME.SAFE_RATE do
  sched:advance(1 / GAME.SAFE_RATE)
  longest = math.max(longest, a.RQ:CommState().queued)
end
check(#SentSince(t0) == steady and longest <= 1,
  ("%d per second for 60 s on %d prefixes: all %d sent, the queue never holds more than %d"):format(GAME.SAFE_RATE, #P10, #SentSince(t0), longest))
sched:advance(5)
check(heard == steady, ("and the guildmate reads all of them (%d of %d)"):format(heard, steady))
sched:advance(30)
t0 = sched.t
local LOGIN, order = { TstA = 12, TstB = 9, TstC = 6 }, {}
for round = 1, 12 do
  for _, p in ipairs({ "TstA", "TstB", "TstC" }) do if round <= LOGIN[p] then order[#order + 1] = p end end
end
for i, p in ipairs(order) do SendOn(a, p, "l" .. i) end
sched:advance(10)
local login = SentSince(t0)
local drained = login[#login] and login[#login].t - t0
check(#login == #order and drained <= 4, ("a login-like queue of %d on 3 prefixes (12, 9, 6) drains in %s s (<= 4)")
  :format(#order, tostring(drained)))
WithinGameLimits("all of the above")
sched:advance(60)
for _ = 1, C.GUILD_BURST - 1 do a.env.C_ChatInfo.SendAddonMessage("OtherAddon", "x", "GUILD") end
local countBefore = #ownEvt()
Send(a, "after-small-burst")
sched:advance(INSTANT)
local last = ownEvt()[countBefore + 1]
check(last and last.msg == "after-small-burst", "a token left after another addon's small burst: sent at once")
sched:advance(60)
for _ = 1, C.GUILD_BURST + 2 do a.env.C_ChatInfo.SendAddonMessage("OtherAddon", "x", "GUILD") end
check(a.RQ:CommState().tokens == 0, "a bigger foreign burst empties the shared bucket, never below 0")
t0 = sched.t
Send(a, "after-big-burst")
sched:advance(1 / C.GUILD_RATE - 0.01)
check(#ownEvt() == countBefore + 1, "then ours waits for the next token")
sched:advance(1)
last = ownEvt()[countBefore + 2]
check(last and last.msg == "after-big-burst" and last.t - t0 <= 1 / C.GUILD_RATE + C.TICK + 1e-9,
  ("and goes out once one refilled (%s s, a token every %.3f s)"):format(last and tostring(last.t - t0) or "-", 1 / C.GUILD_RATE))
sched:advance(120)
t0 = sched.t
local K = GAME.PREFIX_BURST + 4
for i = 1, K do sched:at(t0 + i - 1, function() Send(a, "b" .. i) end) end
sched:advance(K + 5)
local bs, slowest = {}, 0
for _, e in ipairs(ownEvt()) do if e.msg:match("^b%d+$") then bs[#bs + 1] = e end end
for i, e in ipairs(bs) do slowest = math.max(slowest, e.t - (t0 + i - 1)) end
check(#bs == K and slowest <= INSTANT, ("%d messages, one per second on one prefix: each goes out within %.2f s (slowest %.2f s)")
  :format(K, INSTANT, slowest))
local r1, r2
Send(a, "same", function(s) r1 = s end)
Send(a, "same", function(s) r2 = s end)
sched:advance(120)
check(r1 == "delivered" and r2 == "delivered", "two identical messages: both echoed (" .. tostring(r1) .. ", " .. tostring(r2) .. ")")

section("A refused send holds back only its own prefix")
sched, bus, a = Kit.Two()
local refusedA, triesA = true, 0
local passSend = a.env.C_ChatInfo.SendAddonMessage
a.env.C_ChatInfo.SendAddonMessage = function(prefix, ...)
  if refusedA and prefix == "TstA" then triesA = triesA + 1; return 9 end
  return passSend(prefix, ...)
end
t0 = sched.t
SendOn(a, "TstA", "a1"); SendOn(a, "TstA", "a2"); SendOn(a, "TstB", "b1")
sched:advance(INSTANT)
local outB = SentSince(t0)
check(#outB == 1 and outB[1].msg == "b1", ("prefix A refused: B's message goes out at once anyway (%s)"):format(tostring(outB[1] and outB[1].msg)))
sched:advance(10)
check(triesA >= 9 and triesA <= 11 and #SentSince(t0) == 1,
  ("the refused one is retried once per second (%d tries in 10 s), its prefix waits"):format(triesA))
refusedA = false
sched:advance(1 + INSTANT)
local outA = SentSince(t0)
check(#outA == 3 and outA[2].msg == "a1" and outA[3].msg == "a2", "once the game takes it, A's messages follow in their order")

section("A boss fight locks every addon message (code 11): one probe at a time, all of it goes out when the fight ends")
sched, bus, a = Kit.Two()
local attempts = 0
local lockedSend = a.env.C_ChatInfo.SendAddonMessage
a.env.C_ChatInfo.SendAddonMessage = function(...)
  if a.lockdown then attempts = attempts + 1 end
  return lockedSend(...)
end
a.lockdown = true
local lockResults, P3 = {}, { "TstA", "TstB", "TstC" }
t0 = sched.t
for i = 1, 24 do SendOn(a, P3[(i - 1) % #P3 + 1], "k" .. i, function(s) lockResults[i] = s end) end
sched:advance(20)
check(#SentSince(t0) == 0 and attempts >= 2 and attempts <= 20 / C.LOCK_PROBE + 1,
  ("24 queued on 3 prefixes during the fight: %d attempts in 20 s, one probe per %d s for the whole queue"):format(attempts, C.LOCK_PROBE))
check(a.RQ:CommState().queued == 24 and next(lockResults) == nil and a.RQ:OverviewSyncState() == "locked",
  ("nothing is dropped, and /rq says it waits for the boss fight to end (%s)"):format(a.RQ:OverviewSyncState()))
a.lockdown = false
local endedAt = sched.t
a.fire("ENCOUNTER_END", 1144, "Edwin VanCleef", 1, 5, 1)
sched:advance(INSTANT)
check(#SentSince(t0) == C.GUILD_BURST, ("the boss dies: %d go out at once (%d)"):format(C.GUILD_BURST, #SentSince(t0)))
sched:advance(5)
local afterFight = SentSince(t0)
local fightDrained = afterFight[24] and afterFight[24].t - endedAt
check(#afterFight == 24 and fightDrained <= 3, ("and the whole queue within %s s (<= 3)"):format(tostring(fightDrained)))
WithinGameLimits("after the fight")
a.lockdown = true
SendOn(a, "TstA", "probe")
sched:advance(7)
a.lockdown = false
local freedAt = sched.t
sched:advance(C.LOCK_PROBE + INSTANT)
local probe = bus:sentBy("Anna Stone", function(e) return e.msg == "probe" end)[1]
check(probe and probe.t - freedAt <= C.LOCK_PROBE + INSTANT,
  ("no ENCOUNTER_END: the next probe finds the lock gone (%s s later)"):format(probe and tostring(probe.t - freedAt) or "-"))

section("Instances and combat don't hold; a refused send stays queued")
sched, bus, a = Kit.Two()
a.instance = true
local inside
Send(a, "x", function(s) inside = s end)
sched:advance(5)
check(inside == "delivered" and #ownEvt() == 1, "inside an instance a message goes out and is echoed (" .. tostring(inside) .. ")")
check(a.RQ:OverviewSyncState() == "ok", "and the /rq sync line says ok, not paused (" .. a.RQ:OverviewSyncState() .. ")")
sched, bus, a = Kit.Two()
local queuedIn = {}
for i = 1, 5 do Send(a, "q" .. i, function(s) queuedIn[i] = s end) end
a.instance = true
a.fire("PLAYER_ENTERING_WORLD")
sched:advance(30)
check(#ownEvt() == 5 and queuedIn[5] == "delivered",
  ("entering an instance keeps the queue and delivers it (%d of %d)"):format(#ownEvt(), 5))
sched, bus, a = Kit.Two()
a.combat = true
local inCombat
Send(a, "c", function(s) inCombat = s end)
sched:advance(5)
check(inCombat == "delivered", "in combat a message goes out at once (" .. tostring(inCombat) .. ")")
local refuse, tries = nil, 0
local hookedSend = a.env.C_ChatInfo.SendAddonMessage
a.env.C_ChatInfo.SendAddonMessage = function(...)
  if refuse then tries = tries + 1; return refuse end
  return hookedSend(...)
end
local refused, txTrace
a.RQ.Trace = function(_, cat, msg, data) if cat == "comm.tx" and data == "TstEvt r" then txTrace = msg end end
refuse = 9
Send(a, "r", function(s) refused = s end)
sched:advance(60)
check(refused == nil and #ownEvt() == 1 and tries >= 2 and tries <= 60 / C.RETRY + 1,
  ("a send the game refuses (code 9) stays queued and is retried at most once per %d s (%d tries in 60 s)"):format(C.RETRY, tries))
check(txTrace == "error 9", "the trace shows the game's own result code (" .. tostring(txTrace) .. ")")
a.combat, refuse = false, nil
a.fire("PLAYER_REGEN_ENABLED")
sched:advance(5)
check(refused == "delivered", "once the game takes it again it goes out within seconds (" .. tostring(refused) .. ")")
local sr = a.newModule("PosR"):NewRawChannel({ prefix = "TstRef", lane = "state" })
sched:advance(120)
refuse = 9
local okRefused, whyRefused = sr:TrySend("P;1")
refuse = nil
check(not okRefused and whyRefused == "send error" and a.RQ:CommState().hold == 0,
  "a refused state-lane send holds nothing (" .. tostring(whyRefused) .. ")")

section("Holds: throttled, busy guild")
sched, bus, a = Kit.Two()
a.throttle = true
t0 = sched.t
Send(a, "z")
sched:advance(1)
a.throttle = false
sched:advance(C.HOLD_THROTTLED - 1.5)
check(#ownEvt() == 0 and a.RQ:CommState().hold > 0, ("a throttled result holds sending for %d s"):format(C.HOLD_THROTTLED))
sched:advance(1)
local afterHold = ownEvt()[1]
check(afterHold and afterHold.t - t0 <= C.HOLD_THROTTLED + 2 * C.TICK + 1e-9,
  ("after the hold it goes out (%s s after it was queued)"):format(afterHold and tostring(afterHold.t - t0) or "-"))
local sched2, bus2 = Kit.Setup()
local cs = { Kit.Client(sched2, bus2, "Anna Stone") }
local noisy = math.ceil(C.BUSY_HEARD / C.HEARD_PER_SENDER)
for i = 1, noisy do cs[#cs + 1] = Kit.Client(sched2, bus2, "Noisy" .. i .. " Field") end
for _, c in ipairs(cs) do c.login() end
sched2:advance(5)
for _ = 1, C.HEARD_PER_SENDER + 4 do Send(cs[2], "noise") end
sched2:advance(10)
Send(cs[1], "solo")
sched2:advance(5)
check(#bus2:sentBy("Anna Stone", OnPrefix("TstEvt")) == 1, ("one chatty client (%d messages) doesn't hold Anna"):format(C.HEARD_PER_SENDER + 4))
sched2:advance(90)
for i = 2, #cs do for _ = 1, C.HEARD_PER_SENDER do Send(cs[i], "noise") end end
sched2:advance(10)
check(#cs[1].RQ.Comm.heard >= C.BUSY_HEARD, ("%d senders x %d heard (counted %d)"):format(noisy, C.HEARD_PER_SENDER, #cs[1].RQ.Comm.heard))
Send(cs[1], "mine")
sched2:advance(5)
check(#bus2:sentBy("Anna Stone", OnPrefix("TstEvt")) == 1, ("busy guild (%d+ event messages heard in 60 s): Anna holds"):format(C.BUSY_HEARD))
sched2:advance(90)
check(#bus2:sentBy("Anna Stone", OnPrefix("TstEvt")) == 2, "and sends once it quiets down")

section("A chatty other addon doesn't hold the suite back (in game: War Effort sends every 5-50 s)")
sched, bus, a = Kit.Two()
local every = 0.25
sched:at(sched.t + 1, function() a.env.C_ChatInfo.SendAddonMessage("WEFF1", "x", "GUILD") end, every)
sched:advance(60)
local got3 = {}
local queuedAt = sched.t
for i = 1, 3 do Send(a, "chatty" .. i, function(s) got3[i] = s end) end
sched:advance(INSTANT)
local own = ownEvt()
check(#own == 3 and own[3].t - queuedAt <= INSTANT,
  ("another addon sending %d per second leaves room: all 3 of ours go out within %.2f s (%d sent)"):format(1 / every, INSTANT, #own))
sched:advance(5)
check(got3[3] == "delivered", "and are echoed (" .. tostring(got3[3]) .. ")")

section("Slow mode: our messages never come back")
sched, bus, a = Kit.Two()
bus.drop = function(sender) return sender == "Anna Stone" end
local lost = 0
for i = 1, 3 do Send(a, "lost" .. i, function(s) if s == "lost" then lost = lost + 1 end end) end
sched:advance(300)
check(lost >= 2 and a.RQ:CommState().slow, "no echo for 120 s: lost, then slow mode")
check(a.printedMatch("sending slowly") ~= nil, "the player is told once")
do
  local before = #bus:sentBy("Anna Stone")
  for i = 1, 10 do Send(a, "slow" .. i) end
  sched:advance(600)
  local n = #bus:sentBy("Anna Stone") - before
  check(a.RQ:CommState().slow and n <= 2, "while slow: 10 queued events, 600 s -> at most 2 sent (1 per 5 min), sent " .. n)
end
bus.drop = function() return false end
a.RQ:CommResume()
check(not a.RQ:CommState().slow, "CommResume leaves slow mode")
sched, bus, a = Kit.Two()
local deliveredBefore = a.RQ:CommState().delivered
Send(a, "fine")
sched:advance(40)
check(a.RQ:CommState().delivered == deliveredBefore + 1 and not a.RQ:CommState().slow, "first message echoed")
bus.drop = function(sender) return sender == "Anna Stone" end
for i = 1, 2 do Send(a, "gone" .. i) end
sched:advance(400)
check(a.RQ:CommState().slow, "later echoes stop for 120 s after a loss: slow mode")
bus.drop = function() return false end
Send(a, "back")
sched:advance(700)
check(not a.RQ:CommState().slow, "the next echo ends slow mode")

section("Slow mode: one lost message is not enough")
sched, bus, a = Kit.Two()
bus.drop = function(sender) return sender == "Anna Stone" end
local single
Send(a, "hiccup", function(s) single = s end)
sched:advance(300)
check(single == "lost" and not a.RQ:CommState().slow, "one loss, then 300 s without an echo: still normal pace")
check(a.printedMatch("sending slowly") == nil, "and no warning in chat")
bus.drop = function() return false end
local nextAt = sched.t
Send(a, "after")
sched:advance(30)
local afterHiccup = bus:sentBy("Anna Stone", function(e) return e.msg == "after" end)[1]
check(afterHiccup and afterHiccup.t - nextAt <= 2, "the next event goes out right away (" .. tostring(afterHiccup and afterHiccup.t - nextAt) .. " s)")

section("Slow mode: the warning speaks the player's language")
sched, bus, a = Kit.Two({ a = { locale = "deDE" } })
bus.drop = function(sender) return sender == "Anna Stone" end
for i = 1, 2 do Send(a, "verloren" .. i) end
sched:advance(300)
check(a.RQ:CommState().slow and a.printedMatch("langsam") ~= nil and a.printedMatch("sending slowly") == nil,
  "two losses: slow mode, told in German")

section("Slow mode: the /rq overview offers a way out")
a.RQ:ToggleOverview()
local ov = a.env.RavenquillExpeditionOverview
local retry = ov and ov.home.retry
check(retry and retry:IsShown() and retry:GetText() == "Jetzt erneut versuchen", "while slow, the sync line has a 'try again now' button")
bus.drop = function() return false end
local waitingAt = sched.t
Send(a, "wartet")
sched:advance(30)
check(#bus:sentBy("Anna Stone", function(e) return e.msg == "wartet" end) == 0, "a new event waits while slow")
if retry then retry._scripts.OnClick(retry) end
sched:advance(10)
local resent = bus:sentBy("Anna Stone", function(e) return e.msg == "wartet" end)[1]
check(not a.RQ:CommState().slow and resent ~= nil, "clicking it leaves slow mode and the waiting event goes out ("
  .. tostring(resent and resent.t - waitingAt) .. " s after it was queued)")
check(retry and not retry:IsShown(), "and the button goes away")
check(#a.errors == 0, "no Lua errors (" .. tostring(a.errors[1]) .. ")")

section("Record lane: whole records, replace, drop")
sched, bus, a, b = Kit.Two()
local ra = a.newModule("RecA"):NewRawChannel({ prefix = "TstRec", lane = "record" })
local rb = b.newModule("RecB"):NewRawChannel({ prefix = "TstRec", lane = "record" })
a.fire("PLAYER_LOGIN"); b.fire("PLAYER_LOGIN")
local got = {}
rb:OnMessage(function(sender, text) got[#got + 1] = sender .. ":" .. text end)
local done
ra:SendRecord("self", { "c1", "c2", "c3" }, { onDone = function() done = true end })
ra:SendRecord("self", { "n1", "n2" }, { onDone = function() done = "new" end })
sched:advance(100)
check(table.concat(got, ",") == "Anna Stone:n1,Anna Stone:n2" and done == "new", "an unstarted record is replaced by a newer one with the same key")
Send(a, "evt")
ra:SendRecord("r:x", { "r1", "r2" })
sched:advance(2)
check(bus:sentBy("Anna Stone", OnPrefix("TstEvt", "TstRec"))[3].msg == "evt", "events go before record chunks")
sched:advance(120)
a.throttle = true
local dropped
ra:SendRecord("late", { "x1" }, { onDrop = function(why) dropped = why end })
sched:advance(400)
check(dropped == "timeout", "a record not started within 5 min is dropped whole (" .. tostring(dropped) .. ")")
a.throttle = false

section("State lane: now or never, lowest priority")
sched, bus, a, b = Kit.Two()
local sa = a.newModule("PosA"):NewRawChannel({ prefix = "TstPos", lane = "state" })
local sb = b.newModule("PosB"):NewRawChannel({ prefix = "TstPos", lane = "state" })
a.fire("PLAYER_LOGIN"); b.fire("PLAYER_LOGIN")
local heardPos = 0
sb:OnMessage(function() heardPos = heardPos + 1 end)
check(sa:TrySend("P;1") == true, "TrySend sends when nothing waits")
sched:advance(C.STATE_QUIET - 1)
local ok, why = sa:TrySend("P;2")
check(not ok and why:find("another addon sent", 1, true), ("not again within %d s: %s"):format(C.STATE_QUIET, tostring(why)))
sched:advance(2)
ok = sa:TrySend("P;2b")
check(ok, ("after %d s quiet it may send again (a token left)"):format(C.STATE_QUIET))
Send(a, "first")
sched:advance(20)
Send(a, "q1"); Send(a, "q2"); Send(a, "q3")
ok, why = sa:TrySend("P;3")
check(not ok and why:find("waiting", 1, true), "a queued event goes first: " .. tostring(why))
ok = sa:TrySend("P;4", { starving = true })
check(not ok, "even starving, a waiting event wins")
sched:advance(200)
for _ = 1, C.STATE_MAX_60 do a.env.C_ChatInfo.SendAddonMessage("OtherAddon", "x", "GUILD") end
sched:advance(C.STATE_QUIET + 1)
ok, why = sa:TrySend("P;5")
check(not ok and why:find("in 60 s", 1, true), ("%d+ GUILD sends in 60 s: refused: %s"):format(C.STATE_MAX_60, tostring(why)))
ok = sa:TrySend("P;6", { starving = true })
check(ok, "starving waives the quiet rules once")
sched:advance(5)
check(heardPos == 3, "the receiver got the three state messages that were sent (" .. heardPos .. ")")
local sentBefore = sa:Status().sent
check(sa:SendNow("L;1") == true, "SendNow: best effort now")
check(sa:Status().sent == sentBefore + 1, ("SendNow counts in the channel's sent statistics (%d -> %d)"):format(sentBefore, sa:Status().sent))
sched:advance(200)
local wireBefore = #bus:sentBy("Anna Stone")
ok, why = sa:TrySend("P;\0x", { starving = true })
check(not ok and #bus:sentBy("Anna Stone") == wireBefore, "TrySend refuses a NUL byte: " .. tostring(why))
check(sa:SendNow("L;\0x") == false and #bus:sentBy("Anna Stone") == wireBefore, "SendNow refuses a NUL byte")

section("Intake caps and busy counting by lane")
sched, bus, a, b = Kit.Two()
sb = b.newModule("PosB2"):NewRawChannel({ prefix = "TstPos", lane = "state" })
b.fire("PLAYER_LOGIN")
local n = 0
sb:OnMessage(function() n = n + 1 end)
for i = 1, C.INTAKE_STATE_PER_MIN + 5 do b.fire("CHAT_MSG_ADDON", "TstPos", "x" .. i, "GUILD", "Cora Vale-Realm") end
check(n == C.INTAKE_STATE_PER_MIN, ("state prefixes: at most %d per sender per minute (%d)"):format(C.INTAKE_STATE_PER_MIN, n))
check(C.INTAKE_STATE_PER_MIN >= 60 / C.STATE_QUIET and C.INTAKE_PER_MIN >= C.GUILD_BURST + 60 * C.GUILD_RATE,
  ("intake caps read everything one paced client can send: events %d (bucket allows %d per 60 s), state %d (one per %d s)")
    :format(C.INTAKE_PER_MIN, C.GUILD_BURST + 60 * C.GUILD_RATE, C.INTAKE_STATE_PER_MIN, C.STATE_QUIET))
local heardBefore = #b.RQ.Comm.heard
check(heardBefore == 0, "state messages don't count towards the busy hold")
local m = 0
local zz = b.newModule("ZZ"):NewRawChannel({ prefix = "TstZZ", lane = "event" })
zz:OnMessage(function() m = m + 1 end)
for i = 1, C.INTAKE_PER_MIN + 5 do b.fire("CHAT_MSG_ADDON", "TstZZ", "x" .. i, "GUILD", "Dora Field-Realm") end
check(m == C.INTAKE_PER_MIN and #b.RQ.Comm.heard == C.HEARD_PER_SENDER,
  ("event prefix: %d per sender per minute, at most %d count as busy (%d, %d)"):format(C.INTAKE_PER_MIN, C.HEARD_PER_SENDER, m, #b.RQ.Comm.heard))
sched:advance(61)
for i = 1, 3 do b.fire("CHAT_MSG_ADDON", "TstZZ", "y" .. i, "GUILD", "Dora Field-Realm") end
check(m == C.INTAKE_PER_MIN + 3, "a minute later the same sender is read again")

section("Registration rules and the foreign-send hook")
local tm = a.newModule("Tags")
check((pcall(tm.NewChannel, tm, { tag = "~T" })), "a free tag works")
check(not pcall(tm.NewChannel, tm, { tag = "~T" }), "the same tag twice: error")
check(a.RQ.RegisterComm == nil and a.RQ.SendGuild == nil and a.RQ.CanSendGuild == nil, "the old sync API is gone (channels only)")
check(pcall(tm.NewRawChannel, tm, { prefix = "TstDup" }) and not pcall(tm.NewRawChannel, tm, { prefix = "TstDup" }), "a prefix twice: error")
check(not pcall(tm.NewRawChannel, tm, { prefix = "RQE1" }), "the core prefix can't be taken")
local before = a.RQ:CommState()
a.env.C_ChatInfo.SendAddonMessage("OtherAddon", "hi", "GUILD")
local after = a.RQ:CommState()
check(after.foreign == before.foreign + 1, "another addon's GUILD send is counted (and costs a token)")
a.env.C_ChatInfo.SendAddonMessage("OtherAddon", "hi", "WHISPER")
check(a.RQ:CommState().foreign == after.foreign, "a whisper is not")

section("Schema channels")
sched, bus, a, b = Kit.Two()
local function Fishing(c)
  local mod = c.newModule("Fish")
  local ch = mod:NewChannel({ tag = "F", version = 1 })
  ch:Define("catch", { lane = "event", from = "self", fields = { { "who", "key" }, { "item", "int", 1, 9999999 },
    { "q", "int", 0, 8, opt = true }, { "note", "text", 20 }, { "cls", "class" }, { "t", "time" }, { "big", "flag" },
    { "kind", "enum", { "fish", "junk" } }, { "w", "b36", 0, 46655 } } })
  return mod, ch
end
local _, cha = Fishing(a)
local _, chb = Fishing(b)
local caught = {}
chb:On("catch", function(sender, msg) caught[#caught + 1] = { sender = sender, msg = msg } end)
local status
cha:Send("catch", { who = "Anna Stone", item = 6522, note = "Großer |cffff0000Fisch|r; echt", cls = "MAGE", t = a.RQ:Now(),
  big = true, kind = "fish", w = 1234 }, { onResult = function(s) status = s end })
sched:advance(10)
local wire = bus:sentBy("Anna Stone", OnPrefix("RQE1"))[1]
check(wire and wire.prefix == "RQE1" and wire.msg == "F;1;catch;Anna Stone;6522;;Großer Fisch echt;7;" .. a.RQ:Now() - 10 + 0 .. ";1;fish;ya"
  or (wire and wire.msg:match("^F;1;catch;Anna Stone;6522;;Großer Fisch echt;7;%d+;1;fish;ya$")), "wire format: " .. tostring(wire and wire.msg))
local c1 = caught[1]
check(c1 and c1.sender == "Anna Stone" and c1.msg.item == 6522 and c1.msg.q == nil and c1.msg.cls == "MAGE" and c1.msg.big == true
  and c1.msg.kind == "fish" and c1.msg.w == 1234 and c1.msg.note == "Großer Fisch echt", "decoded on the other client")
check(status == "delivered", "onResult: delivered (" .. tostring(status) .. ")")
local function inject(text, sender)
  b.RQ.Comm.intake = {}
  b.fire("CHAT_MSG_ADDON", "RQE1", text, "GUILD", (sender or "Anna Stone") .. "-Realm")
end
local now = a.RQ:Now()
inject("F;2;catch;Anna Stone;1;;x;1;" .. now .. ";0;fish;1")
inject("F;1;catch;Anna Stone;1;;x;1;" .. now .. ";0;fish")
inject("F;1;catch;Cora Vale;1;;x;1;" .. now .. ";0;fish;1")
inject("F;1;catch;Anna Stone;0;;x;1;" .. now .. ";0;fish;1")
inject("F;1;catch;Anna Stone;1;;x;1;" .. (now + 9999) .. ";0;fish;1")
inject("F;1;catch;Anna Stone;1;;x;1;" .. now .. ";0;shark;1")
inject("F;1;nope;1")
local rej = chb:Status().rejected
check(#caught == 1, "nothing invalid reached the handler")
check(rej["version"] == 1 and rej["field w"] == 1 and rej["not the sender"] == 1 and rej["field item"] == 1
  and rej["field t"] == 1 and rej["field kind"] == 1 and rej["unknown type"] == 1, "each rejection counted by reason")
for i = 1, 200 do inject("F;" .. (100 + i) .. ";catch") inject("F;1;bogus" .. i .. ";1") end
local keys = 0
for _ in pairs(chb:Status().rejected) do keys = keys + 1 end
check(keys <= 8 and chb:Status().rejected["version"] == 201, "400 malformed messages add no new keys (" .. keys .. " keys)")
for what, bad in pairs({ ["item 0"] = { item = 0 }, ["item inf"] = { item = math.huge }, ["item NaN"] = { item = 0 / 0 },
  ["w above hi"] = { w = 46656 }, ["w inf"] = { w = math.huge }, ["class unknown"] = { cls = "PIRATE" } }) do
  local msg = { who = "Anna Stone", item = 1, note = "x", cls = "MAGE", t = now, big = false, kind = "fish", w = 1 }
  for k, v in pairs(bad) do msg[k] = v end
  check(cha:Encode("catch", msg) == nil, "encode refuses " .. what)
end
check(a.RQ.Wire.b36(math.huge) == "0" and a.RQ.Wire.b36(0 / 0) == "0" and a.RQ.Wire.b36(-5) == "0"
  and a.RQ.Wire.b36(2 ^ 60) == "0" and a.RQ.Wire.b36(46655) == "zzz", "b36: NaN, infinity, negative, huge -> 0; normal unchanged")
check(not pcall(function() a.newModule("StateType"):NewChannel({ tag = "ST", version = 1 }):Define("pos", { lane = "state",
  fields = {} }) end), "Define rejects lane = state (schema types are always event traffic)")
local dropped2
cha:Send("catch", { who = "Anna Stone", item = 1, note = "x", cls = "MAGE", t = now, big = false, kind = "nope", w = 1 },
  { onResult = function(s) dropped2 = s end })
check(dropped2 == "dropped", "a message that can't be encoded reports dropped")
local longCh = a.newModule("Long"):NewChannel({ tag = "LG", version = 1 })
longCh:Define("t", { fields = { { "a", "text", 200 }, { "b", "text", 200 } } })
local enc = longCh:Encode("t", { a = string.rep("x", 200), b = string.rep("y", 200) })
check(enc and #enc <= 250 and enc:find("x;y", 1, true), "too long: text fields are halved once")

section("Mixed versions: a released 0.2.0 client and a new one exchange highlights")
local OLD = DEV .. "fixtures/compat_0.2.0/"
local sched3, bus3 = Kit.Setup()
local function OldFiles()
  local list = {}
  for _, f in ipairs({ "Core.lua", "Comm.lua", "Overview.lua" }) do list[#list + 1] = { OLD .. "RavenquillExpedition/" .. f, "RavenquillExpedition" } end
  for _, f in ipairs({ "Locale.lua", "Highlights.lua", "Wire.lua", "Detectors.lua", "LogWindow.lua" }) do
    list[#list + 1] = { OLD .. "RavenquillExpedition_Highlights/" .. f, "RavenquillExpedition_Highlights" }
  end
  return list
end
local stub = function(env)
  env.C_Item = { GetItemInfo = function() end, GetDetailedItemLevelInfo = function() end, RequestLoadItemDataByID = function() end }
  env.C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() end }
  env.C_QuestLog = { GetNumQuestLogEntries = function() return 0 end }
  env.GetInventoryItemLink = function() end
  env.NUM_BAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS, env.NUM_BANKBAGSLOTS, env.BANK_CONTAINER = 4, 4, 6, -1
  env.LOOT_ITEM_SELF, env.LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
  env.LOOT_ITEM, env.LOOT_ITEM_MULTIPLE = "%s receives loot: %s.", "%s receives loot: %sx%d."
  env.RAID_CLASS_COLORS = {}
end
local function Released(version, more)
  return function(env, c)
    if more then more(env, c) end
    env.C_AddOns.GetAddOnMetadata = function(_, field) if field == "Version" then return version end end
  end
end
local new = Kit.Client(sched3, bus3, "Neu Mann", { addons = { "RavenquillExpedition_Highlights" }, setup = Released("0.9.2-beta", stub) })
local old = Kit.Client(sched3, bus3, "Alt Frau", { noCore = true, files = OldFiles(), setup = stub })
new.login(); old.login()
sched3:advance(5)
local function H(c) return c.RQ:GetModule("Highlights") end
local tNow = new.RQ:Now() - 100
H(new).channel:Send(H(new).ToMessage({ k = "level", t = tNow, who = "Neu Mann", lvl = 40, cls = "MAGE", id = "Neu Mann#" .. tNow .. "#1" }))
old.RQ:SendGuild("H", H(old).Encode({ k = "level", t = tNow, who = "Alt Frau", lvl = 30, cls = "ROGUE", id = "Alt Frau#" .. tNow .. "#1" }))
sched3:advance(30)
local function has(c, who) for _, e in ipairs((H(c):Log())) do if e.who == who then return true end end end
check(has(old, "Neu Mann"), "the 0.2.0 client stores the new client's highlight")
check(has(new, "Alt Frau"), "the new client stores the 0.2.0 client's highlight")
check(#new.errors == 0 and #old.errors == 0, "no Lua errors on either (" .. tostring(new.errors[1] or old.errors[1]) .. ")")
local oldPrinted = #old.printed
sched3:advance(C.VERSION_DELAY + C.VERSION_JITTER + 5)
local function OnRQE1(e) return e.prefix == "RQE1" end
local newSent = bus3:sentBy("Neu Mann", OnRQE1)
local oldReceived = tonumber(old.RQ:CommStatus():match("received (%d+)"))
local oldFromNew = 0
for _, e in ipairs((H(old):Log())) do if e.who == "Neu Mann" then oldFromNew = oldFromNew + 1 end end
check(#bus3:sentBy("Neu Mann", function(e) return e.msg == "V;1;v;0.9.2-beta" end) == 1 and oldReceived == #newSent,
  ("the 0.2.0 client receives the version announcement too (%s of %d messages)"):format(tostring(oldReceived), #newSent))
check(#old.errors == 0 and #old.printed == oldPrinted and oldFromNew == 1,
  "and drops its unknown tag silently: no error, no chat line, no extra highlight")

do
local RELEASED_INTAKE = 15
local LOGIN_PREFIXES = { "TstA", "TstB", "TstC" }
local function LoginQueue(c, tag)
  for i = 1, 27 do SendOn(c, LOGIN_PREFIXES[(i - 1) % 3 + 1], tag .. i) end
end
local function RQE1Burst(c, tag, count)
  local ch = c.newModule("Burst" .. tag):NewChannel({ tag = tag, version = 1 })
  ch:Define("m", { fields = { { "i", "int" } } })
  for i = 1, count do ch:Send("m", { i = i }) end
end
local function Since(onBus, who, from, pred)
  return onBus:sentBy(who, function(e) return e.t >= from and (not pred or pred(e)) end)
end
local function Drained(list) return list[#list] and list[#list].t - list[1].t or math.huge end

section("Mixed releases: a guildmate on an older release reads every message, 15 per minute")
do
local schedM, busM = Kit.Setup()
local sender = Kit.Client(schedM, busM, "Neu Mann", { random = Kit.Random(41) })
local elder = Kit.Client(schedM, busM, "Alt Frau", { noCore = true, files = OldFiles(), setup = stub, random = Kit.Random(42) })
elder.RQ.CommConst.INTAKE_PER_MIN = RELEASED_INTAKE
sender.login(); elder.login()
schedM:advance(5)
elder.RQ:SendGuild("X", "hallo")
schedM:advance(70)
check(sender.RQ:IsPeer("Alt Frau"), "precondition: the new client has heard the old one (the 0.2.0 fixture, reading "
  .. RELEASED_INTAKE .. " per sender per minute like every release up to 0.14.3)")
local elderBefore, start = elder.RQ.Comm.received, schedM.t
RQE1Burst(sender, "TB", 27)
schedM:advance(6)
check(#Since(busM, "Neu Mann", start) == RELEASED_INTAKE,
  ("27 queued: the first %d go out as fast as the game allows (%d within 6 s)"):format(RELEASED_INTAKE, #Since(busM, "Neu Mann", start)))
schedM:advance(50)
check(#Since(busM, "Neu Mann", start) == RELEASED_INTAKE, "the rest wait while the old guildmate is online")
schedM:advance(120)
local firstBurst = Since(busM, "Neu Mann", start, OnPrefix("RQE1"))
check(#firstBurst == 27 and firstBurst[RELEASED_INTAKE + 1].t - firstBurst[1].t >= 60,
  ("all 27 go out, the 16th %.1f s after the first"):format(firstBurst[RELEASED_INTAKE + 1] and firstBurst[RELEASED_INTAKE + 1].t - firstBurst[1].t or -1))
check(elder.RQ.Comm.received - elderBefore == 27,
  ("the old client reads all 27, none dropped by its intake limit (%d)"):format(elder.RQ.Comm.received - elderBefore))
check(busM:maxPer(60, "Neu Mann") <= RELEASED_INTAKE,
  ("never more than %d of ours in any 60 s, all prefixes (%d)"):format(RELEASED_INTAKE, busM:maxPer(60, "Neu Mann")))
local stateLane = sender.newModule("StateLane"):NewRawChannel({ prefix = "TstSt", lane = "state" })
schedM:advance(70)
RQE1Burst(sender, "TC", RELEASED_INTAKE)
schedM:advance(6)
local okState, whyState = stateLane:TrySend("s", { starving = true })
check(not okState and tostring(whyState):find("intake", 1, true) ~= nil,
  "a state-lane send waits too, even starving (" .. tostring(whyState) .. ")")
schedM:advance(70)
check(stateLane:TrySend("s", { starving = true }), "and goes once the minute has passed")
schedM:advance(70)
local t1 = schedM.t
RQE1Burst(sender, "TD", 27)
schedM:advance(20)
check(#Since(busM, "Neu Mann", t1) == RELEASED_INTAKE, "again 27 queued, " .. RELEASED_INTAKE .. " out, the rest wait")
busM:setOnline("Alt Frau", false)
elder.online = false
sender.fire("GUILD_ROSTER_UPDATE")
local offAt = schedM.t
schedM:advance(C.IDLE_TICK + 3)
local released = Since(busM, "Neu Mann", t1, OnPrefix("RQE1"))
check(#released == 27 and released[27].t - offAt <= C.IDLE_TICK + 3,
  ("the old guildmate goes offline: the cap lifts, all 27 out %.1f s later"):format(released[27] and released[27].t - offAt or -1))
check(#sender.errors + #elder.errors == 0, "no Lua errors (" .. tostring(sender.errors[1] or elder.errors[1]) .. ")")
end

section("Mixed releases: an announcement lifts the cap, a release without one brings it back")
do
local schedK, busK = Kit.Setup()
local ina = Kit.Client(schedK, busK, "Ina Vorn", { random = Kit.Random(43) })
ina.login()
schedK:advance(70)
ina.RQ:Peers()["Kai Neu"] = ina.RQ:Now() - 86400
local kai = Kit.Client(schedK, busK, "Kai Neu", { setup = Released("0.9.2-beta"), random = Kit.Random(44) })
ina.fire("GUILD_ROSTER_UPDATE")
local k0 = schedK.t
LoginQueue(ina, "k")
schedK:advance(5)
check(#Since(busK, "Ina Vorn", k0) == RELEASED_INTAKE,
  "Kai, heard yesterday and online, has not said what he reads: " .. RELEASED_INTAKE .. " go out, the rest wait")
kai.login()
local kaiSaid = schedK.t
schedK:advance(C.IDLE_TICK + 3)
local kq = Since(busK, "Ina Vorn", k0, OnPrefix(table.unpack(P3)))
local kaiAnnounce = busK:sentBy("Kai Neu", OnPrefix("RQEIntake1"))[1]
check(kaiAnnounce and kaiAnnounce.msg == tostring(C.INTAKE_PER_MIN),
  "Kai logs in with the update and says what he reads, on a prefix old releases never registered: " .. tostring(kaiAnnounce and kaiAnnounce.msg))
check(#kq == 27 and kq[27].t - kaiSaid <= C.IDLE_TICK + 3,
  ("Ina sends the other 12 right after (%.1f s), not a minute later"):format(kq[27] and kq[27].t - kaiSaid or -1))
schedK:advance(C.VERSION_DELAY + C.VERSION_JITTER + 5)
check(#busK:sentBy("Kai Neu", function(e) return e.msg == "V;1;v;0.9.2-beta" end) == 1, "precondition: Kai's release announced its version")
local k1 = schedK.t
LoginQueue(ina, "n")
schedK:advance(5)
local nq = Since(busK, "Ina Vorn", k1, OnPrefix(table.unpack(P3)))
check(#nq == 27 and Drained(nq) <= 4,
  ("his version announcement after his intake keeps him new: 27 drain in %.1f s"):format(Drained(nq)))
schedK:advance(C.REPLY_WINDOW + 60)
kai.env.C_ChatInfo.SendAddonMessage("RQE1", "V;1;v;0.14.3-beta", "GUILD")
schedK:advance(C.REPLY_JITTER + 70)
local k2 = schedK.t
LoginQueue(ina, "o")
schedK:advance(5)
check(#Since(busK, "Ina Vorn", k2) == RELEASED_INTAKE,
  "Kai comes back on an older release (a version announcement with no intake before it): the cap is back")
check(#ina.errors + #kai.errors == 0, "no Lua errors (" .. tostring(ina.errors[1] or kai.errors[1]) .. ")")
end

section("Mixed releases: with only updated guildmates online, a login queue drains at once")
do
local schedU, busU = Kit.Setup()
local bodo = Kit.Client(schedU, busU, "Bodo Hain", { setup = Released("0.9.2-beta"), random = Kit.Random(46) })
local cleo = Kit.Client(schedU, busU, "Cleo Ried", { setup = Released("0.9.2-beta"), random = Kit.Random(47) })
bodo.login(); cleo.login()
schedU:advance(C.VERSION_DELAY + C.VERSION_JITTER + C.REPLY_JITTER + 10)
local ute = Kit.Client(schedU, busU, "Ute Weide", { random = Kit.Random(45) })
local function IntakeBy(who, since) return Since(busU, who, since, OnPrefix("RQEIntake1")) end
local function Answers(since) return #IntakeBy("Bodo Hain", since) + #IntakeBy("Cleo Ried", since) end
local u0 = schedU.t
ute.login()
schedU:advance(5)
local uteSaid = IntakeBy("Ute Weide", u0)[1]
check(uteSaid and uteSaid.msg == tostring(C.INTAKE_PER_MIN) and Answers(u0) == 0,
  "Ute, new here, says at login what she reads; she knows nobody yet, so nobody answers: " .. tostring(uteSaid and uteSaid.msg))
local u1 = schedU.t
SendOn(bodo, "TstA", "hallo"); SendOn(cleo, "TstA", "hallo")
schedU:advance(10)
local uteAsks = IntakeBy("Ute Weide", u1)
check(ute.RQ:IsPeer("Bodo Hain") and ute.RQ:IsPeer("Cleo Ried") and #uteAsks == 1 and uteAsks[1].msg == C.INTAKE_PER_MIN .. "?"
  and Answers(u1) == 2,
  ("she then hears Bodo and Cleo, online before her: she asks once (%s), both answer (%d)"):format(
  tostring(uteAsks[1] and uteAsks[1].msg), Answers(u1)))
local u2 = schedU.t
LoginQueue(ute, "u")
schedU:advance(5)
local uq = Since(busU, "Ute Weide", u2, OnPrefix(table.unpack(P3)))
check(#uq == 27 and Drained(uq) <= 4, ("a queue of 27 on 3 prefixes drains in %.1f s (<= 4)"):format(Drained(uq)))
schedU:advance(70)
ute.online = false
local uteDb = ute.env.RavenquillExpeditionDB
local ute2 = Kit.Client(schedU, busU, "Ute Weide", { random = Kit.Random(48) })
ute2.env.RavenquillExpeditionDB = uteDb
local u3 = schedU.t
ute2.login()
local capAtLogin = ute2.RQ.IntakeCap and ute2.RQ:IntakeCap()
LoginQueue(ute2, "r")
schedU:advance(5)
local rq = Since(busU, "Ute Weide", u3, OnPrefix(table.unpack(P3)))
check(capAtLogin == C.INTAKE_PER_MIN, "after a /reload Ute still knows what both read (" .. tostring(capAtLogin) .. ")")
check(#rq == 27 and Drained(rq) <= 4, ("her login queue of 27 drains in %.1f s (<= 4)"):format(Drained(rq)))
SendOn(bodo, "TstA", "wieder"); SendOn(cleo, "TstA", "wieder")
schedU:advance(10)
check(#IntakeBy("Ute Weide", u3) == 1 and Answers(u3) == 0,
  ("she asks nobody, before or after hearing them again (%d sent, %d answers)"):format(#IntakeBy("Ute Weide", u3), Answers(u3)))
check(#ute.errors + #ute2.errors + #bodo.errors + #cleo.errors == 0,
  "no Lua errors (" .. tostring(ute.errors[1] or ute2.errors[1] or bodo.errors[1] or cleo.errors[1]) .. ")")
end
end

section("Suite version: announced once per session, an older release is told once")
check(new.RQ.NewerVersion("0.10.0", "0.9.9") and new.RQ.NewerVersion("1.0.0", "1.0.0-beta")
  and new.RQ.NewerVersion("0.9.1-beta", "0.9.1-alpha") and not new.RQ.NewerVersion("0.9.1-beta", "0.9.1-beta")
  and not new.RQ.NewerVersion("0.9.1", "0.10.0-alpha"),
  "release order: numbers compare as numbers, a plain release beats its -alpha / -beta")
check(not new.RQ.NewerVersion("dev", "0.1.0") and not new.RQ.NewerVersion("0.1.0", "dev") and not new.RQ.IsRelease("dev")
  and not new.RQ.IsRelease("") and new.RQ.IsRelease("0.9.2-beta"), "a dev build is neither newer nor older than anything")
local function Beacons(onBus, who) return onBus:sentBy(who, function(e) return e.prefix == "RQE1" and e.msg:find("^V;1;v;") ~= nil end) end
local function Count(c, needle)
  local hits = 0
  for _, line in ipairs(c.printed) do if line.text:find(needle, 1, true) then hits = hits + 1 end end
  return hits
end
local WINDOW = C.VERSION_DELAY + C.VERSION_JITTER + 5
local schedV, busV, anna, bert = Kit.Two({ a = { setup = Released("0.9.1-beta") }, b = { setup = Released("0.9.2-beta") } })
local dora = Kit.Client(schedV, busV, "Dora Dev")
dora.login()
schedV:advance(WINDOW)
local bertSaid = Beacons(busV, "Bert Hill")
check(#bertSaid == 1 and bertSaid[1].msg == "V;1;v;0.9.2-beta" and bertSaid[1].t >= C.VERSION_DELAY
  and bertSaid[1].t <= C.VERSION_DELAY + C.VERSION_JITTER + 2,
  ("one announcement %d-%d s after login, 16 bytes on RQE1 (%d, at %s s)"):format(C.VERSION_DELAY,
    C.VERSION_DELAY + C.VERSION_JITTER, #bertSaid, tostring(bertSaid[1] and bertSaid[1].t)))
check(#Beacons(busV, "Dora Dev") == 0, "a dev build (clone, no stamped version) announces nothing")
local NOTICE = "Bert Hill runs a newer version (0.9.2-beta, you have 0.9.1-beta). Update with CurseForge or WowUp."
check(Count(anna, NOTICE) == 1, "the older release is told in chat: " .. tostring(anna.printed[#anna.printed] and anna.printed[#anna.printed].text))
check(Count(bert, "newer") == 0 and Count(dora, "newer") == 0, "the newest release and the dev build are told nothing")
check(((anna.env.RavenquillExpeditionDB.peerVersions or {})["Testgilde@Realm"] or {})["Bert Hill"] == "0.9.2-beta"
  and dora.RQ:PeerVersions()["Anna Stone"] == "0.9.1-beta", "every client keeps each peer's version in SavedVariables")
check(anna.RQ:OverviewVersionLine() == "v0.9.1-beta  ·  |cffff8800update to 0.9.2-beta|r" and bert.RQ:OverviewVersionLine() == "v0.9.2-beta"
  and dora.RQ:OverviewVersionLine() == "dev", "the /rq footer shows the update: " .. anna.RQ:OverviewVersionLine())
local cora = Kit.Client(schedV, busV, "Cora Vale", { setup = Released("0.9.3-beta") })
cora.login()
schedV:advance(3 * 3600)
check(#Beacons(busV, "Anna Stone") == 1 and #Beacons(busV, "Bert Hill") == 1 and #Beacons(busV, "Cora Vale") == 1,
  "three hours later: still one announcement per client and session")
check(Count(anna, "runs a newer version") == 1 and anna.RQ:OverviewVersionLine():find("update to 0.9.3-beta", 1, true) ~= nil,
  "an even newer peer updates the footer without a second chat line")
check(Count(dora, "newer") == 0 and dora.RQ:PeerVersions()["Cora Vale"] == "0.9.3-beta", "the dev build stores it, still silent")
dora.env.C_ChatInfo.SendAddonMessage("RQE1", "V;1;v;dev", "GUILD")
schedV:advance(10)
check(anna.RQ:PeerVersions()["Dora Dev"] == nil and anna.RQ:IsPeer("Dora Dev"),
  "a hand-made announcement that is no release makes a peer, but no version is stored")
anna.RQ:ToggleOverview()
busV:setOnline("Bert Hill", false)
anna.fire("GUILD_ROSTER_UPDATE")
local versionLines = table.concat(anna.RQ:PeerVersionLines(), "\n")
check(versionLines == "|cff999999Bert Hill  0.9.2-beta|r\nCora Vale  0.9.3-beta\nDora Dev  ?",
  "the peer list for the dev panel names each guildmate's version, offline ones grey:\n" .. versionLines)
check(anna.env.RavenquillExpeditionOverview.home.version:GetText():find("update to 0.9.3-beta", 1, true) ~= nil,
  "the overview footer text carries the update")
local homeV = anna.env.RavenquillExpeditionOverview.home
rawget(homeV.versionHover, "_scripts").OnEnter(homeV.versionHover)
local hovered = table.concat(anna.env.GameTooltip.lines, "\n")
check(hovered == anna.RQ:OverviewPeersLine() .. "\n" .. versionLines,
  "hovering the version in the overview footer lists who runs which version:\n" .. hovered)
check(not homeV.motd:IsShown(), "no guild message: the overview shows none")
anna.motd = "Raid am Freitag, 20 Uhr"
anna.fire("GUILD_MOTD", anna.motd)
check(homeV.motd:IsShown() and homeV.motd.text:GetText() == "Raid am Freitag, 20 Uhr",
  "the guild message shows on the overview as soon as it changes (" .. tostring(homeV.motd.text:GetText()) .. ")")
check(table.concat(anna.RQ:DiagLines(), "\n"):find("Cora Vale 0.9.3-beta (", 1, true) ~= nil, "diagnostics list each peer's version")

local schedC, busC = Kit.Setup()
local eve = Kit.Client(schedC, busC, "Eve Rook", { setup = Released("0.9.2-beta") })
eve.combat = true
eve.login()
schedC:advance(WINDOW + 3 * C.VERSION_RETRY)
check(#Beacons(busC, "Eve Rook") == 1, "in combat when it is due: sent all the same")
eve.combat = false
schedC:advance(3600)
check(#Beacons(busC, "Eve Rook") == 1, "and never again (" .. #Beacons(busC, "Eve Rook") .. ")")

local schedF, busF, finn, gus = Kit.Two({ a = { setup = Released("0.9.1-beta") }, b = { setup = Released("0.9.1-beta") } })
local ida = Kit.Client(schedF, busF, "Ida Dev")
ida.login()
local finnCh = finn.newModule("Fmt"):NewChannel({ tag = "FM", version = 1 })
local gusCh = gus.newModule("Fmt"):NewChannel({ tag = "FM", version = 2 })
for _, ch in ipairs({ finnCh, gusCh, ida.newModule("Fmt"):NewChannel({ tag = "FM", version = 1 }) }) do
  ch:Define("x", { fields = { { "n", "int" } } })
end
schedF:advance(WINDOW)
check(Count(finn, "newer") == 0 and Count(gus, "newer") == 0, "precondition: same suite version, no notice")
gusCh:Send("x", { n = 1 })
gusCh:Send("x", { n = 2 })
finnCh:Send("x", { n = 3 })
schedF:advance(60)
check(Count(finn, "Bert Hill sends guild data in a newer format than this version reads.") == 1
  and finn.RQ:OverviewVersionLine() == "v0.9.1-beta  ·  |cffff8800update available|r",
  "a message in a newer channel format tells the reader once, at no message cost")
check(Count(gus, "newer") == 0 and gus.RQ:OverviewVersionLine() == "v0.9.1-beta", "an older format tells nobody anything")
check(Count(ida, "newer") == 0 and ida.RQ:OverviewVersionLine() == "dev", "a dev build that reads the newer format is not told either")

local schedS, busS = Kit.Setup()
local hana = Kit.Client(schedS, busS, "Hana Moor", { setup = Released("0.9.1-beta") })
local seenAt = hana.env.time() - 3600
hana.env.RavenquillExpeditionDB = { peersByGuild = { ["Testgilde@Realm"] = { ["Ivo Stern"] = seenAt } },
  peerVersions = { ["Testgilde@Realm"] = { ["Ivo Stern"] = "0.9.4", ["Old Gone"] = "1.0.0" }, ["Left@Realm"] = { x = "2.0.0" } } }
hana.login()
schedS:advance(WINDOW)
local hv = hana.env.RavenquillExpeditionDB.peerVersions
check(Count(hana, "Ivo Stern runs a newer version (0.9.4, you have 0.9.1-beta)") == 1 and Count(hana, "newer") == 1,
  "a newer version stored in an earlier session is told after login, nobody heard this session")
check(hv["Testgilde@Realm"]["Old Gone"] == nil and hv["Left@Realm"] == nil and hv["Testgilde@Realm"]["Ivo Stern"] == "0.9.4",
  "versions are pruned with their peers (and with guilds that have none)")
check(#anna.errors + #bert.errors + #cora.errors + #dora.errors + #eve.errors + #finn.errors + #gus.errors + #ida.errors
  + #hana.errors == 0,
  "no Lua errors on any client")

section("Review 2026-11-15: bounded lists, a module that never loads")
sched, bus, a, b = Kit.Two()
a.combat = true
for _ = 1, 2000 do
  a.env.C_ChatInfo.SendAddonMessage("OtherAddon", "x", "GUILD")
  sched:advance(1)
end
check(#a.RQ.Comm.sends <= 61, "2000 foreign sends over 2000 s while idle: the send list keeps only 60 s (" .. #a.RQ.Comm.sends .. ")")
a.combat = false
do
  local s3 = Kit.Setup()
  local c = Kit.Client(s3, bus, "Cora Vale")
  c.RQ:NewModule("Typo", { addon = "RavenquillExpedition_Typo", sv = "TypoDB" })
  c.login()
  check(c.printedMatch("Typo never loaded") ~= nil, "a module whose addon never loads is named at login")
  check(c.printedMatch("Comm never loaded") == nil and c.printedMatch("Example never loaded") == nil,
    "loaded modules are not named")
end

Kit.finish()
