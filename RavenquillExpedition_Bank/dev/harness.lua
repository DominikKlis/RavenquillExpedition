local HERE = (arg[0]:gsub("[^/\\]*$", ""))
local function LoadKit(dir)
  for _ = 1, 4 do
    local path = dir .. "RavenquillExpedition/dev/testkit.lua"
    local f = io.open(path, "rb")
    if f then f:close(); return dofile(path) end
    dir = dir .. "../"
  end
  error("RavenquillExpedition/dev/testkit.lua not found above " .. HERE)
end
local Kit = LoadKit(HERE .. "../")
local check, section = Kit.check, Kit.section

local function MailSetup(opts)
  opts = opts or {}
  return function(env, c)
    c.mailMoney, c.mailCod, c.clearOnSend = 0, 0, opts.clearOnSend == true
    c.inbox, c.popups = {}, {}
    env.StaticPopupDialogs = {}
    env.StaticPopup_Show = function(name, arg1, arg2, data)
      local def = env.StaticPopupDialogs[name]
      local p = c.newFrame("Frame")
      p.editBox = c.newFrame("EditBox", nil, p)
      p.name, p.arg1, p.arg2 = name, arg1, arg2
      if def and def.OnShow then def.OnShow(p) end
      p.data = data
      c.activePopup = p
      c.popups[#c.popups + 1] = p
      return p
    end
    env.GetInboxNumItems = function() return #c.inbox end
    env.GetInboxHeaderInfo = function(i)
      local m = c.inbox[i]
      if not m then return end
      return nil, nil, m.sender, m.subject or "", m.money or 0, m.cod or 0, 30, m.hasItem, false, m.wasReturned, false, m.canReply, m.isGM
    end
    env.TakeInboxMoney = function(i)
      if c.inbox[i] then c.inbox[i].money = 0 end
    end
    env.AutoLootMailItem = function(i)
      if c.inbox[i] then c.inbox[i].money = 0 end
    end
    env.GetSendMailMoney = function() return c.mailMoney end
    env.GetSendMailCOD = function() return c.mailCod end
    env.SetSendMailMoney = function(v) c.mailMoney = v or 0 end
    env.ClearSendMail = function() c.mailMoney, c.mailCod = 0, 0 end
    env.SendMail = function()
      if c.clearOnSend then c.mailMoney = 0 end
    end
    env.MailFrame = c.newFrame("Frame", "MailFrame", env.UIParent)
    env.InboxFrame = c.newFrame("Frame", "InboxFrame", env.MailFrame)
    env.OpenMailFrame = c.newFrame("Frame", "OpenMailFrame", env.MailFrame)
    env.OpenMail_Update = function() end
    env.InboxFrame_OnClick = function(_, index)
      if env.InboxFrame.openMailID == index then
        env.InboxFrame.openMailID = nil
        env.OpenMailFrame:Hide()
      else
        env.InboxFrame.openMailID = index
        env.OpenMail_Update()
        env.OpenMailFrame:Show()
      end
    end
    env.SendMailFrame = c.newFrame("Frame", "SendMailFrame", env.MailFrame)
    env.SendMailNameEditBox = c.newFrame("EditBox", "SendMailNameEditBox", env.SendMailFrame)
    env.SendMailNameEditBox:SetText("")
    env.SendMailMoney = c.newFrame("Frame", "SendMailMoney", env.SendMailFrame)
    env.MoneyInputFrame_GetCopper = function() return c.mailMoney end
    c.frameMethods.Enable = function(s) s._disabled = false end
    c.frameMethods.Disable = function(s) s._disabled = true end
  end
end

local function AcceptPopup(c, customText)
  local p = c.activePopup
  local def = p and c.env.StaticPopupDialogs[p.name]
  if customText and p and p.editBox then p.editBox:SetText(customText) end
  if def and def.OnAccept then def.OnAccept(p, p.data) end
  c.activePopup = nil
  if def and def.OnHide then def.OnHide(p) end
end

local function DeclinePopup(c)
  local p = c.activePopup
  local def = p and c.env.StaticPopupDialogs[p.name]
  c.activePopup = nil
  if def and def.OnHide then def.OnHide(p) end
end

local sched, bus = Kit.Setup()
local anna = Kit.Client(sched, bus, "Anna Stone", {
  locale = "enUS", random = Kit.Random(11), addons = { "RavenquillExpedition_Bank" }, setup = MailSetup(),
})
local bert = Kit.Client(sched, bus, "Bert Hill", {
  locale = "deDE", random = Kit.Random(22), addons = { "RavenquillExpedition_Bank" }, setup = MailSetup({ clearOnSend = true }),
})
anna.login(); bert.login()
sched:advance(250)

local BA, BB = anna.module("Bank"), bert.module("Bank")

section("Module registration, locale, and options")
check(BA ~= nil and BA.L.TITLE == "Bank Account" and BB.L.TITLE == "Bankkonto", "English and German titles")
check(BA:Option("share").get() == true and BA:Option("promptInbox").get() == true, "share and promptInbox defaults enabled")
check(BA:OverviewStatus() == "No open loans", "initial status: " .. BA:OverviewStatus())

section("Money parsing and formatting")
check(BA.ParseMoney("100") == 1000000 and BA.ParseMoney("12.5") == 125000 and BA.ParseMoney("12,5") == 125000, "plain and decimal gold")
check(BA.ParseMoney("100g 50s 25c") == 1005025 and BA.ParseMoney("100g50s25k") == 1005025 and BA.ParseMoney("0") == 0, "g/s/c/k and zero")
check(BA.ParseMoney("") == nil and BA.ParseMoney("-5g") == nil and BA.ParseMoney("10g foo") == nil and BA.ParseMoney("10g 50") == nil,
  "invalid amounts rejected")
check(BA.ParseMoney(BA.EditMoney(1005025)) == 1005025 and BA.PlainMoney(0) == "0c", "round-trip formatting")

section("Inbox raw gold popup records a loan and syncs to the guild")
anna.inbox = {
  { sender = "Bert Hill-Realm", money = 1000000, canReply = true },
  { sender = "Auction House", money = 500000, canReply = false },
  { sender = "Cora Vale", money = 200000, canReply = true, hasItem = 1 },
  { sender = "Dora Moss", money = 300000, canReply = true, wasReturned = true },
  { sender = "Anna Stone", money = 100000, canReply = true },
  { sender = "Cora Vale", money = 250000, canReply = true },
}
anna.fire("MAIL_SHOW")
anna.env.TakeInboxMoney(2)
anna.env.TakeInboxMoney(3)
anna.env.TakeInboxMoney(4)
anna.env.TakeInboxMoney(5)
check(#anna.popups == 0, "AH, item-attached, returned, and self mail do not prompt")

anna.env.InboxFrame_OnClick(nil, 1)
anna.env.OpenMail_Update()
anna.env.AutoLootMailItem(1)
anna.env.TakeInboxMoney(1)
check(#anna.popups == 1 and anna.activePopup ~= nil and anna.activePopup.editBox:GetText() == "100g",
  "opening a raw-gold letter prompts once with pre-filled return amount, and looting it does not prompt again")
anna.env.InboxFrame_OnClick(nil, 1)
check(#anna.popups == 1, "closing the letter does not re-prompt")
anna.env.TakeInboxMoney(6)
check(#anna.popups == 1, "second raw-gold mail queues behind the open popup")
AcceptPopup(anna, "110g")
sched:advance(10)

local loanA = BA:Find("Anna Stone", "Bert Hill")
local loanB = BB:Find("Anna Stone", "Bert Hill")
check(loanA ~= nil and loanA.given == 1000000 and loanA.owed == 1100000 and loanA.repaid == 0,
  "accepted popup recorded 100g given / 110g to return in Anna's Bank Account")
check(loanB ~= nil and loanB.given == 1000000 and loanB.owed == 1100000,
  "and synced over guild chat to Bert's Bank Account")
check(#anna.popups == 2 and anna.activePopup ~= nil and anna.activePopup.data.sender == "Cora Vale",
  "queued second raw-gold prompt appeared after closing the first")
DeclinePopup(anna)
check(BA:Find("Anna Stone", "Cora Vale") == nil, "clicking No records nothing")

anna.inbox = { { sender = "Bert Hill", money = 500000, canReply = true } }
anna.fire("MAIL_INBOX_UPDATE")
sched:advance(1)
anna.env.TakeInboxMoney(1)
AcceptPopup(anna)
sched:advance(10)
loanA = BA:Find("Anna Stone", "Bert Hill")
check(loanA.given == 1500000 and loanA.owed == 1600000, "second loan from same lender adds to given and owed")

anna.fire("MAIL_CLOSED")
anna.inbox = { { sender = "Cora Vale", money = 300000, canReply = true } }
anna.fire("MAIL_SHOW")
anna.env.InboxFrame_OnClick(nil, 1)
check(anna.activePopup ~= nil and anna.activePopup.data.sender == "Cora Vale" and anna.activePopup.editBox:GetText() == "30g",
  "opening another gold letter after reopening mailbox prompts with its amount")
DeclinePopup(anna)
anna.env.InboxFrame_OnClick(nil, 1)

BA:Option("promptInbox").set(false)
anna.inbox = { { sender = "Cora Vale", money = 100000, canReply = true } }
anna.fire("MAIL_INBOX_UPDATE")
local beforePopups = #anna.popups
anna.env.TakeInboxMoney(1)
check(#anna.popups == beforePopups, "promptInbox off suppresses the popup")
BA:Option("promptInbox").set(true)

section("Outgoing mail repayment deducts and syncs across the guild")
anna.env.SetSendMailMoney(600000)
anna.env.SendMail("bert hill-Realm", "Part 1", "")
anna.fire("MAIL_FAILED")
check(BA:Remaining(BA:Find("Anna Stone", "Bert Hill")) == 1600000, "MAIL_FAILED does not deduct")

anna.env.SetSendMailMoney(600000)
anna.env.SendMail("bert hill-Realm", "Part 1", "")
anna.fire("MAIL_SEND_SUCCESS")
sched:advance(10)
check(BA:Remaining(BA:Find("Anna Stone", "Bert Hill")) == 1000000 and BB:Remaining(BB:Find("Anna Stone", "Bert Hill")) == 1000000,
  "MAIL_SEND_SUCCESS deducts 60g -> 100g left on both clients")
check(anna.printedMatch("Sent 60g to Bert Hill — 100g left to return.") ~= nil, "chat prints leftover")

anna.mailCod = 100000
anna.env.SetSendMailMoney(100000)
anna.env.SendMail("Bert Hill", "COD", "")
anna.fire("MAIL_SEND_SUCCESS")
anna.mailCod = 0
check(BA:Remaining(BA:Find("Anna Stone", "Bert Hill")) == 1000000, "COD mail ignored")

section("Send Mail banner")
anna.fire("MAIL_SHOW")
local bar = BA.mailBar
check(bar ~= nil and bar:IsShown() and bar.text:GetText() == "Open loan: Bert Hill — 100g left",
  "Send Mail bar shows open loan summary: " .. tostring(bar and bar.text:GetText()))
anna.env.SendMailNameEditBox:SetText("bert hill")
rawget(anna.env.SendMailNameEditBox, "_scripts").OnTextChanged(anna.env.SendMailNameEditBox)
check(bar.text:GetText() == "Loan (Bert Hill): 100g left (60g / 160g returned)",
  "typing lender name shows exact progress: " .. tostring(bar.text:GetText()))

anna.env.SetSendMailMoney(1000000)
anna.env.SendMail("Bert Hill", "Final", "")
anna.fire("MAIL_SEND_SUCCESS")
sched:advance(10)
check(BA:Remaining(BA:Find("Anna Stone", "Bert Hill")) == 0 and not bar:IsShown(), "final 100g pays off loan and hides banner")
check(anna.printedMatch("loan paid off!") ~= nil, "chat announces payoff")

section("Top Lenders ranking and late-joiner catch-up")
BB:Save("Bert Hill", "Cora Vale", 3000000, 3000000, 500000)
BB:Save("Dora Moss", "Bert Hill", 2000000, 2000000, 0)
sched:advance(20)
local rank = BA:Lenders()
check(#rank == 2 and rank[1].lender == "Bert Hill" and rank[1].total == 3500000 and rank[1].count == 2 and rank[1].open == 2000000
  and rank[2].lender == "Cora Vale" and rank[2].total == 3000000 and rank[2].open == 2500000,
  "Top Lenders ranks Bert #1 (350g across 2 loans, 200g open) and Cora #2 (300g, 250g open)")

local cora = Kit.Client(sched, bus, "Cora Vale", {
  locale = "enUS", random = Kit.Random(33), addons = { "RavenquillExpedition_Bank" }, setup = MailSetup(),
})
cora.login()
sched:advance(600)
local BC = cora.module("Bank")
check(#BC:Entries() == 3 and BC:Lenders()[1].lender == "Bert Hill" and BC:Lenders()[1].total == 3500000,
  "late joiner catches up on all guild loans and sees the same Top Lenders ranking")

section("/rq Bank Account UI and synced deletion")
anna.RQ:ShowModulePage("Bank")
local ov = anna.env.RavenquillExpeditionOverview
local page = BA.page
check(page ~= nil and page:IsShown() and BA.pages == nil and page.borrowerBox:GetText() == "Anna Stone",
  "Bank Account page opens with borrower pre-filled and keeps Top Lenders as a sub-tab")
page.lenderBox:SetText("Egon")
page.givenBox:SetText("40g")
page.owedBox:SetText("bad")
BA.PageView.SubmitForm(page)
check(BA:Find("Anna Stone", "Egon") == nil and page.feedback:GetText() == BA.L.ERR_AMOUNT, "invalid owed rejected")
page.owedBox:SetText("")
BA.PageView.SubmitForm(page)
sched:advance(10)
check(BA:Find("Anna Stone", "Egon") ~= nil and BB:Find("Anna Stone", "Egon") ~= nil, "form save creates and syncs loan")

local extraTab = false
for _, t in ipairs(ov.tabs) do
  if rawget(t, "_shown") and t.page == "BankLenders" then extraTab = true end
end
check(not extraTab, "no extra side tab for Top Lenders")
rawget(page.tabs.lenders, "_scripts").OnClick(page.tabs.lenders)
check(not page.form:IsShown() and page.lenders:IsShown(), "Top Lenders sub-tab hides form and shows ranking")
rawget(page.tabs.loans, "_scripts").OnClick(page.tabs.loans)
check(page.form:IsShown() and page.loans:IsShown(), "Loans sub-tab restores form and ledger")

local egonRow
for _, r in ipairs(page.loans.pools.default) do
  if r.entry and r.entry.lender == "Egon" then egonRow = r end
end
check(egonRow ~= nil, "Egon row rendered")
rawget(egonRow, "_scripts").OnClick(egonRow)
BA.PageView.DeleteSelected(page)
check(BA:Find("Anna Stone", "Egon") ~= nil and page.deleteBtn:GetText() == BA.L.BTN_DELETE_CONFIRM, "first Delete arms confirm")
BA.PageView.DeleteSelected(page)
sched:advance(10)
check(BA:Find("Anna Stone", "Egon") == nil and BB:Find("Anna Stone", "Egon") == nil, "second Delete removes and syncs tombstone")

section("Overview lists Bank when disabled or not installed")
do
  local bankState = "DISABLED"
  local off = Kit.Client(sched, nil, "Fina Frost", {
    locale = "enUS", random = Kit.Random(44), setup = function(env)
      env.C_AddOns = {
        GetAddOnMetadata = function() return "dev" end,
        IsAddOnLoaded = function(n) return n == "RavenquillExpedition" end,
        GetAddOnInfo = function(n)
          if n == "RavenquillExpedition_Bank" and bankState == "DISABLED" then
            return n, "Ravenquill Expedition: Bank Account", "", false, "DISABLED"
          end
          return n, nil, nil, false, "MISSING"
        end,
      }
    end,
  })
  off.login()
  local function BankRow()
    for _, r in ipairs(off.RQ:OverviewRows()) do if r.slash == "/rq bank" then return r end end
  end
  local row = BankRow()
  check(row ~= nil and row.state == "disabled" and row.status == off.RQ.OverviewL.ENABLE_HINT and row.note == off.RQ.OverviewL.DISABLED,
    "disabled Bank addon appears in OverviewRows with enable hint")
  bankState = "MISSING"
  row = BankRow()
  check(row ~= nil and row.state == "missing" and row.status == off.RQ.OverviewL.MISSING and row.note == off.RQ.OverviewL.NOT_INSTALLED,
    "missing Bank addon appears in OverviewRows as not installed")
  check(#off.errors == 0, "no Lua errors on core-only overview")
end

local overA, busA = bus:overGameLimits("Anna Stone")
local overB, busB = bus:overGameLimits("Bert Hill")
check(overA == 0 and overB == 0 and busA <= Kit.GAME.CHANNEL_PER_SECOND and busB <= Kit.GAME.CHANNEL_PER_SECOND,
  "sync traffic stays within game send limits")
check(#anna.errors == 0 and #bert.errors == 0 and #cora.errors == 0,
  "no Lua errors (" .. tostring(anna.errors[1] or bert.errors[1] or cora.errors[1]) .. ")")
Kit.finish()
