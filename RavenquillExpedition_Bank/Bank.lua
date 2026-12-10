local ADDON, ns = ...
local L = ns.L
local RQ = RavenquillExpedition
local SafeCall = RQ.SafeCall

local B = RQ:NewModule("Bank", {
  addon = ADDON, api = 2, slash = "bank", title = L.TITLE,
  icon = "Interface\\Icons\\INV_Misc_Coin_02",
  sv = "RavenquillExpeditionBankDB", dbVersion = 1,
  locale = ns.Locales, openFirst = true,
  defaults = { share = true, promptInbox = true },
})
ns.B = B

local UNITS = { g = 10000, s = 100, c = 1, k = 1 }
local MAX_COPPER = 100000000000
local TOMBSTONE_DAYS = 90
local MAX_ENTRIES = 500

local function Trim(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ClampCopper(n)
  if type(n) ~= "number" or n ~= n or n < 0 or n > MAX_COPPER then return nil end
  return math.floor(n + 0.5)
end

local function ParsePlainGold(s)
  if not s:match("^%d+[.,]?%d*$") then return nil end
  local n = tonumber((s:gsub(",", ".")))
  return n and ClampCopper(n * 10000) or nil
end

function B.ParseMoney(text)
  local s = Trim(text):lower()
  if s == "" then return nil end
  local plain = ParsePlainGold(s)
  if plain then return plain end
  local total, pos, matched = 0, 1, false
  while pos <= #s do
    local a, b, num, unit = s:find("^%s*(%d+[.,]?%d*)%s*([gsck])%s*", pos)
    if not a then return nil end
    local n = tonumber((num:gsub(",", ".")))
    if not n then return nil end
    total = total + n * UNITS[unit]
    pos = b + 1
    matched = true
  end
  if not matched then return nil end
  return ClampCopper(total)
end

function B.PlainMoney(copper)
  copper = math.max(0, math.floor(tonumber(copper) or 0))
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 or not parts[1] then parts[#parts + 1] = c .. "c" end
  return table.concat(parts, " ")
end

function B.EditMoney(copper)
  copper = math.max(0, math.floor(tonumber(copper) or 0))
  if copper == 0 then return "0g" end
  return B.PlainMoney(copper)
end

function B.FormatMoney(copper)
  copper = math.max(0, math.floor(tonumber(copper) or 0))
  local s = SafeCall(GetCoinTextureString, copper)
  if type(s) == "string" and s ~= "" then return s end
  return B.PlainMoney(copper)
end

local function FoldCase(s)
  return (s:lower():gsub("Ä", "ä"):gsub("Ö", "ö"):gsub("Ü", "ü"))
end

function B.CleanPlayer(name)
  local s = Trim(name)
  if s == "" then return nil end
  local norm = RQ:NormName(s) or s
  if norm == "" then return nil end
  return norm, FoldCase(norm)
end

local function CleanPair(borrower, lender)
  local bn, bk = B.CleanPlayer(borrower)
  local ln, lk = B.CleanPlayer(lender)
  if not (bk and lk) or bk == lk then return nil end
  return bn, ln, bk .. ">" .. lk
end

function B.LoanKey(borrower, lender)
  local _, _, key = CleanPair(borrower, lender)
  return key
end

local function CleanAmounts(given, owed, repaid)
  local g, o, r = ClampCopper(tonumber(given)), ClampCopper(tonumber(owed)), ClampCopper(tonumber(repaid))
  if not (g and o and r) then return nil end
  return g, o, r
end

local function Newer(a, b)
  if a.t ~= b.t then return a.t > b.t end
  if a.on ~= b.on then return not a.on end
  return tostring(a.by) > tostring(b.by)
end

local function EvictFirst(a, b, ka, kb)
  if a.on ~= b.on then return not a.on end
  if a.t ~= b.t then return a.t < b.t end
  return ka < kb
end

local function Accept(_, m)
  local bn, ln = CleanPair(m.borrower, m.lender)
  if not bn then return nil end
  local on = m.on == true
  if not on then
    return { borrower = bn, lender = ln, by = m.by, t = m.t, on = false, given = 0, owed = 0, repaid = 0 }
  end
  local g, o, r = CleanAmounts(m.given, m.owed, m.repaid)
  if not g then return nil end
  return { borrower = bn, lender = ln, by = m.by, t = m.t, on = true, given = g, owed = o, repaid = r }
end

local FIELDS = {
  { "borrower", "key" },
  { "lender", "key" },
  { "by", "key" },
  { "t", "time" },
  { "on", "flag" },
  { "given", "b36", 0, MAX_COPPER },
  { "owed", "b36", 0, MAX_COPPER },
  { "repaid", "b36", 0, MAX_COPPER },
  { "re", "key", opt = true },
}

local store = B:NewSyncedStore({
  tag = "BK", version = 1, store = "loans", max = MAX_ENTRIES,
  key = function(m) return B.LoanKey(m.borrower, m.lender) end,
  fields = FIELDS, newer = Newer, accept = Accept, evictFirst = EvictFirst,
  expired = function(rec, now) return not rec.on and rec.t < now - TOMBSTONE_DAYS * 86400 end,
  enabled = function() return B.settings and B.settings.share end,
  onChange = function() B:Changed() end,
})
B.store = store

local function NextTime(old)
  local now = RQ:Now()
  if old and old.t >= now then return old.t + 1 end
  return now
end

function B:Changed()
  if self.RefreshPage then RQ:Call(self.RefreshPage, self) end
  if self.RefreshMailBar then RQ:Call(self.RefreshMailBar, self) end
  RQ:RefreshOverview()
end

function B:Find(borrower, lender)
  local key = B.LoanKey(borrower, lender)
  local rec = key and store:Get(key)
  if rec and rec.on then return rec, key end
end

function B:Remaining(rec)
  if type(rec) ~= "table" then return 0 end
  return math.max(0, (tonumber(rec.owed) or 0) - (tonumber(rec.repaid) or 0))
end

local function ExistingRepaid(old)
  if old and old.on then return tonumber(old.repaid) or 0 end
  return 0
end

function B:Save(borrower, lender, given, owed, repaid)
  local bn, ln, key = CleanPair(borrower, lender)
  if not key then return nil, "names" end
  local old = store:Get(key)
  local g, o, r = CleanAmounts(given, owed, repaid == nil and ExistingRepaid(old) or repaid)
  if not g then return nil, "amount" end
  local rec = { borrower = bn, lender = ln, by = RQ:PlayerKey() or bn, t = NextTime(old), on = true,
    given = g, owed = o, repaid = r }
  return store:Put(key, rec), key
end

function B:RecordLoan(borrower, lender, given, owed)
  local g = ClampCopper(given)
  local o = ClampCopper(owed == nil and given or owed)
  if not (g and o) then return nil, "amount" end
  local old = self:Find(borrower, lender)
  local baseG, baseO, baseR = 0, 0, 0
  if old then baseG, baseO, baseR = old.given, old.owed, old.repaid end
  local saved, key = self:Save(borrower, lender, baseG + g, baseO + o, baseR)
  if not saved then return nil, key end
  self:Print(L.LOAN_RECORDED:format(saved.lender, B.FormatMoney(g), saved.borrower, B.FormatMoney(o)))
  return saved, key
end

function B:Delete(borrower, lender)
  local key = B.LoanKey(borrower, lender)
  local old = key and store:Get(key)
  if not (old and old.on) then return false end
  local rec = { borrower = old.borrower, lender = old.lender, by = RQ:PlayerKey() or old.borrower,
    t = NextTime(old), on = false, given = 0, owed = 0, repaid = 0 }
  return store:Put(key, rec) ~= nil
end

local function LoanOrder(a, b)
  if (a.left > 0) ~= (b.left > 0) then return a.left > 0 end
  if a.left ~= b.left then return a.left > b.left end
  if a.borrower ~= b.borrower then return a.borrower < b.borrower end
  return a.lender < b.lender
end

function B:Entries()
  local out = {}
  for key, e in pairs(store:All()) do
    if type(e) == "table" and e.on then
      out[#out + 1] = {
        key = key, borrower = e.borrower, lender = e.lender,
        given = tonumber(e.given) or 0, owed = tonumber(e.owed) or 0,
        repaid = tonumber(e.repaid) or 0, left = self:Remaining(e),
      }
    end
  end
  table.sort(out, LoanOrder)
  return out
end

function B:MyOpenLoans()
  local out = {}
  for _, e in ipairs(self:Entries()) do
    if e.left > 0 and RQ:IsMe(e.borrower) then out[#out + 1] = e end
  end
  return out
end

function B:MyTotalRemaining()
  local total = 0
  for _, e in ipairs(self:MyOpenLoans()) do total = total + e.left end
  return total
end

local function LenderOrder(a, b)
  if a.total ~= b.total then return a.total > b.total end
  if a.count ~= b.count then return a.count > b.count end
  return a.lender < b.lender
end

function B:Lenders()
  local byKey, out = {}, {}
  for _, e in ipairs(self:Entries()) do
    if e.given > 0 then
      local lk = FoldCase(e.lender)
      local row = byKey[lk]
      if not row then
        row = { lender = e.lender, total = 0, count = 0, open = 0 }
        byKey[lk] = row
        out[#out + 1] = row
      end
      row.total = row.total + e.given
      row.count = row.count + 1
      row.open = row.open + e.left
    end
  end
  table.sort(out, LenderOrder)
  for i, row in ipairs(out) do row.place = i end
  return out
end

function B:RecordPayment(lender, copper)
  local paid = ClampCopper(copper)
  local me = RQ:PlayerKey()
  if not (paid and paid > 0 and me) then return nil end
  local e = self:Find(me, lender)
  if not e or self:Remaining(e) <= 0 then return nil end
  local saved = self:Save(e.borrower, e.lender, e.given, e.owed, e.repaid + paid)
  if not saved then return nil end
  local left = self:Remaining(saved)
  if left == 0 then
    self:Print(L.PAID_OFF_CHAT:format(B.FormatMoney(paid), saved.lender))
  else
    self:Print(L.PAID_CHAT:format(B.FormatMoney(paid), saved.lender, B.FormatMoney(left)))
  end
  return saved, left
end

function B:OverviewStatus()
  local mine = self:MyTotalRemaining()
  if mine > 0 then return L.STATUS_YOU_OWE:format(B.FormatMoney(mine)) end
  local open = 0
  for _, e in ipairs(self:Entries()) do if e.left > 0 then open = open + 1 end end
  if open > 0 then return L.STATUS_GUILD_OPEN:format(open) end
  return L.STATUS_NONE
end

function B:OnGuildChanged() self:Changed() end
function B:Open() RQ:ShowModulePage("Bank") end

B:SetOptions({
  { type = "header", label = L.HEADER_GUILD },
  { type = "toggle", key = "share", label = L.SETTING_SHARE, tooltip = L.TT_SHARE },
  { type = "header", label = L.HEADER_MAIL },
  { type = "toggle", key = "promptInbox", label = L.SETTING_PROMPT, tooltip = L.TT_PROMPT },
})
