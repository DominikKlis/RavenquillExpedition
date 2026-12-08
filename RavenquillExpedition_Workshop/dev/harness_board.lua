local ROOT = (arg[0]:gsub("[^/\\]*$", "")) .. "../"
local Kit = dofile(ROOT .. "../RavenquillExpedition/dev/testkit.lua")
local check, section = Kit.check, Kit.section
local CA = "RavenquillExpedition_Workshop"
local Files = dofile(ROOT .. "dev/files.lua")
local FILES = Files.kitFiles(Files.list({ except = { "Data/Sources.lua", "Data/ExtraSources.lua", "Auction.lua",
  "RecipeSources.lua", "UI" } }))
local DAY = 86400
local VEST, BOOTS, HILLMAN = 2160, 2149, 3762
local LW = "Leatherworking"

local GUILD = {
  { name = "Anna Stone", class = "ROGUE", level = 36 },
  { name = "Bert Hill", class = "DRUID", level = 35 },
  { name = "Cora Vale", class = "HUNTER", level = 31 },
  { name = "Dora Field", class = "WARRIOR", level = 35 },
  { name = "Emil Brook", class = "MAGE", level = 33 },
  { name = "Finn Moor", class = "PRIEST", level = 34 },
}
local GUILD_BY = {}
for _, g in ipairs(GUILD) do GUILD_BY[g.name] = g end
local CRAFTS = { ["Bert Hill"] = { VEST, HILLMAN }, ["Emil Brook"] = { VEST }, ["Finn Moor"] = { VEST } }

local sched = Kit.Scheduler({ trap = true })
local bus = Kit.Bus(sched)
bus.latency = 0.2
local clients = {}
local function advance(sec) sched:advance(sec) end

