local ADDON, ns = ...
local GCA = ns.GCA
local RQ = GCA.RQ
local b36 = RQ.Wire.b36

local DAY = 86400
local B = { QTY_MAX = 20, NOTE_MAX = 80, SEQ_MAX = 9999, ID_MAX = 2147483647, FINAL_TTL = 14 * DAY, OPEN_TTL = 30 * DAY, MAX = 200 }
GCA.BOARD = B

B.STATES = {
  open = { crafter = false, writer = "opener" },
  claimed = { crafter = true, writer = "crafter" },
  crafted = { crafter = true, writer = "crafter" },
  done = { crafter = true, writer = "requester", final = true },
  cancelled = { writer = "requester", final = true },
}
B.STATE_LIST = { "open", "claimed", "crafted", "done", "cancelled" }

B.ACTIONS = {
  claim = { from = { open = true }, to = "claimed", role = "other", crafter = "writer", recipe = true },
  release = { from = { claimed = true }, to = "open", role = "crafter", crafter = "none" },
  crafted = { from = { claimed = true }, to = "crafted", role = "crafter", crafter = "keep" },
  done = { from = { crafted = true }, to = "done", role = "requester", crafter = "keep" },
  cancel = { from = { open = true, claimed = true, crafted = true }, to = "cancelled", role = "requester", crafter = "keep" },
}
B.ACTION_ORDER = { "claim", "crafted", "done", "release", "cancel" }

local PROF_KEYS = {}
for i, p in ipairs(GCA.PROFESSIONS) do PROF_KEYS[i] = p.key end

local FIELDS = { { "requester", "key" }, { "id", "b36", 1, B.ID_MAX }, { "prof", "enum", PROF_KEYS }, { "spell", "b36", 1, GCA.MAX_SPELL_ID },
  { "qty", "int", 1, B.QTY_MAX }, { "state", "enum", B.STATE_LIST }, { "seq", "int", 1, B.SEQ_MAX }, { "crafter", "key", opt = true },
  { "by", "key" }, { "t", "time" }, { "re", "key", opt = true }, { "note", "text", B.NOTE_MAX } }
local SAME = { "requester", "id", "prof", "spell", "qty" }

local function KeyOf(o) return o.requester .. "#" .. b36(o.id) end
GCA.OrderKey = KeyOf

local function Final(o)
  local st = B.STATES[o.state]
  return st ~= nil and st.final == true
end
GCA.OrderFinal = Final

function GCA.CleanOrderNote(note)
  note = GCA.Plain(note, "string") or ""
  note = note:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[;|%c%s]+", " "):gsub("^ ", ""):gsub(" $", "")
  return RQ.Cut(note, B.NOTE_MAX)
end

local function IntIn(v, lo, hi) return type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi end
local function IsString(v) return type(v) == "string" end

local SHAPE = {
  requester = IsString, by = IsString, note = IsString,
  id = function(v) return IntIn(v, 1, B.ID_MAX) end,
  spell = function(v) return IntIn(v, 1, GCA.MAX_SPELL_ID) end,
  qty = function(v) return IntIn(v, 1, B.QTY_MAX) end,
  seq = function(v) return IntIn(v, 1, B.SEQ_MAX) end,
  t = function(v) return type(v) == "number" end,
  prof = function(v) return GCA.PROF_BY_KEY[v] ~= nil end,
  state = function(v) return B.STATES[v] ~= nil end,
  crafter = function(v) return v == nil or IsString(v) end,
}

local WRITERS = {
  requester = function(o) return o.by == o.requester end,
  crafter = function(o) return o.by == o.crafter end,
  opener = function(o) return (o.seq == 1) == (o.by == o.requester) end,
}

local ROLES = {
  requester = function(o, who) return who == o.requester end,
  crafter = function(o, who) return o.crafter ~= nil and who == o.crafter end,
  other = function(o, who) return who ~= o.requester end,
}

local CRAFTER_AFTER = {
  writer = function(_, who) return who end,
  none = function() return nil end,
  keep = function(o) return o.crafter end,
}

local function Shaped(o)
  for field, ok in pairs(SHAPE) do
    if not ok(o[field]) then return false end
  end
  return true
end

local function Fits(o)
  local st = B.STATES[o.state]
  if o.crafter == o.requester then return false end
  if st.crafter ~= nil and st.crafter ~= (o.crafter ~= nil) then return false end
  return WRITERS[st.writer](o)
end

local function Valid(key, o)
  return Shaped(o) and key == KeyOf(o) and Fits(o) and GCA:RecipeRow(o.prof, o.spell) ~= nil
end

local function Same(old, o)
  for _, f in ipairs(SAME) do
    if old[f] ~= o[f] then return false end
  end
  return true
end

local function Order(m)
  local o = {}
  for _, f in ipairs(FIELDS) do o[f[1]] = m[f[1]] end
  o.re, o.note = nil, GCA.CleanOrderNote(m.note)
  return o
