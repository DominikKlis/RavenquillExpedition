local H = dofile((arg[0]:gsub("[^/\\]*$", "")) .. "uikit.lua")
local env, GCA, check, section, advance = H.env, H.GCA, H.check, H.section, H.advance
local plain, captureTip, tipText = H.plain, H.captureTip, H.tipText
H.lateGlobals()

local roster = { { "Alice Wren", "MAGE", true }, { "Bob Marsh", "WARRIOR", false }, { "Cora Vale", "HUNTER", true },
  { "Dan Reed", "PRIEST", true }, { "Eve Lark", "ROGUE", false }, { "Finn Moss", "DRUID", true } }
env.GetNumGuildMembers = function() return #roster end
env.GetGuildRosterInfo = function(i)
  local r = roster[i]
  if r then return r[1], "Member", 1, 40, r[2], "Zone", "", "", r[3], 0, r[2] end
end
GCA.RQ:ReadRoster()
GCA.RequestCrafters = function() end

GCA:StoreCrafter("Alice Wren", 100, { Leatherworking = { rank = 300, ids = { 3762, 2160, 10656 } }, Enchanting = { rank = 225, ids = { 7779 } } })
GCA:StoreCrafter("Bob Marsh", 100, { Leatherworking = { rank = 250, ids = { 3762, 2153 } } })
GCA:StoreCrafter("Cora Vale", 100, { Tailoring = { rank = 120, ids = { 9999999 } }, Engineering = { rank = 200, ids = { 9999998 } } })
GCA:StoreCrafter("Dan Reed", 100, { Leatherworking = { rank = 280, ids = { 3762 } }, Engineering = { rank = 275, ids = { 20222, 9999998 } } })
GCA:StoreCrafter("Eve Lark", 100, { Leatherworking = { rank = 150, ids = { 3762 } }, Engineering = { rank = 100, ids = { 9999998 } } })
GCA:StoreCrafter("Finn Moss", 100, { Leatherworking = { rank = 200, ids = { 3762 } }, Engineering = { rank = 50, ids = { 9999998 } } })
advance(1)

env.CreateColor = env.CreateColor or function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
local atlasInfo = env.C_Texture.GetAtlasInfo
env.C_Texture.GetAtlasInfo = function(name)
  if name == "Skillbar_Fill_Flipbook_Enchanting" then
    return { width = 1712, height = 1258, file = 1, leftTexCoord = 0, rightTexCoord = 0.836, topTexCoord = 0, bottomTexCoord = 0.615 }
  end
  if tostring(name):match("^Profession%-overview%-[Cc]ard") then return { width = 420, height = 140, file = 2 } end
  if tostring(name):match("^Skillbar_") then
    return { width = 1712, height = 1020, file = 1, leftTexCoord = 0, rightTexCoord = 0.836, topTexCoord = 0, bottomTexCoord = 0.499 }
  end
  return atlasInfo(name)
end

local UIx = GCA.UI
local function open()
  UIx.frame = nil
  UIx:Toggle(); advance(1)
  UIx = GCA.UI
  UIx.tabs[2]._scripts.OnClick(UIx.tabs[2])
end
local function tabOf(id)
  for _, b in ipairs(UIx.profTabs.tabs) do
    if b.def.id == id then return b end
  end
end
local function cardOf(prof)
  for _, c in ipairs(UIx.overviewPage.cards) do
    if c.prof == prof then return c end
  end
