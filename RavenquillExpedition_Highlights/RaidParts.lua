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
