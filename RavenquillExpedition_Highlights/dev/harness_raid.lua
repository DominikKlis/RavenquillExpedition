local DEV = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(DEV .. "../../RavenquillExpedition/dev/testkit.lua")
local check = Kit.check
local HL = "RavenquillExpedition_Highlights"

local EPOCH = 1800000000
local TITLES = { [4322] = "Gefängnisausbruch!", [6403] = "Die große Maskerade", [6501] = "Titel aus dem Spiel" }
local MAPS = {
  deDE = { [1428] = "Brennende Steppe", [1453] = "Sturmwind", [1452] = "Winterquell", [1433] = "Rotkammgebirge" },
  enUS = { [1428] = "Burning Steppes", [1453] = "Stormwind City", [1452] = "Winterspring", [1433] = "Redridge Mountains" },
}

local function Stubs(env, faction, locale)
  env.RAID_CLASS_COLORS = {}
  env.Enum = { QuestTag = {} }
  env.C_Item = { GetItemInfo = function() end, GetDetailedItemLevelInfo = function() end, RequestLoadItemDataByID = function() end }
  env.C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() end }
  env.NUM_BAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS, env.NUM_BANKBAGSLOTS, env.BANK_CONTAINER = 4, 4, 6, -1
  function env.GetInventoryItemLink() end
  env.C_QuestLog = { GetNumQuestLogEntries = function() return 0 end, GetTitleForQuestID = function(id) return TITLES[id] end }
  env.UnitFactionGroup = function() return faction or "Alliance" end
  local maps = MAPS[locale or "deDE"]
  env.C_Map = { GetMapInfo = function(id) return maps[id] and { name = maps[id] } end }
end

local function NewWorld()
  local sched, bus = Kit.Setup()
  local w = { sched = sched, bus = bus, seed = 0 }

  function w.join(name, opts)
    opts = opts or {}
    w.seed = w.seed + 1
    local c = Kit.Client(sched, bus, name, { guild = "Die Gilde", realm = "Forever", locale = opts.locale or "deDE",
      class = opts.class or "PALADIN", level = opts.level or 60, epoch = EPOCH, random = Kit.Random(w.seed * 7919),
      addons = { HL }, setup = function(env, cl)
        Stubs(env, opts.faction, opts.locale)
        if opts.setup then opts.setup(env, cl) end
      end })
    c.H = c.ns[HL].H
    bus:setOnline(name, true)
    c.login()
    return c
  end

  function w.sent(pattern, sender)
    return bus:count(function(x) return x.msg:find(pattern) ~= nil and (not sender or x.sender == sender) end)
  end

  return w
end


