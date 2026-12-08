local H = dofile((arg[0]:gsub("[^/\\]*$", "")) .. "uikit.lua")
local env, GCA, check, section, advance = H.env, H.GCA, H.check, H.section, H.advance
local plain, captureTip, tipText, ns = H.plain, H.captureTip, H.tipText, H.ns
H.lateGlobals()

local LW, BOOTS, VEST, HILLMAN = "Leatherworking", 2149, 2160, 3762
local roster = { { "Alice Wren", "MAGE", true }, { "Bob Marsh", "WARRIOR", false } }
env.GetNumGuildMembers = function() return #roster end
env.GetGuildRosterInfo = function(i)
  local r = roster[i]
  if r then return r[1], "Member", 1, 40, r[2], "Zone", "", "", r[3], 0, r[2] end
end
env.GetProfessions = function() return 1 end
env.GetProfessionInfo = function(i) if i == 1 then return LW, nil, 150, 300, nil, nil, 165 end end
env.C_SpellBook.IsSpellKnown = function(id) return id == BOOTS end
GCA.RQ:ReadRoster()
GCA:RefreshKnown()
local printed = {}
GCA.Print = function(_, ...) printed[#printed + 1] = table.concat({ ... }, " ") end
GCA:StoreCrafter("Alice Wren", 100, { Leatherworking = { rank = 300, ids = { HILLMAN, VEST } } })
GCA:StoreCrafter("Bob Marsh", 100, { Leatherworking = { rank = 250, ids = { HILLMAN } } })

local now = GCA.RQ:Now()
local function Put(m)
  m.note = m.note or ""
  return assert(GCA.board:Apply(GCA.OrderKey(m), m, m.by, false), "order refused: " .. tostring(m.id))
end
local boots = Put({ requester = "Alice Wren", id = 101, prof = LW, spell = BOOTS, qty = 2, note = "for my alt", state = "open", seq = 1,
  by = "Alice Wren", t = now - 7200 })
local vest = Put({ requester = "Bob Marsh", id = 102, prof = LW, spell = VEST, qty = 1, state = "open", seq = 1, by = "Bob Marsh", t = now - 60 })
local job = Put({ requester = "Alice Wren", id = 103, prof = LW, spell = BOOTS, qty = 1, state = "claimed", crafter = "Me Stone", seq = 2,
  by = "Me Stone", t = now - 300 })
local mine = Put({ requester = "Me Stone", id = 104, prof = LW, spell = HILLMAN, qty = 1, note = "dark one", state = "crafted",
  crafter = "Alice Wren", seq = 3, by = "Alice Wren", t = now - 100 })
local done = Put({ requester = "Me Stone", id = 105, prof = LW, spell = VEST, qty = 3, state = "done", crafter = "Bob Marsh", seq = 4,
  by = "Me Stone", t = now - 86400 })
local K = GCA.OrderKey

local UIx = GCA.UI
local function open(view)
  UIx.frame = nil
  UIx:Toggle(); advance(1)
  UIx = GCA.UI
  for _, tab in ipairs(UIx.tabs) do
    if tab.view == view then tab._scripts.OnClick(tab) end
  end
end
local function shownCard(key)
  for _, b in ipairs(UIx.orderCards.pools.default or {}) do
    if b._shown and b.data and K(b.data.order) == key then return b end
  end
end
local function card(key)
  local found = shownCard(key)
  for _, list in ipairs(GCA.BOARD.LISTS) do
    if found then return found end
    UIx:SelectOrderList(list)
    found = shownCard(key)
  end
  return found
end
local function listRow(list)
  for _, b in ipairs(UIx.orderLists.pools.default or {}) do
    if b._shown and b.data and b.data.list == list then return b end
  end
end
local function rowsText()
  local out = {}
  for i, d in ipairs(UIx.orderCards.data or {}) do
    if d.rowKind == "head" then out[i] = "#" .. d.list .. ":" .. d.n elseif d.rowKind == "empty" then out[i] = "-" else out[i] = d.order.id end
  end
  return table.concat(out, ",")
end
local function allRows()
  local out = {}
  for i, list in ipairs(GCA.BOARD.LISTS) do
    UIx:SelectOrderList(list)
    out[i] = rowsText()
  end
  return table.concat(out, ",")
end
local function buttons(b)
  local out = {}
  for _, btn in ipairs({ b.primary, b.secondary }) do
    if btn._shown then out[#out + 1] = plain(btn._text) end
  end
  return table.concat(out, ",")
end
local function click(btn) btn._scripts.OnClick(btn) end

section("Jetzt in der Gilde: one Orders row while something waits on you")
local first = GCA:OverviewNow()
check(#first == 1 and first[1].title == "Orders" and first[1].action == "View"
  and first[1].line == "Open orders you can craft: 1 · Orders you claimed: 1 · Crafted for you, to confirm: 1",
  "the row names what waits: " .. tostring(first[1] and first[1].line))

section("The Orders tab")
open("orders")
local errors = UIx.errorCount
check(UIx.view == "orders" and UIx.ordersView._shown and not UIx.crafterView._shown and not UIx.memberView._shown
  and plain(UIx.tabs[3]._text) == "Orders", "the third tab 'Orders' shows the board and hides the other views")
local counts = {}
for _, list in ipairs(GCA.BOARD.LISTS) do
  local r = listRow(list)
  counts[#counts + 1] = plain(r.name._text) .. "=" .. plain(r.right._text)
end
check(table.concat(counts, ", ") == "I can craft=1, All open=2, Mine=1, My jobs=1, Finished=1",
  "the left panel names the five lists with their counts: " .. table.concat(counts, ", "))
check(UIx.orderList == "craftable" and rowsText() == "#craftable:1,101",
  "the board opens on 'I can craft' and shows only that list: " .. rowsText())
local everyList = allRows()
check(everyList == "#craftable:1,101,#open:2,102,101,#mine:1,104,#jobs:1,103,#finished:1,105",
  "each list on the left shows its head and its cards, newest first: " .. everyList)
check(plain(UIx.ordersTitle._text) == "Work orders" and plain(UIx.ordersHint._text):find("\"Get crafted\"", 1, true) ~= nil,
  "title and the hint where requests start: " .. plain(UIx.ordersHint._text))

section("Every board row has a height, or the game stacks its text onto the rows around it")
local unsized = {}
for _, kinds in ipairs({ UIx.ORDER_KINDS, UIx.ORDER_LIST_KINDS }) do
  for name, kind in pairs(kinds) do
    local row = kind.create(UIx.orderCards.content)
    if not (row:GetHeight() and row:GetHeight() > 0) then unsized[#unsized + 1] = name end
  end
end
table.sort(unsized)
check(#unsized == 0, "headers, empty lines, cards and list rows all set a height: unsized " .. table.concat(unsized, ","))

section("Cards show item, quantity, people, age, note and only the allowed buttons")
local b = card(K(boots))
check(plain(b.name._text) == "2× Hillman's Vest" and plain(b.pill.text._text) == "Open",
  "the boots for Alice: quantity and item, an 'Open' pill: " .. plain(b.name._text))
check(plain(b.who._text) == "for Alice Wren  ·  " .. UIx.Ago(boots.t), "who and when: " .. plain(b.who._text))
check(plain(b.note._text) == "\"for my alt\"  ·  You can craft this", "the note, and that you know the recipe: " .. plain(b.note._text))
check(buttons(b) == "Claim", "an open order you can craft: only 'Claim'")
local v = card(K(vest))
check(plain(v.note._text) == "1 guildmate can craft this" and buttons(v) == "",
  "Bob's vest: no note, one guildmate knows it, no button for you: " .. plain(v.note._text))
local j = card(K(job))
check(plain(j.who._text):find("crafter: Me Stone", 1, true) ~= nil and plain(j.pill.text._text) == "Claimed"
  and buttons(j) == "Crafted,Release", "your job: 'Crafted' and 'Release': " .. buttons(j))
local m = card(K(mine))
check(plain(m.pill.text._text) == "Crafted" and buttons(m) == "Received,Cancel order" and plain(m.note._text) == "\"dark one\"",
  "your order crafted by Alice: 'Received' and 'Cancel order': " .. buttons(m))
local d = card(K(done))
check(plain(d.pill.text._text) == "Received" and buttons(d) == "", "a finished order: its state, no buttons")
local bootsCard = card(K(boots))
captureTip(); bootsCard._scripts.OnEnter(bootsCard)
check(tipText():find("Leatherworking", 1, true) ~= nil, "hovering a card shows the recipe tooltip")
local opened, savedTS = {}, env.C_TradeSkillUI
env.C_TradeSkillUI = setmetatable({ OpenRecipe = function(id) opened[#opened + 1] = id end }, { __index = savedTS })
bootsCard = card(K(boots))
bootsCard._scripts.OnClick(bootsCard, "LeftButton")
check(opened[1] == BOOTS, "clicking an order you can craft opens its recipe in the profession window")
local vestCard = card(K(vest))
vestCard._scripts.OnClick(vestCard, "LeftButton")
check(#opened == 1 and printed[#printed] == ns.L.OPEN_NOT_KNOWN, "clicking an order you can't craft: not opened, a chat line says why")
env.C_TradeSkillUI = savedTS

section("Buttons act on the board")
click(card(K(boots)).primary)
advance(1)
check(GCA:Order(K(boots)).state == "claimed" and GCA:Order(K(boots)).crafter == "Me Stone",
  "'Claim' takes the order on: claimed by you")
everyList = allRows()
check(everyList == "#craftable:0,-,#open:1,102,#mine:1,104,#jobs:2,101,103,#finished:1,105",
  "the lists follow: it left 'I can craft' and 'All open' and joined 'My jobs': " .. everyList)
click(card(K(mine)).primary)
advance(1)
everyList = allRows()
check(GCA:Order(K(mine)).state == "done" and everyList:find("#finished:2,104,105", 1, true) ~= nil,
  "'Received' finishes your order: " .. everyList)
UIx:SelectOrderList("open")
local jobsRow = listRow("jobs")
click(jobsRow)
check(UIx.orderList == "jobs" and jobsRow.sel._shown and not listRow("open").sel._shown and rowsText() == "#jobs:2,101,103"
  and UIx.orderCards.scrolledTo == 0,
  "clicking a list on the left swaps the right side to that list, scrolled to the top: " .. rowsText())
local ordersView = UIx.ViewDef("orders")
local tip = table.concat(ordersView.tooltip(), " / ")
check(ordersView.count() == 2 and tip == "Orders you claimed: 2 / Open in the guild: 1",
  "the /rq row counts what waits on you, its tooltip says what: " .. ordersView.count() .. " | " .. tip)

section("Request from the Get crafted tab")
open("commission")
UIx:SelectCommissionTab(UIx.ALL_TAB)
UIx:SelectCrafter("Alice Wren")
local row
for _, r in ipairs(UIx.recipeList.pools.default or {}) do
  if r._shown and r.data and r.data.spellID == HILLMAN then row = r end
end
check(row and row.request._shown and plain(row.request._text) == "Request" and row.ask._shown,
  "every recipe row has 'Request' beside 'Ask'")
captureTip(); row.request._scripts.OnEnter(row.request)
check(tipText():find("any guildmate who knows the recipe", 1, true) ~= nil, "its tooltip says who sees the order")
click(row.request)
local dlg = UIx.orderRequest
check(dlg and dlg._shown and dlg.title._text == "Request |Hitem:4244|h[Hillman's Vest]|h" and plain(dlg.sub._text) == "2 guildmates can craft this"
  and dlg.qty._text == "1" and dlg.note._text == "", "the popup: the item as a link, who can craft it, quantity 1, an empty note")
dlg.qty:SetText("25")
dlg.note:SetText("  dark |cffff0000red|r; please ")
click(dlg.requestBtn)
advance(1)
local posted
for _, o in pairs(GCA.board:All()) do
  if o.requester == "Me Stone" and o.state == "open" then posted = o end
end
check(posted and posted.qty == 20 and posted.note == "dark red please" and posted.spell == HILLMAN and not dlg._shown,
  "Request posts the order: quantity capped at 20, the note cleaned, the popup closed")
check(plain(printed[#printed] or ""):find("Order posted to the guild: 20× Hillman's Vest", 1, true) ~= nil,
  "a chat line confirms it: " .. plain(printed[#printed] or ""))
click(row.request)
dlg.qty:SetText("abc")
local before = #printed
click(dlg.cancelBtn)
check(not dlg._shown and #printed == before, "Cancel closes the popup and posts nothing")
check(UIx.ClampQty("abc") == 1 and UIx.ClampQty("0") == 1 and UIx.ClampQty("7") == 7 and UIx.ClampQty("99") == 20,
  "quantity: not a number or below 1 -> 1, above 20 -> 20")
check(UIx.errorCount == errors, "no error reported")

section("The overview row opens the tab, and goes when nothing waits")
local row1 = GCA:OverviewNow()[1]
UIx:SetView("make")
row1.open()
check(row1.line == "Orders you claimed: 2" and UIx.view == "orders" and UIx.orderList == "jobs",
  "two jobs: 'View' opens the Orders tab on My jobs (" .. row1.line .. ")")
for _, key in ipairs({ K(boots), K(job) }) do GCA:ActOnOrder(GCA:Order(key), "crafted") end
check(#GCA:OverviewNow() == 0, "both jobs crafted, your own order still open: nothing waits on you, no row")

section("German")
ns.locale = "deDE"
open("orders")
local de = {}
for _, key in ipairs({ "VIEW_ORDERS", "ORDER_CLAIM", "ORDER_RELEASE", "ORDER_CRAFTED", "ORDER_DONE", "ORDER_CANCEL" }) do
  de[#de + 1] = ns.L[key]
end
check(plain(UIx.tabs[3]._text) == "Aufträge" and table.concat(de, ",") == "Aufträge,Übernehmen,Abgeben,Hergestellt,Erhalten,Abbrechen",
  "German tab and buttons: " .. table.concat(de, ","))
local tooWide = {}
local function fit(label, text, w)
  if #plain(text):gsub("[\128-\191]", "") * 6.5 > w then tooWide[#tooWide + 1] = label .. " '" .. text .. "'" end
end
for _, loc in ipairs({ "enUS", "deDE" }) do
  local L = ns.Locales[loc]
  for _, key in pairs(UIx.ORDER_ACTION_LABELS) do fit(loc .. " button", L[key], 96 - 10) end
  for _, def in pairs(UIx.ORDER_PILLS) do fit(loc .. " pill", L[def.label], 90) end
  for _, def in pairs(UIx.ORDER_LIST_DEFS) do fit(loc .. " list", L[def.label], 260 - 30 - 40 - 30) end
  fit(loc .. " request", L.REQUEST, 70 - 6)
end
check(#tooWide == 0, "English and German labels fit their buttons, pills and list rows: " .. table.concat(tooWide, "; "))
ns.locale = "enUS"
check(UIx.errorCount == errors, "no error reported in German")

H.finish(true)
