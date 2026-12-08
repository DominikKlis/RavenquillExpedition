local ADDON, ns = ...
local K, L = ns.K, ns.L
local GS = RavenquillExpedition
local SafeCall, Plain = GS.SafeCall, GS.Plain

local C = { SHOW_SECONDS = 10, PENDING_FRESH = 60, WIDTH = 220, HEIGHT = 26, GAP_BELOW_WARNING = -8 }
local F = { pending = nil, pendingAt = 0, shownToken = 0, hideAfterCombat = false }
K.focus = F

local function InCombat() return GS.Bool(SafeCall(InCombatLockdown)) end

local function FocusMacro(name)
  return ("/targetexact %s\n/focus\n/targetlasttarget"):format(name)
end

local function HideNowOrAfterCombat()
  if not F.button then return end
  if InCombat() then
    F.hideAfterCombat = true
    return
  end
  F.hideAfterCombat = false
  F.button:Hide()
end

local function Button()
  if F.button then return F.button end
  local b = CreateFrame("Button", "RavenquillRabenfutterFocusButton", UIParent,
    "SecureActionButtonTemplate, UIPanelButtonTemplate")
  b:SetSize(C.WIDTH, C.HEIGHT)
  b:SetPoint("TOP", RaidWarningFrame or UIParent, "BOTTOM", 0, C.GAP_BELOW_WARNING)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", "macro")
  b:SetScript("PostClick", function(_, _, down) if not down then HideNowOrAfterCombat() end end)
  b:Hide()
  F.button = b
  return b
end

local function ShowPending()
  local pending = F.pending
  F.pending = nil
  if not pending or GetTime() - F.pendingAt > C.PENDING_FRESH then return end
  local b = Button()
  b:SetAttribute("macrotext", FocusMacro(pending.name))
  b:SetText(L.FOCUS_BUTTON:format(pending.key))
  b:Show()
  F.hideAfterCombat = false
  F.shownToken = F.shownToken + 1
  local token = F.shownToken
  K:After(C.SHOW_SECONDS, function()
    if F.shownToken == token then HideNowOrAfterCombat() end
  end)
end

local function TargetName(unit, key)
  local name = Plain(SafeCall(UnitNameUnmodified or UnitName, unit), "string")
  name = (name and name ~= "" and name or key):gsub("%c", "")
  return name
end

function K:OfferFocus(key, unit)
  if not self.settings.focusButton then return end
  F.pending, F.pendingAt = { key = key, name = TargetName(unit, key) }, GetTime()
  if InCombat() then return end
  ShowPending()
end

ns.On("PLAYER_REGEN_ENABLED", function()
  if F.hideAfterCombat then HideNowOrAfterCombat() end
  ShowPending()
end)