Kit.section("Milestone steps of the chain are highlights the guild hears about; plain steps only move the status")
do
  local w = NewWorld()
  local mira = w.join("Mira Sturmfeder")
  local rika = w.join("Rika Steinbeck")
  w.sched:advance(60)
  mira.fire("QUEST_TURNED_IN", 4322, 1000, 500)
  w.sched:advance(120)
  local events = rika.H:Log()
  local heard = events[#events]
  check(heard and heard.k == "quest" and heard.qid == 4322 and heard.who == "Mira Sturmfeder" and heard.tag == "special",
    "a milestone step (Gefängnisausbruch!) reaches a guildmate as a milestone highlight")
  check(w.sent("^H;1;q;%d+;%d+;Mira Sturmfeder;60;%d+;4322;", "Mira Sturmfeder") == 1, "it took one guild message")
  local activity = 0
  for _, a in ipairs(mira.H.cdb.activity) do if a.k == "quest" and a.qid == 4322 then activity = activity + 1 end end
  check(activity == 0, "and it is not tucked away as unshared activity")
  local before = #rika.H:Log()
  mira.fire("QUEST_TURNED_IN", 6402, 1000, 500)
  w.sched:advance(120)
  check(#rika.H:Log() == before and w.sent("^H;1;q;%d+;%d+;Mira Sturmfeder;60;%d+;6402;") == 0,
    "a plain step (Stormwind Rendezvous) is no highlight and no quest message")
  check((rika.H:AttunementFacts()["Mira Sturmfeder"] or {})[6402] ~= nil, "but Rika's raid readiness gets it with Mira's status")
  check(#mira.errors == 0 and #rika.errors == 0, "no Lua errors (" .. tostring(mira.errors[1] or rika.errors[1]) .. ")")
end

local GUILD = {
  { "Mira Sturmfeder", "PRIEST", 60, true }, { "Rika Steinbeck", "WARRIOR", 58, true },
  { "Tamo Eichengrund", "HUNTER", 57, true }, { "Bodo Kesselring", "PALADIN", 56, true },
  { "Kael Wintermoor", "WARLOCK", 50, true }, { "Ilsa Brunnhold", "SHAMAN", 60, false },
}
local MILESTONES = {
  ["Mira Sturmfeder"] = { 4322, 6403, 6502 },
  ["Rika Steinbeck"] = { 4322, 6403 },
  ["Tamo Eichengrund"] = { 6502 },
  ["Kael Wintermoor"] = { 4322 },
}

local seq = 0
local function Milestone(c, who, qid, t)
  seq = seq + 1
  local e = { k = "quest", t = t, who = who, lvl = 60, cls = "PRIEST", id = ("%s#%d#%d"):format(who, t, seq), qid = qid,
    tag = "special", title = TITLES[qid] or ("#" .. qid) }
  return c.H:Add(e, "wire")
end

local function Roster(w, c)
  for _, m in ipairs(GUILD) do
    w.bus:member(m[1], m[2], m[3], true)
    if m[4] then c.RQ:NotePeer(m[1]) end
  end
  c.fire("GUILD_ROSTER_UPDATE")
end

local function Guild(w, c)
  Roster(w, c)
  local t = c.env.time() - 86400
  for _, m in ipairs(GUILD) do
    for i, qid in ipairs(MILESTONES[m[1]] or {}) do Milestone(c, m[1], qid, t + i * 60) end
  end
end

local function Cells(row)
  local out = {}
  for _, st in ipairs(row.raids) do
    out[#out + 1] = st.raid .. "=" .. (st.state == "partial" and (st.n .. "/" .. st.m) or st.state)
      .. (st.next and (">" .. st.next.name) or "")
  end
  return row.who .. ": " .. table.concat(out, " ")
end

local function Table(model)
  local out = {}
  for _, row in ipairs(model.rows) do out[row.who] = Cells(row) end
  return out
end

Kit.section("Readiness: the Onyxia chain gives each member done, partial or none, with the next quest")
do
  local w = NewWorld()
  local lyra = w.join("Lyra Distelbach", { class = "MAGE" })
  Guild(w, lyra)
  local model = lyra.H:ReadinessModel()
  local got = Table(model)
  local want = {
    "Mira Sturmfeder: ony=done",
    "Rika Steinbeck: ony=14/16>The Dragon's Eye",
    "Tamo Eichengrund: ony=done",
    "Lyra Distelbach: ony=none>Dragonkin Menace",
    "Bodo Kesselring: ony=none>Dragonkin Menace",
  }
  for _, line in ipairs(want) do
    local who = line:match("^(.-):")
    check(got[who] == line, who .. ": " .. tostring(got[who]))
  end
  check(#model.rows == #want + 2, ("seven members listed (%d)"):format(#model.rows))
  check(got["Kael Wintermoor"] ~= nil, "Kael at level 50 is listed: " .. tostring(got["Kael Wintermoor"]))
  local ilsa
  for _, row in ipairs(model.rows) do if row.who == "Ilsa Brunnhold" then ilsa = row end end
  check(ilsa and ilsa.known == false and ilsa.level == 60 and ilsa.raids[1].state ~= "done",
    "Ilsa (no Ravenquill, nothing heard) is listed with her level, her progress unknown")
  check(model.low == 0, "nobody below level 50 in this guild (" .. model.low .. ")")
  local H = lyra.H
  local horde = H.Readiness({ [4974] = 1, [4322] = 1, [6403] = 1 }, H.RaidsFor("Horde"))
  check(horde[1].raid == "ony" and horde[1].state == "partial" and horde[1].n == 4 and horde[1].m == 15
    and horde[1].next.name == "What the Wind Carries",
    "a Horde guild follows the Horde chain of 15: Rend is quest 4, What the Wind Carries next; Alliance quests do not count")
  check(#H.RaidsFor(nil) == 1 and #H.RaidsFor("Alliance") == 1 and #H.RaidsFor("Alliance")[1].steps == 16,
    "Onyxia is the only attunement left, 16 quests for the Alliance")
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

Kit.section("Readiness outlives the log: milestones pruned from the 1500-entry log still count, also after a reload")
do
  local w = NewWorld()
  local lyra = w.join("Lyra Distelbach", { class = "MAGE" })
  Guild(w, lyra)
  local H = lyra.H
  local cap = H.MAX_EVENTS
  H.MAX_EVENTS = 3
  local t = lyra.env.time()
  for i = 1, 3 do H:Add({ k = "level", t = t - 100 + i, who = "Bodo Kesselring", lvl = 56, id = "Bodo Kesselring#" .. (t + i) .. "#" .. i }, "wire") end
  H.MAX_EVENTS = cap
  local left = 0
  for _, e in ipairs(H:Log()) do if e.k == "quest" then left = left + 1 end end
  check(left == 0, "setup: every milestone left the log")
  check(Table(H:ReadinessModel())["Mira Sturmfeder"] == "Mira Sturmfeder: ony=done", "Mira still reads attuned")
  lyra.fire("PLAYER_LOGOUT")
  lyra.online = false
  local saved = { db = lyra.env.RavenquillExpeditionHighlightsDB, cdb = lyra.env.RavenquillExpeditionHighlightsCharDB }
  local again = w.join("Lyra Distelbach", { class = "MAGE", setup = function(env)
    env.RavenquillExpeditionHighlightsDB, env.RavenquillExpeditionHighlightsCharDB = saved.db, saved.cdb
  end })
  Roster(w, again)
  check(#again.H:Log() == 3 and Table(again.H:ReadinessModel())["Rika Steinbeck"] == "Rika Steinbeck: ony=14/16>The Dragon's Eye",
    "after a reload Rika's progress is still there")
end

Kit.section("Readiness ignores test entries")
do
  local w = NewWorld()
  local lyra = w.join("Lyra Distelbach", { class = "MAGE" })
  Guild(w, lyra)
  local function Mine()
    for _, row in ipairs(lyra.H:ReadinessModel().rows) do if row.who == "Lyra Distelbach" then return Cells(row) end end
  end
  local before = Mine()
  lyra.H:AddTests()
  check(Mine() == before and before:find("ony=none", 1, true), "the test entries, a raid ready line among them, attune nobody ("
    .. Mine() .. ")")
  lyra.H:ClearTests()
  check(Mine() == before, "removing them changes nothing either (" .. Mine() .. ")")
end

local function RowOf(c, who)
  for _, row in ipairs(c.H:ReadinessModel().rows) do if row.who == who then return row end end
end

local function Three(w)
  local mira = w.join("Mira Sturmfeder", { class = "PALADIN" })
  local rika = w.join("Rika Steinbeck", { class = "WARRIOR", level = 58 })
  w.sched:advance(60)
  return mira, rika
end

Kit.section("Tick: Onyxia attuned before install, ticked once, shows on a guildmate's client")
do
  local w = NewWorld()
  local mira, rika = Three(w)
  check(mira.H:DeclareAttuned("ony") ~= nil, "Mira ticks Onyxia")
  w.sched:advance(120)
  local row = RowOf(rika, "Mira Sturmfeder")
  check(row and Cells(row) == "Mira Sturmfeder: ony=done" and row.raids[1].declared,
    "Rika's table shows Mira attuned to Onyxia, marked as added by hand (" .. (row and Cells(row) or "no row") .. ")")
  local own = RowOf(mira, "Mira Sturmfeder")
  check(own and own.raids[1].state == "done", "and so does Mira's own")
  local events = rika.H:Log()
  local line = rika.H:Format(events[#events])
  check(line:find("Mira Sturmfeder", 1, true) and line:find("schon eingestimmt: |cffffd100Onyxias Hort|r (selbst nachgetragen)", 1, true),
    "Rika's chronicle has the line (" .. line .. ")")
  check(mira.H:DeclareAttuned("ony") == nil, "a second tick adds nothing")
  Milestone(rika, "Rika Steinbeck", 6502, rika.env.time() - 60)
  check(rika.H:DeclareAttuned("ony") == nil, "nor does a tick when the quests already attuned")
  check(mira.H:DeclareAttuned("mc") == nil and mira.H:DeclareAttuned("naxx") == nil,
    "nor one for Molten Core, which Forever does not bring back, or a raid never in the table")
  check(#mira.errors == 0 and #rika.errors == 0, "no Lua errors (" .. tostring(mira.errors[1] or rika.errors[1]) .. ")")
end

Kit.section("Tick cost: one guild message, ever")
do
  local w = NewWorld()
  local mira = Three(w)
  local before = #w.bus.log
  for _, raid in ipairs({ "ony", "mc", "ony", "bwl", "ony" }) do
    mira.H:DeclareAttuned(raid)
    w.sched:advance(5)
  end
  w.sched:advance(3600)
  local ticks = {}
  for i = before + 1, #w.bus.log do
    local x = w.bus.log[i]
    if x.sender == "Mira Sturmfeder" and x.msg:find("^H;1;a;") then ticks[#ticks + 1] = x end
  end
  check(#ticks == 1, "five ticks, one raid that can be ticked: one message in an hour (" .. #ticks .. ")")
  local shape = ticks[1] and ticks[1].msg:match("^H;1;a;%d+;%d+;Mira Sturmfeder;60;2;ony$") ~= nil and #ticks[1].msg < 60
  check(shape, "it is one short record: time, sequence, name, level, class, raid (" .. tostring(ticks[1] and ticks[1].msg) .. ")")
  local C = mira.RQ.CommConst
  local cap60, most = C.GUILD_BURST + 60 * C.GUILD_RATE, w.bus:maxPer(60, "Mira Sturmfeder")
  check(most <= cap60, ("all of Mira's guild messages, ticks included, stay within the core's %d per minute (%d)"):format(cap60, most))
  w.sched:advance(86400)
  local later = 0
  for i = before + 1, #w.bus.log do
    if w.bus.log[i].sender == "Mira Sturmfeder" and w.bus.log[i].msg:find("^H;1;a;") then later = later + 1 end
  end
  check(later == 1, "nothing is resent a day later (" .. later .. ")")
end

Kit.section("Tick catch-up: a guildmate who was offline gets the tick from the others")
do
  local w = NewWorld()
  local mira = Three(w)
  mira.H:DeclareAttuned("ony")
  w.sched:advance(120)
  local bodo = w.join("Bodo Kesselring", { class = "PALADIN", level = 56 })
  w.sched:advance(600)
  local row = RowOf(bodo, "Mira Sturmfeder")
  check(row and row.raids[1].state == "done" and row.raids[1].declared,
    "Bodo logs in later and his table shows Mira's tick (" .. (row and Cells(row) or "no row") .. ")")
  check(w.sent("^H;1;Ra;") >= 1, "it came as a catch-up relay")
end

Kit.section("Tick: the newspaper and the chronicle leave ticks out, raid readiness shows them")
do
  local w = NewWorld()
  local mira = Three(w)
  mira.H:DeclareAttuned("ony")
  w.sched:advance(10)
  local list = mira.H:LogLines()
  check(not (list[#list] and list[#list].k == "attune") and mira.H:MyRaidStatus("ony").state == "done",
    "the chronicle has no line for the tick; raid readiness counts it")
  check(#mira.H:Issues() == 0, "the paper has no issue made of a tick alone (" .. #mira.H:Issues() .. ")")
end

local Layout = dofile(DEV .. "layout.lua")

local function ViewWorld(locale, level)
  local w = NewWorld()
  local lyra = w.join("Lyra Distelbach", { class = "MAGE", locale = locale, level = level, setup = function(env, c)
    Layout.Install(c)
    Layout.Pin(env.UIParent, 0, 0, 1920, 1080)
    local fm = c.frameMethods
    fm.Disable = function(s) s._disabled = true end
    fm.Enable = function(s) s._disabled = false end
    fm.IsEnabled = function(s) return not s._disabled end
    fm.SetTextColor = function(s, r, g, b) s._ink = { r, g, b } end
    fm.Hide = function(s) s._off = true; Kit.FrameMethods.Hide(s) end
    fm.Show = function(s) s._off = nil; Kit.FrameMethods.Show(s) end
    fm.SetShown = function(s, on) if on then s:Show() else s:Hide() end end
  end })
  Guild(w, lyra)
  Milestone(lyra, "Lyra Distelbach", 4322, lyra.env.time() - 3600)
  return w, lyra
end

local PAGE_W, PAGE_H = 632, 522
local KEY = "Interface\\Icons\\INV_Misc_Key_14"

local function Page(c)
  c.RQ:ShowModulePage("Readiness")
  local page = c.env.RavenquillExpeditionOverview.optView.pages.Readiness
  Layout.Pin(page, 600, 300, PAGE_W, PAGE_H)
  return page
end

local function Tabs(c)
  local out, byPage = {}, {}
  for _, t in ipairs(c.env.RavenquillExpeditionOverview.tabs) do
    if t._shown then out[#out + 1] = t.title end
    byPage[t.page or ""] = t
  end
  return table.concat(out, ", "), byPage
end

local function Click(b) b._scripts.OnClick(b) end

local function Plain(s)
  return (tostring(s or ""):gsub("|T[^|]*ReadyCheck%-Ready[^|]*|t", "✔"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function Under(region, root)
  while region and region ~= root do
    if region._off then return false end
    region = region._parent
  end
  return region == root
end

local function BarText(bar) return bar._shown and Plain(bar.text._text) or "" end

local function ListRows(view)
  local rows, at = {}, {}
  for i, d in ipairs(view.list.data or {}) do at[d] = i end
  for _, r in ipairs(view.list.content._children) do
    if r._shown and r.row and at[r.row] then rows[at[r.row]] = r end
  end
  return rows
end

local function RowLine(r)
  local mark = Plain(r.check._text)
  return table.concat({ Plain(r.name._text), Plain(r.level._text), mark ~= "" and mark or BarText(r.bar) }, " | ")
end

local function TableRows(view)
  local rows = {}
  for i, r in ipairs(ListRows(view)) do rows[i] = RowLine(r) end
  return rows
end

local function Marked(view)
  local out = {}
  for _, r in ipairs(ListRows(view)) do
    if r.own._shown then out[#out + 1] = Plain(r.name._text) end
  end
  return table.concat(out, ", ")
end

local function Cards(view)
  local out = {}
  for i, c in ipairs(view.cards) do
    out[i] = Plain(c.name._text) .. (c.isGoal and " [gold]" or "") .. " | " .. Plain(c.size._text) .. " | "
      .. Plain(c.ready._text) .. (Plain(c.when._text) ~= "" and " | " .. Plain(c.when._text) or "")
  end
  return out
end

local function NextBox(view)
  local q = view.next
  local parts = {}
  for _, fs in ipairs({ q.kicker, q.title, q.where }) do
    local text = Plain(fs._text)
    if text ~= "" then parts[#parts + 1] = text end
  end
  if not q.check._off and not q.checkText._off then
    parts[#parts + 1] = "[" .. (q.check._checked and "x" or " ") .. "] " .. q.checkText._text
  end
  return table.concat(parts, " | ")
end

local SEG_MARK = { done = "#", cur = "o", todo = "." }
local function Track(view)
  local out = {}
  for _, s in ipairs(view.track.segs) do if s._shown then out[#out + 1] = SEG_MARK[s.state] end end
  return table.concat(out)
end

local function Lines(got, want, what)
  for i = 1, math.max(#got, #want) do check(got[i] == want[i], ("%s %d: %s"):format(what, i, tostring(got[i]))) end
end

local function TipLines(c, frame)
  c.tip.lines = {}
  frame._scripts.OnEnter(frame)
  local out = {}
  for i, l in ipairs(c.tip.lines) do out[i] = Plain(l) end
  return out
end

local function PlaceRows(view)
  local r, at = Layout.Rect(view.list), {}
  for i, d in ipairs(view.list.data or {}) do at[d] = i end
  for _, row in ipairs(view.list.content._children) do
    local i = row._shown and at[row.row]
    if i then Layout.Pin(row, r.left, r.top - i * 20, r.width, 20) end
  end
end

local function OnScreen(c, page)
  local list, out = Layout.Rect(page.list), {}
  for _, fs in ipairs(c.regions) do
    if fs._type == "FontString" and (fs._text or "") ~= "" and Under(fs, page) then
      local r = Layout.Rect(fs)
      local scrolledAway = r and Under(fs, page.list) and r.top <= list.bottom + 0.5
      if not scrolledAway then out[#out + 1] = fs end
    end
  end
  return out
end

local function Overlap(a, b)
  return a.left < b.right - 0.5 and b.left < a.right - 0.5 and a.bottom < b.top - 0.5 and b.bottom < a.top - 0.5
end

local function Misfits(c, page)
  local pr, texts, out = Layout.Rect(page), OnScreen(c, page), {}
  for i, fs in ipairs(texts) do
    local r = Layout.Rect(fs)
    local bad = not (r and Layout.Inside(pr, r)) or Layout.Truncated(fs)
    for j = i + 1, #texts do bad = bad or (r and Overlap(r, Layout.Rect(texts[j]))) end
    if bad then out[#out + 1] = Plain(fs._text):sub(1, 40) end
  end
  return out, #texts
end

local function Below(upper, lower)
  local a, b = Layout.Rect(upper), Layout.Rect(lower)
  return a and b and a.bottom >= b.top - 0.5
end

local function MineHidden(view)
  return view.mineHead._off == true and view.next._off == true and view.track._off == true
end

local function FillsDown(view, noMine)
  if noMine then
    local list, page = Layout.Rect(view.list), Layout.Rect(view)
    return Below(view.cards[1], view.guildHead) and Below(view.guildHead, view.head) and Below(view.head, view.list)
      and list.bottom - page.bottom < 20 and list.bottom >= page.bottom and list.height % 20 == 0
  end
  local list, page = Layout.Rect(view.list), Layout.Rect(view)
  return Below(view.cards[1], view.mineHead) and Below(view.mineHead, view.next) and Below(view.next, view.track)
    and Below(view.track, view.guildHead) and Below(view.guildHead, view.head) and Below(view.head, view.list)
    and list.bottom - page.bottom < 20 and list.bottom >= page.bottom and list.height % 20 == 0
end

Kit.section("View: Raidbereitschaft is its own /rq tab with a key; the Chronik page has no text tabs")
do
  local _, lyra = ViewWorld("deDE")
  local fm = lyra.frameMethods
  fm.SetTitle = function(f, title) f._title = title end
  fm.SetPortraitToAsset = function(f, icon) f._portrait = icon end
  lyra.RQ:ToggleOverview()
  local ov = lyra.env.RavenquillExpeditionOverview
  local opt = ov.optView
  local titles, tabs = Tabs(lyra)
  check(titles == "Übersicht, Raidbereitschaft, Gilden-Highlights", "the tabs: overview, readiness, then the Chronik (" .. titles .. ")")
  local tab = tabs.Readiness
  check(tab and tab.icon._file == KEY, "the readiness tab shows the key")
  if tab then Click(tab) end
  local page = opt.pages.Readiness
  check(page and page._shown and page.list ~= nil and ov._title == "Raidbereitschaft" and ov._portrait == KEY,
    "clicking it shows the readiness page under its own title and key portrait")
  check(not opt.gear._shown and not opt.openWindow._shown and opt.status._text == "",
    "its header has neither 'Zeitung öffnen' nor 'Einstellungen', and no line about the next raid")
  local inset, body = Layout.Rect(opt.inset), Layout.Rect(opt.body)
  check(opt.line._shown == false and inset.top - body.top == 16,
    "no rule and no empty strip: the raid cards start 16 px under the panel's top edge (" .. (inset.top - body.top) .. ")")
  Click(tabs.Highlights)
  local log = opt.pages.Highlights
  Layout.Pin(log, 600, 300, PAGE_W, PAGE_H)
  check(log._shown and not page._shown and log.links == nil and log.raid == nil and Under(log.msg, log)
    and Under(log.onlyHL, log) and ov._title == "Gilden-Highlights",
    "the Chronik tab shows the log straight away, nothing hides it, no text tabs above it")
  check(opt.line._shown ~= false, "a module's own page keeps the rule under its header")
  check(Layout.Rect(log).top - Layout.Rect(log.msg).top <= 2, "the log starts at the top of the page, where the text tabs were")
  check(opt.openWindow._shown and opt.openWindow:GetText() == "Zeitung öffnen" and opt.gear:GetText() == "Einstellungen",
    "the Chronik header keeps 'Zeitung öffnen' and 'Einstellungen'")
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

local CARDS_DE = {
  "The Barrow Deeps | 10 Spieler | bereit: 3 von 7 | noch kein Termin",
  "Hyjal Summit | 20 Spieler | bereit: 3 von 7 | noch kein Termin",
  "Onyxias Hort | 40 Spieler · Amulett | bereit: 1 von 7 | noch kein Termin",
}
local NEXT_DE = "Als Nächstes · Quest 13 von 16 | Stormwind Rendezvous | bei Marshal Maxwell, Brennende Steppe"
  .. " | [ ] Abgeschlossen"
local TABLE_DE = {
  "Lyra Distelbach | 60 | 12/16",
  "Mira Sturmfeder | 60 | ✔ Eingestimmt",
  "Tamo Eichengrund | 57 | ✔ Eingestimmt",
  "Rika Steinbeck | 58 | 14/16",
  "Kael Wintermoor | 50 | 12/16",
  "Ilsa Brunnhold | 60 | –",
  "Bodo Kesselring | 56 | 0/16",
}

Kit.section("View: the three Forever raids on top, my Onyxia chain, the guild below, and every text fits (deDE)")
do
  local _, lyra = ViewWorld("deDE")
  local view = Page(lyra)
  PlaceRows(view)
  Lines(Cards(view), CARDS_DE, "raid card")
  check(Plain(view.mineLabel._text) == "Deine Einstimmung · Onyxias Hort" and Plain(view.guildLabel._text) == "Die Gilde",
    "two sections, 'Deine Einstimmung · Onyxias Hort' and 'Die Gilde'")
  check(NextBox(view) == NEXT_DE, "my next quest with giver, zone from the client's map and group size: " .. NextBox(view))
  check(Track(view) == "############o..." and view.track.route == nil,
    "the step bar: twelve done, the thirteenth current, three open, and no route line under it: " .. Track(view))
  Lines(TableRows(view), TABLE_DE, "guild row")
  check(Marked(view) == "Lyra Distelbach", "only my own row is highlighted (" .. Marked(view) .. ")")
  check(view.hidden == nil, "no footnote under the guild")
  check(FillsDown(view), "cards, my section, the step bar and the guild stack down to the bottom")
  local misfits, seen = Misfits(lyra, view)
  check(#misfits == 0 and seen > 30, ("all %d texts lie inside the page, none cut or overlapping (%s)"):format(seen, table.concat(misfits, " / ")))
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

Kit.section("View: each step of the bar tells its quest, giver, zone and group; a guildmate on my quest is marked")
do
  local w, lyra = ViewWorld("deDE")
  Milestone(lyra, "Bodo Kesselring", 4322, lyra.env.time() - 60)
  local view = Page(lyra)
  PlaceRows(view)
  local tip = TipLines(lyra, view.track.segs[13])
  check(table.concat(tip, " / ") == "13. Stormwind Rendezvous / Questgeber: Marshal Maxwell / Ort: Brennende Steppe / Gruppe: allein",
    "step 13: " .. table.concat(tip, " / "))
  tip = TipLines(lyra, view.track.segs[1])
  check(tip[#tip] == "erledigt" and tip[1] == "1. Dragonkin Menace", "a done step says so: " .. table.concat(tip, " / "))
  tip = TipLines(lyra, view.track.segs[10])
  check(tip[2] == "Ort: Schwarzfelstiefen" and tip[3] == "Gruppe: Dungeon (5)", "a note found in Blackrock Depths: " .. table.concat(tip, " / "))
  local client
  for _, seg in ipairs(view.track.segs) do if seg.step and seg.step.quest == 6501 then client = seg end end
  tip = TipLines(lyra, client)
  check(tip[1]:find("Titel aus dem Spiel", 1, true) ~= nil, "a step names its quest with the client's title: " .. tostring(tip[1]))
  check(TableRows(view)[5] == "Bodo Kesselring | 56 | 12/16" and view.list.content._children[1].at == nil,
    "Bodo's row shows his progress, without a 'currently on' column (" .. tostring(TableRows(view)[5]) .. ")")
  check(#lyra.errors == 0 and w, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

local function DateDE(t)
  local d = os.date("*t", t)
  local wd = { "So", "Mo", "Di", "Mi", "Do", "Fr", "Sa" }
  local mon = { "Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez" }
  return ("%s, %d. %s · %d:%02d Uhr"):format(wd[d.wday], d.day, mon[d.month], d.hour, d.min)
end

Kit.section("View: an officer clicks a raid card to plan it with a day and time; members only see it")
do
  local w, lyra = ViewWorld("deDE")
  local view = Page(lyra)
  Click(view.cards[3])
  check(not Under(view.picker, view) and lyra.RQ:Goal() == nil, "a member's click on a card plans nothing")
  check(#TipLines(lyra, view.cards[3]) == 2, "and the card's tooltip has no planning hint for a member")
  w.bus:setRank("Lyra Distelbach", 1)
  lyra.fire("GUILD_ROSTER_UPDATE")
  view = Page(lyra)
  check(TipLines(lyra, view.cards[3])[3] == "Klicken, um diesen Schlachtzug mit Termin zu planen.", "an officer's card says it plans")
  Click(view.cards[1])
  local picker = view.picker
  local raid, day, slot, apply = picker.panel.controls[1], picker.panel.controls[2], picker.panel.controls[3], picker.panel.controls[4]
  check(Under(picker, view) and not Under(view.list, view) and raid.value:GetText() == "The Barrow Deeps"
    and day.value:GetText() == "noch kein Termin" and slot.plus._disabled,
    "the picker takes the page's place on the clicked raid, without a date, the time locked until a day is set")
  Click(picker.back)
  check(not Under(picker, view) and Under(view.list, view) and lyra.RQ:Goal() == nil,
    "'« Zurück' goes back to the page without setting anything")
  Click(view.cards[3])
  check(raid.value:GetText() == "Onyxias Hort", "a click on Onyxia opens the picker on Onyxia")
  for _ = 1, 8 do Click(day.plus) end
  check(day.value:GetText():find("(in 7 Tagen)", 1, true) and slot.value:GetText() == "20:00 Uhr" and not slot.plus._disabled,
    "eight steps on the day: a week from today, at 20:00 by default: " .. day.value:GetText())
  Click(apply)
  local goal = lyra.RQ:Goal()
  local today = os.date("*t", lyra.env.time())
  local want = os.time({ year = today.year, month = today.month, day = today.day + 7, hour = 20, min = 0, sec = 0 })
  check(goal and goal.raid == "ony" and goal.at == want and not Under(picker, view) and Under(view.list, view),
    "Festlegen sets Onyxia a week from now at 20:00 and goes back to the page")
  local cards = Cards(view)
  check(cards[3] == "Onyxias Hort [gold] | 40 Spieler · Amulett | bereit: 1 von 7 | " .. DateDE(want) .. " · in 7 Tagen"
    and cards[1] == CARDS_DE[1], "the Onyxia card gets the gold frame and the date: " .. cards[3])
  check(view.cards[3].edge._color and view.cards[3].edge._color[1] == 1 and view.cards[1].edge._color[1] < 1,
    "only the next raid's frame is gold")
  check(NextBox(view):find("Als Nächstes · Quest 13 von 16  Noch 4 Quests bis zum Raid am " .. DateDE(want), 1, true),
    "my next quest counts down to the raid: " .. NextBox(view))
  Click(view.cards[3])
  check(day.value:GetText():find("(in 7 Tagen)", 1, true) and slot.value:GetText() == "20:00 Uhr",
    "the picker opens on the date already set")
  lyra.RQ:ShowModulePage("Highlights")
  view = Page(lyra)
  check(not Under(view.picker, view) and Under(view.list, view), "leaving the tab and coming back shows the page, not the picker")
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

Kit.section("View: 'Abgeschlossen' sends the tick once, turns my chain attuned and my row into a check")
do
  local w, lyra = ViewWorld("deDE")
  local view = Page(lyra)
  local box = view.next.check
  check(TipLines(lyra, box)[2] == "Abhaken, wenn du für diesen Raid schon eingestimmt bist, das Addon es aber nicht weiß "
    .. "(eingestimmt vor der Installation). Geht an die Gilde und lässt sich nicht zurücknehmen.", "the box explains what it does")
  box:SetChecked(true)
  Click(box)
  check(MineHidden(view), "once attuned, my chain section disappears")
  PlaceRows(view)
  check(TableRows(view)[1] == "Lyra Distelbach | 60 | ✔ Eingestimmt" and Cards(view)[3]:find("bereit: 2 von 7", 1, true),
    "my guild row shows the check and the Onyxia card counts two ready: " .. tostring(TableRows(view)[1]))
  w.sched:advance(120)
  check(w.sent("^H;1;a;%d+;%d+;Lyra Distelbach;60;7;ony$", "Lyra Distelbach") == 1, "one guild message went out for it")
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

Kit.section("View: below level 55 the tab shows the raids and the guild, but not my own chain")
do
  local _, low = ViewWorld("deDE", 54)
  low.RQ:ToggleOverview()
  check(Tabs(low) == "Übersicht, Raidbereitschaft, Gilden-Highlights", "at level 54 the tab is there: " .. Tabs(low))
  local view = Page(low)
  PlaceRows(view)
  check(MineHidden(view), "my attunement section, next quest and step bar are hidden, with no hint in their place")
  check(Cards(view)[1] == "The Barrow Deeps | 10 Spieler | bereit: 2 von 7 | noch kein Termin", "the cards count all seven listed: " .. Cards(view)[1])
  Lines(TableRows(view), { "Lyra Distelbach | 54 | 12/16", "Mira Sturmfeder | 60 | ✔ Eingestimmt",
    "Tamo Eichengrund | 57 | ✔ Eingestimmt", "Rika Steinbeck | 58 | 14/16", "Kael Wintermoor | 50 | 12/16",
    "Ilsa Brunnhold | 60 | –", "Bodo Kesselring | 56 | 0/16" }, "guild row")
  check(Below(view.cards[1], view.guildHead) and Layout.Rect(view.cards[1]).bottom - Layout.Rect(view.guildHead).top <= 10,
    "the guild moves up right under the cards")
  check(FillsDown(view, true), "the page still stacks down to the bottom")
  local misfits = Misfits(low, view)
  check(#misfits == 0, ("every text fits (%s)"):format(table.concat(misfits, " / ")))
  low.env.UnitLevel = function(u) if u == "player" then return 55 end end
  view = Page(low)
  check(not MineHidden(view), "at level 55 my chain is there")
  check(#low.errors == 0, "no Lua errors (" .. tostring(low.errors[1]) .. ")")
end

Kit.section("View: the dev preview shows a level 41 character the page as at level 60, on this client only")
do
  local _, low = ViewWorld("deDE", 41)
  low.RQ.previewLevel = 60
  local view = Page(low)
  PlaceRows(view)
  check(NextBox(view) == NEXT_DE, "my next quest shows as at level 60: " .. NextBox(view))
  check(TableRows(view)[1] == TABLE_DE[1] and Cards(view)[1] == CARDS_DE[1], "my row is listed at 60 and the cards count me ready")
  low.RQ.previewLevel = nil
  view = Page(low)
  check(MineHidden(view), "switched off, my chain is hidden again")
  check(#low.errors == 0, "no Lua errors (" .. tostring(low.errors[1]) .. ")")
end

Kit.section("View: the same page in English, with a long guild that scrolls")
do
  local w, lyra = ViewWorld("enUS")
  for i = 1, 10 do
    local name = "Neu Mitglied" .. string.char(64 + i)
    w.bus:member(name, "ROGUE", 60, true)
    lyra.RQ:NotePeer(name)
  end
  lyra.fire("GUILD_ROSTER_UPDATE")
  local view = Page(lyra)
  PlaceRows(view)
  check(Tabs(lyra) == "Overview, Raid readiness, Guild Highlights" and Plain(view.mineLabel._text) == "Your attunement · Onyxia's Lair"
    and Plain(view.guildLabel._text) == "The guild", "tabs and sections in English")
  Lines(Cards(view), { "The Barrow Deeps | 10 players | ready: 13 of 17 | no date yet",
    "Hyjal Summit | 20 players | ready: 13 of 17 | no date yet",
    "Onyxia's Lair | 40 players · amulet | ready: 1 of 17 | no date yet" }, "raid card")
  check(NextBox(view) == "Next · quest 13 of 16 | Stormwind Rendezvous | from Marshal Maxwell, Burning Steppes | [ ] Completed",
    "my next quest in English: " .. NextBox(view))
  check(#view.list.data == 17 and view.list.contentH > view.list.viewH and FillsDown(view),
    "seventeen rows scroll in a list that reaches down to the bottom")
  local misfits = Misfits(lyra, view)
  check(#misfits == 0, ("every text lies inside the page, none cut or overlapping (%s)"):format(table.concat(misfits, " / ")))
  check(#lyra.errors == 0, "no Lua errors (" .. tostring(lyra.errors[1]) .. ")")
end

Kit.section("View: Raidbereitschaft on screen leaves 'new since your last look' alone")
do
  local _, lyra = ViewWorld("deDE")
  local page = Page(lyra)
  page:Hide()
  local before = lyra.H:NewSinceLastLook()
  local t = lyra.env.time()
  lyra.H:Add({ k = "level", t = t, who = "Bodo Kesselring", lvl = 60, cls = "PALADIN", id = "Bodo Kesselring#" .. t .. "#77" }, "wire")
  Page(lyra)
  lyra.sched:advance(1)
  check(lyra.H:NewSinceLastLook() == before + 1,
    "the page on screen keeps every new entry new (" .. before .. " before, " .. lyra.H:NewSinceLastLook() .. " now)")
  lyra.RQ:ShowModulePage("Highlights")
  check(lyra.H:NewSinceLastLook() == 0, "the Chronik clears it")
end

Kit.section("View: a guildmate reaching level 50 shows up when the roster updates")
do
  local w, lyra = ViewWorld("deDE")
  local function Kael(level)
    for _, r in ipairs(w.bus.roster) do if r.name == "Kael Wintermoor" then r.level = level end end
    lyra.fire("GUILD_ROSTER_UPDATE")
  end
  Kael(49)
  local page = Page(lyra)
  PlaceRows(page)
  check(#TableRows(page) == 6, "at level 49 Kael is not listed (" .. #TableRows(page) .. " rows)")
  Kael(50)
  PlaceRows(page)
  local rows = TableRows(page)
  check(#rows == 7 and rows[5] == "Kael Wintermoor | 50 | 12/16",
    "at level 50 Kael is listed with his Onyxia progress (" .. tostring(rows[5]) .. ")")
end

Kit.finish()
