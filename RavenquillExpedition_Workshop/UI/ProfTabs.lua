local ADDON, ns = ...
local GCA, L = ns.GCA, ns.L
local UI = GCA.UI
local P = UI.P
local ProfName = P.ProfName

UI.OVERVIEW_TAB, UI.ALL_TAB = "overview", "all"
UI.commissionTab = UI.OVERVIEW_TAB

function UI.CommissionTabs()
  local tabs = {
    { id = UI.OVERVIEW_TAB, icon = "Interface\\Icons\\INV_Misc_Book_09", label = "COMMISSION_TAB_OVERVIEW" },
    { id = UI.ALL_TAB, icon = "Interface\\Icons\\INV_Misc_Note_01", label = "COMMISSION_TAB_ALL" },
  }
  for _, p in ipairs(GCA.PROFESSIONS) do tabs[#tabs + 1] = { id = p.key, icon = p.icon, prof = p.key } end
  return tabs
end

local function TabName(def)
  return def.prof and ProfName(def.prof) or L[def.label]
end

local function HasProf(entry, prof)
  for _, p in ipairs(entry.profs or {}) do
    if p.prof == prof then return p end
  end
end
UI.CrafterProf = HasProf

local function IsProfTab(tab) return GCA.PROF_BY_KEY[tab] ~= nil end

function UI.TabRoster(roster, tab)
  if not IsProfTab(tab) then return roster end
  local out = {}
  for _, e in ipairs(roster) do
    if HasProf(e, tab) then out[#out + 1] = e end
  end
  return out
end

function UI.TabRecipes(rows, tab)
  if not IsProfTab(tab) then return rows end
  local out = {}
  for _, r in ipairs(rows) do
    if r.prof == tab then out[#out + 1] = r end
  end
  return out
end

function UI.TabCounts(roster)
  local counts = { [UI.OVERVIEW_TAB] = #roster, [UI.ALL_TAB] = #roster }
  for _, p in ipairs(GCA.PROFESSIONS) do counts[p.key] = #UI.TabRoster(roster, p.key) end
  return counts
end

function UI:SelectCommissionTab(tab)
  UI.commissionTab = tab
  UI.crafterSel, UI.crafterCollapsed = nil, UI.AllCollapsed()
  self:RefreshCrafters()
end

local function TabTip(b)
  local n = b.count or 0
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  GameTooltip:SetText(TabName(b.def), 1, 0.82, 0)
  local line
  if n == 0 then
    line = b.def.prof and L.COMMISSION_TAB_NOBODY or L.ENTRY_CRAFTERS_NONE
  else
    line = n == 1 and L.ENTRY_CRAFTERS_1 or string.format(L.ENTRY_CRAFTERS, n)
  end
  GameTooltip:AddLine(line, 1, 1, 1, true)
  GameTooltip:Show()
end

local function NewTab(holder, prev, def)
  local b = RavenquillExpedition.SideTab(holder, prev, function(self) UI:SelectCommissionTab(self.def.id) end)
  b.def, b.title = def, TabName(def)
  b.icon:SetTexture(def.icon)
  P.SetTip(b, "commission tab", TabTip)
  b:SetScript("OnLeave", GameTooltip_Hide)
  return b
end

function UI.CreateProfTabs(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetAllPoints(parent)
  holder.tabs = {}
  local prev
  for i, def in ipairs(UI.CommissionTabs()) do
    prev = NewTab(holder, prev, def)
    holder.tabs[i] = prev
  end
  return holder
end

local function PaintTab(b, count, current)
  local usable = count > 0 or not b.def.prof
  b.count = count
  b:SetEnabled(usable)
  b.icon:SetDesaturated(not usable)
  b.icon:SetAlpha(usable and 1 or 0.5)
  b.selected:SetShown(b.def.id == current)
end

function UI:PaintProfTabs(roster)
  local counts = UI.TabCounts(roster)
  if (counts[UI.commissionTab] or 0) == 0 and IsProfTab(UI.commissionTab) then UI.commissionTab = UI.OVERVIEW_TAB end
  for _, b in ipairs(self.profTabs and self.profTabs.tabs or {}) do PaintTab(b, counts[b.def.id] or 0, UI.commissionTab) end
end
