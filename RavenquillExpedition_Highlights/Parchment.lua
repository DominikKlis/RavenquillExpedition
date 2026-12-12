local ADDON, ns = ...
local GS = RavenquillExpedition
local H = ns.H

H.PARCHMENT_ATLAS = "ui-frame-neutral-cardparchmentwider"
H.PARCHMENT_SLICE = 70
H.PARCHMENT_PAPER = "spellbook-Page-Left-C60-2x"
H.PARCHMENT_PAPER_CROP = { 0.07, 0.95, 0.13, 0.94 }
H.PARCHMENT_RIM_ALPHA = 0.35
H.PARCHMENT = "Interface\\QuestFrame\\QuestBG"
H.PARCHMENT_CROP = { 0.03, 0.54, 0.03, 0.6 }
local VIGNETTE_ALPHA = 0.45

local function FileOK(path)
  if type(GetFileIDFromPath) ~= "function" then return true end
  local ok, id = pcall(GetFileIDFromPath, path)
  return ok and GS.Plain(id) ~= nil
end

local function Region(atlas)
  local info = C_Texture and C_Texture.GetAtlasInfo and GS.SafeCall(C_Texture.GetAtlasInfo, atlas)
  local file = type(info) == "table" and (info.file or info.filename)
  if file and info.width and info.height and info.leftTexCoord then return info, file end
end

function H.PreloadParchment()
  if H.parchmentPreload or not (UIParent and UIParent.CreateTexture) then return end
  H.parchmentPreload = {}
  for _, atlas in ipairs({ H.PARCHMENT_ATLAS, H.PARCHMENT_PAPER }) do
    local tex = UIParent:CreateTexture(nil, "BACKGROUND")
    tex:SetSize(1, 1)
    tex:SetPoint("BOTTOMLEFT", UIParent, "TOPRIGHT")
    GS.SetAtlas(tex, atlas)
    H.parchmentPreload[#H.parchmentPreload + 1] = tex
  end
end

local function CardMask(paper)
  local mask = GS.SafeCall(paper.CreateMaskTexture, paper)
  if mask and GS.SetAtlas(mask, H.PARCHMENT_ATLAS) then return mask end
end

local function MaskedPaper(paper)
  local info, file = Region(H.PARCHMENT_PAPER)
  if not (info and paper.CreateMaskTexture and Region(H.PARCHMENT_ATLAS)) then return end
  local masks = {}
  for i = 1, 9 do
    if i ~= 5 then
      masks[i] = CardMask(paper)
      if not masks[i] then return end
    end
  end
  local pieces = {}
  for i = 1, 9 do
    local tex = paper:CreateTexture(nil, "BACKGROUND", nil, -7)
    tex:SetTexture(file)
    if masks[i] then tex:AddMaskTexture(masks[i]) end
    pieces[i] = tex
  end
  return { pieces = pieces, masks = masks, info = info }
end

local function Cuts(size, edge)
  return { 0, edge, size - edge, size }
end

local function PaperCoords(sheet, w, h, edge)
  local info, crop = sheet.info, H.PARCHMENT_PAPER_CROP
  local du, dv = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
  local u0, u1 = info.leftTexCoord + du * crop[1], info.leftTexCoord + du * crop[2]
  local v0, v1 = info.topTexCoord + dv * crop[3], info.topTexCoord + dv * crop[4]
  local xs, ys = Cuts(w, edge), Cuts(h, edge)
  for i, tex in ipairs(sheet.pieces) do
    local col, row = (i - 1) % 3 + 1, math.floor((i - 1) / 3) + 1
    tex:SetTexCoord(u0 + (u1 - u0) * xs[col] / w, u0 + (u1 - u0) * xs[col + 1] / w,
      v0 + (v1 - v0) * ys[row] / h, v0 + (v1 - v0) * ys[row + 1] / h)
  end
end

local function MaskAxis(band, size, edge, art, margin)
  local stretch = (size - 2 * edge) / (art - 2 * margin)
  if band == 2 then return art * stretch, edge - margin * stretch end
  return art * edge / margin, 0
end

local function PlaceMasks(paper, sheet, w, h, edge)
  local card = Region(H.PARCHMENT_ATLAS)
  local margin = H.PARCHMENT_SLICE
  for i, mask in pairs(sheet.masks) do
    local col, row = (i - 1) % 3 + 1, math.floor((i - 1) / 3) + 1
    local mw, ox = MaskAxis(col, w, edge, card.width, margin)
    local mh, oy = MaskAxis(row, h, edge, card.height, margin)
    local point = (row == 3 and "BOTTOM" or "TOP") .. (col == 3 and "RIGHT" or "LEFT")
    mask:ClearAllPoints()
    mask:SetSize(mw, mh)
    mask:SetPoint(point, paper, point, ox, -oy)
  end
end

function H.FitParchment(paper)
  local p = paper.parchment
  if not (p and p.pieces) then return end
  local edge = GS.ScreenPixels(paper, H.PARCHMENT_SLICE)
  GS.PlaceSlices(p.pieces, paper, edge)
  if not p.sheet then return end
  GS.PlaceSlices(p.rim, paper, edge)
  local w, h = GS.Plain(paper:GetWidth(), "number"), GS.Plain(paper:GetHeight(), "number")
  if not (w and h and w > 2 * edge and h > 2 * edge) then return end
  PaperCoords(p.sheet, w, h, edge)
  PlaceMasks(paper, p.sheet, w, h, edge)
end

local function ApplyFileParchment(tex)
  if not (FileOK(H.PARCHMENT) and tex:SetTexture(H.PARCHMENT) ~= false) then return false end
  local crop = H.PARCHMENT_CROP
  tex:SetTexCoord(crop[1], crop[2], crop[3], crop[4])
  return true
end

local function TornSheet(paper)
  local sheet = MaskedPaper(paper)
  local rim = GS.SliceAtlas(paper, H.PARCHMENT_ATLAS, H.PARCHMENT_SLICE, "BACKGROUND", -6)
  if not rim then return end
  if not sheet then return rim end
  for _, tex in ipairs(rim) do tex:SetAlpha(H.PARCHMENT_RIM_ALPHA) end
  return sheet.pieces, sheet, rim
end

function H.PaperSheet(paper)
  local base = paper:CreateTexture(nil, "BACKGROUND", nil, -8)
  base:SetAllPoints()
  base:SetColorTexture(H.PAPER[1], H.PAPER[2], H.PAPER[3], 1)
  local pieces, sheet, rim = TornSheet(paper)
  local grain = pieces and pieces[5] or paper:CreateTexture(nil, "BACKGROUND", nil, -7)
  local loaded = pieces ~= nil
  if not loaded then
    grain:SetAllPoints()
    loaded = ApplyFileParchment(grain)
    grain:SetShown(loaded)
  end
  base:SetShown(not pieces)
  local vignette = paper:CreateTexture(nil, "BACKGROUND", nil, -6)
  vignette:SetAllPoints()
  local vigLoaded = not pieces and vignette:SetTexture(H.VIGNETTE) ~= false
  if vigLoaded then vignette:SetAlpha(VIGNETTE_ALPHA) end
  vignette:SetShown(vigLoaded)
  paper.parchment = { base = base, texture = grain, pieces = pieces, sheet = sheet, rim = rim, vignette = vignette,
    torn = pieces ~= nil, source = loaded and "texture" or "color" }
  H.FitParchment(paper)
end
