local DEV = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(DEV .. "../../RavenquillExpedition/dev/testkit.lua")
local check, section = Kit.check, Kit.section
local HL = "RavenquillExpedition_Highlights"

local function At(day, hour, min) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = min or 0, sec = 0 }) end
local OFFICER = 1

local function Stubs(env)
  env.RAID_CLASS_COLORS = {}
  env.Enum = { QuestTag = {} }
  env.C_Item = { GetItemInfo = function() end, GetDetailedItemLevelInfo = function() end, RequestLoadItemDataByID = function() end }
  env.C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() end }
  env.NUM_BAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS, env.NUM_BANKBAGSLOTS, env.BANK_CONTAINER = 4, 4, 6, -1
  function env.GetInventoryItemLink() end
  env.C_QuestLog = { GetNumQuestLogEntries = function() return 0 end }
  env.UnitFactionGroup = function() return "Alliance" end
end

local function World(now)
  local sched, bus = Kit.Setup()
  local w = { sched = sched, bus = bus, by = {} }
  function w.join(name, rank, level)
    local c = Kit.Client(sched, bus, name, { guild = "Die Gilde", realm = "Forever", locale = "deDE", class = "PALADIN",
      level = level or 60, epoch = now, random = Kit.Random(#bus.clients + 17), addons = { HL }, setup = Stubs })
    c.H = c.ns[HL].H
    if rank then bus:setRank(name, rank) end
    w.by[name] = c
    return c
  end
  function w.start()
    for _, c in pairs(w.by) do c.login() end
    sched:advance(5)
  end
  return w
end

local seq = 0
local function E(k, who, t, fields)
  seq = seq + 1
  local e = { k = k, who = who, t = t, id = ("%s#%d#%d"):format(who, t, seq) }
  for key, v in pairs(fields or {}) do e[key] = v end
  return e
end
local function Heard(c, e) return c.H:Add(e, "wire") end

local function Row(c, title)
  for _, row in ipairs(c.H:OverviewNow() or {}) do if row.title == title then return row end end
end

section("Now rows: raid readiness for the next raid, and the Sunday edition")
do
  local w = World(At(22, 18))
  local ole, lyra = w.join("Ole Fichtental", OFFICER), w.join("Lyra Distelbach")
  local hanne = w.join("Hanne Moosgrund", nil, 40)
  w.start()
  check(Row(lyra, "Raidbereitschaft") == nil, "without a next raid there is no raid readiness row")
  ole.RQ:SetGoal({ kind = "raid", raid = "ony" })
  w.sched:advance(10)
  local row = Row(lyra, "Raidbereitschaft")
  check(row and row.line == "Dir fehlt noch: Dragonkin Menace" and row.action == nil
    and row.icon == "Interface\\Icons\\INV_Misc_Key_14",
    "Onyxia as the next raid: the row, with the key, tells Lyra the quest she still needs: " .. tostring(row and row.line))
  check(Row(hanne, "Raidbereitschaft") == nil, "Hanne, below raid level, gets no readiness row")
  if row then row.open() end
  local opt = lyra.env.RavenquillExpeditionOverview.optView
  local page = opt.pages.Readiness
  check(select(2, lyra.RQ:OverviewShown()) == "Readiness" and page and page:IsShown() and opt.pages.Highlights == nil,
    "the row opens the Raidbereitschaft tab, not the Chronik")
  lyra.H:DeclareAttuned("ony")
  ole.H:DeclareAttuned("ony")
  w.sched:advance(60)
  row = Row(lyra, "Raidbereitschaft")
  check(row and row.line == "2 von 2 bereit für Onyxias Hort",
    "once attuned, the row counts who is ready at raid level: " .. tostring(row and row.line))
  ole.RQ:SetGoal({ kind = "raid", raid = "barrow" })
  w.sched:advance(10)
  check(Row(lyra, "Raidbereitschaft") == nil, "The Barrow Deeps need no attunement, so no row")
  Heard(lyra, E("loot", "Rika Steinbeck", At(22, 17), { item = 5001, q = 4 }))
  local paper
  for _, r in ipairs(lyra.H:OverviewNow() or {}) do if (r.kicker or ""):find("^Rabenblatt · ") then paper = r end end
  check(paper and paper.title ~= "" and paper.action == nil,
    "news brings the Rabenblatt card next to the next raid's rows: " .. tostring(paper and paper.kicker))
  check(#lyra.errors + #ole.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1] or ole.errors[1]) .. ")")
end

section("Home feed: 'Neu in der Chronik' lists the newest log lines like the Chronik, newest at the bottom, a gold kind highlighted")
do
  local w = World(At(20, 21, 30))
  local lyra = w.join("Lyra Distelbach")
  w.start()
  Heard(lyra, E("level", "Tamo Eichengrund", At(20, 19), { lvl = 40 }))
  Heard(lyra, E("duel", "Hanne Moosgrund", At(20, 21), { foe = "Ole Fichtental" }))
  Heard(lyra, E("mount", "Bodo Kesselring", At(20, 20), { lvl = 40 }))
  local function Entry(who) for _, e in ipairs(lyra.H:Log()) do if e.who == who then return e end end end
  lyra.H.KINDS.duel.gold = true
  local feed = lyra.H:OverviewFeed(2)
  local first, second = feed and feed.rows[1], feed and feed.rows[2]
  check(feed and feed.title == "Neu in der Chronik" and #feed.rows == 2 and first.t == At(20, 20)
    and first.text == lyra.H:Format(Entry("Bodo Kesselring")) and first.highlight == false
    and second.text == lyra.H:Format(Entry("Hanne Moosgrund")) and second.highlight == true,
    "the feed hands the two newest entries oldest first, as the Chronik words and orders them, the gold kind marked")
  lyra.RQ:ToggleOverview()
  local home = lyra.env.RavenquillExpeditionOverview.home
  local list, lines = home.feeds.Highlights, {}
  for _, row in ipairs(list and list.items or {}) do
    if row._shown then lines[#lines + 1] = (row.text:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t ", "")) end
  end
  check(list and list.heading:GetText() == "Neu in der Chronik" and #lines == 3 and lines[1]:find("^19:00 » Tamo Eichengrund")
    and lines[3] == "21:00 » Hanne Moosgrund  ·  Duell gegen Ole Fichtental gewonnen",
    "the /rq home shows them under 'Neu in der Chronik': " .. table.concat(lines, " / "))
  rawget(list.items[2], "_scripts").OnClick(list.items[2])
  check(select(2, lyra.RQ:OverviewShown()) == "Highlights" and lyra.H:NewSinceLastLook() == 0,
    "a click on a line opens the Chronik, which marks them read")
  lyra.H.KINDS.duel.gold = nil
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

section("Attuned by hand: only at raid level, and a declaration made below it no longer counts")
do
  local w = World(At(22, 18))
  local lyra, low = w.join("Lyra Distelbach"), w.join("Ängis Eisenbach", nil, 42)
  w.start()
  check(low.H:DeclareAttuned("ony") == nil and low.H:MyRaidStatus("ony").state ~= "done",
    "at level 42 ticking 'Abgeschlossen' declares nothing")
  local me = "Ängis Eisenbach"
  local old = { k = "attune", raid = "ony", who = me, t = At(2, 19), lvl = 42, id = me .. "#" .. At(2, 19) .. "#13" }
  low.H:Add(old, "self")
  low.H.db.guilds[low.H:GuildKey()].attuned = { [me] = { ony = old.t } }
  low.H:Statuses()[me] = { who = me, t = At(2, 19), q = {}, d = { ony = true } }
  local rec = low.H:RefreshOwnStatus()
  check(rec and next(rec.d) == nil and low.H:MyRaidStatus("ony").state ~= "done",
    "an old declaration from level 42 (log, kept copy and own status) is dropped, and the new status says so")
  Heard(lyra, old)
  check((lyra.H:AttunementFacts()[me] or {}).ony == nil, "a guildmate hearing that old declaration does not count it either")
  lyra.H:DeclareAttuned("ony")
  check(lyra.H:MyRaidStatus("ony").state == "done", "at level 60 the tick still declares the attunement")
  check(#lyra.errors + #low.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1] or low.errors[1]) .. ")")
end

Kit.finish()
