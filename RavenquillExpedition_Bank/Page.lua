local ADDON, ns = ...
local B, L = ns.B, ns.L
local RQ = RavenquillExpedition

local Page = { LOAN_ROWS = 12, LENDER_ROWS = 16, ROW_H = 24, LIST_W = 606, TAB_W = 130, CONFIRM_SEC = 5 }
B.PageView = Page

Page.LOAN_COLUMNS = {
  { "COL_BORROWER", 8, 116, "LEFT" },
  { "COL_LENDER", 128, 116, "LEFT" },
  { "COL_GIVEN", 248, 84, "RIGHT" },
  { "COL_OWED", 336, 84, "RIGHT" },
  { "COL_REPAID", 424, 84, "RIGHT" },
  { "COL_LEFT", 512, 88, "RIGHT" },
}

Page.LENDER_COLUMNS = {
  { "COL_PLACE", 8, 34, "LEFT" },
  { "COL_LENDER", 46, 190, "LEFT" },
  { "COL_TOTAL_LENT", 240, 136, "RIGHT" },
  { "COL_LOANS", 380, 80, "RIGHT" },
  { "COL_STILL_OPEN", 464, 134, "RIGHT" },
}

local function Cell(parent, font, col)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetPoint("LEFT", col[2], 0)
  fs:SetWidth(col[3])
  fs:SetJustifyH(col[4])
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

local function NewEditBox(parent, width, letters)
  local ok, eb = pcall(CreateFrame, "EditBox", nil, parent, "InputBoxTemplate")
  if not (ok and eb) then
    eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    if eb.SetFontObject and ChatFontNormal then eb:SetFontObject(ChatFontNormal) end
  end
  eb:SetSize(width, 22)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(letters)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return eb
end

local function Field(parent, label, x, width, letters)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("TOPLEFT", x - 4, -4)
  fs:SetText(label)
  local eb = NewEditBox(parent, width, letters)
  eb:SetPoint("TOPLEFT", x, -20)
  return eb
end

