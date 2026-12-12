local ADDON, ns = ...
local B, L = ns.B, ns.L
local RQ = RavenquillExpedition
local SafeCall, Plain = RQ.SafeCall, RQ.Plain

local INBOX_POPUP = "RAVENQUILL_BANK_INBOX_LOAN"
local stagedMoney = 0
local pending
local bar
local inboxCache = {}
local promptQueue = {}
local activePrompt
local lastTaken = {}
local promptedMail = {}
local openHooked = false

local function OnSetMoney(copper)
  local n = Plain(copper, "number")
  stagedMoney = (n and n >= 0) and math.floor(n) or 0
end

local function OnClear()
  stagedMoney = 0
end

local function SentCopper()
  local amt = Plain(SafeCall(GetSendMailMoney), "number") or 0
  if amt > 0 then return amt end
  if SendMailMoney and type(MoneyInputFrame_GetCopper) == "function" then
    amt = Plain(SafeCall(MoneyInputFrame_GetCopper, SendMailMoney), "number") or 0
    if amt > 0 then return amt end
  end
  return stagedMoney
end

local function OnSendMail(target)
  pending = nil
  local cod = Plain(SafeCall(GetSendMailCOD), "number") or 0
  local amt = SentCopper()
  stagedMoney = 0
  if amt > 0 and cod == 0 then
    pending = { target = Plain(target, "string"), amount = amt }
  end
end

local function ClearPending()
  pending = nil
  stagedMoney = 0
end

local function OnSendSuccess()
  local p = pending
  ClearPending()
  if p and p.target and p.amount then B:RecordPayment(p.target, p.amount) end
  B:RefreshMailBar()
end

local function ReadInboxRow(index)
  local _, _, sender, subject, money, cod, _, hasItem, _, wasReturned, _, canReply, isGM = SafeCall(GetInboxHeaderInfo, index)
  local items = Plain(hasItem, "number") or (RQ.Bool(hasItem) and 1 or 0)
  return {
    sender = Plain(sender, "string"),
    subject = Plain(subject, "string") or "",
    money = Plain(money, "number") or 0,
    cod = Plain(cod, "number") or 0,
    hasItem = items,
    wasReturned = RQ.Bool(wasReturned),
    canReply = RQ.Bool(canReply),
    isGM = RQ.Bool(isGM),
  }
end

local function SnapshotInbox()
  inboxCache = {}
  local count = Plain(SafeCall(GetInboxNumItems), "number") or 0
  for i = 1, count do
    local row = ReadInboxRow(i)
    if row.money > 0 then inboxCache[i] = row end
  end
end

local function IsRawPlayerMoney(info)
  if type(info) ~= "table" or info.money <= 0 or info.cod > 0 then return false end
  if info.hasItem > 0 or info.wasReturned or info.isGM or not info.canReply then return false end
  local sender = B.CleanPlayer(info.sender)
  return sender ~= nil and not RQ:IsMe(sender)
end

local function EditBoxOf(popup)
  if not popup then return end
  return popup.editBox or popup.EditBox or (popup.GetEditBox and popup:GetEditBox())
end

local function ShowNextPrompt()
  if activePrompt or not promptQueue[1] or type(StaticPopup_Show) ~= "function" then return end
  local item = table.remove(promptQueue, 1)
  activePrompt = item
  local popup = SafeCall(StaticPopup_Show, INBOX_POPUP, item.sender, B.FormatMoney(item.money), item)
  if not popup then activePrompt = nil end
end

local function PopupData(popup, data)
  return data or (popup and popup.data) or activePrompt
end

local function AcceptInboxLoan(popup, data)
  data = PopupData(popup, data)
  if not (data and data.sender and data.money) then return end
  local box = EditBoxOf(popup)
  local text = box and Plain(box:GetText(), "string") or ""
  local owed = B.ParseMoney(text) or data.money
  local me = RQ:PlayerKey()
  if me then B:RecordLoan(me, data.sender, data.money, owed) end
