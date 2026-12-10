local _, ns = ...
local GS = RavenquillExpedition
local H = ns.H

local VIGNETTE_ALPHA = 0.45
local RIM = { scale = 0.4, inset = 40, overlap = 1, stretch = 2, pieces = {
  { atlas = "parchmentpopup-topleft", point = "TOPLEFT" },
  { atlas = "parchmentpopup-topright", point = "TOPRIGHT" },
  { atlas = "parchmentpopup-bottomleft", point = "BOTTOMLEFT" },
  { atlas = "parchmentpopup-bottomright", point = "BOTTOMRIGHT" },
  { atlas = "parchmentpopup-top", point = "TOPLEFT", along = { 1, 0 } },
  { atlas = "parchmentpopup-bottom", point = "BOTTOMLEFT", along = { 1, 0 } },
  { atlas = "parchmentpopup-left", point = "TOPLEFT", along = { 0, -1 } },
  { atlas = "parchmentpopup-right", point = "TOPRIGHT", along = { 0, -1 } },
} }

local function FileOK(path)
  if type(GetFileIDFromPath) ~= "function" then return true end
  local ok, id = pcall(GetFileIDFromPath, path)
  return ok and GS.Plain(id) ~= nil
end

local function ApplyAtlasParchment(tex)
  for _, source in ipairs(H.PARCHMENT_ATLASES) do
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(source[1])
    if type(info) == "table" and GS.SetAtlas(tex, source[1]) then
      local l, r, t, b, crop = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord, source.crop
      if crop and l and r and t and b then
        tex:SetTexCoord(l + (r - l) * crop[1], l + (r - l) * crop[2], t + (b - t) * crop[3], t + (b - t) * crop[4])
      end
      return true
    end
  end
  return false
end

local function ApplyFileParchment(tex)
  if not (FileOK(H.PARCHMENT) and tex:SetTexture(H.PARCHMENT) ~= false) then return false end
  local crop = H.PARCHMENT_CROP
  tex:SetTexCoord(crop[1], crop[2], crop[3], crop[4])
  return true
end

local function RimAvailable()
  if not (C_Texture and C_Texture.GetAtlasInfo) then return false end
  for _, piece in ipairs(RIM.pieces) do
    local info = C_Texture.GetAtlasInfo(piece.atlas)
    if type(info) ~= "table" then return false end
  end
  return true
end

local function RimTexture(paper, piece)
  local info = C_Texture.GetAtlasInfo(piece.atlas)
  local t = paper:CreateTexture(nil, "BACKGROUND", nil, -5)
  GS.SetAtlas(t, piece.atlas)
  local w, h = (GS.Plain(info.width, "number") or 0) * RIM.scale, (GS.Plain(info.height, "number") or 0) * RIM.scale
  t:SetSize(w, h)
  return t, w, h
end

local function TornRim(paper)
  local rim = { edges = {} }
  for _, piece in ipairs(RIM.pieces) do
    local t, w, h = RimTexture(paper, piece)
    if piece.along then
      rim.edges[#rim.edges + 1] = { piece = piece, w = w, h = h, across = piece.along[1] ~= 0, tiles = { t } }
    else
      t:SetPoint(piece.point, paper, piece.point, 0, 0)
      rim.span = w
    end
  end
  return rim
end

local function LayEdge(paper, span, edge, length)
  local piece = edge.piece
  local count = math.max(1, math.floor(length / ((edge.across and edge.w or edge.h) * RIM.stretch) + 0.5))
  local step = length / count
  for i = 1, math.max(count, #edge.tiles) do
    local t = edge.tiles[i] or RimTexture(paper, piece)
    edge.tiles[i] = t
    local at = span + (i - 1) * step
    t:ClearAllPoints()
    t:SetPoint(piece.point, paper, piece.point, piece.along[1] * at, piece.along[2] * at)
    if edge.across then t:SetSize(step + RIM.overlap, edge.h) else t:SetSize(edge.w, step + RIM.overlap) end
    t:SetShown(i <= count)
  end
end

function H.LayRim(paper)
  local rim = paper.parchment and paper.parchment.rim
  if not rim then return end
  local w, h = GS.Plain(paper:GetWidth(), "number") or 0, GS.Plain(paper:GetHeight(), "number") or 0
  for _, edge in ipairs(rim.edges) do LayEdge(paper, rim.span, edge, (edge.across and w or h) - 2 * rim.span) end
end

local function Fill(paper, tex, inset)
  tex:SetPoint("TOPLEFT", paper, "TOPLEFT", inset, -inset)
  tex:SetPoint("BOTTOMRIGHT", paper, "BOTTOMRIGHT", -inset, inset)
end

function H.PaperSheet(paper)
  local rim = RimAvailable()
  local inset = rim and RIM.inset * RIM.scale or 0
  local base = paper:CreateTexture(nil, "BACKGROUND", nil, -8)
  Fill(paper, base, inset)
  base:SetColorTexture(H.PAPER[1], H.PAPER[2], H.PAPER[3], 1)
  local grain = paper:CreateTexture(nil, "BACKGROUND", nil, -7)
  Fill(paper, grain, inset)
  local loaded = ApplyAtlasParchment(grain) or ApplyFileParchment(grain)
  grain:SetShown(loaded)
  local vignette = paper:CreateTexture(nil, "BACKGROUND", nil, -6)
  Fill(paper, vignette, inset)
  local vigLoaded = vignette:SetTexture(H.VIGNETTE) ~= false
  if vigLoaded then vignette:SetAlpha(VIGNETTE_ALPHA) end
  vignette:SetShown(vigLoaded)
  paper.parchment = { base = base, texture = grain, vignette = vignette, source = loaded and "texture" or "color",
    rim = rim and TornRim(paper) or nil }
  H.LayRim(paper)
end
