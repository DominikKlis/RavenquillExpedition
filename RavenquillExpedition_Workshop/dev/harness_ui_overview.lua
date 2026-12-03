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

GCA:StoreCrafter("Alice Wren", 100, { Leatherworking = { rank = 300, ids = { 3762, 2160 } }, Enchanting = { rank = 225, ids = { 7779 } } })
GCA:StoreCrafter("Bob Marsh", 100, { Leatherworking = { rank = 250, ids = { 3762, 2153 } } })
GCA:StoreCrafter("Cora Vale", 100, { Tailoring = { rank = 120, ids = { 9999999 } }, Engineering = { rank = 200, ids = { 9999998 } } })
GCA:StoreCrafter("Dan Reed", 100, { Leatherworking = { rank = 280, ids = { 3762 } }, Engineering = { rank = 275, ids = { 9999998 } } })
GCA:StoreCrafter("Eve Lark", 100, { Leatherworking = { rank = 150, ids = { 3762 } }, Engineering = { rank = 100, ids = { 9999998 } } })
GCA:StoreCrafter("Finn Moss", 100, { Leatherworking = { rank = 200, ids = { 3762 } }, Engineering = { rank = 50, ids = { 9999998 } } })
advance(1)

local atlasInfo = env.C_Texture.GetAtlasInfo
env.C_Texture.GetAtlasInfo = function(name)
  if name == "Skillbar_Fill_Flipbook_Enchanting" then
    return { width = 1712, height = 1258, file = 1, leftTexCoord = 0, rightTexCoord = 0.836, topTexCoord = 0, bottomTexCoord = 0.615 }
  end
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
check(lw.rows[1].spec._text == "", "no specialization known yet: the column stays empty")
local cw, ch = lw._w, lw._h
local sameSize = true
for _, c in ipairs(UIx.overviewPage.cards) do sameSize = sameSize and c._w == cw and c._h == ch end
check(sameSize and cw > 0 and ch > 0, "every card has the same size: " .. cw .. "x" .. ch)

section("Rank bars: Blizzard's flipbook fill, full width at once, played once per opening")
local function trackW(card) return card.barW - 9 end
local function plays(card) return card.bar.plays or 0 end
local function tick(card, dt) local tk = card.bar.ticker; if tk._scripts.OnUpdate then tk._scripts.OnUpdate(tk, dt) end end
check(lw.bar.barKind == "atlas" and lw.bar.fill._atlas == "Skillbar_Fill_Flipbook_Leatherworking"
  and eng.bar.fill._atlas == "Skillbar_Fill_Flipbook_Engineering", "the bar fill is the profession's flipbook atlas")
check(lw.bar.clip and lw.bar.clip._w == trackW(lw) and lw.bar.fill._shown,
  "a full bar is filled across the whole track as soon as the overview shows: " .. tostring(lw.bar.clip and lw.bar.clip._w) .. " of " .. trackW(lw))
check(math.abs(eng.bar.clip._w - trackW(eng) * 275 / 300) < 0.01, "275/300 fills 275/300 of the track: " .. eng.bar.clip._w)
check(not bs.bar.fill._shown and plays(bs) == 0, "a profession nobody has: an empty bar, nothing played")
check(plays(lw) == 1 and plays(eng) == 1, "opening the overview plays each bar's flipbook once")
check(lw.bar.flare._atlas == "Skillbar_Flare_Leatherworking" and not lw.bar.flare._shown and eng.bar.flare._shown,
  "the flare marks the fill's end, hidden on a full bar")
local still, ench = lw.bar.stillTC, cardOf("Enchanting")
check(math.abs((still[4] - still[3]) - 0.499 / 30) < 1e-9 and math.abs((still[2] - still[1]) - 0.836 / 2) < 1e-9,
  "the resting frame is one flipbook frame of the atlas region: " .. (still[4] - still[3]) .. " x " .. (still[2] - still[1]))
check(lw.bar.frames.rows == 30 and ench.bar.frames.rows == 37 and ench.bar.frames.cols == 2,
  "rows come from the atlas height like Blizzard's (1020/34, 1258/34): " .. ench.bar.frames.rows)
local first = lw.bar.fill._SetTexCoord
check(first[1] == 0 and first[3] == 0 and math.abs(first[2] - 0.418) < 1e-9 and math.abs(first[4] - 0.499 / 30) < 1e-9,
  "it starts on the atlas region's first frame, not a slice of the whole file: " .. table.concat(first, ","))
tick(lw, 1.0)
local mid = lw.bar.fill._SetTexCoord
check(mid[1] == 0 and math.abs(mid[3] - 0.499 * 15 / 30) < 1e-9 and math.abs(mid[4] - 0.499 * 16 / 30) < 1e-9,
  "after 1 of 2 s it shows frame 31 of 60 (row 16, column 1) inside the region: " .. table.concat(mid, ","))
check(math.abs((ench.bar.stillTC[4] - ench.bar.stillTC[3]) - 0.615 / 37) < 1e-9, "Enchanting rests on one of its 37 rows")
check(lw.bar._h == 23, "the bar keeps the progress bar art's own 23 px height: " .. tostring(lw.bar._h))
local function coords(card) return table.concat(card.bar.fill._SetTexCoord or {}, ",") end
local before = coords(lw)
lw.bar.fill._SetTexCoord = nil
UIx:RefreshCrafters()
check(plays(lw) == 1, "a refresh while it stays open does not replay it")
check(lw.bar.fill._SetTexCoord == nil, "a refresh while the flipbook plays leaves its frames alone")
tick(lw, 1.1)
check(not lw.bar.playing and lw.bar.ticker._scripts.OnUpdate == nil, "after 2 s it stops stepping")
local tc = lw.bar.fill._SetTexCoord
check(tc and math.abs(tc[1] - 0.418) < 1e-9 and math.abs(tc[3] - 0.499 * 29 / 30) < 1e-9 and math.abs(tc[4] - 0.499) < 1e-9,
  "when it ends it stays on the last frame, the one it just showed: " .. coords(lw) .. " (was " .. before .. ")")
UIx:RefreshCrafters()
check(coords(lw) == table.concat(tc, ","), "a later refresh keeps that last frame")
tabOf("all")._scripts.OnClick(tabOf("all"))
tabOf("overview")._scripts.OnClick(tabOf("overview"))
check(plays(lw) == 2 and lw.bar.clip._w == trackW(lw), "showing the overview again replays it, still full")

section("Hovering a card lists every crafter; clicking it opens that profession")
captureTip(); lw._scripts.OnEnter(lw)
local tip = plain(tipText())
check(H.tip[1] == "Leatherworking" and select(2, tip:gsub(" | ", "")) == 5 and tip:find("Eve Lark | 150", 1, true)
  and H.tip[#H.tip] == "<Click to see the recipes>", "card tooltip: every crafter with rank, then the click hint: " .. tip:gsub("\n", " / "))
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

section("Entering the world loads every profession's fill texture before the window opens")
GCA.UI.rankWarm = nil
GCA.eventHandlers.PLAYER_ENTERING_WORLD(GCA)
local warm = {}
for i, t in ipairs(GCA.UI.rankWarm and GCA.UI.rankWarm.textures or {}) do warm[i] = t._atlas end
check(#warm == 8 and warm[1] == "Skillbar_Fill_Flipbook_Leatherworking" and warm[8] == "Skillbar_Fill_Flipbook_FirstAid",
  "all eight flipbook atlases are set at login: " .. table.concat(warm, ","))

check((UIx.errorCount or 0) == 0, "no error reported")
H.finish()
