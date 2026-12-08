local ADDON, ns = ...
local K = ns.K
local GS = RavenquillExpedition
local SafeCall, Plain = GS.SafeCall, GS.Plain

local Skull = { TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcons", COORDS = { 0.75, 1, 0.25, 0.5 },
  PLATE_SIZE = 22, TARGET_SIZE = 26, PLATE_LIFT = 4, byPlate = {}, byUnit = {} }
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

function Skull.Wanted(unit)
  if not K.settings.skull then return false end
  if not GS.Bool(SafeCall(UnitIsPlayer, unit)) then return false end
  local key = GS:UnitKey(unit)
  return key ~= nil and not GS:IsMe(key) and K:IsListed(key)
end

local function PlateMark(plate)
  local mark = Skull.byPlate[plate]
  if mark then return mark end
  local frame = plate.UnitFrame or plate
  mark = NewMark(frame, Skull.PLATE_SIZE)
  local slot = frame.RaidTargetFrame
  if slot then
    mark:SetPoint("CENTER", slot, "CENTER")
  else
    mark:SetPoint("BOTTOM", frame, "TOP", 0, Skull.PLATE_LIFT)
  end
  Skull.byPlate[plate] = mark
  return mark
end

function Skull.PlateAdded(unit)
  local plate = C_NamePlate and SafeCall(C_NamePlate.GetNamePlateForUnit, unit)
  if type(plate) ~= "table" then return end
  local mark = PlateMark(plate)
  Skull.byUnit[unit] = mark
  mark:SetShown(Skull.Wanted(unit))
end

function Skull.PlateRemoved(unit)
  local mark = Skull.byUnit[unit]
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
  if not mark then return end
  local raidMarker = Plain(SafeCall(GetRaidTargetIndex, "target"), "number")
  mark:SetShown(Skull.Wanted("target") and not raidMarker)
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
