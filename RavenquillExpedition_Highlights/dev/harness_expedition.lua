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

local function Goal(c) return c.H:OverviewGoal(c.RQ:Goal()) end

section("Raid card: how many are ready for the next raid, and the step you still need")
do
  local w = World(At(22, 18))
  local ole, lyra = w.join("Ole Fichtental", OFFICER), w.join("Lyra Distelbach")
  local hanne = w.join("Hanne Moosgrund", nil, 40)
  w.start()
  check(Goal(lyra) == nil, "without a next raid there is no readiness")
  check(lyra.H.OverviewNow == nil, "no 'Jetzt in der Gilde' row for the raid any more: the raid card carries it")
  ole.RQ:SetGoal({ kind = "raid", raid = "ony" })
  w.sched:advance(10)
  local r = Goal(lyra)
  check(r and r.count == "0" and r.label == "eingestimmt" and r.fill == 0
    and r.bar == "0 bereit · 40 Plätze · dir fehlt: Dragonkin Menace",
    "Onyxia: nobody attuned yet, 40 places, and Lyra is told the quest she still needs: " .. tostring(r and r.bar))
  r = Goal(hanne)
  check(r and r.bar == "0 bereit · 40 Plätze", "Hanne, below raid level, is not told a step: " .. tostring(r and r.bar))
  lyra.H:DeclareAttuned("ony")
  ole.H:DeclareAttuned("ony")
  w.sched:advance(60)
  r = Goal(lyra)
  check(r and r.count == "2" and r.fill == 2 / 40 and r.bar == "2 bereit · 40 Plätze",
    "once attuned, the card counts who is ready at raid level: " .. tostring(r and r.bar))
  ole.RQ:SetGoal({ kind = "raid", raid = "barrow" })
  w.sched:advance(10)
  r = Goal(lyra)
  check(r and r.count == "2" and r.label == "auf Stufe 60" and r.fill == 0.2 and r.bar == "2 bereit · 10 Plätze",
    "The Barrow Deeps need no attunement: ready means level 60, of 10 places: " .. tostring(r and r.bar))
  lyra.RQ:ToggleOverview()
  local card = lyra.env.RavenquillExpeditionOverview.home.goal
  check(card.label:GetText() == "The Barrow Deeps" and card.count:GetText() == "2" and card.countLabel:GetText() == "auf Stufe 60"
    and card.bar.text:GetText() == "2 bereit · 10 Plätze",
    "the /rq home's raid card shows it: " .. tostring(card.bar.text:GetText()))
  check(#lyra.errors + #ole.errors + #hanne.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1] or ole.errors[1]) .. ")")
end

section("Home: the Rabenblatt card leads with the paper's story and opens the paper; there is no chronicle feed")
do
  local w = World(At(20, 21, 30))
  local lyra = w.join("Lyra Distelbach")
  w.start()
  check(lyra.H:OverviewNews() == nil and lyra.H.OverviewFeed == nil, "no issue yet: no card, and never a feed")
  Heard(lyra, E("loot", "Rika Steinbeck", At(20, 17), { item = 5001, q = 4 }))
  local card = (lyra.H:OverviewNews() or {})[1]
  check(card and card.title == lyra.H:PaperLead().head and card.line == "Rabenblatt · 1 neu" and card.action == "Zeitung öffnen",
    "the card: the lead's headline, 'Rabenblatt · 1 neu' and 'Zeitung öffnen': " .. tostring(card and card.line))
  lyra.RQ:ToggleOverview()
  local home = lyra.env.RavenquillExpeditionOverview.home
  local shown = home.news.items[1]
  check(shown and shown._shown and shown.open:GetText() == "Zeitung öffnen" and home.feeds == nil,
    "the /rq home shows it with its button, and no 'Neu in der Chronik'")
  rawget(shown.open, "_scripts").OnClick(shown.open)
  check(lyra.env.RavenquillExpeditionHighlightsFrame:IsShown(), "the button opens the Rabenblatt")
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

Kit.finish()