local function Button(parent, text, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function ResetDelete(page)
  page.armedDelete = nil
  page.deleteBtn:SetText(L.BTN_DELETE)
end

local function SetFeedback(page, msg, isErr)
  page.feedback:SetText(msg or L.AMOUNT_HINT)
  if isErr then page.feedback:SetTextColor(1, 0.3, 0.3) else page.feedback:SetTextColor(0.5, 0.5, 0.5) end
end

local function SelectedRecord(page)
  local sel = page.selected
  if not sel then return nil end
  return B:Find(sel.borrower, sel.lender)
end

local function SyncDeleteButton(page)
  local has = SelectedRecord(page) ~= nil
  if has then page.deleteBtn:Enable() else page.deleteBtn:Disable() end
  if not has then ResetDelete(page) end
end

local function ClearForm(page)
  page.selected = nil
  page.borrowerBox:SetText(RQ:PlayerKey() or "")
  page.lenderBox:SetText("")
  page.givenBox:SetText("")
  page.owedBox:SetText("")
  page.repaidBox:SetText("")
  ResetDelete(page)
  SetFeedback(page, L.AMOUNT_HINT, false)
  SyncDeleteButton(page)
  B:RenderPage()
end

local function LoadIntoForm(page, e)
  page.selected = { key = e.key, borrower = e.borrower, lender = e.lender }
  page.borrowerBox:SetText(e.borrower)
  page.lenderBox:SetText(e.lender)
  page.givenBox:SetText(B.EditMoney(e.given))
  page.owedBox:SetText(B.EditMoney(e.owed))
  page.repaidBox:SetText(B.EditMoney(e.repaid))
  ResetDelete(page)
  SetFeedback(page, L.AMOUNT_HINT, false)
  SyncDeleteButton(page)
  B:RenderPage()
end

local function ParseOptional(text, fallback)
  if not text:match("%S") then return fallback end
  return B.ParseMoney(text)
end

local function ParseForm(page)
  local borrower = page.borrowerBox:GetText() or ""
  local lender = page.lenderBox:GetText() or ""
  local given = B.ParseMoney(page.givenBox:GetText() or "")
  local owed = ParseOptional(page.owedBox:GetText() or "", given)
  local repaid = ParseOptional(page.repaidBox:GetText() or "", 0)
  return borrower, lender, given, owed, repaid
end

local function SubmitForm(page)
  local borrower, lender, given, owed, repaid = ParseForm(page)
  if not B.LoanKey(borrower, lender) then return SetFeedback(page, L.ERR_NAMES, true) end
  if not (given and owed and repaid) then return SetFeedback(page, L.ERR_AMOUNT, true) end
  local entry = B:Save(borrower, lender, given, owed, repaid)
  if not entry then return SetFeedback(page, L.ERR_AMOUNT, true) end
  ClearForm(page)
end

local function DeleteSelected(page)
  local sel = page.selected
  if not (sel and SelectedRecord(page)) then return end
  if page.armedDelete ~= sel.key then
    page.armedDelete = sel.key
    page.deleteBtn:SetText(L.BTN_DELETE_CONFIRM)
    local key = sel.key
    B:After(Page.CONFIRM_SEC, function()
      if page.armedDelete == key then ResetDelete(page) end
    end)
    return
  end
  B:Delete(sel.borrower, sel.lender)
  ClearForm(page)
end

local function WireTabOrder(boxes, submit)
  for i, box in ipairs(boxes) do
    local nextBox = boxes[i % #boxes + 1]
    box:SetScript("OnEnterPressed", submit)
    box:SetScript("OnTabPressed", function() nextBox:SetFocus() end)
  end
end

local function BuildForm(page)
  local form = CreateFrame("Frame", nil, page)
  form:SetPoint("TOPLEFT")
  form:SetPoint("TOPRIGHT")
  form:SetHeight(100)
  page.form = form
  page.borrowerBox = Field(form, L.FIELD_BORROWER, 10, 126, 64)
  page.lenderBox = Field(form, L.FIELD_LENDER, 148, 126, 64)
  page.givenBox = Field(form, L.FIELD_GIVEN, 286, 96, 32)
  page.owedBox = Field(form, L.FIELD_OWED, 394, 96, 32)
  page.repaidBox = Field(form, L.FIELD_REPAID, 502, 96, 32)
  local submit = function() RQ:Call(SubmitForm, page) end
  WireTabOrder({ page.borrowerBox, page.lenderBox, page.givenBox, page.owedBox, page.repaidBox }, submit)
  page.saveBtn = Button(form, L.BTN_SAVE, 100, submit)
  page.saveBtn:SetPoint("TOPLEFT", 8, -52)
  page.clearBtn = Button(form, L.BTN_CLEAR, 84, function() RQ:Call(ClearForm, page) end)
  page.clearBtn:SetPoint("LEFT", page.saveBtn, "RIGHT", 6, 0)
  page.deleteBtn = Button(form, L.BTN_DELETE, 104, function() RQ:Call(DeleteSelected, page) end)
  page.deleteBtn:SetPoint("LEFT", page.clearBtn, "RIGHT", 6, 0)
  page.deleteBtn:Disable()
  page.feedback = form:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  page.feedback:SetPoint("TOPLEFT", 8, -80)
  page.feedback:SetPoint("RIGHT", form, "RIGHT", -8, 0)
  page.feedback:SetJustifyH("LEFT")
  SetFeedback(page, L.AMOUNT_HINT, false)
  local rule = form:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(1)
  rule:SetPoint("BOTTOMLEFT", 4, 0)
  rule:SetPoint("BOTTOMRIGHT", -4, 0)
  rule:SetColorTexture(1, 0.82, 0, 0.25)
end

local function PaintPlayer(fs, name)
  fs:SetText(name)
  if RQ:IsMe(name) then fs:SetTextColor(0.25, 1, 0.25) else fs:SetTextColor(1, 1, 1) end
end

local function CreateLoanRow(page)
  return function(content)
    local r = CreateFrame("Button", nil, content)
    r:SetHeight(Page.ROW_H)
    local hover = r:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
    r.selected = r:CreateTexture(nil, "BACKGROUND")
    r.selected:SetAllPoints()
    r.selected:SetColorTexture(1, 0.82, 0, 0.14)
    r.selected:Hide()
    r.cells = {}
    for c, col in ipairs(Page.LOAN_COLUMNS) do r.cells[c] = Cell(r, "GameFontHighlightSmall", col) end
    r:SetScript("OnClick", function(self) if self.entry then RQ:Call(LoadIntoForm, page, self.entry) end end)
    return r
  end
end

local function UpdateLoanRow(page)
  return function(r, e)
    r.entry = e
    r.selected:SetShown(page.selected ~= nil and page.selected.key == e.key)
    PaintPlayer(r.cells[1], e.borrower)
    PaintPlayer(r.cells[2], e.lender)
    r.cells[3]:SetText(B.FormatMoney(e.given))
    r.cells[4]:SetText(B.FormatMoney(e.owed))
    r.cells[5]:SetText(B.FormatMoney(e.repaid))
    if e.left == 0 then
      r.cells[6]:SetText(L.PAID_OFF)
      r.cells[6]:SetTextColor(0.25, 1, 0.25)
    else
      r.cells[6]:SetText(B.FormatMoney(e.left))
      r.cells[6]:SetTextColor(1, 0.82, 0)
    end
  end
end

local function CreateLenderRow(content)
  local r = CreateFrame("Frame", nil, content)
  r:SetHeight(Page.ROW_H)
  r.cells = {}
  for c, col in ipairs(Page.LENDER_COLUMNS) do r.cells[c] = Cell(r, "GameFontHighlightSmall", col) end
  return r
end

local function UpdateLenderRow(r, row)
  r.cells[1]:SetText(row.place .. ".")
  PaintPlayer(r.cells[2], row.lender)
  r.cells[3]:SetText(B.FormatMoney(row.total))
  r.cells[3]:SetTextColor(1, 0.82, 0)
  r.cells[4]:SetText(tostring(row.count))
  if row.open == 0 then
    r.cells[5]:SetText(L.PAID_OFF)
    r.cells[5]:SetTextColor(0.25, 1, 0.25)
  else
    r.cells[5]:SetText(B.FormatMoney(row.open))
    r.cells[5]:SetTextColor(1, 1, 1)
  end
end

local function Header(parent, columns, y)
  local head = CreateFrame("Frame", nil, parent)
  head:SetHeight(20)
  head:SetPoint("TOPLEFT", 0, y)
  head:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  for _, col in ipairs(columns) do Cell(head, "GameFontNormalSmall", col):SetText(L[col[1]]) end
  return head
end

local function OverviewWindow(page)
  local frame, up = page, page:GetParent()
  while up and up ~= UIParent do frame, up = up, up:GetParent() end
  return frame
end

local VIEWS = {
  { key = "loans", label = "SHOW_LOANS", hint = "PAGE_HINT", empty = "PAGE_EMPTY" },
  { key = "lenders", label = "SHOW_LENDERS", hint = "LENDERS_HINT", empty = "LENDERS_EMPTY" },
}

local function CreateTemplatedTabs(page)
  local tabs = {}
  for i, view in ipairs(VIEWS) do
    local ok, tab = pcall(CreateFrame, "Button", "RavenquillExpeditionBankTab" .. i, page, "PanelTabButtonTemplate")
    if not (ok and tab) then
      for _, made in ipairs(tabs) do made:Hide() end
      return nil
    end
    if tab.SetID then tab:SetID(i) end
    tab:SetText(L[view.label])
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
    if i == 1 then tab:SetPoint("TOPLEFT", OverviewWindow(page), "BOTTOMLEFT", 12, 2) else tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", 3, 0) end
    tabs[i] = tab
  end
  return tabs
end

local function CreatePlainTabs(page)
  local tabs = {}
  for i, view in ipairs(VIEWS) do
    local tab = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    tab:SetSize(Page.TAB_W, 22)
    tab:SetText(L[view.label])
    if i == 1 then tab:SetPoint("BOTTOMLEFT", 8, 4) else tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", 4, 0) end
    tabs[i] = tab
  end
  return tabs
end

local function CreateTabs(page)
  local tabs = CreateTemplatedTabs(page)
  page.tabsTemplated = tabs ~= nil
  tabs = tabs or CreatePlainTabs(page)
  page.tabs = {}
  for i, tab in ipairs(tabs) do
    tab.view = VIEWS[i].key
    tab:SetScript("OnClick", function(self)
      page.view = self.view
      RQ:Call(B.RenderPage, B)
    end)
    page.tabs[tab.view] = tab
  end
end

local function PaintTab(page, tab, on)
  tab.selected = on
  if page.tabsTemplated then
    local look = on and PanelTemplates_SelectTab or PanelTemplates_DeselectTab
    if type(look) == "function" then pcall(look, tab) end
  elseif on then
    tab:LockHighlight()
  else
    tab:UnlockHighlight()
  end
end

function B:BuildPage(parent)
  BuildForm(parent)
  parent.loanHead = Header(parent, Page.LOAN_COLUMNS, -106)
  parent.loans = RQ.CreateScrollList(parent, Page.LIST_W, Page.LOAN_ROWS * Page.ROW_H, {
    default = { create = CreateLoanRow(parent), update = UpdateLoanRow(parent), height = Page.ROW_H },
  })
  parent.loans:SetPoint("TOPLEFT", 0, -128)
  parent.lenderHead = Header(parent, Page.LENDER_COLUMNS, 0)
  parent.lenders = RQ.CreateScrollList(parent, Page.LIST_W, Page.LENDER_ROWS * Page.ROW_H, {
    default = { create = CreateLenderRow, update = UpdateLenderRow, height = Page.ROW_H },
  })
  parent.lenders:SetPoint("TOPLEFT", 0, -24)
  CreateTabs(parent)
  parent.note = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  parent.note:SetPoint("TOPLEFT", 8, -(132 + Page.LOAN_ROWS * Page.ROW_H))
  parent.note:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
  parent.note:SetJustifyH("LEFT")
  parent.view = "loans"
  parent.borrowerBox:SetText(RQ:PlayerKey() or "")
  parent:SetScript("OnShow", function() RQ:Call(B.RenderPage, B) end)
  self.page = parent
end

local function RenderView(page, isLoans)
  local view = isLoans and VIEWS[1] or VIEWS[2]
  local rows = isLoans and B:Entries() or B:Lenders()
  if isLoans then page.loans:SetData(rows) else page.lenders:SetData(rows) end
  page.note:SetText(rows[1] and L[view.hint] or L[view.empty])
  if isLoans then SyncDeleteButton(page) end
end

function B:RenderPage()
  local page = self.page
  if not (page and page:IsVisible()) then return end
  local isLoans = page.view ~= "lenders"
  page.form:SetShown(isLoans)
  page.loanHead:SetShown(isLoans)
  page.loans:SetShown(isLoans)
  page.lenderHead:SetShown(not isLoans)
  page.lenders:SetShown(not isLoans)
  PaintTab(page, page.tabs.loans, isLoans)
  PaintTab(page, page.tabs.lenders, not isLoans)
  RenderView(page, isLoans)
end

function B:RefreshPage() self:RenderPage() end

Page.SubmitForm = SubmitForm
Page.ClearForm = ClearForm
Page.DeleteSelected = DeleteSelected
