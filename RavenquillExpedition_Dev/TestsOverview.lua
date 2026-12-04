local ADDON, ns = ...
local RQ = RavenquillExpedition
local Dev = ns.Dev

local SHARED_ATLASES = { "Profession-overview-Card", "Profession-ProgressBar-BG", "Profession-ProgressBar-frame", "Professions-Slot-Frame",
  "common-sidetab", "common-sidetab-selected", "common-sidetab-hover", "common-sidetab-mask" }
local FILES = { "Interface\\FriendsFrame\\StatusIcon-Online", "Interface\\FriendsFrame\\StatusIcon-Offline",
  "Interface\\Buttons\\ButtonHilight-Square", "Interface\\Icons\\INV_Misc_Book_09", "Interface\\Icons\\INV_Misc_Note_01" }

local function AtlasLine(name)
  local ok, info = pcall(C_Texture.GetAtlasInfo, name)
  if not (ok and type(info) == "table") then return false, name .. ": missing" end
  return true, ("%s: %sx%s, tex %.3f-%.3f x %.3f-%.3f"):format(name, tostring(info.width), tostring(info.height),
    info.leftTexCoord or 0, info.rightTexCoord or 1, info.topTexCoord or 0, info.bottomTexCoord or 1)
end

local function OverviewAtlases(UI, gca)
  local names = {}
  for _, n in ipairs(SHARED_ATLASES) do names[#names + 1] = n end
  for _, p in ipairs(gca.PROFESSIONS) do
    names[#names + 1] = UI.OverviewCardAtlas(p.key)
    names[#names + 1] = UI.OverviewFillAtlas(p.key)
    names[#names + 1] = UI.RANKBAR.flare .. p.key
  end
  return names
end

local function ReportArt(t, UI, gca)
  for _, name in ipairs(OverviewAtlases(UI, gca)) do
    local found, line = AtlasLine(name)
    t:ok(found, line)
  end
  for _, path in ipairs(FILES) do
    local ok, id = pcall(GetFileIDFromPath, path)
    t:ok(ok and id ~= nil, ("%s: file id %s"):format(path, tostring(ok and id)))
  end
end

local function BarLine(bar)
  local clipW = bar.clip and bar.clip:GetWidth() or 0
  local playing = bar.anim and bar.anim:IsPlaying() and "playing" or "still"
  return ("bar %s, fill %.0f of %.0f px, %s"):format(tostring(bar.barKind), clipW, bar.track:GetWidth() or 0, playing)
end

local function ReportWarm(t, UI)
  local textures = UI.rankWarm and UI.rankWarm.textures or {}
  local loaded = 0
  for _, tex in ipairs(textures) do
    if tex.IsObjectLoaded and tex:IsObjectLoaded() then loaded = loaded + 1 end
  end
  t:ok(#textures > 0, ("rank bar textures preloaded at login: %d, loaded: %d"):format(#textures, loaded))
end

local function ReportCards(t, UI)
  for _, card in ipairs(UI.overviewPage.cards) do
    t:note(("%s: '%s', %d shown, %s, art %s, %s"):format(card.prof, tostring(card.bar.text:GetText()), #(card.shown or {}),
      card.moreCount > 0 and ("+" .. card.moreCount) or "no more", card.bg.GetAtlas and card.bg:GetAtlas() or "fallback", BarLine(card.bar)))
  end
end

local function EnabledProfTab(UI)
  for _, b in ipairs(UI.profTabs.tabs) do
    if b.def.prof and b:IsEnabled() then return b end
  end
end

local function CheckSwitch(t, UI)
  local tab = EnabledProfTab(UI)
  if not tab then t:note("nobody shares a profession yet: no profession tab to switch to") return end
  tab:Click()
  t:ok(UI.commissionTab == tab.def.id and UI.crafterInset:IsShown() and not UI.overviewPage:IsShown(),
    ("the %s tab shows its crafters (%d) and hides the overview"):format(tab.def.id, #(UI.crafterList.data or {}) - 1))
  UI.profTabs.tabs[1]:Click()
  t:ok(UI.commissionTab == UI.OVERVIEW_TAB and UI.overviewPage:IsShown(), "the Overview tab brings the cards back")
end

Dev:Register("craft.overview", function(t)
  local gca = RQ:GetModule("Craft")
  if not (gca and gca.db and gca.UI) then t:note("Workshop not loaded") t:done() return end
  if InCombatLockdown() then t:note("in combat: skipped") t:done() return end
  local UI = gca.UI
  ReportArt(t, UI, gca)
  local f = rawget(_G, "RavenquillExpeditionCraftFrame")
  local wasShown = f and f:IsShown()
  if not wasShown then gca:Open() end
  UI:SetView("commission")
  t:ok(UI.profTabs and UI.profTabs:IsVisible() and #UI.profTabs.tabs == 2 + #gca.PROFESSIONS,
    ("side tabs built and shown: %d"):format(UI.profTabs and #UI.profTabs.tabs or 0))
  t:ok(UI.overviewPage and #UI.overviewPage.cards == #gca.PROFESSIONS, ("overview cards built: %d"):format(#UI.overviewPage.cards))
  t:ok(UI.commissionTab == UI.OVERVIEW_TAB and UI.overviewPage:IsShown(), "the commission view opens on the overview")
  local disabled = {}
  for _, b in ipairs(UI.profTabs.tabs) do
    if not b:IsEnabled() then disabled[#disabled + 1] = b.def.id end
  end
  t:note("disabled tabs: " .. (disabled[1] and table.concat(disabled, ", ") or "none"))
  ReportWarm(t, UI)
  ReportCards(t, UI)
  CheckSwitch(t, UI)
  if not wasShown then rawget(_G, "RavenquillExpeditionCraftFrame"):Hide() end
  t:done()
end, 20)

local PROBE_STEP, PROBE_END = 0.1, 3

local function FrameOf(bar)
  local ulx, uly, _, _, _, _, lrx, lry = bar.fill:GetTexCoord()
  if not ulx then return "?" end
  return ("tex %.3f,%.3f-%.3f,%.3f"):format(ulx, uly, lrx, lry)
end

local function ProbeLine(at, card)
  local bar = card.bar
  local playing = bar.anim and bar.anim:IsPlaying() and "playing" or "still"
  return ("%.1fs %s: %s, shown %s, alpha %.2f, fill %.0fx%.0f, clip %.0f, %s"):format(at, card.prof, playing,
    tostring(bar.fill:IsVisible()), bar.fill:GetAlpha(), bar.fill:GetWidth() or 0, bar.fill:GetHeight() or 0,
    bar.clip and bar.clip:GetWidth() or 0, FrameOf(bar))
end

local function ProbeCards(UI)
  local out = {}
  for _, card in ipairs(UI.overviewPage.cards) do
    if card.prof == "Leatherworking" or card.prof == "Blacksmithing" then out[#out + 1] = card end
  end
  return out
end

Dev:Register("craft.rankbar", function(t)
  local gca = RQ:GetModule("Craft")
  if not (gca and gca.db and gca.UI) then t:note("Workshop not loaded") t:done() return end
  if InCombatLockdown() then t:note("in combat: skipped") t:done() return end
  local UI = gca.UI
  gca:Open()
  UI:SetView("commission")
  local tab = EnabledProfTab(UI)
  if tab then tab:Click() end
  local clickAt = debugprofilestop()
  UI.profTabs.tabs[1]:Click()
  t:note(("opening the overview ran %.1f ms of Lua"):format(debugprofilestop() - clickAt))
  local cards = ProbeCards(UI)
  local start, last, worst = GetTime(), GetTime(), 0
  local function Sample()
    local now = GetTime()
    local at = now - start
    worst = math.max(worst, now - last)
    last = now
    for _, card in ipairs(cards) do t:note(ProbeLine(at, card)) end
    if at < PROBE_END then return t:after(PROBE_STEP, Sample) end
    t:ok(#cards > 0, ("sampled %d bars for %.1f s, longest gap %.0f ms"):format(#cards, at, worst * 1000))
    t:done()
  end
  Sample()
end, 15)