end

local function FinishPrompt()
  activePrompt = nil
  if promptQueue[1] then B:After(0.05, ShowNextPrompt) end
end

local function ShowInboxLoan(popup)
  local box = EditBoxOf(popup)
  local data = PopupData(popup)
  if box and data then
    box:SetText(B.EditMoney(data.money))
    box:HighlightText()
  end
end

local function EnterAccepts(box)
  local popup = box:GetParent()
  AcceptInboxLoan(popup)
  if popup then popup:Hide() end
end

if type(StaticPopupDialogs) == "table" then
  StaticPopupDialogs[INBOX_POPUP] = {
    text = L.POPUP_INBOX_LOAN,
    button1 = L.YES,
    button2 = L.NO,
    hasEditBox = true,
    maxLetters = 32,
    editBoxWidth = 180,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnShow = ShowInboxLoan,
    OnAccept = AcceptInboxLoan,
    OnHide = FinishPrompt,
    EditBoxOnEnterPressed = EnterAccepts,
    EditBoxOnEscapePressed = function(box) local p = box:GetParent(); if p then p:Hide() end end,
  }
end

B.inboxPopup = { name = INBOX_POPUP, Accept = AcceptInboxLoan, Finish = FinishPrompt }

local function DuplicateTake(index, sender, money)
  local now = GetTime()
  if lastTaken.index == index and lastTaken.sender == sender and lastTaken.money == money and now - (lastTaken.at or 0) < 0.5 then
    return true
  end
  lastTaken = { index = index, sender = sender, money = money, at = now }
  return false
end

local function MailSignature(sender, info)
  return sender .. "\0" .. tostring(info.money) .. "\0" .. tostring(info.subject or "")
end

local function ReadPromptInfo(index, fromOpen)
  index = Plain(index, "number")
  if not index then return nil end
  local info = ReadInboxRow(index)
  if not fromOpen then
    if info.money <= 0 then info = inboxCache[index] end
    inboxCache[index] = nil
  end
  if not IsRawPlayerMoney(info) then return nil end
  local sender = B.CleanPlayer(info.sender)
  if not sender then return nil end
  return index, sender, info
end