end
local function rowNames(card)
  local out = {}
  for _, row in ipairs(card.rows) do
    if row.name._text ~= "" then out[#out + 1] = row.name._text .. "=" .. row.rank._text end
  end
  return table.concat(out, ",")
end
local function crafterKeys()
  local out = {}
  for _, d in ipairs(UIx.crafterList.data or {}) do
    if d.rowKind == nil then out[#out + 1] = d.key end
  end
  return table.concat(out, ",")
end

section("The commission view opens on the overview, with side tabs on the window's right edge")
open()
check(UIx.view == "commission" and UIx.crafterView._shown, "the 'Get crafted' tab shows the commission view")
check(UIx.commissionTab == "overview" and UIx.overviewPage._shown and not UIx.crafterInset._shown and not UIx.crafterDetail._shown,
  "the overview replaces the crafter list and the recipe panel")
local ids = {}
for i, b in ipairs(UIx.profTabs.tabs) do ids[i] = b.def.id end
check(table.concat(ids, ",") == "overview,all,Leatherworking,Blacksmithing,Tailoring,Engineering,Enchanting,Alchemy,Cooking,FirstAid",
  "tabs: Overview, All, then every profession in order: " .. table.concat(ids, ","))
check(UIx.profTabs:IsVisible() and tabOf("overview").selected._shown and not tabOf("all").selected._shown,
  "the tabs are visible and Overview is selected")
check(tabOf("overview").icon._tex == "Interface\\Icons\\INV_Misc_Book_09" and tabOf("all").icon._tex == "Interface\\Icons\\INV_Misc_Note_01"
  and tabOf("Cooking").icon._tex == "Interface\\Icons\\INV_Misc_Food_15", "tab icons: book, note, the profession icons")

section("A profession tab is disabled exactly when no guildmate has it")
local disabled = {}
for _, b in ipairs(UIx.profTabs.tabs) do
  if not b:IsEnabled() then disabled[#disabled + 1] = b.def.id end
end
check(table.concat(disabled, ",") == "Blacksmithing,Alchemy,Cooking,FirstAid", "disabled: " .. table.concat(disabled, ","))
check(tabOf("Blacksmithing").icon._SetDesaturated[1] == true and tabOf("Leatherworking").icon._SetDesaturated[1] == false,
  "a disabled tab's icon is grey")
captureTip(); tabOf("Leatherworking")._scripts.OnEnter(tabOf("Leatherworking"))
check(tipText() == "Leatherworking\n5 guildmates share their recipes", "tab tooltip: name and how many share it: " .. tipText())
captureTip(); tabOf("Blacksmithing")._scripts.OnEnter(tabOf("Blacksmithing"))
check(tipText() == "Blacksmithing\nNobody in the guild shares this profession", "disabled tab tooltip: " .. tipText())

section("Overview cards: crafters sorted by rank, four rows at most")
local profs = {}
for i, c in ipairs(UIx.overviewPage.cards) do profs[i] = c.prof end
check(table.concat(profs, ",") == "Leatherworking,Blacksmithing,Tailoring,Engineering,Enchanting,Alchemy,Cooking,FirstAid",
  "one card per profession, the primary ones first: " .. table.concat(profs, ","))
local lw, eng, bs = cardOf("Leatherworking"), cardOf("Engineering"), cardOf("Blacksmithing")
check(rowNames(lw) == "Alice Wren=300,Dan Reed=280,Bob Marsh=250" and lw.more._shown and lw.more._text == "+2 more",
  "five crafters: the best three and '+2 more': " .. rowNames(lw) .. " / " .. tostring(lw.more._text))
check(rowNames(eng) == "Dan Reed=275,Cora Vale=200,Eve Lark=100,Finn Moss=50" and not eng.more._shown,
  "four crafters: all four rows, no '+N more': " .. rowNames(eng))
check(plain(lw.bar.text._text) == "Leatherworking 300/300" and plain(eng.bar.text._text) == "Engineering 275/300",
  "the bar names the profession and the guild's best rank")
check(lw.rows[3].name._alpha == UIx.OVERVIEW.OFFLINE_ALPHA and lw.rows[1].name._alpha == 1
  and lw.rows[1].status._tex == "Interface\\FriendsFrame\\StatusIcon-Online" and lw.rows[3].status._tex == "Interface\\FriendsFrame\\StatusIcon-Offline",
  "offline crafters are dimmed with the offline status icon")
check(bs.empty._shown and plain(bs.empty._text) == "Nobody in the guild has this profession" and rowNames(bs) == ""
  and plain(bs.bar.text._text) == "Blacksmithing 0/300" and not bs:IsEnabled(), "a profession nobody has: its card says so")
check(lw.rows[1].spec._text == "Dragonscale" and lw.rows[2].spec._text == "" and eng.rows[1].spec._text == "Goblin",
  "the specialization column: Alice Dragonscale, Dan none in Leatherworking but Goblin in Engineering: "
    .. tostring(lw.rows[1].spec._text) .. " / " .. tostring(lw.rows[2].spec._text) .. " / " .. tostring(eng.rows[1].spec._text))
local cw, ch = lw._w, lw._h
local sameSize = true
for _, c in ipairs(UIx.overviewPage.cards) do sameSize = sameSize and c._w == cw and c._h == ch end
check(sameSize and cw > 0 and ch > 0, "every card has the same size: " .. cw .. "x" .. ch)

section("Rank bars built like Blizzard's ProfessionsRankBarTemplate: atlas, flipbook, no texture coordinates")
local function trackW(card) return card.barW - 9 end
local function plays(card) return card.bar.anim and card.bar.anim._plays or 0 end
local ench = cardOf("Enchanting")
check(lw.bar.barKind == "atlas" and lw.bar.fill._atlas == "Skillbar_Fill_Flipbook_Leatherworking"
  and eng.bar.fill._atlas == "Skillbar_Fill_Flipbook_Engineering", "the bar fill is the profession's flipbook atlas")
check(lw.bar.fill._SetTexCoord == nil and ench.bar.fill._SetTexCoord == nil,
  "the fill's texture coordinates are never set, so the flipbook cuts its frames from the atlas")
check(lw.bar.clip and lw.bar.clip._w == trackW(lw) and lw.bar.fill._w == trackW(lw) and lw.bar.fill._shown,
  "a full bar is filled across the whole track as soon as the overview shows: " .. tostring(lw.bar.clip and lw.bar.clip._w) .. " of " .. trackW(lw))
check(math.abs(eng.bar.clip._w - trackW(eng) * 275 / 300) < 0.01, "275/300 fills 275/300 of the track: " .. eng.bar.clip._w)
local flip = lw.bar.flip
check(flip._SetFlipBookColumns[1] == 2 and flip._SetFlipBookRows[1] == 30 and flip._SetFlipBookFrames[1] == 60 and flip._SetDuration[1] == 2
  and flip._SetFlipBookFrameWidth[1] == 0 and flip._SetSmoothing[1] == "NONE" and lw.bar.anim._SetLooping[1] == "NONE",
  "Blizzard's flipbook: 2 columns, rows from the atlas, 2 s, no smoothing, no looping")
check(ench.bar.flip._SetFlipBookRows[1] == 37 and ench.bar.flip._SetFlipBookFrames[1] == 74,
  "rows come from the atlas height (1258/34 for Enchanting): " .. ench.bar.flip._SetFlipBookRows[1])
check(not bs.bar.fill._shown and plays(bs) == 0, "a profession nobody has: an empty bar, nothing played")
check(plays(lw) == 1 and plays(eng) == 1, "opening the overview plays each bar's flipbook once")
check(lw.bar.flare._atlas == "Skillbar_Flare_Leatherworking" and not lw.bar.flare._shown and eng.bar.flare._shown,
  "the flare marks the fill's end, hidden on a full bar")
check(lw.bar._h == 23, "the bar keeps the progress bar art's own 23 px height: " .. tostring(lw.bar._h))
UIx:RefreshCrafters()
check(plays(lw) == 1 and lw.bar.fill._SetTexCoord == nil, "a refresh while it stays open neither replays it nor touches its frames")
tabOf("all")._scripts.OnClick(tabOf("all"))
tabOf("overview")._scripts.OnClick(tabOf("overview"))
check(plays(lw) == 2 and lw.bar.clip._w == trackW(lw), "showing the overview again replays it, still full")

section("The flare at the end of the progress is drawn above the fill, like Blizzard's")
local partial
for _, c in ipairs(UIx.overviewPage.cards) do
  if (c.ratio or 0) > 0 and c.ratio < 1 then partial = partial or c end
end
check(partial and partial.bar.flare._parent == partial.bar.fill._parent and partial.bar.flare._shown and partial.bar.flare._SetBlendMode[1] == "ADD",
  "a partly filled bar shows its flare in the fill's own layer, not behind it: " .. tostring(partial and partial.prof))

section("Cooking and First Aid put their small picture on the big card, unstretched, fading in at both sides")
local cook = cardOf("Cooking")
local A = UIx.OVERVIEW.GENERIC_ART
local pieces = cook.artPieces or {}
local artH = cook._h - 2 * A.inset
local shownW = 0
for _, p in ipairs(pieces) do shownW = shownW + p._w end
local nativeAspect = (A.right - A.left) * A.w / ((A.bottom - A.top) * A.h)
check(#pieces == 3 and cook.bg._atlas == "Profession-overview-Card" and pieces[2]._atlas == "Profession-overview-card-generic-cooking",
  "the big card frame behind, the cooking picture on it in three strips")
check(math.abs(shownW / artH - nativeAspect) < 0.01, ("the picture keeps its own proportions: %.3f vs %.3f"):format(shownW / artH, nativeAspect))
local gl, gr = pieces[1] and pieces[1]._SetGradient, pieces[3] and pieces[3]._SetGradient
check(gl and gl[2].a == 0 and gl[3].a == 1 and gr and gr[2].a == 1 and gr[3].a == 0 and pieces[2]._SetGradient == nil,
  "the outer strips fade in and out, the middle stays solid")
local x = pieces[1] and pieces[1]._points[#pieces[1]._points][4] or 0
check(math.abs(x + shownW - (cook._w - A.inset - cook._h * A.rightGap)) < 0.5, "it stands off the right edge like the other cards' art")

section("Hovering a card brightens its own art without a tooltip; clicking it opens that profession")
check(lw._scripts.OnEnter == nil, "no tooltip: the card already shows its crafters")
check(lw.highlight._atlas == "Profession-overview-card-leatherworking" and lw.highlight._SetBlendMode[1] == "ADD"
  and cardOf("Cooking").highlight._atlas == "Profession-overview-Card",
  "the hover is the card's own art added on top: " .. tostring(lw.highlight._atlas))
lw._scripts.OnClick(lw)
check(UIx.commissionTab == "Leatherworking" and tabOf("Leatherworking").selected._shown and not tabOf("overview").selected._shown
  and not UIx.overviewPage._shown and UIx.crafterInset._shown, "the click selects the Leatherworking tab and shows the lists")

section("A profession tab filters the crafters and the recipes")
check(crafterKeys() == "Alice Wren,Dan Reed,Finn Moss,Bob Marsh,Eve Lark", "only leatherworkers on the left: " .. crafterKeys())
check(plain(UIx.crafterSub._text) == "Crafters: 5 (3 online)  ·  recipes: 3", "only Leatherworking recipes: " .. plain(UIx.crafterSub._text))
local allTab = tabOf("all")
allTab._scripts.OnClick(allTab)
check(crafterKeys() == "Alice Wren,Cora Vale,Dan Reed,Finn Moss,Bob Marsh,Eve Lark", "All: every crafter: " .. crafterKeys())
check(plain(UIx.crafterSub._text) == "Crafters: 6 (4 online)  ·  recipes: 4", "All: every recipe: " .. plain(UIx.crafterSub._text))

section("The tabs belong to the commission view only")
UIx:SetView("make", "member")
check(not UIx.profTabs:IsVisible(), "the Craft view has no side tabs")
UIx:SetView("commission")
check(UIx.profTabs:IsVisible(), "back on 'Get crafted' they show again")
UIx.frame:Hide()
UIx.frame:Show(); advance(1)
UIx:SetView("commission")
check(UIx.commissionTab == "overview" and UIx.overviewPage._shown, "reopening the window starts on the overview again")

section("Entering the world draws every texture the overview uses before the window opens")
GCA.UI.rankWarm = nil
GCA.eventHandlers.PLAYER_ENTERING_WORLD(GCA)
local warm = {}
for _, t in ipairs(GCA.UI.rankWarm and GCA.UI.rankWarm.textures or {}) do warm[t._atlas] = true end
local missing = {}
for _, c in ipairs(UIx.overviewPage.cards) do
  for _, tex in ipairs({ c.bg, c.artPieces and c.artPieces[2] or false, c.bar.fill, c.bar.bg, c.bar.frame }) do
    if tex and tex._atlas and not warm[tex._atlas] then missing[#missing + 1] = tex._atlas end
  end
end
check(#missing == 0 and warm.Skillbar_Fill_Flipbook_FirstAid and warm["Profession-overview-card-leatherworking"],
  "every card, picture, bar fill and bar frame is warmed at login; missing: " .. table.concat(missing, ","))
local holder = GCA.UI.rankWarm
check(holder and holder._shown ~= false and (holder._alpha or 1) > 0 and (holder._alpha or 1) <= 0.01,
  "they are drawn once, nearly transparent, so the graphics card has them before the window opens: alpha " .. tostring(holder and holder._alpha))

check((UIx.errorCount or 0) == 0, "no error reported")
H.finish()
