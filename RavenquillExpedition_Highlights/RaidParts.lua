local ADDON, ns = ...
local GS = RavenquillExpedition

local P = {}
ns.RaidParts = P

P.GOLD, P.DIM, P.DARK, P.GREEN = { 1, 0.82, 0 }, { 0.63, 0.63, 0.63 }, { 0.02, 0.016, 0.012 }, { 0.12, 1, 0 }
P.CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16|t"
local BAR = { bg = "Professions-skillbar-bg", frame = "Professions-skillbar-frame",
  fill = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", tint = { 0.29, 0.53, 1 }, inset = 2 }
local HEAD = { left = "Professions-recipe-header-left", middle = "Professions-recipe-header-middle",
  right = "Professions-recipe-header-right", cap = 14, h = 26, ink = { 0.2, 0.13, 0.07 } }
P.HEAD = HEAD

function P.Text(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetJustifyH("LEFT")
  return fs
end

function P.Cell(parent, font, x, w)
  local fs = P.Text(parent, font)
  fs:SetPoint("LEFT", x, 0)
  fs:SetWidth(w)
  fs:SetWordWrap(false)
  return fs
end

function P.Paint(t, c, a) t:SetColorTexture(c[1], c[2], c[3], a or 1) end

function P.Fill(frame, layer, sublevel, c, a)
  local t = frame:CreateTexture(nil, layer, nil, sublevel)
  t:SetAllPoints()
  P.Paint(t, c, a)
  return t
end

local CARD = { atlas = "Profession-overview-Card", edge = 24 }
local ROW = { hover = { atlas = "Professions_Recipe_Hover", alpha = 0.5, color = { 1, 1, 1 }, fallback = 0.07 },
  active = { atlas = "Professions_Recipe_Active", alpha = 1, color = P.GOLD, fallback = 0.14 } }

function P.Card(frame)
  local card = GS.SlicedCard(frame, CARD.atlas, CARD.edge)
  card:SetAllPoints()
  card:SetFrameLevel(math.max(0, (frame:GetFrameLevel() or 1) - 1))
  return card
end

function P.RowArt(frame, layer, kind)
  local art = ROW[kind]
  local t = frame:CreateTexture(nil, layer)
  t:SetAllPoints()
  if GS.SetAtlas(t, art.atlas) then
    t:SetAlpha(art.alpha)
  else
    P.Paint(t, art.color, art.fallback)
    t:SetBlendMode("ADD")
  end
  return t
end

function P.Tip(frame, lines)
  frame:SetScript("OnEnter", function(self)
    local list = GS:Call(lines, self)
    if type(list) ~= "table" or not list[1] then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for i, line in ipairs(list) do
      if i == 1 then GameTooltip:AddLine(line) else GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function BarArt(bar)
  bar.bg = bar:CreateTexture(nil, "BORDER")
  bar.bg:SetAllPoints()
  if not GS.SetAtlas(bar.bg, BAR.bg) then P.Paint(bar.bg, P.DARK) end
  bar.frame = bar:CreateTexture(nil, "ARTWORK", nil, 2)
  bar.frame:SetAllPoints()
  bar.frame:SetShown(GS.SetAtlas(bar.frame, BAR.frame))
end

function P.Bar(parent, w, h)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetSize(w, h)
  bar.inner = w - 2 * BAR.inset
  BarArt(bar)
  bar.fill = bar:CreateTexture(nil, "ARTWORK")
  bar.fill:SetTexture(BAR.fill)
  bar.fill:SetVertexColor(BAR.tint[1], BAR.tint[2], BAR.tint[3])
  bar.fill:SetPoint("TOPLEFT", BAR.inset, -BAR.inset)
  bar.fill:SetPoint("BOTTOMLEFT", BAR.inset, BAR.inset + 1)
  bar.text = P.Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("CENTER", 0, 0)
  return bar
end

function P.ShowBar(bar, n, m)
  bar:SetShown(m > 0)
  if m == 0 then return end
  bar.fill:SetShown(n > 0)
  bar.fill:SetWidth(math.max(1, bar.inner * n / m))
  bar.text:SetText(("%d/%d"):format(n, m))
end

local function HeadArt(head)
  local left, middle, right = head:CreateTexture(nil, "BACKGROUND"), head:CreateTexture(nil, "BACKGROUND"),
    head:CreateTexture(nil, "BACKGROUND")
  local atlas = GS.SetAtlas(left, HEAD.left) and GS.SetAtlas(middle, HEAD.middle) and GS.SetAtlas(right, HEAD.right)
  left:SetPoint("TOPLEFT")
  left:SetSize(HEAD.cap, HEAD.h)
  right:SetPoint("TOPRIGHT")
  right:SetSize(HEAD.cap, HEAD.h)
  middle:SetPoint("TOPLEFT", atlas and HEAD.cap or 0, 0)
  middle:SetPoint("BOTTOMRIGHT", atlas and -HEAD.cap or 0, 0)
  left:SetShown(atlas)
  right:SetShown(atlas)
  if not atlas then P.Paint(middle, HEAD.ink, 0.95) end
end

function P.SectionHead(parent, w, text)
  local head = CreateFrame("Frame", nil, parent)
  head:SetSize(w, HEAD.h)
  HeadArt(head)
  local label = P.Text(head, "GameFontNormal")
  label:SetPoint("LEFT", HEAD.cap, 0)
  label:SetText(text)
  head.side = P.Text(head, "GameFontDisableSmall")
  head.side:SetPoint("RIGHT", -HEAD.cap, 0)
  head.side:SetJustifyH("RIGHT")
  return head, label
end

local CARD_ART = { file = 174 / 256, h = 96 / 128, ratio = 96 / 174, edge = { 0.36, 0.29, 0.16 },
  top = { share = 0.34, alpha = 0.65 }, bottom = { share = 0.54, alpha = 0.85 }, blank = "groupfinder-background", dim = 0.55 }
P.CARD_RATIO = CARD_ART.ratio

local function Fade(t, bottom, top)
  if not (t.SetGradient and CreateColor) then return end
  t:SetGradient("VERTICAL", CreateColor(0, 0, 0, bottom), CreateColor(0, 0, 0, top))
end

local function Shade(frame, point, y, h)
  local t = frame:CreateTexture(nil, "ARTWORK")
  t:SetColorTexture(0, 0, 0, 1)
  t:SetPoint(point .. "LEFT", 1, y)
  t:SetPoint(point .. "RIGHT", -1, y)
  t:SetHeight(h)
  return t
end

function P.RaidCard(frame, h)
  frame.edge = P.Fill(frame, "BACKGROUND", -1, CARD_ART.edge)
  frame.art = frame:CreateTexture(nil, "BACKGROUND")
  frame.art:SetPoint("TOPLEFT", 1, -1)
  frame.art:SetPoint("BOTTOMRIGHT", -1, 1)
  Fade(Shade(frame, "TOP", -1, math.floor(h * CARD_ART.top.share + 0.5)), 0, CARD_ART.top.alpha)
  Fade(Shade(frame, "BOTTOM", 1, math.floor(h * CARD_ART.bottom.share + 0.5)), CARD_ART.bottom.alpha, 0)
  local glow = P.Fill(frame, "HIGHLIGHT", 0, { 1, 1, 1 }, 0.08)
  glow:SetBlendMode("ADD")
end

local function BlankArt(t, w, h)
  local info = C_Texture and C_Texture.GetAtlasInfo and GS.SafeCall(C_Texture.GetAtlasInfo, CARD_ART.blank)
  local file = type(info) == "table" and (info.file or info.filename)
  if not file then return P.Paint(t, P.DARK) end
  t:SetTexture(file)
  local l, r, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
  local keep = math.min(1, (h / w) * (info.width / info.height))
  local cut = (bottom - top) * (1 - keep) / 2
  t:SetTexCoord(l, r, top + cut, bottom - cut)
  t:SetVertexColor(CARD_ART.dim, CARD_ART.dim, CARD_ART.dim)
end

function P.ShowRaidCard(frame, file, goal, w, h)
  if file then
    frame.art:SetTexture(file)
    frame.art:SetTexCoord(0, CARD_ART.file, 0, CARD_ART.h)
    frame.art:SetVertexColor(1, 1, 1)
  else
    BlankArt(frame.art, w, h)
  end
  local c = goal and P.GOLD or CARD_ART.edge
  frame.edge:SetColorTexture(c[1], c[2], c[3], 1)
  frame.isGoal = goal and true or false
end

local STEP = { h = 31, bar = 15, inset = 8, bgOut = 2, bgCap = { 29, 18 }, cap = { 35, 31 }, tick = { 17, 31 },
  spark = { 8, 32 }, fill = "widgetstatusbar-fill-yellow", ink = { 1, 0.82, 0 } }

local function Art(parent, layer, sub, atlas, w, h)
  local t = parent:CreateTexture(nil, layer, nil, sub)
  local ok = GS.SetAtlas(t, atlas)
  if w then t:SetSize(w, h) end
  return t, ok
end

local function StepBorder(bar)
  local l = Art(bar, "ARTWORK", 2, "widgetstatusbar-borderleft", STEP.cap[1], STEP.cap[2])
  l:SetPoint("LEFT", -STEP.inset, 0)
  local r = Art(bar, "ARTWORK", 2, "widgetstatusbar-borderright", STEP.cap[1], STEP.cap[2])
  r:SetPoint("RIGHT", STEP.inset, 0)
  local c = Art(bar, "ARTWORK", 2, "widgetstatusbar-bordercenter")
  c:SetPoint("TOPLEFT", l, "TOPRIGHT")
  c:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
end

local function StepBack(bar)
  local l, ok = Art(bar, "BACKGROUND", 0, "widgetstatusbar-bgleft", STEP.bgCap[1], STEP.bgCap[2])
  l:SetPoint("LEFT", -STEP.bgOut, 0)
  local r = Art(bar, "BACKGROUND", 0, "widgetstatusbar-bgright", STEP.bgCap[1], STEP.bgCap[2])
  r:SetPoint("RIGHT", STEP.bgOut, 0)
  local c = Art(bar, "BACKGROUND", 0, "widgetstatusbar-bgcenter")
  c:SetPoint("TOPLEFT", l, "TOPRIGHT")
  c:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
  if not ok then P.Fill(bar, "BACKGROUND", -1, P.DARK) end
end

function P.StepBar(parent, w)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(w, STEP.h)
  local bar = CreateFrame("Frame", nil, holder)
  bar:SetSize(w - 2 * STEP.inset, STEP.bar)
  bar:SetPoint("LEFT", STEP.inset, 0)
  StepBack(bar)
  local fill, ok = Art(bar, "BORDER", 0, STEP.fill)
  if not ok then P.Paint(fill, STEP.ink) end
  fill:SetPoint("TOPLEFT")
  fill:SetPoint("BOTTOMLEFT")
  StepBorder(bar)
  local spark = Art(bar, "ARTWORK", 3, "widgetstatusbar-spark", STEP.spark[1], STEP.spark[2])
  spark:SetBlendMode("ADD")
  holder.bar, holder.fill, holder.spark, holder.ticks = bar, fill, spark, {}
  holder.barW, holder.barH = w - 2 * STEP.inset, STEP.bar
  holder.text = P.Text(bar, "GameFontHighlightSmall")
  holder.text:SetPoint("CENTER", 0, 0)
  return holder
end

local function Tick(holder, i)
  local t = holder.ticks[i]
  if not t then
    t = Art(holder.bar, "OVERLAY", 0, "widgetstatusbar-bordertick", STEP.tick[1], STEP.tick[2])
    holder.ticks[i] = t
  end
  return t
end

function P.ShowStepBar(holder, n, m)
  holder:SetShown(m > 0)
  if m == 0 then return end
  local w = holder.barW
  local x = math.floor(w * n / m + 0.5)
  holder.fill:SetShown(n > 0)
  holder.fill:SetWidth(math.max(1, x))
  holder.spark:SetShown(n > 0 and n < m)
  holder.spark:ClearAllPoints()
  holder.spark:SetPoint("CENTER", holder.bar, "LEFT", x, 0)
  for i = 1, math.max(m - 1, #holder.ticks) do
    local t = Tick(holder, i)
    t:SetShown(i < m)
    t:ClearAllPoints()
    t:SetPoint("CENTER", holder.bar, "LEFT", math.floor(w * i / m + 0.5), 0)
  end
  holder.text:SetText(("%d / %d"):format(n, m))
end
