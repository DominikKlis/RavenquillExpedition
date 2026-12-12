local ADDON, ns = ...
local K, L = ns.K, ns.L
local GS = RavenquillExpedition
local SafeCall, Plain = GS.SafeCall, GS.Plain

local NOTE_POPUP, NAME_POPUP = "RAVENQUILL_RABENFUTTER_NOTE", "RAVENQUILL_RABENFUTTER_NAME"
local MENU_TAGS = { "MENU_UNIT_PLAYER", "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS",
  "MENU_UNIT_FRIEND", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER" }

local function EditBoxOf(popup)
  if not popup then return end
  return popup.editBox or popup.EditBox or (popup.GetEditBox and popup:GetEditBox())
end

local function PopupText(popup)
  local box = EditBoxOf(popup)
  return box and Plain(box:GetText(), "string") or ""
end

local function AcceptNote(popup, data)
  if data and data.key then K:Mark(data.key, PopupText(popup), data.info) end
end

local function AcceptName(popup)
  local key = GS:NormName(PopupText(popup))
  if key and not GS:IsMe(key) then K:AskNote(key) end
end

local function EnterAccepts(accept)
  return function(box, data)
    local popup = box:GetParent()
    accept(popup, data or (popup and popup.data))
    if popup then popup:Hide() end
  end
end

local function Popup(text, accept, onShow)
  return { text = text, button1 = L.ACCEPT, button2 = L.CANCEL, hasEditBox = true, maxLetters = K.C.NOTE_MAX,
    editBoxWidth = 260, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    OnShow = onShow, OnAccept = accept, EditBoxOnEnterPressed = EnterAccepts(accept),
    EditBoxOnEscapePressed = function(box) local p = box:GetParent(); if p then p:Hide() end end }
end

local function ShowNote(popup, data)
  local box = EditBoxOf(popup)
  if not box then return end
  local e = data and K:Entry(data.key)
  box:SetText(e and e.note or "")
  box:HighlightText()
end

local function ShowEmpty(popup)
  local box = EditBoxOf(popup)
  if box then box:SetText("") end
end

if type(StaticPopupDialogs) == "table" then
  StaticPopupDialogs[NOTE_POPUP] = Popup(L.POPUP_NOTE, AcceptNote, function(p) ShowNote(p, p.data) end)
  StaticPopupDialogs[NAME_POPUP] = Popup(L.POPUP_NAME, AcceptName, ShowEmpty)
end
K.popups = { note = NOTE_POPUP, name = NAME_POPUP, AcceptNote = AcceptNote, AcceptName = AcceptName, ShowNote = ShowNote }

local function WithPlace(info)
  local out = {}
  for f, v in pairs(type(info) == "table" and info or {}) do out[f] = v end
  out.place = K.Place()
  return out
end

function K:AskNote(key, info)
  if not K:IsListed(key) then info = WithPlace(info) end
  SafeCall(StaticPopup_Show, NOTE_POPUP, key, nil, { key = key, info = info })
end

function K:AskName() SafeCall(StaticPopup_Show, NAME_POPUP) end

local function UnitTarget(unit)
  if not unit or not GS.Bool(SafeCall(UnitIsPlayer, unit)) then return end
  return GS:UnitKey(unit), K.UnitInfo(unit)
end

local function ContextName(context)
  local name, server = Plain(context.name, "string"), Plain(context.server, "string")
  if name and server and server ~= "" then name = name .. "-" .. server end
  return GS:NormName(name)
end

function K.MenuTarget(context)
  if type(context) ~= "table" then return end
  local unit = Plain(context.unit, "string")
  local key, info = UnitTarget(unit)
  if not key then
    if unit and SafeCall(UnitExists, unit) then return end
    key = ContextName(context)
  end
  if not key or GS:IsMe(key) or GS:IsGuildMember(key) then return end
  return key, info
end

function K.FillMenu(root, key, info)
  root:CreateDivider()
  if not K:IsListed(key) then
    root:CreateButton(L.MENU_ADD, function() K:AskNote(key, info) end)
  else
    root:CreateButton(L.MENU_EDIT, function() K:AskNote(key, info) end)
    if K:CanRemove(key) then root:CreateButton(L.MENU_REMOVE, function() K:Unmark(key) end) end
  end
  if not K:Bounty(key) then root:CreateButton(L.LINK_BOUNTY, function() K:SetBounty(key, "", info) end) end
  if K:CanWithdraw(key) then root:CreateButton(L.MENU_WITHDRAW, function() K:WithdrawBounty(key) end) end
end

local function ExtendMenu(_, root, context)
  local key, info = K.MenuTarget(context)
  if key and root and root.CreateButton then K.FillMenu(root, key, info) end
end

if Menu and type(Menu.ModifyMenu) == "function" then
  for _, tag in ipairs(MENU_TAGS) do
    pcall(Menu.ModifyMenu, tag, function(...) GS:Call(ExtendMenu, ...) end)
  end
end