local function StubPlayer(env, kc, name)
  local first, surname = name:match("^(%S+) (%S+)$")
  local g = GUILD_BY[name]
  env.UnitName = function(u) if u == "player" then return first, surname end end
  env.UnitNameUnmodified = env.UnitName
  env.UnitClass = function(u) if u == "player" then return g.class, g.class end end
  env.UnitLevel = function(u) if u == "player" then return g.level end end
  env.UnitGUID = function(u) if u == "player" then return "G-" .. name end end
  env.UnitIsPlayer = function(u) return u == "player" end
  env.UnitIsUnit = function(a, b) return a == b end
  env.GetInventoryItemLink = function() return nil end
  env.GetNumSubgroupMembers = function() return 0 end
  env.GetNumGuildMembers = function() return #GUILD end
  env.GetGuildRosterInfo = function(i)
    local m = GUILD[i]
    if not m then return end
    local c = clients[m.name]
    return m.name, "Member", 1, m.level, m.class, "Zone", "", "", c ~= nil and c.online, 0, m.class
  end
  env.C_GuildInfo = { GuildRoster = function() end }
  env.C_Item = { GetItemInfoInstant = function() return nil end, GetItemInfo = function() return nil end,
    GetItemStats = function() return {} end }
  env.C_SpellBook = { IsSpellKnown = function() return false end }
  kc.known = {}
  for _, id in ipairs(CRAFTS[name] or {}) do kc.known[id] = true end
  env.IsPlayerSpell = function(id) return kc.known[id] == true end
  env.GetProfessions = function() if CRAFTS[name] then return 1 end end
  env.GetProfessionInfo = function(i) if i == 1 and CRAFTS[name] then return LW, nil, 250, 300, nil, nil, 165 end end
  local send = env.C_ChatInfo.SendAddonMessage
  env.C_ChatInfo.SendAddonMessage = function(prefix, msg, chan)
    assert(#msg <= 255, "message over 255 bytes: " .. #msg)
    assert(chan == "GUILD", "non-GUILD send: " .. tostring(chan))
    return send(prefix, msg, chan)
  end
end

local function Login(name, db)
  if clients[name] then clients[name].online = false end
  local g = GUILD_BY[name]
  local c = Kit.Client(sched, bus, name, { class = g.class, level = g.level, epoch = 1800000000, random = Kit.Random(#name * 13),
    files = FILES, setup = function(env, kc)
      StubPlayer(env, kc, name)
      env.RavenquillExpeditionWorkshopDB = db or {}
    end })
  c.GCA = c.ns[CA].GCA
  clients[name] = c
  c.login()
  return c
end

local function Logout(c) c.online = false end
local function SavedDB(c) return c.env.RavenquillExpeditionWorkshopDB end

local function Online()
  local out = {}
  for _, g in ipairs(GUILD) do
    local c = clients[g.name]
    if c and c.online then out[#out + 1] = c end
  end
  return out
end

local function StateOf(c, key)
  local o = c.GCA:Order(key)
  if not o then return "none" end
  return o.state .. (o.crafter and (":" .. o.crafter) or "") .. "#" .. o.seq
end

local function Everywhere(key, want)
  local wrong = {}
  for _, c in ipairs(Online()) do
    local got = StateOf(c, key)
    if got ~= want then wrong[#wrong + 1] = c.name .. "=" .. got end
  end
  return #wrong == 0, table.concat(wrong, ", ")
end

local function Actions(c, key)
  local o = c.GCA:Order(key)
  return o and table.concat(c.GCA:OrderActions(o), ",") or "-"
end

local function InList(c, list, key)
  for _, o in ipairs(c.GCA:OrderLists()[list]) do
    if c.GCA.OrderKey(o) == key then return true end
  end
  return false
end

local function BoardSends(who, from)
  local n = 0
  for i = (from or 0) + 1, #bus.log do
    local e = bus.log[i]
    if e.sender == who and e.msg:find("^WB;") then n = n + 1 end
  end
  return n
end

local function Inject(sender, body)
  for _, c in ipairs(Online()) do
    if c.name ~= sender then c.fire("CHAT_MSG_ADDON", "RQE1", body, "GUILD", sender .. "-Realm") end
  end
end

local function Forge(c, key, over)
  local m = {}
  for k, v in pairs(c.GCA:Order(key)) do m[k] = v end
  for k, v in pairs(over) do m[k] = v end
  if over.crafter == false then m.crafter = nil end
  return assert(c.GCA.board.channel:Encode("e", m))
end

local function NoErrors()
  local n = 0
  for _, c in pairs(clients) do n = n + #c.errors end
  return n == 0
end

local function WithinGameLimits(who)
  local over, busiest = bus:overGameLimits(who)
  return over == 0 and busiest <= Kit.GAME.CHANNEL_PER_SECOND, over, busiest
end

local A, B, C, E = Login("Anna Stone"), Login("Bert Hill"), Login("Cora Vale"), Login("Emil Brook")
advance(240)

section("Setup: who knows the vest")
check(B.GCA:IsKnown(VEST, LW) and E.GCA:IsKnown(VEST, LW) and not C.GCA:IsKnown(VEST, LW) and not A.GCA:IsKnown(VEST, LW),
  "Bert and Emil know the Embossed Leather Vest, Anna and Cora do not")

section("A request reaches every guildmate")
local mark = #bus.log
local first = A.GCA:RequestOrder(LW, VEST, 2, "  green |cffff0000please|r; size M\n ")
local key = A.GCA.OrderKey(first)
advance(5)
check(first.note == "green please size M", "the note is cleaned before it is stored: " .. first.note)
local sent = bus.log[mark + 1]
check(BoardSends("Anna Stone", mark) == 1 and sent.msg == ("WB;1;e;Anna Stone;%s;Leatherworking;1o0;2;open;1;;Anna Stone;%d;;green please size M")
  :format(key:match("#(.*)$"), first.t), "one message with the order's fields in schema order: " .. sent.msg)
check(Everywhere(key, "open#1"), "every online guildmate stored the open order")
check(InList(B, "craftable", key) and InList(E, "craftable", key) and not InList(C, "craftable", key) and not InList(A, "craftable", key),
  "'I can craft' lists it for Bert and Emil, not for Cora or the requester")
check(InList(C, "open", key) and InList(A, "open", key) and InList(A, "mine", key) and not InList(B, "mine", key),
  "'All open' lists it for everyone and 'Mine' only for Anna")
check(Actions(A, key) == "cancel" and Actions(B, key) == "claim" and Actions(E, key) == "claim" and Actions(C, key) == "",
  ("buttons on an open order: requester cancel, crafters claim, others none (%s / %s / %s / %s)")
    :format(Actions(A, key), Actions(B, key), Actions(E, key), Actions(C, key)))

section("Claim, release, claim, crafted, done across clients")
mark = #bus.log
check(B.GCA:ActOnOrder(first, "claim") ~= nil, "Bert claims")
advance(5)
check(BoardSends("Bert Hill", mark) == 1, "a claim is one message")
local ok, wrong = Everywhere(key, "claimed:Bert Hill#2")
check(ok, "everyone sees Bert's claim " .. wrong)
check(Actions(B, key) == "crafted,release" and Actions(A, key) == "cancel" and Actions(E, key) == "",
  "claimed: the crafter may mark crafted or release, the requester may cancel, Emil nothing")
check(InList(B, "jobs", key) and InList(A, "mine", key) and not InList(E, "craftable", key) and not InList(C, "open", key),
  "'My jobs' lists it for Bert, it left 'I can craft' and 'All open'")
B.GCA:ActOnOrder(first, "release")
advance(5)
check(Everywhere(key, "open#3") and Actions(E, key) == "claim", "Bert releases: open again everywhere, Emil may claim")
E.GCA:ActOnOrder(first, "claim")
advance(5)
E.GCA:ActOnOrder(first, "crafted")
advance(5)
ok, wrong = Everywhere(key, "crafted:Emil Brook#5")
check(ok, "Emil claims and marks it crafted " .. wrong)
check(Actions(A, key) == "done,cancel" and Actions(E, key) == "" and Actions(B, key) == "",
  "crafted: the requester may confirm or cancel, nobody else may act")
A.GCA:ActOnOrder(first, "done")
advance(5)
ok, wrong = Everywhere(key, "done:Emil Brook#6")
check(ok, "Anna confirms: done everywhere " .. wrong)
check(InList(A, "finished", key) and InList(E, "finished", key) and not InList(B, "finished", key) and not InList(A, "mine", key),
  "'Finished' lists it for requester and crafter only, 'Mine' no longer")
check(Actions(A, key) == "" and Actions(E, key) == "", "a done order offers no buttons")
local boots = A.GCA:RequestOrder(LW, BOOTS, 1, "")
local bootsKey = A.GCA.OrderKey(boots)
advance(5)
A.GCA:ActOnOrder(boots, "cancel")
advance(5)
check(Everywhere(bootsKey, "cancelled#2") and bootsKey ~= key, "the requester cancels an open order: cancelled everywhere")

section("Local writes are checked before anything is sent")
local hill = A.GCA:RequestOrder(LW, HILLMAN, 1, "")
local hillKey = A.GCA.OrderKey(hill)
advance(5)
mark = #bus.log
check(C.GCA:ActOnOrder(hill, "claim") == nil and E.GCA:ActOnOrder(hill, "claim") == nil,
  "Cora and Emil cannot claim a recipe they do not know")
check(A.GCA:ActOnOrder(hill, "claim") == nil and A.GCA:ActOnOrder(hill, "done") == nil, "Anna cannot claim or confirm her own open order")
check(B.GCA:ActOnOrder(hill, "crafted") == nil and B.GCA:ActOnOrder(first, "cancel") == nil, "Bert cannot skip the claim or cancel Anna's order")
check(#bus.log == mark and Everywhere(hillKey, "open#1"), "nothing was sent and nothing changed")

section("Offline guildmates catch up on login")
Logout(B)
local bertDB = SavedDB(B)
local late = A.GCA:RequestOrder(LW, VEST, 1, "for my alt")
local lateKey = A.GCA.OrderKey(late)
advance(5)
E.GCA:ActOnOrder(late, "claim")
advance(5)
B = Login("Bert Hill", bertDB)
local D = Login("Dora Field")
advance(300)
for _, k in ipairs({ key, bootsKey, hillKey, lateKey }) do
  ok, wrong = Everywhere(k, StateOf(A, k))
  check(ok, ("%s caught up to %s %s"):format(k, StateOf(A, k), wrong))
end
check(D.GCA:Order(key).note == "green please size M" and B.GCA:Order(lateKey).crafter == "Emil Brook",
  "relayed orders carry the note and the crafter")
check(NoErrors(), "no Lua errors so far")

section("Chat lines")
local marks = {}
local function Mark() for _, c in pairs(clients) do marks[c.name] = #c.printed end end
local function Said(c) return c.printedSince(marks[c.name] or 0) end
local function Says(c, text) return Said(c):find(text, 1, true) ~= nil end
Mark()
local talk = A.GCA:RequestOrder(LW, VEST, 2, "chat")
advance(5)
local NEW = "Anna Stone requests 2× Embossed Leather Vest, a recipe you know: claim it in the Orders tab."
check(Says(B, NEW) and Says(E, NEW), "Bert and Emil, who know the vest, get one line: " .. Said(B))
check(Said(C) == "" and Said(D) == "" and Said(A) == "", "Cora and Dora (no recipe) and Anna herself get none")
E.GCA:SetSetting("orderChatOff", true)
Mark()
local quiet = A.GCA:RequestOrder(LW, VEST, 1, "")
advance(5)
check(Says(B, "requests 1× Embossed Leather Vest") and Said(E) == "", "with the option off Emil gets no line, Bert still does")
E.GCA:SetSetting("orderChatOff", nil)
Mark()
B.GCA:ActOnOrder(talk, "claim")
advance(5)
check(Says(A, "Bert Hill took on your order: 2× Embossed Leather Vest.") and Said(B) == "",
  "the requester hears of the claim, the crafter gets no line for his own write: " .. Said(A))
Mark()
B.GCA:ActOnOrder(talk, "crafted")
advance(5)
check(Says(A, "Bert Hill crafted your order: 2× Embossed Leather Vest. It is marked Received once you get it by trade or mail."), "and when it is crafted")
Mark()
E.GCA:ActOnOrder(quiet, "claim")
advance(5)
A.GCA:ActOnOrder(quiet, "cancel")
advance(5)
check(Says(E, "Anna Stone cancelled the order you took on: 1× Embossed Leather Vest."), "the crafter hears of a cancel: " .. Said(E))
local waiting = A.GCA:RequestOrder(LW, VEST, 4, "still open")
advance(5)

section("Concurrent claims converge")
local race = A.GCA:RequestOrder(LW, VEST, 3, "race")
local raceKey = A.GCA.OrderKey(race)
advance(5)
B.GCA:ActOnOrder(race, "claim")
E.GCA:ActOnOrder(race, "claim")
check(StateOf(B, raceKey) == "claimed:Bert Hill#2" and StateOf(E, raceKey) == "claimed:Emil Brook#2", "both claimed in the same second")
advance(10)
ok, wrong = Everywhere(raceKey, "claimed:Bert Hill#2")
check(ok, "same second: the lower name keeps the order on every client " .. wrong)
check(E.printedMatch("Bert Hill was quicker and claimed 3× Embossed Leather Vest.") ~= nil, "Emil hears that Bert was quicker")
check(not InList(E, "jobs", raceKey) and InList(B, "jobs", raceKey) and Actions(E, raceKey) == "", "Emil's job list drops it")
local race2 = A.GCA:RequestOrder(LW, VEST, 1, "race two")
local race2Key = A.GCA.OrderKey(race2)
advance(5)
bus.latency = 4
E.GCA:ActOnOrder(race2, "claim")
advance(1)
B.GCA:ActOnOrder(race2, "claim")
advance(10)
bus.latency = 0.2
ok, wrong = Everywhere(race2Key, "claimed:Emil Brook#2")
check(ok, "one second apart, neither saw the other: the earlier claim wins everywhere " .. wrong)

section("A stale view after login loses to what happened meanwhile")
local F = Login("Finn Moor")
advance(300)
check(F.GCA:Order(A.GCA.OrderKey(waiting)).state == "open" and F.GCA:IsKnown(VEST, LW) and not F.printedMatch("requests"),
  "catching up on an open order he can craft prints nothing: only live requests get a line")
local stale = A.GCA:RequestOrder(LW, VEST, 1, "stale")
local staleKey = A.GCA.OrderKey(stale)
advance(10)
Logout(F)
local finnDB = SavedDB(F)
B.GCA:ActOnOrder(stale, "claim")
advance(5)
B.GCA:ActOnOrder(stale, "crafted")
advance(60)
F = Login("Finn Moor", finnDB)
advance(5)
check(StateOf(F, staleKey) == "open#1" and F.GCA:ActOnOrder(F.GCA:Order(staleKey), "claim") ~= nil,
  "Finn still sees it open and claims before his catch-up")
advance(5)
check(StateOf(A, staleKey) == "crafted:Bert Hill#3", "the guild ignores Finn's older claim")
advance(300)
ok, wrong = Everywhere(staleKey, "crafted:Bert Hill#3")
check(ok, "after his catch-up Finn sees it crafted by Bert, like everyone " .. wrong)

section("Writes by the wrong person are refused on every client")
local guarded = A.GCA:RequestOrder(LW, VEST, 1, "guarded")
local gKey = A.GCA.OrderKey(guarded)
advance(5)
B.GCA:ActOnOrder(guarded, "claim")
advance(5)
local now = A.RQ:Now()
local forged = {
  { "Dora Field", { state = "crafted", seq = 3, by = "Dora Field", t = now }, "a non-crafter marks it crafted" },
  { "Dora Field", { state = "cancelled", seq = 3, by = "Dora Field", t = now }, "a non-requester cancels it" },
  { "Bert Hill", { state = "done", seq = 3, by = "Bert Hill", t = now }, "the crafter marks it done" },
  { "Bert Hill", { state = "cancelled", seq = 3, by = "Bert Hill", t = now }, "the crafter cancels it" },
  { "Anna Stone", { state = "crafted", seq = 3, by = "Anna Stone", t = now }, "the requester marks it crafted" },
  { "Anna Stone", { state = "claimed", crafter = "Anna Stone", seq = 3, by = "Anna Stone", t = now }, "the requester claims her own order" },
  { "Anna Stone", { state = "cancelled", qty = 5, seq = 3, by = "Anna Stone", t = now }, "the requester changes the quantity" },
  { "Anna Stone", { state = "cancelled", spell = HILLMAN, seq = 3, by = "Anna Stone", t = now }, "the requester changes the recipe" },
  { "Dora Field", { state = "crafted", seq = 3, by = "Bert Hill", t = now }, "Dora sends a write in Bert's name" },
}
for _, f in ipairs(forged) do
  Inject(f[1], Forge(A, gKey, f[2]))
  advance(2)
  ok, wrong = Everywhere(gKey, "claimed:Bert Hill#2")
  check(ok, "refused: " .. f[3] .. " " .. wrong)
end
Inject("Dora Field", Forge(A, gKey, { id = guarded.id + 1000, seq = 1, by = "Dora Field", t = now }))
advance(2)
check(A.GCA:Order(("Anna Stone#%s"):format(A.RQ.Wire.b36(guarded.id + 1000))) == nil
  and C.GCA:Order(("Anna Stone#%s"):format(A.RQ.Wire.b36(guarded.id + 1000))) == nil,
  "refused: Dora opens an order in Anna's name")
check(NoErrors(), "no Lua errors from forged writes")

section("Malformed messages are dropped")
local function CountOrders(c) local n = 0; for _ in pairs(c.GCA.board:All()) do n = n + 1 end; return n end
local before = CountOrders(C)
local id36 = A.RQ.Wire.b36(guarded.id + 2000)
local T = A.RQ:Now()
local bad = {
  ("WB;1;e;Anna Stone;%s;Leatherworking;1o0;2;stolen;1;;Anna Stone;%d;;x"):format(id36, T),
  ("WB;1;e;Anna Stone;%s;Leatherworking;1o0;21;open;1;;Anna Stone;%d;;x"):format(id36, T),
  ("WB;1;e;Anna Stone;%s;Leatherworking;1o0;0;open;1;;Anna Stone;%d;;x"):format(id36, T),
  ("WB;1;e;Anna Stone;%s;Cooking;1o0;1;open;1;;Anna Stone;%d;;x"):format(id36, T),
  ("WB;1;e;Anna Stone;%s;Leatherworking;255r;1;open;1;;Anna Stone;%d;;x"):format(id36, T),
  ("WB;1;e;Anna Stone;0;Leatherworking;1o0;1;open;1;;Anna Stone;%d;;x"):format(T),
  ("WB;1;e;Anna Stone;%s;Leatherworking;1o0;1;open;0;;Anna Stone;%d;;x"):format(id36, T),
  ("WB;1;e;Anna Stone;%s;Leatherworking;1o0;1;open;1;;Anna Stone;%d;;x"):format(id36, T + 3600),
  ("WB;1;e;Anna Stone;%s;Leatherworking;1o0;1;open;1;;Anna Stone"):format(id36),
  ("WB;1;e;Anna|Stone;%s;Leatherworking;1o0;1;open;1;;Anna|Stone;%d;;x"):format(id36, T),
  ("WB;2;e;Anna Stone;%s;Leatherworking;1o0;1;open;1;;Anna Stone;%d;;x"):format(id36, T),
  "WB;1;e;;;;;;;;;;;;;",
  "WB;1;ask;-5",
  "WB;1;done;;x;y",
}
for _, body in ipairs(bad) do Inject("Anna Stone", body) end
advance(5)
check(CountOrders(C) == before and CountOrders(B) == before, ("%d malformed messages stored nothing"):format(#bad))
check(NoErrors(), "and raised no Lua error")

section("Send budget")
for _, c in ipairs(Online()) do
  local within, over, busiest = WithinGameLimits(c.name)
  check(within, ("%s stayed within the game limits: %d over the per-prefix budget, busiest second %d"):format(c.name, over, busiest))
end
for _, c in ipairs(Online()) do Logout(c) end
local Bulk = Login("Anna Stone", SavedDB(A))
advance(240)
mark = #bus.log
local t0 = sched.t
for i = 1, 150 do Bulk.GCA:RequestOrder(LW, VEST, 1 + i % 20, "bulk " .. i) end
advance(600)
local bulkSends = BoardSends("Anna Stone", mark)
check(bulkSends == 150, ("150 requests in one go: 150 messages, the last one %d s later"):format(math.floor(bus.log[#bus.log].t - t0)))
mark = #bus.log
t0 = sched.t
local Fresh = Login("Dora Field")
advance(900)
local stored = CountOrders(Fresh)
local answers = BoardSends("Anna Stone", mark)
local lastAnswer = t0
for i = mark + 1, #bus.log do
  if bus.log[i].sender == "Anna Stone" and bus.log[i].msg:find("^WB;1;done;Dora Field;") then lastAnswer = bus.log[i].t end
end
check(stored == CountOrders(Bulk) and stored >= 150,
  ("a fresh client caught up on %d orders, the answer done %d s after login"):format(stored, math.floor(lastAnswer - t0)))
check(answers <= stored + math.ceil(stored / 40), ("the answerer sent %d messages for %d orders (entries plus one per page)"):format(answers, stored))
for _, who in ipairs({ "Anna Stone", "Dora Field" }) do
  local within, over, busiest = WithinGameLimits(who)
  check(within, ("%s within the game limits during bulk and catch-up: over %d, busiest second %d"):format(who, over, busiest))
end

section("Expiry and the cap")
local doneLong = Bulk.GCA:RequestOrder(LW, BOOTS, 1, "old done")
advance(5)
Bulk.GCA:ActOnOrder(doneLong, "cancel")
advance(5)
local doneKey = Bulk.GCA.OrderKey(doneLong)
local keeper = Login("Cora Vale", SavedDB(C))
advance(300)
check(keeper.GCA:Order(doneKey) ~= nil, "Cora stores the cancelled order")
Logout(Fresh)
advance(15 * DAY)
local againDB = SavedDB(Bulk)
Logout(Bulk)
local Again = Login("Anna Stone", againDB)
advance(60)
check(Again.GCA:Order(doneKey) == nil, "a cancelled order 15 days old is pruned at login")
check(Again.GCA:Order(lateKey) ~= nil, "an unfinished order 15 days old is kept")
Logout(Again)
mark = #bus.log
local Newbie = Login("Dora Field")
advance(1800)
local resent = false
for i = mark + 1, #bus.log do
  local e = bus.log[i]
  if e.sender == "Cora Vale" and e.msg:find(doneKey:gsub("#", ";"), 1, true) and e.msg:find(";Dora Field;", 1, true) then resent = true end
end
check(resent and Newbie.GCA:Order(doneKey) == nil,
  "Cora, online the whole time, still sends the expired order in her catch-up answer; the new client refuses it")
advance(16 * DAY)
local Last = Login("Anna Stone", againDB)
advance(60)
local openLeft = 0
for _, o in pairs(Last.GCA.board:All()) do if not Last.GCA.BOARD.STATES[o.state].final then openLeft = openLeft + 1 end end
check(openLeft == 0, "every unfinished order older than 30 days is pruned too")
local store = Last.GCA.board:All()
for k in pairs(store) do store[k] = nil end
local base = Last.RQ:Now() - DAY
for i = 1, 210 do
  local o = { requester = "Anna Stone", id = i, prof = LW, spell = VEST, qty = 1, note = "", seq = 1, by = "Anna Stone", t = base + i,
    state = i % 3 == 0 and "cancelled" or "open" }
  store[Last.GCA.OrderKey(o)] = o
end
store["Anna Stone#zz"] = { state = "open" }
Last.GCA.board:Prune()
local finals, opens = 0, 0
for _, o in pairs(store) do if Last.GCA.BOARD.STATES[o.state].final then finals = finals + 1 else opens = opens + 1 end end
check(finals + opens == Last.GCA.BOARD.MAX and opens == 140 and store["Anna Stone#zz"] == nil,
  ("the cap keeps %d orders, dropping broken records and finished orders first (%d open, %d finished)")
    :format(Last.GCA.BOARD.MAX, opens, finals))
check(NoErrors(), "no Lua errors")

Kit.finish()