end

local function Accept(key, m, old)
  local o = Order(m)
  if not Valid(key, o) then return nil end
  if old and not Valid(key, old) then old = nil end
  if old and not Same(old, o) then return nil end
  return o
end

local function Newer(a, b)
  local sa, sb = tonumber(a.seq) or 0, tonumber(b.seq) or 0
  if sa ~= sb then return sa > sb end
  if a.t ~= b.t then return (tonumber(a.t) or 0) < (tonumber(b.t) or 0) end
  return tostring(a.by) < tostring(b.by)
end

local function Expired(o, now)
  return now - (tonumber(o.t) or 0) > (Final(o) and B.FINAL_TTL or B.OPEN_TTL)
end

local function EvictFirst(a, b, ka, kb)
  local fa, fb = Final(a), Final(b)
  if fa ~= fb then return fa end
  if a.t ~= b.t then return a.t < b.t end
  return ka < kb
end

local board = GCA:NewSyncedStore({ tag = "WB", version = 1, store = "board", key = KeyOf, fields = FIELDS, newer = Newer,
  accept = Accept, expired = Expired, max = B.MAX, evictFirst = EvictFirst,
  onChange = function(_, o, old, sender, relayed) GCA:OnOrderChanged(o, old, sender, relayed) end })
GCA.board = board

function GCA:OnOrderChanged(o, old, sender, relayed)
  self:Invalidate()
  self:NoticeOrder(o, old, sender, relayed)
end

function GCA:Order(key) return board:Get(key) end

local function NextId(me)
  local last = 0
  for _, o in pairs(board:All()) do
    if type(o) == "table" and o.requester == me and type(o.id) == "number" and o.id > last then last = o.id end
  end
  return math.max(RQ:Now(), last + 1)
end

function GCA:RequestOrder(prof, spell, qty, note)
  local me = RQ:PlayerKey()
  if not me then return nil end
  local id = NextId(me)
  local o = { requester = me, id = id, prof = prof, spell = spell, qty = qty, note = note, state = "open", seq = 1, by = me,
    t = RQ:Now() }
  return board:Put(KeyOf(o), o)
end

function GCA:MayAct(o, name, who)
  local a = B.ACTIONS[name]
  if not (a and a.from[o.state] and ROLES[a.role](o, who)) then return false end
  return not a.recipe or self:IsKnown(o.spell, o.prof)
end

function GCA:OrderActions(o)
  local me, out = RQ:PlayerKey(), {}
  for _, name in ipairs(B.ACTION_ORDER) do
    if self:MayAct(o, name, me) then out[#out + 1] = name end
  end
  return out
end

function GCA:ActOnOrder(o, name)
  local me, cur = RQ:PlayerKey(), board:Get(KeyOf(o))
  if not (me and cur and self:MayAct(cur, name, me)) then return nil end
  local a, n = B.ACTIONS[name], {}
  for k, v in pairs(cur) do n[k] = v end
  n.state, n.seq, n.by, n.t, n.crafter = a.to, cur.seq + 1, me, math.max(RQ:Now(), cur.t), CRAFTER_AFTER[a.crafter](cur, me)
  return board:Put(KeyOf(cur), n)
end

B.LISTS = { "craftable", "open", "mine", "jobs", "finished" }
local LIST_RULES = {
  craftable = function(self, o, me) return o.state == "open" and o.requester ~= me and self:IsKnown(o.spell, o.prof) end,
  open = function(_, o) return o.state == "open" end,
  mine = function(_, o, me) return o.requester == me and not Final(o) end,
  jobs = function(_, o, me) return o.crafter == me and not Final(o) end,
  finished = function(_, o, me) return Final(o) and (o.requester == me or o.crafter == me) end,
}

local function Newest(a, b)
  if a.t ~= b.t then return a.t > b.t end
  return KeyOf(a) < KeyOf(b)
end

local function AddToLists(self, lists, o, me)
  for _, name in ipairs(B.LISTS) do
    if LIST_RULES[name](self, o, me) then table.insert(lists[name], o) end
  end
end

function GCA:OrderLists()
  local me, lists = RQ:PlayerKey(), {}
  for _, name in ipairs(B.LISTS) do lists[name] = {} end
  for key, o in pairs(board:All()) do
    if type(o) == "table" and Valid(key, o) then AddToLists(self, lists, o, me) end
  end
  for _, list in pairs(lists) do table.sort(list, Newest) end
  return lists
end

function GCA:OrdersWaiting()
  local lists = self:OrderLists()
  local n = { craftable = #lists.craftable, open = #lists.open, jobs = 0, confirm = 0 }
  for _, o in ipairs(lists.jobs) do
    if o.state == "claimed" then n.jobs = n.jobs + 1 end
  end
  for _, o in ipairs(lists.mine) do
    if o.state == "crafted" then n.confirm = n.confirm + 1 end
  end
  n.total = n.craftable + n.jobs + n.confirm
  return n
end