local function EnqueuePrompt(sender, money)
  promptQueue[#promptQueue + 1] = { sender = sender, money = money }
  ShowNextPrompt()
end

local function OpenMailIndex(index)
  if type(InboxFrame) == "table" then
    local openId = Plain(InboxFrame.openMailID, "number")
    if not openId then return nil end
    return Plain(index, "number") or openId
  end
  return Plain(index, "number")
end

local function OnOpenInboxMail(index)
  if not (B.settings and B.settings.promptInbox) then return end
  local idx, sender, info = ReadPromptInfo(index, true)
  if not idx then return end
  local sig = MailSignature(sender, info)
  if promptedMail[idx] == sig then return end
  promptedMail[idx] = sig
  EnqueuePrompt(sender, info.money)
end

local function OnInboxClick(_, index)
  OnOpenInboxMail(OpenMailIndex(index))
end

local function OnOpenMailUpdate()
  OnOpenInboxMail(OpenMailIndex())
end

local function OnTakeInboxMoney(index)
  if not (B.settings and B.settings.promptInbox) then return end
  local idx, sender, info = ReadPromptInfo(index, false)
  if not idx then return end
  local sig = MailSignature(sender, info)
  if promptedMail[idx] == sig then
    promptedMail[idx] = nil
    DuplicateTake(idx, sender, info.money)
    return
  end
  if DuplicateTake(idx, sender, info.money) then return end
  EnqueuePrompt(sender, info.money)
end

function B.MailBarText(recipient)
  local me = RQ:PlayerKey()
  local e = me and B:Find(me, recipient)
  if e then
    local left = B:Remaining(e)
    if left > 0 then
      return L.MAIL_LOAN:format(e.lender, B.FormatMoney(left), B.FormatMoney(e.repaid), B.FormatMoney(e.owed)), true
    end
  end
  local open = B:MyOpenLoans()
  if not open[1] then return nil, false end
  if #open == 1 then
    return L.MAIL_OPEN_ONE:format(open[1].lender, B.FormatMoney(open[1].left)), false
  end
  return L.MAIL_OPEN_MANY:format(#open, B.FormatMoney(B:MyTotalRemaining())), false
end

local function RecipientText()
  if not (SendMailNameEditBox and SendMailNameEditBox.GetText) then return "" end
  return Plain(SafeCall(SendMailNameEditBox.GetText, SendMailNameEditBox), "string") or ""
end

local function StyleBar(f)
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 14,
      insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
  end
end

local function EnsureMailBar()
  if bar or not SendMailFrame then return bar end
  local anchor = MailFrame or SendMailFrame
  local f = CreateFrame("Frame", nil, SendMailFrame, "BackdropTemplate")
  f:SetHeight(28)
  f:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
  f:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 2)
  StyleBar(f)
  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("LEFT", 8, 0)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
  local text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  text:SetPoint("RIGHT", f, "RIGHT", -8, 0)
  text:SetJustifyH("LEFT")
  if text.SetWordWrap then text:SetWordWrap(false) end
  f.text = text
  f:Hide()
  if SendMailFrame.HookScript then
    SendMailFrame:HookScript("OnShow", function() RQ:Call(B.RefreshMailBar, B) end)
  end
  if SendMailNameEditBox and SendMailNameEditBox.HookScript then
    SendMailNameEditBox:HookScript("OnTextChanged", function() RQ:Call(B.RefreshMailBar, B) end)
  end
  bar = f
  B.mailBar = f
  return bar
end

function B:RefreshMailBar()
  local f = EnsureMailBar()
  if not f then return end
  local msg, exact = B.MailBarText(RecipientText())
  if not msg then
    f:Hide()
    return
  end
  f.text:SetText(msg)
  if exact then f.text:SetTextColor(1, 0.82, 0) else f.text:SetTextColor(0.9, 0.9, 0.9) end
  f:Show()
end

local function EnsureOpenMailHook()
  if openHooked or not (OpenMailFrame and OpenMailFrame.HookScript) then return end
  openHooked = true
  OpenMailFrame:HookScript("OnShow", function() RQ:Call(OnOpenMailUpdate) end)
end

function B:OnLogin()
  EnsureMailBar()
  EnsureOpenMailHook()
end

if type(hooksecurefunc) == "function" then
  if type(SetSendMailMoney) == "function" then hooksecurefunc("SetSendMailMoney", OnSetMoney) end
  if type(ClearSendMail) == "function" then hooksecurefunc("ClearSendMail", OnClear) end
  if type(SendMail) == "function" then hooksecurefunc("SendMail", OnSendMail) end
  if type(TakeInboxMoney) == "function" then hooksecurefunc("TakeInboxMoney", OnTakeInboxMoney) end
  if type(AutoLootMailItem) == "function" then hooksecurefunc("AutoLootMailItem", OnTakeInboxMoney) end
  if type(InboxFrame_OnClick) == "function" then hooksecurefunc("InboxFrame_OnClick", OnInboxClick) end
  if type(OpenMail_Update) == "function" then hooksecurefunc("OpenMail_Update", OnOpenMailUpdate) end
end

B:RegisterEvent("MAIL_SEND_SUCCESS", OnSendSuccess)
B:RegisterEvent("MAIL_FAILED", ClearPending)
B:RegisterEvent("MAIL_CLOSED", function() ClearPending(); inboxCache = {}; promptedMail = {} end)
B:RegisterEvent("MAIL_SHOW", function() SnapshotInbox(); EnsureOpenMailHook(); B:RefreshMailBar() end)
B:RegisterEvent("MAIL_INBOX_UPDATE", function()
  SnapshotInbox()
  if OpenMailFrame and OpenMailFrame:IsShown() then OnOpenMailUpdate() end
end)
