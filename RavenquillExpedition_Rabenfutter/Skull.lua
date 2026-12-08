local ADDON, ns = ...
local K = ns.K
local GS = RavenquillExpedition
local SafeCall, Plain = GS.SafeCall, GS.Plain

local Skull = { TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcons", COORDS = { 0.75, 1, 0.25, 0.5 },
  PLATE_SIZE = 22, TARGET_SIZE = 26, PLATE_LIFT = 4, LEVEL_ABOVE = 10, byPlate = {}, byUnit = {}, watched = {} }
K.skull = Skull

local function NewMark(parent, size)
  local mark = CreateFrame("Frame", nil, parent)
  mark:SetSize(size, size)
  local icon = mark:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexture(Skull.TEXTURE)
  icon:SetTexCoord(unpack(Skull.COORDS))
  mark.icon = icon
  mark:Hide()
  return mark
end

local function Why(msg) GS:Trace("rf.skull", msg) end

function Skull.Wanted(unit)
  if not K.settings.skull then return false end
  if not GS.Bool(SafeCall(UnitIsPlayer, unit)) then return false end
  local key = GS:UnitKey(unit)
  local wanted = key ~= nil and not GS:IsMe(key) and K:IsListed(key)
  Why(("%s: player %s, listed %s"):format(unit, tostring(key), tostring(wanted)))
  return wanted
end

local function PlateMark(plate)
  local mark = Skull.byPlate[plate]
  if mark then return mark end
  mark = NewMark(plate, Skull.PLATE_SIZE)
  Skull.byPlate[plate] = mark
  return mark
end

function Skull.Rect(frame)
  local left, bottom, width, height = SafeCall(frame.GetRect, frame)
  if not left then return "nowhere" end
  return ("%d,%d %dx%d"):format(left, bottom, width, height)
end

function Skull.Place(plate, mark)
  local inner = plate.UnitFrame
  local bar = inner and (inner.HealthBarsContainer or inner.healthBar)
  mark:ClearAllPoints()
  if bar then
    mark:SetPoint("RIGHT", bar, "LEFT")
  else
    mark:SetPoint("BOTTOM", plate, "TOP", 0, Skull.PLATE_LIFT)
  end
  if inner then mark:SetFrameLevel((SafeCall(inner.GetFrameLevel, inner) or 0) + Skull.LEVEL_ABOVE) end
  if mark:IsShown() then
    Why(("skull placed, health bar %s, alpha %s, skull at %s, bar at %s"):format(tostring(bar ~= nil),
      tostring(SafeCall(mark.GetEffectiveAlpha, mark)), Skull.Rect(mark), bar and Skull.Rect(bar) or "-"))
  end
end

function Skull.WatchLook(plate)
  local inner = plate.UnitFrame
  local bar = inner and (inner.HealthBarsContainer or inner.healthBar)
  if not bar or Skull.watched[bar] then return end
  Skull.watched[bar] = true
  local function Note(state)
    local mark = Skull.byPlate[plate]
    if mark and mark:IsShown() then Why(("health bar %s while the skull shows: skull at %s"):format(state, Skull.Rect(mark))) end
  end
  bar:HookScript("OnHide", function() Note("hidden") end)
  bar:HookScript("OnShow", function() Note("shown") end)
end

function Skull.PlateAdded(unit)
  local plate = C_NamePlate and SafeCall(C_NamePlate.GetNamePlateForUnit, unit)
  if type(plate) ~= "table" then return Why(unit .. ": the game hands out no nameplate frame") end
  local mark = PlateMark(plate)
  Skull.byUnit[unit] = mark
  mark:SetShown(Skull.Wanted(unit))
  Skull.Place(plate, mark)
  Skull.WatchLook(plate)
  K:After(0, function() Skull.Place(plate, mark) end)
end

function Skull.PlateRemoved(unit)
  local mark = Skull.byUnit[unit]
  Why(("%s: nameplate removed (%s), skull was %s"):format(unit, tostring(GS:UnitKey(unit)), mark and mark:IsShown() and "shown" or "off"))
  if mark then mark:Hide() end
  Skull.byUnit[unit] = nil
end

local function TargetMark()
  if Skull.target ~= nil then return Skull.target end
  local frame = TargetFrame
  if type(frame) ~= "table" then
    Skull.target = false
    return false
  end
  local content = frame.TargetFrameContent
  local container = frame.TargetFrameContainer
  local portrait = (container and container.Portrait) or frame.portrait or frame
  Skull.target = NewMark(content and content.TargetFrameContentContextual or frame, Skull.TARGET_SIZE)
  Skull.target:SetPoint("CENTER", portrait, "TOP")
  return Skull.target
end

function Skull.UpdateTarget()
  local mark = TargetMark()
  if not mark then return Why("no TargetFrame") end
  local raidMarker = Plain(SafeCall(GetRaidTargetIndex, "target"), "number")
  mark:SetShown(Skull.Wanted("target") and not raidMarker)
  if mark:IsShown() then
    Why(("target: skull shown, raid marker %s, visible %s"):format(tostring(raidMarker), tostring(mark:IsVisible())))
  end
end

function Skull.Refresh()
  for unit, mark in pairs(Skull.byUnit) do mark:SetShown(Skull.Wanted(unit)) end
  Skull.UpdateTarget()
end

function K:OnEntryChanged() Skull.Refresh() end

function K:OnOptionChanged(key)
  if key == "skull" then Skull.Refresh() end
end

ns.On("NAME_PLATE_UNIT_ADDED", Skull.PlateAdded)
ns.On("NAME_PLATE_UNIT_REMOVED", Skull.PlateRemoved)
ns.On("PLAYER_TARGET_CHANGED", Skull.UpdateTarget)
ns.On("RAID_TARGET_UPDATE", Skull.UpdateTarget)
ns.On("UNIT_NAME_UPDATE", function(unit)
  if unit == "target" then return Skull.UpdateTarget() end
  local mark = Skull.byUnit[unit]
  if mark then mark:SetShown(Skull.Wanted(unit)) end
end)
