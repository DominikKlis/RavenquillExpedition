local DEV = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(DEV .. "testkit.lua")
local Layout = dofile(DEV .. "../../RavenquillExpedition_Highlights/dev/layout.lua")
local check, section = Kit.check, Kit.section

local WEDNESDAY_NOON = os.time({ year = 2026, month = 11, day = 18, hour = 12, min = 0, sec = 0 })
local OFFICER = 1
local COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 }, DRUID = { r = 1, g = 0.49, b = 0.04 },
  MAGE = { r = 0.41, g = 0.8, b = 0.94 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }

local sched, bus = Kit.Setup()
local function Join(name, rank, class)
  local c = Kit.Client(sched, bus, name, { locale = "deDE", epoch = WEDNESDAY_NOON, random = Kit.Random(#bus.clients + 5),
    class = class, setup = function(env, cl)
      Layout.Install(cl)
      Layout.Pin(env.UIParent, 0, 0, 1920, 1080)
      env.RAID_CLASS_COLORS = COLORS
      cl.frameMethods.SetTextColor = function(s, r, g, b) s._ink = { r, g, b } end
    end })
  if rank then bus:setRank(name, rank) end
  return c
end
local ole, hanne = Join("Ole Fichtental", OFFICER, "DRUID"), Join("Hanne Moosgrund", nil, "ROGUE")
bus:member("Rika Steinbeck", "WARRIOR", 58, true, "Brennende Steppe")
bus:member("Bodo Kesselring", "PALADIN", 52, false, "Winterquell")
bus:member("Ilsa Brunnhold", "MAGE", 36, true, "Rotkammgebirge")
for _, r in ipairs(bus.roster) do if r.name == "Ole Fichtental" then r.zone = "Tanaris" end end
ole.login(); hanne.login()
sched:advance(5)

local function Shown(f) return f ~= nil and rawget(f, "_shown") == true end
local function Click(b) rawget(b, "_scripts").OnClick(b) end
local function Plain(s)
  return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end
local function Home(c)
  if c.RQ:OverviewShown() then c.RQ:ShowHome() else c.RQ:ToggleOverview() end
  return c.env.RavenquillExpeditionOverview.home
end
local function Lists(home) return { home.now, home.news } end
local function Headings(home)
  local shown = {}
  for _, list in ipairs(Lists(home)) do if Shown(list) and Shown(list.heading) then shown[#shown + 1] = list.heading end end
  table.sort(shown, function(a, b) return Layout.Rect(a).top > Layout.Rect(b).top end)
  local out = {}
  for i, h in ipairs(shown) do out[i] = h:GetText() end
  return table.concat(out, " | "), shown[1]
end
local function Items(list, text)
  local out = {}
  for _, item in ipairs(list.items) do if Shown(item) then out[#out + 1] = text(item) end end
  return table.concat(out, " | ")
end
local function Cards(home)
  return Items(home.now, function(card)
    local parts = {}
    for _, fs in ipairs({ card.kicker, card.title, card.line }) do if (fs:GetText() or "") ~= "" then parts[#parts + 1] = fs:GetText() end end
    return table.concat(parts, " / ")
  end)
end
local function News(home)
  return Items(home.news, function(card) return card.title:GetText() .. " / " .. card.line:GetText() .. " [" .. card.open:GetText() .. "]" end)
end

local function Modules(c)
  local m = {}
  m.board = c.RQ:NewModule("Board", { addon = "BoardAddon", title = "Anschlagbrett" })
  function m.board:BuildPage() end
  m.coach = c.RQ:NewModule("Coach", { addon = "CoachAddon", title = "Postkutsche" })
  function m.coach:OverviewStatus() return "2 Linien" end
  return m
end
Modules(ole)
local hanneMods = Modules(hanne)

section("Home: no chronicle feed and no online list, even when a module offers a feed")
do
  function hanneMods.board:OverviewFeed() return { title = "Neu am Brett", rows = { { t = WEDNESDAY_NOON, text = "Aushang" } } } end
  local home = Home(hanne)
  check(home.feeds == nil and home.online == nil and Headings(home) == "",
    "nothing to do, no goal: the home has no sections, no feed and no 'Gerade online': '" .. Headings(home) .. "'")
  local sync = {}
  for _, fs in ipairs(Layout.Texts(hanne, home)) do if Plain(fs._text):find("Gilden-Sync", 1, true) then sync[#sync + 1] = fs._text end end
  check(#sync == 0 and table.concat(hanne.RQ:DiagLines(), "\n"):find("\nGilden-Sync: ok  ·  1 zugestellt, 0 wartend\n", 1, true),
    "the sync line is not on the home, the diagnostics carry it (" .. table.concat(sync, " / ") .. ")")
end

section("Home: the guild message opens the page, whole, and the sections follow below it")
do
  function hanneMods.board:OverviewNow() return { { title = "Anschlagbrett", line = "1 Aushang", open = function() end } } end
  local home = Home(hanne)
  check(home.guild == nil and home.peers == nil, "no header card with the guild name and the Ravenquill count")
  check(not Shown(home.motd), "no guild message set: no section for it")
  hanne.motd = "Raid am Freitag um 20 Uhr in Molten Core, bitte Feuerresistenz mitbringen und pünktlich sein. "
    .. "Am Sonntag gibt es eine Gildenrunde durch Düsterbruch für alle Twinks."
  hanne.fire("GUILD_MOTD", hanne.motd)
  local text = home.motd.text
  local lineH = Layout.Rect(home.motd.title).top - Layout.Rect(home.motd.title).bottom
  local _, first = Headings(home)
  check(Shown(home.motd) and home.motd.title:GetText() == "Gildennachricht" and text:GetText() == hanne.motd,
    "the section 'Gildennachricht' carries the whole message")
  check(text:GetStringHeight() > lineH and Layout.Rect(home.motd).bottom >= Layout.Rect(first).top,
    "a long message wraps onto more lines instead of being cut, and the first section starts below it")
  hanne.motd = ""
  hanne.fire("GUILD_MOTD", "")
  check(not Shown(home.motd), "a cleared guild message removes the section")
  hanneMods.board.OverviewNow = nil
end

section("Home: without a next raid there is no raid card, also not for officers; it is set on Raidbereitschaft")
do
  local home = Home(ole)
  check(not Shown(home.goal) and home.goal.set == nil and home.goal.change == nil and home.picker == nil,
    "an officer's home has no raid card, no set button and no picker")
end

section("Home: the next raid is a card with the raid's picture, its name and when, on every home, read-only")
do
  check(ole.RQ:SetGoal({ kind = "raid", raid = "bwl" }), "the officer sets Pechschwingenhort")
  sched:advance(15)
  local home, other = Home(ole), Home(hanne)
  local card = home.goal
  check(Shown(card) and card.title:GetText() == "Nächster Schlachtzug" and card.label:GetText() == "Pechschwingenhort"
    and card.when:GetText() == "noch kein Termin" and card.icon._file == "Interface\\Icons\\Achievement_Boss_Nefarion",
    "the card: Nefarian's picture, 'Nächster Schlachtzug', the raid's name, and no date yet: " .. tostring(card.when:GetText()))
  check(not Shown(card.bar) and card.count:GetText() == "",
    "no module tells how many are ready: no count and no bar")
  check(Shown(other.goal) and other.goal.label:GetText() == "Pechschwingenhort", "a member's home shows the officer's next raid")
  local asked
  function hanneMods.coach:OverviewGoal(goal)
    asked = goal.raid
    return { count = "14", label = "auf Stufe 60", fill = 1.4, bar = "14 bereit · 10 Plätze" }
  end
  other = Home(hanne)
  card = other.goal
  check(asked == "bwl" and Shown(card.bar) and card.count:GetText() == "14" and card.countLabel:GetText() == "auf Stufe 60"
    and card.bar.text:GetText() == "14 bereit · 10 Plätze" and card.bar.value == 1,
    "a module that knows the readiness fills the count on the right and the bar, full at most: "
    .. tostring(card.count:GetText()) .. " / " .. tostring(card.bar.value))
  function hanneMods.coach:OverviewGoal() error("Bereitschaft kaputt") end
  local errorsBefore = #hanne.errors
  other = Home(hanne)
  check(Shown(other.goal) and not Shown(other.goal.bar) and #hanne.errors == errorsBefore + 1,
    "a failing readiness hook reaches BugSack and the card stays, without the bar")
  hanne.errors[#hanne.errors] = nil
  hanneMods.coach.OverviewGoal = nil
end

section("Home: 'Jetzt in der Gilde' lists what modules offer to do now, each card opened by a click on it")
do
  local now, opened, line = hanne.RQ:Now(), {}, "2 Aushänge für dich"
  function hanneMods.board:OverviewNow()
    return { { title = "Anschlagbrett", line = line, open = function(b) opened[#opened + 1] = { "Brett", b } end },
      { title = "Ohne Ziel", line = "nichts zu tun" } }
  end
  function hanneMods.coach:OverviewNow()
    return { { title = "Postkutsche", line = "fährt in 5 min", ends = now + 300,
      open = function() opened[#opened + 1] = { "Kutsche" } end } }
  end
  local home = Home(hanne)
  local _, first = Headings(home)
  check(Cards(home) == "Postkutsche / fährt in 5 min | Anschlagbrett / 2 Aushänge für dich"
    and Shown(home.now) and Layout.Rect(home.goal).bottom >= Layout.Rect(first).top,
    "each module's rows are cards below the raid card, title over line; what ends soonest comes first; rows with nothing to open are left out: "
    .. Cards(home))
  local card = home.now.items[2]
  check(card.open == nil and Shown(card.more) and card.more:GetText() == "›", "a card has no button, only a '›' on the right")
  Click(card)
  check(#opened == 1 and opened[1][1] == "Brett" and opened[1][2] == card,
    "a click anywhere on the card runs the row's open, handing it the card (to anchor a menu)")
  line = "3 Aushänge für dich"
  home = Home(hanne)
  check(Cards(home):find("Anschlagbrett / 3 Aushänge für dich", 1, true), "the rows are read anew on each refresh")
  function hanneMods.coach:OverviewNow()
    return { { kicker = "Postkutsche · Fahrplan", title = "Die Kutsche nach Sturmwind fährt", line = "nicht gezeigt",
      icon = "Interface\\Icons\\INV_Misc_Note_01", ends = now + 60, open = function() end } }
  end
  home = Home(hanne)
  card = home.now.items[1]
  check(Cards(home):find("^Postkutsche · Fahrplan / Die Kutsche nach Sturmwind fährt | ")
    and card.icon._file == "Interface\\Icons\\INV_Misc_Note_01",
    "a row with a kicker shows it with its title and the row's own image, without the line: " .. Cards(home))
  function hanneMods.coach:OverviewNow()
    local out = {}
    for i = 1, 7 do out[i] = { title = "Kutsche " .. i, line = "Halt " .. i, ends = now + i, open = function() end } end
    return out
  end
  home = Home(hanne)
  local shown = select(2, Cards(home):gsub("Halt ", ""))
  check(shown == 3 and Headings(home) == "Jetzt in der Gilde", "at most three cards: " .. shown .. " cards; " .. Headings(home))
  function hanneMods.coach:OverviewNow() error("Kutsche kaputt") end
  local errorsBefore = #hanne.errors
  home = Home(hanne)
  check(Cards(home) == "Anschlagbrett / 3 Aushänge für dich" and #hanne.errors == errorsBefore + 1,
    "a failing hook reaches BugSack and the other modules' rows stay: " .. Cards(home))
  hanne.errors[#hanne.errors] = nil
  function hanneMods.board:OverviewNow() return {} end
  hanneMods.coach.OverviewNow = nil
  home = Home(hanne)
  check(not Shown(home.now) and Headings(home) == "",
    "when no module has anything to do, 'Jetzt in der Gilde' is skipped, no addon list takes its place: '" .. Headings(home) .. "'")
end

section("Home: a module's news is one card with its button, below the cards, without a heading")
do
  local opened = 0
  function hanneMods.board:OverviewNow() return { { title = "Anschlagbrett", line = "1 Aushang", open = function() end } } end
  function hanneMods.coach:OverviewNews()
    return { { title = "Die Kutsche fährt wieder", line = "Postkutsche · 3 neu", action = "Fahrplan öffnen",
      open = function() opened = opened + 1 end }, { title = "Ohne Ziel", line = "nichts" } }
  end
  local home = Home(hanne)
  check(News(home) == "Die Kutsche fährt wieder / Postkutsche · 3 neu [Fahrplan öffnen]" and Headings(home) == "Jetzt in der Gilde",
    "the news card shows the headline, its line and the module's button; a row with nothing to open is left out, no heading of its own: "
    .. News(home))
  local news, now = Layout.Rect(home.news.items[1]), Layout.Rect(home.now.items[1])
  check(news.top <= now.top - 44, "it sits below the card in 'Jetzt in der Gilde': " .. news.top .. " vs " .. now.top)
  Click(home.news.items[1].open)
  check(opened == 1, "the button runs the row's open")
  hanneMods.coach.OverviewNews = nil
  hanneMods.board.OverviewNow = nil
  home = Home(hanne)
  check(not Shown(home.news), "no news: no card")
end

check(#ole.errors + #hanne.errors == 0, "no Lua errors (" .. tostring(ole.errors[1] or hanne.errors[1]) .. ")")
Kit.finish()
