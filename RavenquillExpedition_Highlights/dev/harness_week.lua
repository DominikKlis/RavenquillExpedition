local DEV = (arg[0]:gsub("[^/\\]*$", ""))
local NK = dofile(DEV .. "newskit.lua")
local Kit, Layout, At, E, Ctx = NK.Kit, NK.Layout, NK.At, NK.E, NK.Ctx
local check = Kit.check

NK.sched:advance(At(22, 21, 30) - NK.NOW)
local reader = NK.Client("Lyra Distelbach")
local News = reader.ns[NK.HL].News
local DE, EN = reader.ns[NK.HL].NewsLocales.deDE, reader.ns[NK.HL].NewsLocales.enUS

local function Counts(week)
  local out = {}
  for _, c in ipairs(week and week.counts or {}) do out[#out + 1] = c.n .. " " .. c.label end
  return table.concat(out, " | ")
end

local function Honors(week)
  local out = {}
  for _, h in ipairs(week and week.honors or {}) do out[#out + 1] = h.title .. " · " .. h.who .. " · " .. h.why end
  return table.concat(out, " | ")
end

local function Reversed(list)
  local out = {}
  for i = #list, 1, -1 do out[#out + 1] = list[i] end
  return out
end

local function Run(who, t, inst, n, nf, lvl)
  return E("run", who, t, { inst = inst, boss = "Endboss von " .. inst, n = n, nf = nf, lvl = lvl })
end

local function Raid(who, t, boss, enc)
  return E("boss", who, t, { inst = "Geschmolzener Kern", boss = boss, enc = enc, raid = true, grp = true, n = 12, lvl = 60 })
end

local function Quest(who, t, lvl) return E("quest", who, t, { qid = t, title = "Auftrag " .. t, tag = "special", lvl = lvl }) end

local WEEK = {
  Quest("Ole Fichtental", At(16, 10), 40),
  Run("Ole Fichtental", At(17, 19), "Uldaman", 7, 7, 42),
  Run("Rika Steinbeck", At(17, 19, 2), "Uldaman", 7, 3, 44),
  E("skill", "Ilsa Brunnhold", At(18, 11), { skill = "Leatherworking", rank = 225, lvl = 36 }),
  Quest("Ole Fichtental", At(19, 22), 44),
  Raid("Tamo Eichengrund", At(20, 21, 20), "Lucifron", 663),
  Raid("Bodo Kesselring", At(20, 21, 21), "Lucifron", 663),
  Raid("Tamo Eichengrund", At(20, 21, 50), "Magmadar", 664),
  E("loot", "Rika Steinbeck", At(21, 20), { item = 5001, q = 4, lvl = 45 }),
  E("gear", "Rika Steinbeck", At(21, 20, 1), { item = 5001, q = 4, il = 50, oil = 45, slot = 16, lvl = 45 }),
  E("mount", "Hanne Moosgrund", At(22, 12), { lvl = 40 }),
  Run("Rika Steinbeck", At(22, 15), "Zul'Farrak", 6, 6, 45),
  Run("Hanne Moosgrund", At(22, 15, 1), "Zul'Farrak", 6, 2, 40),
}

Kit.section("Week in numbers: levels gained, bosses defeated and epic finds of a fixed week")
do
  local week = News.Week(WEEK, DE, Ctx())
  check(Counts(week) == "5 Stufen gewonnen | 15 Bosse besiegt | 1 epischer Fund",
    "Ole 40 to 44 and Rika 44 to 45 are five levels; 7 + 1 + 1 + 6 bosses; one epic (" .. Counts(week) .. ")")
  check(week and week.counts[1].key == "levels" and week.counts[2].key == "bosses" and week.counts[3].key == "epics",
    "the numbers come in a fixed order, each with its key")
  local twice = News.Week({ Raid("Tamo Eichengrund", At(20, 21, 20), "Lucifron", 663),
    Raid("Bodo Kesselring", At(20, 21, 21), "Lucifron", 663), Run("Rika Steinbeck", At(17, 19), "Uldaman", 7, 7, 44),
    Run("Ole Fichtental", At(17, 19, 2), "Uldaman", 7, 2, 42) }, DE, Ctx())
  check(Counts(twice) == "8 Bosse besiegt",
    "a raid kill two guildmates report counts once, a run two guildmates both report counts once (" .. Counts(twice) .. ")")
  local one = News.Week({ Quest("Mira Sturmfeder", At(16, 9), 20), Quest("Mira Sturmfeder", At(18, 9), 21),
    Raid("Tamo Eichengrund", At(20, 21), "Onyxia", 1084), E("loot", "Rika Steinbeck", At(18, 20), { item = 5001, q = 4 }) }, DE, Ctx())
  check(Counts(one) == "1 Stufe gewonnen | 1 Boss besiegt | 1 epischer Fund", "one of each reads in the singular (" .. Counts(one) .. ")")
  local clear = News.Week({ E("clear", "Rika Steinbeck", At(20, 1, 40), { enc = 672, inst = "Geschmolzener Kern", n = 10, grp = true, lvl = 60 }),
    E("clear", "Mira Sturmfeder", At(20, 1, 41), { enc = 672, inst = "Geschmolzener Kern", n = 10, grp = true, lvl = 60 }),
    E("clear", "Alex Morgenrot", At(21, 22), { enc = 1084, inst = "Onyxias Hort", n = 40, grp = true, lvl = 60 }) }, DE, Ctx())
  check(Counts(clear) == "11 Bosse besiegt",
    "a raid clear counts every boss of its raid, once even if two report it: Molten Core 10 + Onyxia 1 (" .. Counts(clear) .. ")")
  local visits = News.Week({ E("visit", "Hanne Moosgrund", At(18, 21), { inst = "Zul'Farrak", boss = "Gahz'rilla", n = 8 }),
    E("visit", "Tamo Eichengrund", At(18, 21), { inst = "Zul'Farrak", boss = "Gahz'rilla", n = 8 }),
    E("visit", "Faro Wegemann", At(19, 20), { inst = "Maraudon", boss = "Tüftler Gizlock", n = 2 }) }, DE, Ctx())
  check(Counts(visits) == "10 Bosse besiegt",
    "old first-time lines count their bosses, once for two guildmates in the same outing: 8 + 2 (" .. Counts(visits) .. ")")
  local en = News.Week(WEEK, EN, Ctx())
  check(Counts(en) == "5 levels gained | 15 bosses defeated | 1 epic find", "English: " .. Counts(en))
end

Kit.section("Honors: a crafter, a climber and a companion, each with the reason")
do
  local week = News.Week(WEEK, DE, Ctx())
  check(Honors(week) == "Meisterhand der Woche · Ilsa Brunnhold · Lederverarbeitung auf 225"
    .. " | Aufstieg der Woche · Ole Fichtental · von Stufe 40 auf 44"
    .. " | Treue Seele der Woche · Rika Steinbeck · zwei Dungeonläufe mit Gildenmitgliedern",
    "three honors in the paper's order, with name and reason (" .. Honors(week) .. ")")
  check(week and week.honors[1].key == "crafter" and week.honors[2].key == "climber" and week.honors[3].key == "companion",
    "each honor carries its rule's key")
  check(Honors(News.Week(Reversed(WEEK), DE, Ctx())) == Honors(week) and Counts(News.Week(Reversed(WEEK), DE, Ctx())) == Counts(week),
    "the same entries in another order give the same review")
  local clear = News.Week({ E("clear", "Rika Steinbeck", At(20, 1, 40), { enc = 672, inst = "Geschmolzener Kern", n = 10, grp = true, lvl = 60 }),
    E("clear", "Mira Sturmfeder", At(20, 1, 41), { enc = 672, inst = "Geschmolzener Kern", n = 10, grp = true, lvl = 60 }),
    E("clear", "Alex Morgenrot", At(21, 22), { enc = 1084, inst = "Onyxias Hort", n = 40, grp = true, lvl = 60 }) }, DE, Ctx())
  check(Counts(clear) == "11 Bosse besiegt",
    "a raid clear counts every boss of its raid, once even if two report it: Molten Core 10 + Onyxia 1 (" .. Counts(clear) .. ")")
  local en = News.Week(WEEK, EN, Ctx())
  check(Honors(en) == "Crafter of the week · Ilsa Brunnhold · Leatherworking up to 225"
    .. " | Climber of the week · Ole Fichtental · from level 40 to 44"
    .. " | Companion of the week · Rika Steinbeck · two dungeon runs with guildmates", "English: " .. Honors(en))
end

Kit.section("Honors: a tie goes to the name first in the alphabet, whatever order the entries came in")
do
  local tie = { Quest("Mira Sturmfeder", At(16, 9), 20), Quest("Bodo Kesselring", At(16, 9, 5), 30),
    Quest("Mira Sturmfeder", At(22, 9), 23), Quest("Bodo Kesselring", At(22, 9, 5), 33) }
  local week = News.Week(tie, DE, Ctx())
  check(Honors(week) == "Aufstieg der Woche · Bodo Kesselring · von Stufe 30 auf 33",
    "Bodo and Mira both climb three levels: Bodo is honored (" .. Honors(week) .. ")")
  check(Honors(News.Week(Reversed(tie), DE, Ctx())) == Honors(week), "and still Bodo when Mira's entries come first")
end

Kit.section("Honors: nobody is honored twice, a rule nobody qualifies for is left out")
do
  local week = News.Week({ Quest("Ole Fichtental", At(16, 10), 40),
    E("skill", "Ole Fichtental", At(18, 11), { skill = "Alchemy", rank = 150, lvl = 42 }), Quest("Ole Fichtental", At(21, 10), 44),
    Quest("Rika Steinbeck", At(17, 10), 44), Quest("Rika Steinbeck", At(21, 12), 45) }, DE, Ctx())
  check(Honors(week) == "Meisterhand der Woche · Ole Fichtental · Alchemie auf 150 | Aufstieg der Woche · Rika Steinbeck · von Stufe 44 auf 45",
    "Ole tops crafting and climbing: the climb goes to Rika, no companion honor without a shared run (" .. Honors(week) .. ")")
  local luck = News.Week({ E("loot", "Rika Steinbeck", At(18, 20), { item = 5001, q = 4, lvl = 58 }),
    E("loot", "Hanne Moosgrund", At(19, 20), { item = 5003, q = 4, lvl = 39 }),
    E("loot", "Hanne Moosgrund", At(20, 20), { item = 9999, q = 4, lvl = 39 }) }, DE, Ctx())
  check(Counts(luck) == "3 epische Funde" and Honors(luck) == "Glückspilz der Woche · Hanne Moosgrund · zwei epische Funde",
    "a week of loot only: no levels row, the luck honor goes to the most finds (" .. Counts(luck) .. "; " .. Honors(luck) .. ")")
  local single = News.Week({ E("loot", "Rika Steinbeck", At(18, 20), { item = 5001, q = 4, lvl = 58 }) }, DE, Ctx())
  check(Honors(single) == "Glückspilz der Woche · Rika Steinbeck · |cff7b2cbf[Klinge der Morgenröte]|r",
    "a single find is named, in the paper's epic colour (" .. Honors(single) .. ")")
end

Kit.section("Empty weeks: nothing to count, no review")
do
  check(News.Week({}, DE, Ctx()) == nil, "a week without entries has no review")
  local quiet = { E("mount", "Hanne Moosgrund", At(18, 12), { lvl = 40 }),
    E("rep", "Mira Sturmfeder", At(19, 19), { st = 8, fac = "Argentumdämmerung", lvl = 60 }), Quest("Mira Sturmfeder", At(20, 13), 60) }
  check(News.Week(quiet, DE, Ctx()) == nil, "a mount, a reputation and a quest without a level gained: no numbers, no review")
end

Kit.section("Sunday: the paper's calendar finds the Sunday, its week number and its Monday")
do
  local function Sunday(t)
    local s = News.Sunday(t)
    return s and (s.from .. " KW " .. s.no) or "-"
  end
  check(Sunday(At(22, 0, 1)) == "2026-11-16 KW 47" and Sunday(At(22, 23, 59)) == "2026-11-16 KW 47",
    "Sunday 22 November, from 00:01 to 23:59: week 47, which began on Monday the 16th (" .. Sunday(At(22, 0, 1)) .. ")")
  check(Sunday(At(21, 23, 59)) == "-" and Sunday(At(23, 0, 1)) == "-", "Saturday and Monday are no Sundays")
  check(Sunday(os.time({ year = 2027, month = 1, day = 3, hour = 12 })) == "2026-12-28 KW 53"
    and Sunday(os.time({ year = 2026, month = 1, day = 4, hour = 12 })) == "2025-12-29 KW 1",
    "around New Year the week numbers follow ISO 8601: week 53 of 2026, week 1 of 2026")
  check(Sunday(os.time({ year = 2026, month = 10, day = 25, hour = 0, min = 30 })) == "2026-10-19 KW 43",
    "the Sunday the clocks go back is still week 43 from Monday the 19th")
end

local function Joined(list)
  local out = {}
  for _, e in ipairs(list) do out[#out + 1] = e end
  return out
end

Kit.section("Sunday edition: the Sunday issue reviews its Monday to Sunday, other issues review nothing")
do
  local entries = Joined(WEEK)
  entries[#entries + 1] = Quest("Mira Sturmfeder", At(15, 10), 50)
  entries[#entries + 1] = Raid("Tamo Eichengrund", At(15, 21), "Onyxia", 1084)
  local days = News.Days(entries, News.DayOf)
  local function Edition(day)
    for i, d in ipairs(days) do if d.day == day then return News.Edition(days, i, DE, Ctx()).week end end
    return "no issue"
  end
  local this, last = Edition("2026-11-22"), Edition("2026-11-15")
  check(this and this.no == 47 and Counts(this) == Counts(News.Week(WEEK, DE, Ctx())) and Honors(this) == Honors(News.Week(WEEK, DE, Ctx())),
    "the issue of Sunday the 22nd reviews week 47, without the 15th (" .. Counts(this) .. ")")
  check(last and last.no == 46 and Counts(last) == "1 Boss besiegt", "the issue of Sunday the 15th reviews week 46 (" .. Counts(last) .. ")")
  check(Edition("2026-11-21") == nil and Edition("2026-11-16") == nil, "the Saturday and Monday issues have no review")
end

local SPEC = { side = 34, sidePad = 18 }

local function LayoutClient(locale, extra)
  return NK.Client("Lyra Distelbach", locale, function(env, c)
    Layout.Install(c)
    Layout.Pin(env.UIParent, 0, 0, 1920, 1080)
    c.frameMethods.SetDesaturated = function(s, on) s._desaturated = on end
    c.frameMethods.SetVertexColor = function(s, r, g, b) s._tint = { r, g, b } end
    c.frameMethods.SetTextColor = function(s, r, g, b) s._ink = { r, g, b } end
    c.frameMethods.SetJustifyH = function(s, j) s._justify = j end
    if extra then extra(env, c) end
  end)
end

local function Paper(entries, locale, extra)
  local c = LayoutClient(locale, extra)
  for _, e in ipairs(entries) do c.H:Add(e, "wire") end
  c.H:ShowWindow()
  local f = c.env.RavenquillExpeditionHighlightsFrame
  return c, f, f.paper
end

local function R(region) return Layout.Rect(region) end

local function SideTexts(c, paper)
  local rule, out = R(paper.sideRule), {}
  for _, fs in ipairs(Layout.Texts(c, paper)) do
    local r = R(fs)
    if r.left > rule.right and r.top <= rule.top + 0.5 then out[#out + 1] = fs end
  end
  table.sort(out, function(a, b)
    local ra, rb = R(a), R(b)
    if math.abs(ra.top - rb.top) > 0.5 then return ra.top > rb.top end
    return ra.left < rb.left
  end)
  return out
end

local function Read(list)
  local out = {}
  for i, fs in ipairs(list) do out[i] = fs._text end
  return table.concat(out, " / ")
end

local function Group(who, t, inst, with, lvl) return E("group", who, t, { inst = inst, with = { with }, grp = true, lvl = lvl }) end

local function WorldBoss(who, t, inst, boss, enc) return E("boss", who, t, { inst = inst, boss = boss, enc = enc, first = true, lvl = 60 }) end

local SHOWN_WEEK = {
  E("level", "Ole Fichtental", At(16, 10), { lvl = 40 }),
  Group("Rika Steinbeck", At(17, 19), "Uldaman", "Ole Fichtental", 44),
  E("skill", "Ilsa Brunnhold", At(18, 11), { skill = "Leatherworking", rank = 300, lvl = 36 }),
  E("rep", "Ole Fichtental", At(19, 22), { st = 8, fac = "Argentumdämmerung", lvl = 44 }),
  WorldBoss("Tamo Eichengrund", At(20, 21, 20), "Azshara", "Azuregos", 1100),
  WorldBoss("Bodo Kesselring", At(20, 21, 50), "Verwüstete Lande", "Lord Kazzak", 1101),
  E("loot", "Rika Steinbeck", At(21, 20), { item = 5001, q = 4, lvl = 45 }),
  E("mount", "Hanne Moosgrund", At(22, 12), { lvl = 40 }),
  Group("Hanne Moosgrund", At(22, 15), "Zul'Farrak", "Rika Steinbeck", 40),
}

local REVIEW_DE = "Die Woche in Zahlen / 5 / Stufen gewonnen / 2 / Bosse besiegt / 1 / epischer Fund"
  .. " / MEISTERHAND DER WOCHE / Ilsa Brunnhold / Lederverarbeitung auf 300 / AUFSTIEG DER WOCHE / Ole Fichtental"
  .. " / von Stufe 40 auf 44 / TREUE SEELE DER WOCHE / Rika Steinbeck / zwei Dungeonläufe mit Gildenmitgliedern"

Kit.section("Window: the Sunday paper prints the week in numbers and the honors instead of In Kürze")
do
  local c, f, paper = Paper(SHOWN_WEEK)
  check(paper.meta.mid:GetText() == "Sonntag, 22. November", "the latest issue is Sunday's (" .. paper.meta.mid:GetText() .. ")")
  local side = Read(SideTexts(c, paper))
  check(side == REVIEW_DE, "the side column reads the review top to bottom (" .. side .. ")")
  check(f.issueLabel:GetText() == "Sonntagsausgabe · KW 47", "the footer calls it the Sunday edition of week 47 (" .. f.issueLabel:GetText() .. ")")
  f.prev:GetScript("OnClick")(f.prev)
  check(not paper.week.box:IsShown() and not paper.sideRule:IsShown() and f.issueLabel:GetText() == "Ausgabe vom 21. November",
    "Saturday's issue has no review, no empty In Kürze column and the normal footer (" .. f.issueLabel:GetText() .. ")")
  f.next:GetScript("OnClick")(f.next)
  check(Read(SideTexts(c, paper)) == REVIEW_DE and f.issueLabel:GetText() == "Sonntagsausgabe · KW 47", "and back on Sunday the review")
  local en, ef, ep = Paper(SHOWN_WEEK, "enUS")
  local english = Read(SideTexts(en, ep))
  check(english:find("^The week in numbers / 5 / levels gained / 2 / bosses defeated / 1 / epic find / CRAFTER OF THE WEEK / ")
    and ef.issueLabel:GetText() == "Sunday edition · week 47", "English: " .. english .. " · " .. ef.issueLabel:GetText())
  check(#c.errors == 0 and #en.errors == 0, "no Lua errors (" .. tostring(c.errors[1] or en.errors[1]) .. ")")
end

Kit.section("Window: a Sunday after a week with nothing to count keeps the normal paper")
do
  local c, f, paper = Paper({ E("mount", "Hanne Moosgrund", At(18, 12), { lvl = 40 }),
    E("rep", "Mira Sturmfeder", At(22, 11), { st = 8, fac = "Argentumdämmerung", lvl = 60 }) })
  check(paper.meta.mid:GetText() == "Sonntag, 22. November" and not paper.week.box:IsShown() and not paper.sideRule:IsShown(),
    "Sunday's paper has no review column, and no empty In Kürze column either (" .. paper.meta.mid:GetText() .. ")")
  check(f.issueLabel:GetText() == "Ausgabe vom 22. November", "and the footer names the date (" .. f.issueLabel:GetText() .. ")")
  check(#c.errors == 0, "no Lua errors (" .. tostring(c.errors[1]) .. ")")
end

Kit.section("Window: the Sunday edition reviews only what the Chronik shows, not the entries the rules hide")
do
  local c, _, paper = Paper({
    E("level", "Ole Fichtental", At(16, 10), { lvl = 40 }),
    E("skill", "Ilsa Brunnhold", At(18, 11), { skill = "Leatherworking", rank = 225, lvl = 36 }),
    Quest("Ole Fichtental", At(19, 22), 44),
    Raid("Tamo Eichengrund", At(20, 21, 20), "Lucifron", 663),
    Raid("Tamo Eichengrund", At(20, 21, 50), "Magmadar", 664),
    E("loot", "Rika Steinbeck", At(21, 20), { item = 5001, q = 4, lvl = 45 }),
    E("mount", "Ole Fichtental", At(22, 12), { lvl = 42 }),
  })
  check(#c.H:Log() == 7 and #c.H:ShownLog() == 3, "all seven entries are kept, the Chronik shows three of them ("
    .. #c.H:Log() .. ", " .. #c.H:ShownLog() .. ")")
  local side = Read(SideTexts(c, paper))
  check(side == "Die Woche in Zahlen / 2 / Stufen gewonnen / 1 / epischer Fund / AUFSTIEG DER WOCHE / Ole Fichtental"
    .. " / von Stufe 40 auf 42",
    "the hidden quest, raid kill records and leatherworking step count for nothing; Rika's epic is already a story, so no find of the week ("
    .. side .. ")")
  check(#c.errors == 0, "no Lua errors (" .. tostring(c.errors[1]) .. ")")
end

local ALEX_FIRST = E("first", "Alex Morgenrot", At(20, 21, 20), { what = "level", lvl = 60 })
local SUNDAY_MOUNT = E("mount", "Hanne Moosgrund", At(22, 12), { lvl = 40 })
local SUNDAY_REP = E("rep", "Mira Sturmfeder", At(22, 15), { st = 8, fac = "Argentumdämmerung", lvl = 60 })
local BIG_FRIDAY = {
  E("level", "Ole Fichtental", At(16, 10), { lvl = 40 }),
  E("loot", "Rika Steinbeck", At(19, 20), { item = 5001, q = 4, lvl = 45 }),
  ALEX_FIRST,
  E("duel", "Bodo Kesselring", At(21, 18), { foe = "Ole Fichtental" }),
  SUNDAY_MOUNT,
  SUNDAY_REP,
}

local function BriefIds(issue)
  local out = {}
  for _, b in ipairs(issue and issue.brief or {}) do out[#out + 1] = b.id end
  table.sort(out)
  return table.concat(out, " ")
end

Kit.section("Window: the Sunday edition leads with the week's biggest stories, In Kürze keeps Sunday's own")
do
  local c, f, paper = Paper(BIG_FRIDAY)
  local issue = paper.issue
  check(f.issueLabel:GetText() == "Sonntagsausgabe · KW 47" and issue.lead.id == ALEX_FIRST.id
    and paper.lead.head:GetText():find("Alex Morgenrot", 1, true),
    "Friday's first in the guild at 60 is the Sunday lead (" .. paper.lead.head:GetText() .. ")")
  check(issue.second.kind == "epic" and paper.second.head:GetText():find("Rika Steinbeck", 1, true),
    "Thursday's epic is the second story (" .. paper.second.head:GetText() .. ")")
  local extras = {}
  for i, s in ipairs(issue.extra) do extras[i] = s.kind end
  check(table.concat(extras, ",") == "level,mount", "then Monday's level 40 and Sunday's mount (" .. table.concat(extras, ",") .. ")")
  local sunday = { SUNDAY_MOUNT.id, SUNDAY_REP.id }
  table.sort(sunday)
  check(BriefIds(issue) == table.concat(sunday, " "), "In Kürze holds only Sunday's lines (" .. BriefIds(issue) .. ")")
  f.prev:GetScript("OnClick")(f.prev)
  check(f.issueLabel:GetText() == "Ausgabe vom 21. November" and paper.issue.lead.kind == "duel" and paper.issue.second == nil,
    "Saturday's issue is still Saturday's own: the duel, nothing else (" .. paper.lead.head:GetText() .. ")")
  check(#c.errors == 0, "no Lua errors (" .. tostring(c.errors[1]) .. ")")
end

local function StoryTexts(story)
  local out = { story.kicker or "", story.head or "", story.dek or "", story.caption or "" }
  for _, p in ipairs(story.body or {}) do out[#out + 1] = p end
  return out
end

local function Stories(issue)
  local out = { issue.lead, issue.second }
  for _, s in ipairs(issue.extra) do out[#out + 1] = s end
  return out
end

local function Misdated(issue, weekdayOf, clock, dated)
  for _, s in ipairs(Stories(issue)) do
    local day = weekdayOf[s.id]
    for _, text in ipairs(StoryTexts(s)) do
      local at = text:find(clock)
      local named = select(2, text:gsub(dated("%a+"), ""))
      local from, to = text:find(dated(day or "%a+"))
      local right = not at or (day and named == 1 and from and from <= at and to >= at) or (not day and named == 0)
      if not right then return text end
    end
  end
end

local function Saying(issue, words)
  for _, s in ipairs(Stories(issue)) do
    for _, text in ipairs(StoryTexts(s)) do
      for _, word in ipairs(words) do if text:lower():find(word:lower(), 1, true) then return text end end
    end
  end
  return nil
end

Kit.section("Sunday edition: a story from earlier in the week names its day once at its first time, and never says today")
do
  local _, _, paper = Paper(BIG_FRIDAY)
  local issue = paper.issue
  check(issue.lead.dek == "Am Freitag um 21:20 Uhr war es so weit.",
    "Friday's first at 60, the day in front of the time as German says it: " .. tostring(issue.lead.dek))
  local weekdayOf = { [ALEX_FIRST.id] = "Freitag", [BIG_FRIDAY[1].id] = "Montag", [BIG_FRIDAY[2].id] = "Donnerstag" }
  local bad = Misdated(issue, weekdayOf, "%d+:%d%d Uhr", function(day) return "[Aa]m " .. day .. " %a*%s?%d+:%d%d Uhr" end)
  check(bad == nil, "every earlier story names its weekday once, at its first time; Sunday's own stories name none (" .. tostring(bad) .. ")")
  local stale = Saying(issue, { "heute", "des Tages" })
  check(stale == nil, "no earlier story says 'heute' or 'des Tages' (" .. tostring(stale) .. ")")
  local en, _, ep = Paper(BIG_FRIDAY, "enUS")
  check(ep.issue.lead.dek == "At 21:20 on Friday it was done.", "English: " .. tostring(ep.issue.lead.dek))
  local enBad = Misdated(ep.issue, { [ALEX_FIRST.id] = "Friday", [BIG_FRIDAY[1].id] = "Monday", [BIG_FRIDAY[2].id] = "Thursday" },
    "%d+:%d%d", function(day) return "%d+:%d%d on " .. day end) or Saying(ep.issue, { "today", "of the day" })
  check(enBad == nil, "English: every earlier story names its weekday, none says today (" .. tostring(enBad) .. ")")
  check(#en.errors == 0, "no Lua errors (" .. tostring(en.errors[1]) .. ")")
end

Kit.section("Sunday edition: an epic told as a story is not honored again as the find of the week")
do
  local c, _, paper = Paper({
    E("level", "Ole Fichtental", At(17, 20), { lvl = 50 }),
    E("level", "Glamdir Honigkrug", At(18, 20), { lvl = 55 }),
    E("level", "Glamdir Honigkrug", At(20, 21), { lvl = 60 }),
    E("level", "Ole Fichtental", At(21, 20), { lvl = 53 }),
    E("loot", "Tarodil Fenvarien", At(21, 21, 54), { item = 5001, q = 4, lvl = 45 }),
    E("mount", "Hanne Moosgrund", At(22, 12), { lvl = 40 }),
  })
  local issue = paper.issue
  local told = {}
  for _, s in ipairs({ issue.lead or false, issue.second or false }) do if s then told[#told + 1] = s.head or "" end end
  for _, s in ipairs(issue.extra or {}) do told[#told + 1] = s.head or "" end
  local honors = {}
  for _, h in ipairs(issue.week and issue.week.honors or {}) do honors[#honors + 1] = h.key .. ":" .. h.who end
  local list = table.concat(honors, ", ")
  check(table.concat(told, " | "):find("Tarodil", 1, true) and not list:find("Tarodil", 1, true),
    "Tarodil's epic is a story, so no 'Glückspilz' repeats it (" .. list .. ")")
  check(list:find("climber:Glamdir Honigkrug", 1, true),
    "the climber honor still goes to Glamdir: 55 to 60 over the week says more than his story (" .. list .. ")")
  check(#c.errors == 0, "no Lua errors (" .. tostring(c.errors[1]) .. ")")
end

Kit.section("Sunday edition: two guildmates at 60 on Friday lead without 'heute', Friday's own issue still says it")
do
  local c, f, paper = Paper({
    E("loot", "Rika Steinbeck", At(19, 20), { item = 5001, q = 4, lvl = 45 }),
    E("level", "Alex Morgenrot", At(20, 20, 10), { lvl = 60 }),
    E("level", "Bodo Kesselring", At(20, 21, 0), { lvl = 60 }),
    E("mount", "Hanne Moosgrund", At(22, 12), { lvl = 40 }),
  })
  check(paper.issue.lead.kind == "levelmax" and Saying(paper.issue, { "heute" }) == nil,
    "the Sunday lead is Friday's level 60 and says no 'heute' (" .. tostring(Saying(paper.issue, { "heute" })) .. ")")
  f.prev:GetScript("OnClick")(f.prev)
  check(f.issueLabel:GetText() == "Ausgabe vom 20. November"
    and paper.issue.lead.dek == "Gleich zwei aus der Gilde erreichten heute die Höchststufe.",
    "Friday's own issue keeps its words (" .. tostring(paper.issue.lead.dek) .. ")")
  check(#c.errors == 0, "no Lua errors (" .. tostring(c.errors[1]) .. ")")
end

Kit.section("Sunday edition: two firsts in the guild from one week each carry a kicker, whatever their ids")
do
  local function TwoFirsts(i)
    return {
      E("level", "Ole Fichtental", At(16, 10) + i, { lvl = 40 }),
      E("first", "Alex Morgenrot", At(19, 22, 14) + i, { what = "level", lvl = 60 }),
      E("loot", "Rika Steinbeck", At(20, 12) + i, { item = 5001, q = 4, lvl = 58 }),
      E("first", "Rika Steinbeck", At(20, 21, 20) + i, { what = "boss", enc = 1084, boss = "Onyxia", inst = "Onyxias Hort", n = 12,
        grp = true }),
      E("mount", "Hanne Moosgrund", At(22, 11, 5) + i, { lvl = 40 }),
    }
  end
  for _, L in ipairs({ DE, EN }) do
    local bare, firsts = nil, 0
    for i = 0, 39 do
      local days = News.Days(TwoFirsts(i), News.DayOf)
      local issue = News.Edition(days, #days, L, Ctx())
      if issue.lead.kind == "first" and issue.second.kind == "first" then firsts = firsts + 1 end
      for _, s in ipairs({ issue.lead, issue.second }) do
        if (s.kicker or "") == "" then bare = bare or s.head end
      end
    end
    check(firsts == 40 and bare == nil, L.LOCALE .. ": in 40 weeks with two firsts, both lead and each has a kicker ("
      .. firsts .. " weeks, without kicker: " .. tostring(bare) .. ")")
  end
end

Kit.section("Home: on a Sunday the Rabenblatt card shows the lead the Sunday edition opens with")
do
  local c = LayoutClient()
  for _, e in ipairs(BIG_FRIDAY) do c.H:Add(e, "wire") end
  local card
  for _, row in ipairs(c.H:OverviewNow() or {}) do if (row.kicker or ""):find("^Rabenblatt") then card = row end end
  if card then card.open() end
  local paper = c.env.RavenquillExpeditionHighlightsFrame.paper
  check(card and paper.issue.lead.id == ALEX_FIRST.id and card.title == paper.lead.head:GetText(),
    "the card and the paper both lead with Friday's first at 60 (" .. tostring(card and card.title) .. " / "
    .. paper.lead.head:GetText() .. ")")
  check(card and card.kicker == "Rabenblatt · " .. paper.issue.lead.kicker and card.icon == c.H.StoryImage(paper.issue.lead),
    "with the lead's section and picture (" .. tostring(card and card.kicker) .. ")")
  check(#c.errors == 0, "no Lua errors (" .. tostring(c.errors[1]) .. ")")
end

local function Offenders(c, paper, texts)
  local pr, out = R(paper), {}
  for _, fs in ipairs(texts or Layout.Texts(c, paper)) do
    local r = R(fs)
    if not (r and Layout.Inside(pr, r)) or Layout.Truncated(fs) then out[#out + 1] = fs._text:sub(1, 50) end
  end
  return out
end

local function Overlapping(list)
  for i = 1, #list do
    for j = i + 1, #list do
      local a, b = R(list[i]), R(list[j])
      if a.left < b.right - 0.5 and b.left < a.right - 0.5 and a.bottom < b.top - 0.5 and b.bottom < a.top - 0.5 then
        return list[i]._text .. " / " .. list[j]._text
      end
    end
  end
end

local function InColumn(paper, list)
  local left, right = R(paper.sideRule).right + SPEC.sidePad * paper.scale - 0.5, R(paper).right - SPEC.side + 0.5
  for _, fs in ipairs(list) do
    local r = R(fs)
    if r.left < left or r.right > right then return fs._text end
  end
end

local function RowsBesideFigures(paper)
  local n = 0
  for _, row in ipairs(paper.week.rows) do
    if row.label:IsShown() then
      local fig, label = R(row.figure), R(row.label)
      if not (label.left > fig.right and label.top <= fig.top + 0.5 and label.bottom >= fig.bottom - 0.5) then return false end
      n = n + 1
    end
  end
  return n > 0
end

local function RuleBetween(paper, side)
  local rule, kicker = R(paper.week.rule), nil
  for _, fs in ipairs(side) do if fs == paper.week.honors[1].title then kicker = R(fs) end end
  local lastRow
  for _, row in ipairs(paper.week.rows) do if row.label:IsShown() then lastRow = R(row.figure) end end
  return kicker and lastRow and paper.week.rule:IsShown() and rule.top <= lastRow.bottom and rule.bottom >= kicker.top
end

local function Fits(c, paper, tag)
  local off, side = Offenders(c, paper), SideTexts(c, paper)
  check(#off == 0, "every text is on the page and shown in full" .. tag .. " (" .. (off[1] or "none") .. ")")
  local overlap, outside = Overlapping(side), InColumn(paper, side)
  check(overlap == nil and outside == nil, "the review's texts do not overlap and stay inside the column" .. tag .. " ("
    .. tostring(overlap or outside) .. ")")
  check(RowsBesideFigures(paper) and RuleBetween(paper, side),
    "each label sits beside its figure, a rule runs between the numbers and the honors" .. tag)
end

Kit.section("Layout: the review fits its column at full size, on a small screen and in English")
do
  local c, f, paper = Paper(SHOWN_WEEK)
  Fits(c, paper, " at 900 px")
  local low = math.huge
  for _, fs in ipairs(Layout.Texts(c, paper)) do low = math.min(low, R(fs).bottom) end
  local fr, spare = R(f), low - R(f.footerRule).top
  check(fr.height <= 780 and fr.height >= c.H.WINDOW_MIN_H and spare >= 0 and spare < 60,
    ("the sheet grows to hold the review and ends just under its last text (%.0f px high, %.0f px spare)"):format(fr.height, spare))
  local small, _, sp = Paper(SHOWN_WEEK, "deDE", function(env) Layout.Pin(env.UIParent, 0, 0, 1024, 600) end)
  Fits(small, sp, " on a 1024x600 screen")
  check(Read(SideTexts(small, sp)) == REVIEW_DE, "with all three honors")
  local en, _, ep = Paper(SHOWN_WEEK, "enUS")
  Fits(en, ep, " in English")
  check(#c.errors + #small.errors + #en.errors == 0, "no Lua errors")
end

Kit.section("Layout: on a very short sheet the honors that do not fit are left out whole")
do
  local c = LayoutClient()
  for _, e in ipairs(SHOWN_WEEK) do c.H:Add(e, "wire") end
  c.H.WINDOW_W, c.H.WINDOW_H = 640, 395
  c.H:ShowWindow()
  local paper = c.env.RavenquillExpeditionHighlightsFrame.paper
  local off, side = Offenders(c, paper, SideTexts(c, paper)), Read(SideTexts(c, paper))
  check(#off == 0, "every text of the review stays on the page (" .. (off[1] or "none") .. ")")
  check(side:find("^Die Woche in Zahlen / 5 / Stufen gewonnen / 2 / Bosse besiegt / 1 / epischer Fund / MEISTERHAND DER WOCHE / ")
    and not side:find("TREUE SEELE", 1, true), "the numbers stay, the last honors are dropped (" .. side .. ")")
  local whole = true
  for _, h in ipairs(c.env.RavenquillExpeditionHighlightsFrame.paper.week.honors) do
    if h.title:IsShown() ~= h.who:IsShown() or h.who:IsShown() ~= h.why:IsShown() then whole = false end
  end
  check(whole, "an honor is shown with its title, name and reason, or not at all")
  check(#c.errors == 0, "no Lua errors (" .. tostring(c.errors[1]) .. ")")
end

Kit.section("PvP activity in the weekly review: HK count and Blade of the week")
do
  local pvpCtx = Ctx()
  pvpCtx.pvpWeek = { day = "2026-11-22", totalHK = 42, byPlayer = { ["Rika Steinbeck"] = { hk = 27 }, ["Ole Fichtental"] = { hk = 15 } } }
  local week = News.Week({ E("mount", "Hanne Moosgrund", At(22, 12), { lvl = 40 }) }, DE, pvpCtx)
  check(Counts(week) == "42 ehrenhafte Siege" and Honors(week) == "Klinge der Woche · Rika Steinbeck · 27 ehrenhafte Siege diese Woche",
    "German PvP weekly review: " .. Counts(week) .. " | " .. Honors(week))
  local en = News.Week({ E("mount", "Hanne Moosgrund", At(22, 12), { lvl = 40 }) }, EN, pvpCtx)
  check(Counts(en) == "42 honorable kills" and Honors(en) == "Blade of the week · Rika Steinbeck · 27 honorable kills this week",
    "English PvP weekly review: " .. Counts(en) .. " | " .. Honors(en))
  local rankWeek = News.Week({ E("level", "Ole Fichtental", At(20, 12), { lvl = 40 }),
    E("level", "Ole Fichtental", At(21, 12), { lvl = 41 }),
    E("pvp", "Mira Sturmfeder", At(22, 10), { pk = "rank", pr = 5, name = "Sergeant Major" }) }, DE, Ctx())
  check(Honors(rankWeek):find("Klinge der Woche · Mira Sturmfeder · PvP-Rang 5", 1, true) ~= nil,
    "PvP rank-up grants Blade of the week when no HK summary exists: " .. Honors(rankWeek))
  local duelWeek = News.Week({ E("level", "Ole Fichtental", At(20, 12), { lvl = 40 }),
    E("level", "Ole Fichtental", At(21, 12), { lvl = 41 }),
    E("duel", "Bodo Kesselring", At(22, 9), { foe = "Ole Fichtental" }),
    E("duel", "Bodo Kesselring", At(22, 10), { foe = "Ole Fichtental" }) }, EN, Ctx())
  check(Honors(duelWeek):find("Blade of the week · Bodo Kesselring · two duels won", 1, true) ~= nil,
    "duels grant Blade of the week when no HKs or rank-ups exist: " .. Honors(duelWeek))
  local days = News.Days({ E("level", "Ole Fichtental", At(15, 10), { lvl = 30 }),
    E("level", "Ole Fichtental", At(22, 10), { lvl = 31 }) }, News.DayOf)
  local prevEd = News.Edition(days, 1, DE, pvpCtx)
  local currEd = News.Edition(days, 2, DE, pvpCtx)
  check(Counts(currEd.week):find("42 ehrenhafte Siege", 1, true) ~= nil
    and not Counts(prevEd.week or { counts = {} }):find("ehrenhafte Siege", 1, true),
    "pvpWeek applies only to the Sunday edition whose week contains pvpWeek.day")
end

Kit.finish()
