local ADDON, ns = ...
local GCA, L = ns.GCA, ns.L
local UI = GCA.UI
local P = UI.P
local Label, SetAtlasSafe, Guard, Backdrop = P.Label, P.SetAtlasSafe, P.Guard, P.Backdrop
local NAME = "RavenquillExpeditionCraftOrderRequest"
local MAIN = "RavenquillExpeditionCraftFrame"
local DLG = { W = 380, H = 178, PAD = 16, QTY_W = 44 }

function UI.ClampQty(text)
  local n = math.floor(tonumber(text) or 1)
  return math.max(1, math.min(GCA.BOARD.QTY_MAX, n))
end

local function Backing(dlg)
  dlg.backing = dlg:CreateTexture(nil, "BACKGROUND")
  if SetAtlasSafe(dlg.backing, "common-dropdown-bg") then
    dlg.backing:SetPoint("TOPLEFT", -10, 3)
    dlg.backing:SetPoint("BOTTOMRIGHT", 10, -3)
    return
  end
  dlg.backing:Hide()
  if dlg.SetBackdrop then Backdrop(dlg, 0.97) end
end

local function EscapeHandling(dlg)
  UI.SetEscCloses(NAME, true)
  dlg:SetScript("OnShow", function() UI.SetEscCloses(MAIN, false) end)
  dlg:SetScript("OnHide", Guard("order request: hide", function(self)
    C_Timer.After(0, function()
      if not self:IsShown() and UI.frame then UI.SetEscCloses(MAIN, true) end
    end)
  end))
end

local function Field(dlg, label, y, width, letters)
  local fs = Label(dlg, "GameFontNormalSmall")
  fs:SetPoint("TOPLEFT", DLG.PAD, y)
  fs:SetText(label)
  local eb = P.NewEditBox(dlg, width)
  eb:SetPoint("TOPLEFT", DLG.PAD + 4, y - 14)
  eb:SetMaxLetters(letters)
  return eb
end

local function Button(dlg, text, w, fn)
  local b = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetText(text)
  b:SetScript("OnClick", fn)
  return b
end

local function Texts(dlg)
  dlg.title = Label(dlg, "GameFontNormal")
  dlg.title:SetPoint("TOPLEFT", DLG.PAD, -14)
  dlg.title:SetWidth(DLG.W - 2 * DLG.PAD)
  dlg.sub = Label(dlg, "GameFontHighlightSmall")
  dlg.sub:SetPoint("TOPLEFT", DLG.PAD, -34)
  dlg.sub:SetWidth(DLG.W - 2 * DLG.PAD)
end

local function Submit(dlg)
  local row = dlg.row
  local qty = UI.ClampQty(dlg.qty:GetText())
  local o = row and GCA:RequestOrder(row.prof, row.spellID, qty, dlg.note:GetText() or "")
  if not o then return end
  GCA:Print(string.format(L.REQUEST_POSTED, UI.OrderTitle(o)))
  dlg:Hide()
  UI:Refresh()
end

local function CreateRequestDialog()
  local dlg = CreateFrame("Frame", NAME, UIParent, "BackdropTemplate")
  dlg:SetSize(DLG.W, DLG.H)
  dlg:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  dlg:SetFrameStrata("DIALOG")
  dlg:EnableMouse(true)
  dlg:SetClampedToScreen(true)
  Backing(dlg)
  dlg:Hide()
  EscapeHandling(dlg)
  Texts(dlg)
  dlg.qty = Field(dlg, L.REQUEST_QTY, -58, DLG.QTY_W, 2)
  dlg.note = Field(dlg, L.REQUEST_NOTE, -96, DLG.W - 2 * DLG.PAD - 8, GCA.BOARD.NOTE_MAX)
  dlg.cancelBtn = Button(dlg, P.G("CANCEL"), 100, function() dlg:Hide() end)
  dlg.cancelBtn:SetPoint("BOTTOMRIGHT", -14, 12)
  dlg.requestBtn = Button(dlg, L.REQUEST, 100, function() Submit(dlg) end)
  dlg.requestBtn:SetPoint("RIGHT", dlg.cancelBtn, "LEFT", -6, 0)
  dlg.note:SetScript("OnEnterPressed", function() Submit(dlg) end)
  return dlg
end

local function CraftersLine(row)
  local n = #GCA:CraftersOf(row.prof, row.spellID)
  if n == 0 then return L.ORDER_NOBODY end
  return n == 1 and L.ORDER_ONE_CAN or string.format(L.ORDER_N_CAN, n)
end

function UI:OpenOrderRequest(row)
  if not (GCA.db and row and GCA:RecipeRow(row.prof, row.spellID)) then return end
  self.orderRequest = self.orderRequest or CreateRequestDialog()
  local dlg = self.orderRequest
  dlg.row = row
  local look = UI.RecipeLook(row)
  dlg.title:SetText(string.format(L.REQUEST_TITLE, look.link or look.name))
  dlg.sub:SetText(CraftersLine(row))
  dlg.qty:SetText("1")
  dlg.note:SetText("")
  dlg:Show()
end

UI.OpenOrderRequest = Guard("UI:OpenOrderRequest", UI.OpenOrderRequest)

local function RequestTip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(L.REQUEST, 1, 1, 1)
  GameTooltip:AddLine(L.REQUEST_TIP, 1, 0.82, 0, true)
  GameTooltip:Show()
end

function UI.CreateRequestButton(row, width, x)
  local req = P.NewTextButton(row, width, 20, L.REQUEST)
  req.row = row
  req:SetPoint("RIGHT", row, "RIGHT", x, 0)
  req:SetScript("OnClick", function(self) UI:OpenOrderRequest(self.row.data) end)
  P.SetTip(req, "request order", RequestTip)
  req:SetScript("OnLeave", GameTooltip_Hide)
  return req
end
