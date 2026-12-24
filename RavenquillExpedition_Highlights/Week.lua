local ADDON, ns = ...
local News = ns.News

News.HONOR_MAX, News.DAY = 3, 86400

function News.DayOf(t) return date("%Y-%m-%d", t) end

function News.Days(entries, dayOf)
  local byDay, days = {}, {}
  for _, e in ipairs(entries) do
    local day = dayOf(e.t)
    local rec = byDay[day]
    if not rec then
      rec = { day = day, entries = {} }
      byDay[day], days[#days + 1] = rec, rec
    end
    rec.entries[#rec.entries + 1] = e
  end
  table.sort(days, function(a, b) return a.day < b.day end)
  for i, rec in ipairs(days) do rec.no = i end
  return days
end

function News.Sunday(t)
  local d = date("*t", t)
  if d.wday ~= 1 then return nil end
  local noon = t + (12 - d.hour) * 3600 - d.min * 60 - d.sec
  return { from = News.DayOf(noon - 6 * News.DAY), no = math.floor((date("*t", noon - 3 * News.DAY).yday - 1) / 7) + 1 }
end

function News.Past(v, t, ctx, T)
  if not ctx.day or News.DayOf(t) == ctx.day then return end
  v.past, v.on = "", News.Fill(T.ON_DAY, { weekday = T.WEEKDAYS[date("*t", t).wday] })
end

local CLOCKS = { "time", "start", "leadtime", "lasttime", "weartime" }

local function Capitalized(s) return s:sub(1, 1):upper() .. s:sub(2) end

local function DayBeforePrep(text, at, on, prep)
  local word = text:sub(1, at - 1):match("(%a+) $")
  if not (word and prep ~= "" and word:lower() == prep) then return nil end
  local head = text:sub(1, at - #word - 2)
  return head .. (word == Capitalized(word) and Capitalized(on) or on) .. " " .. prep .. " " .. text:sub(at)
end

function News.DayNamed(text, v, T)
  local at, clock
  for _, key in ipairs(CLOCKS) do
    local c = v[key] and News.Fill(T.CLOCK, { time = v[key] })
    local i = c and text:find(c, 1, true)
    if i and (not at or i < at) then at, clock = i, c end
  end
  if not at then return text end
  local before = DayBeforePrep(text, at, v.on, T.CLOCK_PREP)
  if before then return before end
  local cut = at + #clock - 1
  return text:sub(1, cut) .. " " .. v.on .. text:sub(cut + 1)
end

local function RaidSize(e)
  for _, range in pairs(ns.H.RAID_ENCOUNTERS) do
    if (e.enc or 0) >= range[1] and (e.enc or 0) <= range[2] then return range[2] - range[1] + 1 end
  end
  return 1
end

local function OneKill() return 1 end
local KILL_WORTH = { raid = OneKill, boss = OneKill, clear = RaidSize }

local function Kills(g, last)
  if g.kind == "run" or g.kind == "visit" then return g.first.n or 1 end
  local worth = KILL_WORTH[g.kind]
  if not worth then return 0 end
  local n = 0
  for _, e in ipairs(g.entries) do
    local id = tostring(e.enc or e.boss)
    if not (last[id] and math.abs(e.t - last[id]) <= News.SAME_OUTING) then n = n + worth(e) end
    last[id] = e.t
  end
  return n
end

local function Epic(g) return g.kind == "epic" and 1 or 0 end

local function Sum(groups, of)
  local n = 0
  for _, g in ipairs(groups) do n = n + of(g) end
  return n
end

local function Spans(entries)
  local spans = {}
  for _, e in ipairs(entries) do
    local s = e.lvl and (spans[e.who] or { lo = e.lvl, hi = e.lvl })
    if s then s.lo, s.hi, spans[e.who] = math.min(s.lo, e.lvl), math.max(s.hi, e.lvl), s end
  end
  return spans
end

local function Gained(spans)
  local n = 0
  for _, s in pairs(spans) do n = n + s.hi - s.lo end
  return n
end

local TOGETHER = { run = true, group = true }
local function Together(g) return TOGETHER[g.kind] and #g.people >= 2 end

local function ActivePvpWeek(w, ctx)
  local pvp = type(ctx) == "table" and ctx.pvpWeek
  if type(pvp) ~= "table" then return nil end
  if not w.from then return pvp end
  if type(pvp.day) == "string" and pvp.day >= w.from and pvp.day <= w.to then return pvp end
end

News.WEEK_COUNTS = {
  { key = "levels", count = function(w) return Gained(w.spans) end },
  { key = "bosses", count = function(w)
    local last = {}
    return Sum(w.groups, function(g) return Kills(g, last) end)
  end },
  { key = "epics", count = function(w) return Sum(w.groups, Epic) end },
  { key = "hks", count = function(w, ctx)
    local pvp = ActivePvpWeek(w, ctx)
    return pvp and tonumber(pvp.totalHK) or 0
  end },
}

local function BestSkill(w, T)
  local out = {}
  for _, e in ipairs(w.entries) do
    local rank, had = e.rank or 0, out[e.who]
    if e.k == "skill" and rank > (had and had.n or 0) then
      out[e.who] = { n = rank, vars = { skill = News.LocalName(e.skill, T.LOCALE), rank = rank } }
    end
  end
  return out
end

local function Climb(w)
  local out = {}
  for who, s in pairs(w.spans) do out[who] = { n = s.hi - s.lo, vars = { from = s.lo, to = s.hi } } end
  return out
end

local function SharedRuns(w)
  local out = {}
  for _, g in ipairs(w.groups) do
    if Together(g) then
      for _, who in ipairs(g.people) do out[who] = { n = (out[who] and out[who].n or 0) + 1 } end
    end
  end
  return out
end

local function EpicName(g, ctx)
  local facts = ctx.item(g.first.item) or {}
  return facts.name and News.ItemName(facts.name, g.first.q or 4)
end

local function Finds(w, _, ctx)
  local out = {}
  for _, g in ipairs(w.groups) do
    local had = g.kind == "epic" and not w.told[g.id] and (out[g.first.who] or { n = 0 })
    if had then out[g.first.who] = { n = had.n + 1, vars = { item = had.n == 0 and EpicName(g, ctx) or nil } } end
  end
  return out
end

local function PvpKills(pvp)
  local out = {}
  for who, rec in pairs(pvp.byPlayer or {}) do
    local n = type(rec) == "table" and tonumber(rec.hk) or 0
    if n > 0 then out[who] = { n = n, vars = { hk = "" } } end
  end
  return out
end

local function PvpRanks(entries)
  local out = {}
  for _, e in ipairs(entries) do
    local pr = tonumber(e.pr) or 0
    if e.k == "pvp" and e.pk == "rank" and pr > (out[e.who] and out[e.who].n or 0) then
      out[e.who] = { n = pr, vars = { prank = pr } }
    end
  end
  return out
end

local function DuelWins(entries)
  local out = {}
  for _, e in ipairs(entries) do
    if e.k == "duel" then
      out[e.who] = { n = (out[e.who] and out[e.who].n or 0) + 1, vars = { duel = "" } }
    end
  end
  return out
end

local function BestPvp(w, _, ctx)
  local pvp = ActivePvpWeek(w, ctx)
  local kills = pvp and PvpKills(pvp)
  if kills and next(kills) then return kills end
  local ranks = PvpRanks(w.entries)
  if next(ranks) then return ranks end
  return DuelWins(w.entries)
end

News.HONORS = {
  { key = "crafter", score = BestSkill },
  { key = "climber", score = Climb },
  { key = "companion", score = SharedRuns },
  { key = "pvp", score = BestPvp },
  { key = "lucky", score = Finds },
}

local function Ahead(who, s, best) return not best or s.n > best.n or (s.n == best.n and who < best.who) end

local function Best(scores, honored)
  local best
  for who, s in pairs(scores) do
    if s.n > 0 and not honored[who] and Ahead(who, s, best) then best = { who = who, n = s.n, vars = s.vars or {} } end
  end
  return best
end

local function Honor(rule, best, T)
  local text, vars = T.HONORS[rule.key], best.vars
  vars.n, vars.one = News.Count(best.n, T), best.n == 1 and "" or nil
  return { key = rule.key, who = best.who, title = text.title, why = News.Fit(text.why, vars) }
end

local function Honors(w, T, ctx)
  local honors, honored = {}, {}
  for _, rule in ipairs(News.HONORS) do
    local best = #honors < News.HONOR_MAX and Best(rule.score(w, T, ctx), honored)
    if best then
      honored[best.who] = true
      honors[#honors + 1] = Honor(rule, best, T)
    end
  end
  return honors
end

function News.Week(entries, T, ctx, told, from, to)
  local w = { entries = entries, groups = News.Groups(entries, ctx), spans = Spans(entries), told = told or {}, from = from, to = to }
  local counts = {}
  for _, c in ipairs(News.WEEK_COUNTS) do
    local n = c.count(w, ctx)
    if n > 0 then counts[#counts + 1] = { key = c.key, n = n, label = News.Counted(T.WEEK_COUNTS[c.key], n, T) } end
  end
  if not counts[1] then return nil end
  return { counts = counts, honors = Honors(w, T, ctx) }
end

local function AllEntries(days)
  local out = {}
  for _, rec in ipairs(days) do
    for _, e in ipairs(rec.entries) do out[#out + 1] = e end
  end
  return out
end

local function Without(groups, a, b)
  local out = {}
  for _, g in ipairs(groups) do if g ~= a and g ~= b then out[#out + 1] = g end end
  return out
end

local function InBrief(issue, groups, told, T, ctx, desk)
  local shown = {}
  for _, g in ipairs(groups) do
    if #shown < News.BRIEF_MAX then shown[#shown + 1] = g else issue.more = issue.more + 1 end
  end
  table.sort(shown, function(a, b) return News.Earlier(a.first, b.first) end)
  for i, g in ipairs(shown) do issue.brief[i] = News.Brief(g, T, ctx, not told[g] and desk or nil, not told[shown[i - 1]] and shown[i - 1] or nil) end
end

local function Ranked(week, day, own, ctx)
  local all = {}
  for _, d in ipairs(week) do
    for _, g in ipairs(d == day and own or News.Groups(d.entries, ctx)) do all[#all + 1] = g end
  end
  table.sort(all, News.Ahead)
  return all
end

local function OnPaper(ctx, day)
  local out = {}
  for k, v in pairs(ctx) do out[k] = v end
  out.day = day
  return out
end

local function Told(groups, last)
  local out = {}
  for i = 1, math.min(#groups, last) do out[groups[i].id] = true end
  return out
end

function News.Issue(day, T, ctx, week)
  if week then ctx = OnPaper(ctx, day.day) end
  local own, desk, told = News.Groups(day.entries, ctx), News.Desk(T), {}
  local groups = week and Ranked(week, day, own, ctx) or own
  local issue = { day = day.day, no = day.no, t = day.entries[1] and day.entries[1].t, brief = {}, more = 0, extra = {} }
  issue.lead = groups[1] and News.Story(groups[1], T, ctx, desk, true)
  issue.second = groups[2] and News.Story(groups[2], T, ctx, desk)
  for i = 3, math.min(#groups, 2 + News.EXTRA_MAX) do issue.extra[#issue.extra + 1], told[groups[i]] = News.Story(groups[i], T, ctx, desk), true end
  InBrief(issue, Without(own, groups[1], groups[2]), told, T, ctx, desk)
  issue.told = Told(groups, 2 + News.EXTRA_MAX)
  return issue
end

local function WeekOf(days, i)
  local sunday = News.Sunday(days[i].entries[1].t)
  if not sunday then return nil end
  local week = {}
  for j = 1, i do
    if days[j].day >= sunday.from then week[#week + 1] = days[j] end
  end
  return week, sunday.no, sunday.from
end

local function Review(week, no, T, ctx, told, from, to)
  local review = News.Week(AllEntries(week), T, ctx, told, from, to)
  if review then review.no = no end
  return review
end

function News.Edition(days, i, T, ctx)
  if not days[i] then return nil end
  local week, no, from = WeekOf(days, i)
  local to = days[i].day
  local review = week and Review(week, no, T, ctx, nil, from, to)
  local issue = News.Issue(days[i], T, ctx, review and week)
  issue.week = review and Review(week, no, T, ctx, issue.told, from, to)
  return issue
end
