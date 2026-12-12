local HERE = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(HERE .. "../../RavenquillExpedition/dev/testkit.lua")
local check, section = Kit.check, Kit.section
local ADDON = "RavenquillExpedition_Rabenfutter"

local function World(env, c)
  c.units, c.sounds, c.banners, c.popups, c.zone = {}, {}, {}, {}, "Elwynn Forest"
  local playerName, playerClass = env.UnitName, env.UnitClass
  env.UnitName = function(u)
    if c.units[u] then return c.units[u].name end
    return playerName(u)
  end
  env.UnitNameUnmodified = env.UnitName
  env.UnitClass = function(u)
    if c.units[u] then return "x", c.units[u].class end
    return playerClass(u)
  end
  local playerLevel = env.UnitLevel
  env.UnitRace = function(u) if c.units[u] then return "x", "x", c.units[u].race end end
  env.UnitLevel = function(u)
    if c.units[u] then return c.units[u].level end
    return playerLevel(u)
  end
  env.C_CreatureInfo = { GetRaceInfo = function(id)
    local races = { [2] = { "Orc", "Ork" }, [5] = { "Scourge", "Untoter" } }
    if races[id] then return { clientFileString = races[id][1], raceName = races[id][2] } end
  end }
  c.guids = {}
  env.GetPlayerInfoByGUID = function(guid)
    local p = c.guids[guid]
    if p then return "x", p.class, "x", p.race end
  end
  env.LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Krieger", PRIEST = "Priester" }
  env.UnitIsPlayer = function(u) return u == "player" or (c.units[u] ~= nil and not c.units[u].npc) end
  env.UnitExists = function(u) return u == "player" or c.units[u] ~= nil end
  local playerDead = env.UnitIsDeadOrGhost
  env.UnitIsDeadOrGhost = function(u)
    if c.units[u] then return c.units[u].dead == true end
    return playerDead and playerDead(u)
  end
  env.C_UnitAuras = { GetAuraDataByIndex = function(u, i, filter)
    local buffs = filter == "HELPFUL" and c.units[u] and c.units[u].buffs
    if buffs and buffs[i] then return { spellId = buffs[i] } end
  end }
  env.UnitGUID = function(u)
    if u == "player" then return "Player-1-" .. c.name end
    if c.units[u] then return c.units[u].guid end
  end
  env.PlaySound = function(kit) c.sounds[#c.sounds + 1] = kit end
  env.RaidWarningFrame = {}
  env.RaidNotice_AddMessage = function(_, text) c.banners[#c.banners + 1] = text end
  env.GetRealZoneText = function() return c.zone end
  function c.frameMethods.SetAttribute(f, k, v)
    if c.combat then error("SetAttribute on a secure frame in combat") end
    f._attributes = f._attributes or {}
    f._attributes[k] = v
  end
  function c.frameMethods.GetAttribute(f, k) return f._attributes and f._attributes[k] end
  function c.frameMethods.SetEnabled(f, v) f._enabled = v and true or false end
  function c.frameMethods.IsEnabled(f) return f._enabled ~= false end
  c.recaps = {}
  local function LatestId() return #c.recaps > 0 and 29 + #c.recaps or nil end
  env.C_DeathRecap = {
    HasRecapEvents = function(id) return LatestId() ~= nil and (id == nil or id == LatestId()) end,
    GetRecapEvents = function(id)
      if LatestId() and (id == nil or id == LatestId()) then return c.recaps[#c.recaps] end
    end,
  }
  env.EventRegistry = { RegisterCallback = function(_, event, fn) if event == "SetItemRef" then c.itemRef = fn end end }
  env.StaticPopupDialogs = {}
  env.StaticPopup_Show = function(which, arg1, _, data) c.popups[#c.popups + 1] = { which = which, arg1 = arg1, data = data } end
  c.tipHooks = {}
  env.Enum = env.Enum or {}
  env.Enum.TooltipDataType = { Item = 0, Unit = 2 }
  env.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) c.tipHooks[#c.tipHooks + 1] = { kind = kind, fn = fn } end }
  env.PanelTemplates_TabResize = function(tab) tab._resized = true end
  env.PanelTemplates_SelectTab = function(tab) tab._look = "selected" end
  env.PanelTemplates_DeselectTab = function(tab) tab._look = "open" end
  c.plates, c.raidMarks = {}, {}
  env.C_NamePlate = { GetNamePlateForUnit = function(u) return c.plates[u] end }
  env.GetRaidTargetIndex = function(u) return c.raidMarks[u] end
  env.TargetFrame = c.newFrame("Frame")
  env.TargetFrame.TargetFrameContainer = { Portrait = c.newFrame("Frame", nil, env.TargetFrame) }
  env.TargetFrame.TargetFrameContent = { TargetFrameContentContextual = c.newFrame("Frame", nil, env.TargetFrame) }
end

local function NewPlate(cl)
  local plate = cl.newFrame("Frame")
  plate.UnitFrame = cl.newFrame("Frame", nil, plate)
  plate.UnitFrame.HealthBarsContainer = cl.newFrame("Frame", nil, plate.UnitFrame)
  return plate
end

local function Opts(locale, seed)
  return { locale = locale, addons = { ADDON }, setup = World, random = Kit.Random(seed) }
end

local function Count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

local function Relays(bus, re)
  return bus:count(function(e) return e.prefix == "RQE1" and e.msg:find("^RF;1;e;") and e.msg:find(";" .. re .. ";", 1, true) end)
end

local sched, bus, a, b = Kit.Two({ a = Opts("enUS", 11), b = Opts("deDE", 22) })
local ka, kb = a.module("Rabenfutter"), b.module("Rabenfutter")

section("Loads, options, locale")
check(ka and ka.db and ka.settings.share == true and ka.settings.gapMin == 5, "registered; SavedVariables with defaults")
check(ka:Option("killers") and ka:Option("gapMin") and ka:Option("share"), "options for /rq")
check(ka.L.MENU_ADD == "Put on the Raven Food list" and kb.L.MENU_ADD == "Auf die Rabenfutter-Liste", "English and German texts")
check(a.env.StaticPopupDialogs.RAVENQUILL_RABENFUTTER_NOTE and a.env.StaticPopupDialogs.RAVENQUILL_RABENFUTTER_NOTE.hasEditBox, "note popup with an edit box")
local file = assert(io.open(HERE .. "../Sync.lua", "rb"))
local src = file:read("a")
file:close()
check(not src:find("C_ChatInfo", 1, true) and not src:find("SendAddonMessage", 1, true), "sends only through mod:NewChannel")

section("A mark reaches the guild")
sched:advance(60)
ka:Mark("Evil Guy", "camps the flight master")
sched:advance(20)
local eb = kb:Entry("Evil Guy")
check(eb and eb.note == "camps the flight master" and eb.by == "Anna Stone", "Bert stored the entry with note and author")
check(b.printedMatch("Anna Stone hat Evil Guy auf die Liste gesetzt: camps the flight master") ~= nil, "and was told in German")
local own = a.printedMatch("Anna Stone put Evil Guy on the list: camps the flight master")
check(own and own.rgb and own.text:find("^%[Guild%]") and not a.printedMatch("Evil Guy is now on the list."),
  "Anna sees the same green guild line the guild gets, not a purple one")
ka:Mark("Evil Guy", "camps the flight master in Goldshire")
sched:advance(20)
check(kb:Entry("Evil Guy").note == "camps the flight master in Goldshire", "a changed note replaces the old one")
check(not b.printedMatch("in Goldshire"), "a changed note is not announced again")
local changed = a.printed[#a.printed]
check(changed.text:find("Evil Guy is now on the list.", 1, true) and not changed.rgb, "so Anna's own line for it stays purple")
ka:Option("share").set(false)
ka:Mark("Lone Larry")
local alone = a.printed[#a.printed]
check(alone.text:find("Lone Larry is now on the list.", 1, true) and not alone.rgb, "with sharing off the line is purple")
ka:Unmark("Lone Larry")
ka:Option("share").set(true)
sched:advance(20)
ka:Mark("Sneaky Pete", "bad|cffff0000 colours|r\nand lines")
sched:advance(20)
check(kb:Entry("Sneaky Pete") and not kb:Entry("Sneaky Pete").note:find("[|%c]"), "pipes and control characters never go on the wire or the list")
ka:Unmark("Sneaky Pete")
sched:advance(20)
check(not kb:IsListed("Sneaky Pete") and kb:Store()["Sneaky Pete"].on == false, "a removal reaches Bert and stays as a tombstone")
check(not ka:Mark("Anna Stone", "me"), "you can't put yourself on the list")

section("Messages that change nothing")
local before = kb:Entry("Evil Guy").note
b.fire("CHAT_MSG_ADDON", "RQE1", "RF;1;e;Evil Guy;Anna Stone;" .. (b.env.time() - 5) .. ";0;;;;;", "GUILD", "Cora Vale-Realm")
check(kb:Entry("Evil Guy") and kb:Entry("Evil Guy").note == before, "a live message in someone else's name is rejected")
b.fire("CHAT_MSG_ADDON", "RQE1", "RF;1;e;Evil Guy;Cora Vale;1000;0;;;;Anna Stone;", "GUILD", "Cora Vale-Realm")
check(kb:Entry("Evil Guy") and kb:Entry("Evil Guy").note == before, "an older relayed entry loses against the newer one")
b.fire("CHAT_MSG_ADDON", "RQE1", "RF;1;e;Bert Hill;Cora Vale;" .. (b.env.time() - 5) .. ";1;;;;;nope", "GUILD", "Cora Vale-Realm")
check(not kb:IsListed("Bert Hill") and #b.errors == 0, "nobody can put you on your own list")

section("A guildmate who was offline catches up on login")
for i = 1, 45 do ka:Mark("Raider" .. i, "wave " .. i); sched:advance(1) end
sched:advance(900)
check(kb:IsListed("Raider45"), "Bert has all 45 new entries")
local c = Kit.Client(sched, bus, "Cora Vale", Opts("enUS", 33))
c.login()
sched:advance(1500)
local kc = c.module("Rabenfutter")
local listed = 0
for _ in pairs(kc:Entries()) do listed = listed + 1 end
check(listed == ka:Count() and kc:IsListed("Evil Guy") and kc:IsListed("Raider1") and kc:IsListed("Raider45"),
  ("Cora got all %d entries, over two pages"):format(listed))
check(kc:Store()["Sneaky Pete"] and kc:Store()["Sneaky Pete"].on == false, "and the removal")
check(not c.printedMatch("put"), "caught-up entries are not announced one by one")
local relays = Relays(bus, "Cora Vale")
check(relays <= Count(ka:Store()) + 2, ("one guildmate answered (%d relays for %d entries)"):format(relays, Count(ka:Store())))
local st = kc:GuildStore("sync")
check(bus:count(function(e) return e.msg:find("^RF;1;done;Cora Vale;40;") end) >= 1, "the first answer stopped after a page of 40")
check(st.ready == true and type(st.upto) == "number" and st.upto > 0, "Cora is caught up and may answer others now")
local function WithinGameLimits(who)
  local over, busiest = bus:overGameLimits(who)
  return over == 0 and busiest <= Kit.GAME.CHANNEL_PER_SECOND
end
check(WithinGameLimits("Anna Stone") and WithinGameLimits("Bert Hill"), "within the game's send limits (per prefix and per second)")

section("Logging in again asks only for what is new")
local asks = bus:count(function(e) return e.sender == "Cora Vale" and e.msg:find("^RF;1;ask;") end)
c.online = false
ka:Mark("Late Comer", "while Cora was away")
sched:advance(30)
c.online = true
local mark = #bus.log
c.login()
sched:advance(600)
check(kc:IsListed("Late Comer"), "Cora got the entry she missed")
local again = 0
for i = mark + 1, #bus.log do
  local e = bus.log[i]
  if e.msg:find("^RF;1;e;") and e.msg:find(";Cora Vale;", 1, true) then again = again + 1 end
end
check(again < 10, ("a short catch-up, not the whole list again (%d relays)"):format(again))
check(bus:count(function(e) return e.sender == "Cora Vale" and e.msg:find("^RF;1;ask;") end) > asks, "she asked once more")

section("Alone in the guild")
local sched2, bus2 = Kit.Setup()
local d = Kit.Client(sched2, bus2, "Dora Lone", Opts("enUS", 44))
d.login()
sched2:advance(600)
local kd = d.module("Rabenfutter")
check(kd:GuildStore("sync").ready == true and (kd:GuildStore("sync").upto or 0) == 0,
  "nobody answers: ready to answer later, but still asks from the start next time")

section("A listed player shows up")
a.units.target = { name = "Evil Guy", class = "ROGUE" }
a.env.RAID_CLASS_COLORS = { SHAMAN = { r = 0, g = 0.44, b = 0.87 } }
local soundsBefore = #a.sounds
a.fire("PLAYER_TARGET_CHANGED")
local annaInBlue = "|cff0070deAnna Stone|r|cffff3030"
check(a.printedMatch("[Raven Food]:|r |cffff3030Evil Guy (camps the flight master in Goldshire) · " .. annaInBlue .. " spotted|r") ~= nil,
  "chat warning with the note and who listed him in her class color, without how he was seen")
check(#a.banners == 1 and #a.sounds == soundsBefore + 1, "warning on screen and a sound")
check(a.banners[1] == "|cffff3030Raven food: Evil Guy (camps the flight master in Goldshire) · " .. annaInBlue .. "|r",
  "the warning on screen names who listed him, in her class color")
a.fire("PLAYER_TARGET_CHANGED")
a.units.mouseover = { name = "Evil Guy" }
a.fire("UPDATE_MOUSEOVER_UNIT")
check(#a.banners == 1, "the same player doesn't warn again within 5 minutes")
sched:advance(301)
a.units.nameplate3 = { name = "Evil Guy" }
a.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
check(#a.banners == 2 and a.printedMatch("(nameplate)") == nil, "after the gap a nameplate warns again, without saying it was a nameplate")
a.units.target = { name = "Friendly Fred" }
a.fire("PLAYER_TARGET_CHANGED")
check(#a.banners == 2, "unlisted players don't warn")
ka:Option("banner").set(false)
ka:Option("sound").set(false)
sched:advance(301)
soundsBefore = #a.sounds
local printedBefore = #a.printed
local listensToCombatLog = false
for _, f in ipairs(a.frames) do listensToCombatLog = listensToCombatLog or f._events.COMBAT_LOG_EVENT_UNFILTERED == true end
check(not listensToCombatLog, "never listens to the combat log: registering it is forbidden on Forever")
a.units.target = { name = "Evil Guy" }
a.fire("PLAYER_TARGET_CHANGED")
check(#a.printed == printedBefore + 1 and a.printed[#a.printed].text:find("Evil Guy", 1, true) and #a.banners == 2 and #a.sounds == soundsBefore,
  "with banner and sound off a sighting warns in chat only")
ka:Option("banner").set(true)
ka:Option("sound").set(true)

section("A focus button for a listed player")
local function Spot(who)
  sched:advance(301)
  a.units.target = { name = who }
  a.fire("PLAYER_TARGET_CHANGED")
end
local function FocusButton() return a.env.RavenquillRabenfutterFocusButton end
check(ka.settings.focusButton == true and ka:Option("focusButton"), "on by default, with an option in /rq")
Spot("Evil Guy")
local fb = FocusButton()
check(fb and fb:IsShown() and fb:GetText():find("Evil Guy", 1, true), "a sighting shows a button naming the player")
local macro = fb and fb:GetAttribute("macrotext") or ""
check(fb:GetAttribute("type") == "macro" and macro:find("/targetexact Evil Guy", 1, true) and macro:find("/focus", 1, true),
  "a click focuses that player through a secure macro")
sched:advance(9)
check(fb:IsShown(), "still there after 9 seconds")
sched:advance(2)
check(not fb:IsShown(), "gone after 10 seconds")
a.units.target = { name = "Evil Guy" }
a.fire("PLAYER_TARGET_CHANGED")
check(not fb:IsShown(), "no new button inside the warning gap")
Spot("Friendly Fred")
check(not fb:IsShown(), "unlisted players get no button")
a.combat = true
Spot("Evil Guy")
check(not fb:IsShown() and #a.errors == 0, "in combat the button waits (secure frames can't change)")
sched:advance(20)
a.combat = false
a.fire("PLAYER_REGEN_ENABLED")
check(fb:IsShown(), "and shows once combat ends")
a.combat = true
sched:advance(11)
check(fb:IsShown(), "combat starting while it shows keeps it up")
a.combat = false
a.fire("PLAYER_REGEN_ENABLED")
check(not fb:IsShown(), "and it goes when combat ends")
a.combat = true
Spot("Evil Guy")
sched:advance(61)
a.combat = false
a.fire("PLAYER_REGEN_ENABLED")
check(not fb:IsShown(), "a sighting from more than a minute ago brings no button after combat")
Spot("Evil Guy")
local postClick = fb:GetScript("PostClick")
if postClick then postClick(fb, "LeftButton", true) end
check(postClick and fb:IsShown(), "pressing the mouse leaves it up, so the release can still run the macro")
if postClick then postClick(fb, "LeftButton", false) end
check(postClick and not fb:IsShown(), "releasing the click closes it")
ka:Option("focusButton").set(false)
Spot("Evil Guy")
check(not fb:IsShown(), "with the option off there is no button")
ka:Option("focusButton").set(true)
check(ka.L.SETTING_FOCUS and kb.L.SETTING_FOCUS and kb.L.SETTING_FOCUS ~= ka.L.SETTING_FOCUS and ka.L.TT_FOCUS and kb.L.TT_FOCUS
  and kb.L.FOCUS_BUTTON ~= ka.L.FOCUS_BUTTON, "texts in English and German")
check(#a.errors == 0, "no Lua errors")
section("A skull over listed players")
local skull = ka.skull
local evilPlate, fredPlate = NewPlate(a), NewPlate(a)
a.units.nameplate1, a.plates.nameplate1 = { name = "Evil Guy" }, evilPlate
a.units.nameplate2, a.plates.nameplate2 = { name = "Friendly Fred" }, fredPlate
a.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
a.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
local evilMark, fredMark = skull.byPlate[evilPlate], skull.byPlate[fredPlate]
check(evilMark and evilMark:IsShown() and evilMark:GetParent() == evilPlate, "a listed player's nameplate shows the skull")
check(evilMark:GetParent() ~= evilPlate.UnitFrame, "on the nameplate itself: the game swaps the inner unit frame between nameplates")
check(fredMark and not fredMark:IsShown(), "an unlisted player's nameplate doesn't")
a.units.target = { name = "Evil Guy" }
a.fire("PLAYER_TARGET_CHANGED")
local targetMark = skull.target
check(targetMark and targetMark:IsShown() and targetMark:GetParent() == a.env.TargetFrame.TargetFrameContent.TargetFrameContentContextual,
  "targeting them shows the skull on the target frame")
a.raidMarks.target = 2
a.fire("RAID_TARGET_UPDATE")
check(not targetMark:IsShown(), "a real raid marker on the target takes its place")
a.raidMarks.target = nil
a.fire("RAID_TARGET_UPDATE")
check(targetMark:IsShown(), "and the skull comes back when the marker goes")
a.units.target = { name = "Friendly Fred" }
a.fire("PLAYER_TARGET_CHANGED")
check(not targetMark:IsShown(), "targeting someone unlisted hides it")
kb:Mark("Friendly Fred", "not so friendly")
sched:advance(20)
check(ka:IsListed("Friendly Fred") and fredMark:IsShown() and targetMark:IsShown(), "a guildmate listing them puts the skull up right away")
ka:Option("skull").set(false)
check(not evilMark:IsShown() and not fredMark:IsShown() and not targetMark:IsShown(), "switched off: every skull goes")
a.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
check(not evilMark:IsShown(), "and new nameplates stay plain")
ka:Option("skull").set(true)
check(evilMark:IsShown() and fredMark:IsShown() and targetMark:IsShown(), "switched on again: they're back")
local frames = #a.frames
a.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
check(not evilMark:IsShown() and skull.byUnit.nameplate1 == nil, "a nameplate leaving takes its skull along")
a.units.nameplate1, a.plates.nameplate1 = nil, nil
a.units.nameplate3, a.plates.nameplate3 = { name = "Some Npc" }, evilPlate
a.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
check(not evilMark:IsShown() and #a.frames == frames, "a reused nameplate keeps its one skull frame and shows it only when needed")
a.units.nameplate4 = { name = "Evil Guy" }
a.fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
check(skull.byUnit.nameplate4 == nil and #a.errors == 0, "a nameplate the game won't hand out is skipped quietly")
kb:Unmark("Friendly Fred")
sched:advance(20)
check(not fredMark:IsShown() and not targetMark:IsShown(), "taken off the list: the skull goes")
for _, u in ipairs({ "nameplate2", "nameplate3", "nameplate4" }) do a.units[u], a.plates[u] = nil, nil end
a.units.target = nil

section("Whoever kills you goes on the list")
local function Die(cl, who, opts)
  opts = opts or {}
  local now = cl.env.time()
  local events = { { timestamp = now, sourceGUID = "Creature-0-1", sourceName = "Kristallrückenbasilisk", event = "SWING_DAMAGE" } }
  if who then
    events[2] = { timestamp = now - (opts.ago or 1), sourceGUID = opts.guid or "Player-2-99", sourceName = who,
      event = "SPELL_DAMAGE", hideCaster = opts.hidden or false }
  end
  if not opts.noRecap then cl.recaps[#cl.recaps + 1] = events end
  cl.diedAt = #cl.printed
  cl.fire("PLAYER_DEAD")
  sched:advance(2)
end
local function Asked(cl)
  for i = (cl.diedAt or 0) + 1, #cl.printed do
    local text = cl.printed[i].text
    local id = text:match("|Haddon:RavenquillRabenfutter:(%d+)|h")
    if id then return "addon:RavenquillRabenfutter:" .. id, text end
  end
end
local function Answer(cl, link) cl.itemRef(nil, link) end
check(#a.recaps == 0 and not ka:IsListed("Kristallrückenbasilisk") and not Asked(a), "dying to a creature offers nothing")
check(type(a.itemRef) == "function", "chat link clicks are heard")
local popups = #a.popups
a.guids["Player-2-99"] = { class = "PRIEST", race = "Scourge" }
Die(a, "Ganker Gus")
local link, line = Asked(a)
check(link and line:find("Ganker Gus (Untoter Priester) killed you.", 1, true) and line:find("|h[Put on the list]|h", 1, true),
  "a player killing you: the chat names them with a link to list them")
check(#a.popups == popups, "no window opens")
check(not ka:IsListed("Ganker Gus") and kb:Entry("Ganker Gus") == nil, "nothing is listed or shared before you click")
Answer(a, "addon:SomeoneElse:1")
Answer(a, "addon:RavenquillRabenfutter:999")
check(not ka:IsListed("Ganker Gus") and #a.errors == 0, "other links and unknown offers do nothing")
Answer(a, link)
local gus = ka:Entry("Ganker Gus")
check(gus and gus.note == "Killed me" and gus.place == "Elwynn Forest" and a.printedMatch("Anna Stone put Ganker Gus on the list: Killed me") ~= nil,
  "answering yes lists the player: the note says what happened, the place where")
check(gus and gus.class == "PRIEST" and gus.race == 5 and gus.level == nil, "with class and race from the recap's GUID")
local listedAt = gus and gus.t
Answer(a, link)
check(ka:Entry("Ganker Gus").t == listedAt, "a second click on the same link does nothing")
sched:advance(30)
check(kb:IsListed("Ganker Gus") and kb:Entry("Ganker Gus").race == 5 and kb:Entry("Ganker Gus").class == "PRIEST"
  and kb:Entry("Ganker Gus").place == "Elwynn Forest", "the guild learns about it, class, race and place included")
a.guids["Player-2-99"] = nil
a.units.nameplate7 = { name = "Ganker Gus", class = "PRIEST", race = 5, level = 61, guid = "Player-2-99" }
Die(a, "Ganker Gus")
check(a.printedMatch("Ganker Gus killed you (already on the list).") ~= nil and not Asked(a), "killed again: told, no link")
check(ka:Entry("Ganker Gus").level == 61 and ka:Entry("Ganker Gus").race == 5, "but the level is learned from the killer's nameplate")
a.units.nameplate7 = nil
a.units.target = { name = "Tall Tom", class = "WARRIOR", level = 57, guid = "Player-2-98" }
a.guids["Player-2-98"] = { class = "WARRIOR", race = "Orc" }
Die(a, "Tall Tom", { guid = "Player-2-98" })
local tomLink, tomLine = Asked(a)
check(tomLine and tomLine:find("Tall Tom (57 Ork Krieger)", 1, true), "the chat line shows the level when it's known")
Answer(a, tomLink)
local tom = ka:Entry("Tall Tom")
check(tom and tom.level == 57 and tom.race == 2 and tom.class == "WARRIOR", "a killer still in sight is listed with level, race and class")
a.units.target, a.guids["Player-2-98"] = nil, nil
Die(a, "Old Hit", { ago = 30 })
check(not ka:IsListed("Old Hit") and not Asked(a), "a hit long before the death doesn't count")
Die(a, "Mob Boss", { guid = "Creature-0-2" })
check(not ka:IsListed("Mob Boss") and not Asked(a), "creatures don't count")
Die(a, "Bert Hill")
check(not ka:IsListed("Bert Hill") and not Asked(a), "guildmates don't count")
Die(a, "Shady Shade", { hidden = true })
check(not ka:IsListed("Shady Shade") and not Asked(a), "a hidden caster doesn't count")
Die(a, "Stale Sam", { noRecap = true })
check(not ka:IsListed("Stale Sam") and not Asked(a), "no new recap: the old one isn't read again")
a.recaps[#a.recaps + 1] = { { timestamp = a.env.time() - 600, sourceGUID = "Player-2-5", sourceName = "Past Pete" } }
sched:advance(1)
Die(a, nil, { noRecap = true })
check(not ka:IsListed("Past Pete") and not Asked(a), "a recap from long ago doesn't count")
a.instance = true
Die(a, "Arena Andy")
check(not ka:IsListed("Arena Andy") and not Asked(a), "battlegrounds and dungeons don't count")
a.instance = false
ka:Option("killers").set(false)
Die(a, "Quiet Quinn")
check(not ka:IsListed("Quiet Quinn") and not Asked(a), "the option turns it off")
ka:Option("killers").set(true)

do
  local GS = a.env.RavenquillExpedition
  local function Traced(fn)
    local lines, trace = {}, GS.Trace
    GS.Trace = function(_, cat, msg) if cat == "rf.death" then lines[#lines + 1] = msg end end
    fn()
    GS.Trace = trace
    return lines, table.concat(lines, " / ")
  end
  local function Has(lines, pattern)
    for _, traced in ipairs(lines) do if traced:find(pattern) then return true end end
    return false
  end

  local lines, all = Traced(function()
    Die(a, "Bert Hill")
    Die(a, "Mob Boss", { guid = "Creature-0-3" })
    a.instance = true
    Die(a, "Arena Andy", { noRecap = true })
    a.instance = false
  end)
  check(#lines == 9 and lines[1]:find("^recap of %d+%.%d, now %d+, 2 events$") and lines[2]:find("^event 1: %d+ Kristallr")
    and lines[3]:find("^event 2: %d+ Bert Hill Player%-2%-99$") and lines[4] == "skip: killer is in the guild"
    and lines[8] == "skip: no player hit in the last seconds" and lines[9] == "skip: in an instance",
    "every death tells the dev log each recap event and why no one was offered (" .. all .. ")")

  lines, all = Traced(function() Die(a, "Stale Sam", { noRecap = true }) end)
  check(#lines == 1 and lines[1]:find("^no new death recap since the one of %d+%.%d$"),
    "a death without a new recap says so in the dev log (" .. all .. ")")

  local now = a.env.time()
  local mob = "Creature-0-5250-0-3104-61-0000ABCDEF"
  a.recaps[#a.recaps + 1] = {
    { timestamp = now, sourceGUID = mob .. "1", sourceName = "Kristallrückenbasilisk" },
    { timestamp = now, sourceGUID = mob .. "2", sourceName = "Kristallrückenbasilisk" },
    { timestamp = now, sourceGUID = mob .. "3", sourceName = "Kristallrückenbasilisk" },
    { timestamp = now - 1, sourceGUID = "Player-4395-0A1B2C3D", sourceName = "Bert Hill" },
  }
  lines, all = Traced(function() Die(a, nil, { noRecap = true }) end)
  local longest = 0
  for _, traced in ipairs(lines) do longest = math.max(longest, #traced) end
  check(longest <= 120 and Has(lines, "Bert Hill Player%-4395%-0A1B2C3D$"),
    "with real-length GUIDs every line fits the dev log's 120 characters, the player hit included (" .. all .. ")")

  local SECRET = {}
  a.env.issecretvalue = function(v) return rawequal(v, SECRET) end
  a.recaps[#a.recaps + 1] = { { timestamp = a.env.time(), sourceGUID = SECRET, sourceName = SECRET } }
  lines, all = Traced(function() Die(a, nil, { noRecap = true }) end)
  a.env.issecretvalue = nil
  check(Has(lines, "^event 1: %d+ <secret> <secret>$") and not Has(lines, "nil"),
    "hidden recap fields show as <secret>, not as missing (" .. all .. ")")
end

do
  local guild = a.guild
  a.guild = nil
  local printed = #a.printed
  ka:Mark("Lone Larry", "")
  a.guild = guild
  local text = a.printed[printed + 1] and a.printed[printed + 1].text or ""
  check(text:find("Lone Larry is now on the list.", 1, true) and not a.printedMatch("put Lone Larry on the list"),
    "without a guild a new mark is your own line, not a guild line nobody got")
  ka:Unmark("Lone Larry")
end

section("A bounty on whoever killed you")
local function BountyAsked(cl)
  for i = (cl.diedAt or 0) + 1, #cl.printed do
    local text = cl.printed[i].text
    local id = text:match("|Haddon:RavenquillRabenfutter:(%d+):b|h")
    if id then return "addon:RavenquillRabenfutter:" .. id .. ":b", text end
  end
end
local function SentAbout(who, typ, key)
  return bus:count(function(e) return e.sender == who and e.msg:find("^RF;1;" .. typ .. ";" .. key .. ";") end)
end
check(ka.settings.bounties == true and ka:Option("bounties"), "a bounty offer is on by default, with an option in /rq")
check(ka.L.SETTING_BOUNTY == "Offer to put a bounty on whoever killed me" and kb.L.SETTING_BOUNTY == "Anbieten, ein Kopfgeld auszusetzen"
  and ka.L.TT_BOUNTY and kb.L.TT_BOUNTY and ka.L.TT_BOUNTY ~= kb.L.TT_BOUNTY, "in English and German")
a.guids["Player-2-97"] = { class = "WARRIOR", race = "Orc" }
Die(a, "Bounty Bob", { guid = "Player-2-97" })
local bobList, bobLine = Asked(a)
local bobBounty = BountyAsked(a)
check(bobList and bobBounty and bobLine:find("|h[Put on the list]|h", 1, true) and bobLine:find("|h[Put a bounty on them]|h", 1, true),
  "a player killing you: one chat line offers both links")
check(not ka:IsListed("Bounty Bob"), "nothing happens before a click")
Answer(a, bobBounty)
local bob = ka:Entry("Bounty Bob")
check(bob and bob.note == "Killed me" and bob.place == "Elwynn Forest" and bob.class == "WARRIOR" and bob.race == 2,
  "a bounty puts the killer on the list with where it happened")
check(bob and bob.bountyBy == "Anna Stone" and math.abs(bob.bounty - a.env.time()) <= 1 and ka:Bounty("Bounty Bob") == bob,
  "the bounty is yours, from now")
local bobRow
for _, row in ipairs(ka:Entries()) do if row.key == "Bounty Bob" then bobRow = row end end
check(bobRow and ka.PageView.BountyLine(bobRow) == "Bounty: 1 blood penny, set by Anna Stone, 30 d left",
  "the list's tooltip names the bounty, who set it and the days left")
local bobOwn = a.printedMatch("Anna Stone put a bounty on Bounty Bob: 1 blood penny.")
check(bobOwn and bobOwn.rgb and not a.printedMatch("Anna Stone put Bounty Bob on the list"),
  "you see the guild line for the bounty, not a second one for the list")
sched:advance(30)
check(kb:Bounty("Bounty Bob") and kb:Entry("Bounty Bob").bountyBy == "Anna Stone", "the guild gets the bounty")
check(b.printedMatch("Anna Stone hat ein Kopfgeld auf Bounty Bob ausgesetzt: 1 Blut-Groschen.")
  and b.printedMatch("Anna Stone hat Bounty Bob auf die Liste gesetzt: Killed me"), "and is told, in German, about the entry and the bounty")
check(SentAbout("Anna Stone", "e", "Bounty Bob") == 1 and SentAbout("Anna Stone", "b", "Bounty Bob") == 1, "one entry and one bounty message")
local bobAt = ka:Entry("Bounty Bob").t
Answer(a, bobBounty)
Answer(a, bobList)
check(ka:Entry("Bounty Bob").t == bobAt and #a.errors == 0, "clicking the links again changes nothing")
Die(a, "Bounty Bob", { guid = "Player-2-97" })
check(a.printedMatch("Bounty Bob killed you (already on the list).") and not BountyAsked(a) and not Asked(a),
  "killed again while the bounty is open: no links")
Die(a, "Ganker Gus")
local gusBounty, gusLine = BountyAsked(a)
check(gusBounty and not Asked(a) and gusLine:find("Ganker Gus killed you (already on the list).", 1, true),
  "a listed killer without a bounty: only the bounty link")
local gusNote = ka:Entry("Ganker Gus").note
Answer(a, gusBounty)
check(ka:Bounty("Ganker Gus") and ka:Entry("Ganker Gus").note == gusNote, "a bounty keeps the note already on the list")
sched:advance(30)
kb:Mark("Bounty Bob", "camps the mailbox")
sched:advance(30)
check(ka:Entry("Bounty Bob").note == "camps the mailbox" and ka:Bounty("Bounty Bob") and ka:Entry("Bounty Bob").bountyBy == "Anna Stone",
  "a guildmate changing the note keeps the bounty")
a.fire("CHAT_MSG_ADDON", "RQE1", "RF;1;e;Bounty Bob;Bert Hill;" .. (a.env.time() + 2) .. ";1;;;;;without bounty fields", "GUILD", "Bert Hill-Realm")
check(ka:Entry("Bounty Bob").note == "without bounty fields" and ka:Bounty("Bounty Bob"),
  "an entry from a version without bounties keeps the bounty too")
ka:Store()["Bounty Bob"].bounty = a.env.time() - 31 * 86400
check(not ka:Bounty("Bounty Bob") and ka:IsListed("Bounty Bob"), "after 30 days the bounty runs out, the player stays on the list")
Die(a, "Bounty Bob", { guid = "Player-2-97" })
check(BountyAsked(a), "and the next death offers a new bounty")
sched:advance(301)
a.units.target = { name = "Ganker Gus" }
a.fire("PLAYER_TARGET_CHANGED")
check(a.banners[#a.banners]:find("Bounty: 1 blood penny", 1, true) and a.printedMatch("Ganker Gus") ~= nil,
  "spotting a player with a bounty names the bounty in the warning")
check(a.banners[#a.banners]:find("|cff0070deAnna Stone|r|cffff3030 · Bounty: 1 blood penny", 1, true) ~= nil,
  "the bounty comes after who listed him")
check(ka.Author("Stranger Sam") == "Stranger Sam" and ka.Author(nil) == nil and ka.Author("") == nil,
  "someone not in the roster is named without a color, and an entry without an author names nobody")
a.units.target = nil
ka:Unmark("Ganker Gus")
sched:advance(30)
check(not ka:Bounty("Ganker Gus") and not kb:Bounty("Ganker Gus"), "taking a player off the list ends the bounty, for the guild too")
ka:Option("bounties").set(false)
Die(a, "Quiet Quentin", { guid = "Player-2-96" })
check(Asked(a) and not BountyAsked(a), "the option turns the bounty link off")
ka:Option("killers").set(false)
Die(a, "Silent Sid", { guid = "Player-2-95" })
check(not Asked(a) and not BountyAsked(a) and not a.printedMatch("Silent Sid"), "with both options off a death says nothing")
ka:Option("bounties").set(true)
Die(a, "Lone Wolf", { guid = "Player-2-94" })
local wolfBounty, wolfLine = BountyAsked(a)
check(wolfBounty and not Asked(a) and wolfLine:find("Lone Wolf killed you.", 1, true), "bounties on, list offers off: only the bounty link")
ka:Option("killers").set(true)
ka:SetBounty("Late Larry", "camps the bridge")
sched:advance(60)
c.online = false
local late = Kit.Client(sched, bus, "Dana Late", Opts("enUS", 55))
late.login()
sched:advance(1500)
local kl = late.module("Rabenfutter")
check(kl:Bounty("Late Larry") and kl:Entry("Late Larry").bountyBy == "Anna Stone" and kl:Entry("Late Larry").note == "camps the bridge",
  "a guildmate logging in later catches up on the bounty")
check(not late.printedMatch("bounty"), "caught-up bounties are not announced")
check(#a.errors == 0 and #b.errors == 0 and #late.errors == 0, "no Lua errors")

section("Hunting bounties and earning blood pennies")
local function HK(cl, honor)
  local text = cl == b and ("Ihr werdet mit %d Ehre belohnt."):format(honor) or ("You have been awarded %d honor points."):format(honor)
  cl.fire("CHAT_MSG_COMBAT_HONOR_GAIN", text)
end
local function Kill(cl, who, honor)
  cl.units.target = { name = who }
  cl.fire("PLAYER_TARGET_CHANGED")
  cl.units.target.dead = true
  HK(cl, honor)
  cl.units.target = nil
end
local function Pennies(k, who) return (k:Hunter(who) or {}).pennies or 0 end
local function Hunts(k, who) return (k:Hunter(who) or {}).hunts or 0 end
check(ka.HunterTitle(0) == nil and ka.HunterTitle(1) == "Tracker" and ka.HunterTitle(9) == "Tracker"
  and ka.HunterTitle(10) == "Bounty Hunter" and ka.HunterTitle(50) == "Raven of Retribution"
  and kb.HunterTitle(1) == "Spurenleser" and kb.HunterTitle(10) == "Kopfgeldjäger" and kb.HunterTitle(50) == "Rabe der Vergeltung",
  "titles after 1, 10 and 50 hunts, in English and German")
HK(a, 198)
check(Pennies(ka, "Anna Stone") == 1 and Hunts(ka, "Anna Stone") == 0
  and a.printedMatch("+1 blood penny for an honorable kill. You have 1 blood penny."),
  "honor from a kill in the open world earns 1 blood penny, though the game doesn't say who died")
local function PurseSends(who)
  local live = "^RH;1;e;" .. who .. ";" .. who .. ";%d+;%d+;%d+;[^;]*;$"
  return bus:count(function(e) return e.sender == who and e.msg:find(live) ~= nil end)
end
local purseSends = PurseSends("Anna Stone")
HK(a, 150)
check(PurseSends("Anna Stone") == purseSends, "pennies from kills are not sent one by one")
sched:advance(71)
check(PurseSends("Anna Stone") == purseSends + 1 and Pennies(kb, "Anna Stone") == 2,
  "but together a minute later, and the guild knows Anna's purse")
HK(a, 0)
a.fire("CHAT_MSG_COMBAT_HONOR_GAIN", "something without a number")
check(Pennies(ka, "Anna Stone") == 2, "no honor, no penny")
a.instance = true
HK(a, 200)
a.instance = false
check(Pennies(ka, "Anna Stone") == 2, "honor in battlegrounds and dungeons earns nothing")
HK(b, 80)
check(Pennies(kb, "Bert Hill") == 1 and b.printedMatch("+1 Blut-Groschen für einen ehrenhaften Sieg. Du hast 1 Blut-Groschen."),
  "the German honor message works too")
kb:SetBounty("Prey Paul", "ganks at the mine")
sched:advance(30)
check(ka:Bounty("Prey Paul") and kl:Bounty("Prey Paul"), "Anna and Dana know Bert's bounty")
local annaBefore = Pennies(ka, "Anna Stone")
Kill(a, "Prey Paul", 180)
Kill(late, "Prey Paul", 180)
check(Pennies(ka, "Anna Stone") == annaBefore + 2 and Hunts(ka, "Anna Stone") == 1,
  "honor while the bounty target lies dead in sight: 1 penny for the kill and 1 for the bounty")
check(a.printedMatch("Anna Stone claimed the bounty on Prey Paul: 1 blood penny.") and a.printedMatch("Anna Stone earned the title Tracker."),
  "Anna hears about her claim and her new title")
sched:advance(30)
check(b.printedMatch("Anna Stone hat das Kopfgeld auf Prey Paul eingelöst: 1 Blut-Groschen.")
  and b.printedMatch("Anna Stone trägt jetzt den Titel Spurenleser."), "the guild hears it, in German too")
check(Hunts(kl, "Dana Late") == 1 and Hunts(kb, "Dana Late") == 1 and Hunts(kb, "Anna Stone") == 1,
  "everyone in the group who got honor for the kill gets the bounty, and the guild knows both hunts")
check(not ka:Bounty("Prey Paul") and not kb:Bounty("Prey Paul") and kb:IsListed("Prey Paul") and kb:Entry("Prey Paul").hunted,
  "the bounty is done for everyone, the player stays on the list")
annaBefore = Pennies(ka, "Anna Stone")
Kill(a, "Prey Paul", 90)
check(Hunts(ka, "Anna Stone") == 1 and Pennies(ka, "Anna Stone") == annaBefore + 1, "killing them again: only the penny for the kill")
sched:advance(200)
Kill(b, "Prey Paul", 100)
check(Hunts(kb, "Bert Hill") == 0 and Pennies(kb, "Bert Hill") == 2, "minutes after the hunt the bounty can't be claimed any more")
ka:SetBounty("Old Otto", "")
ka:Store()["Old Otto"].bounty = a.env.time() - 31 * 86400
Kill(a, "Old Otto", 100)
check(Hunts(ka, "Anna Stone") == 1, "a bounty that ran out can't be claimed")
ka:SetBounty("Corpse Carl", "")
sched:advance(400)
a.units.target = { name = "Corpse Carl", dead = true }
a.fire("PLAYER_TARGET_CHANGED")
HK(a, 50)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == 1 and ka:Bounty("Corpse Carl"), "a bounty target only seen dead doesn't count")
a.units.target = { name = "Corpse Carl" }
a.fire("PLAYER_TARGET_CHANGED")
HK(a, 50)
check(Hunts(ka, "Anna Stone") == 1 and ka:Bounty("Corpse Carl"), "nor one still alive")
a.units.target = nil
sched:advance(301)
a.units.target = { name = "Corpse Carl" }
a.fire("PLAYER_TARGET_CHANGED")
a.units.target.dead = true
sched:advance(301)
HK(a, 50)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == 1 and ka:Bounty("Corpse Carl"), "nor one last seen alive more than five minutes ago")
a.units.nameplate4 = { name = "Corpse Carl" }
a.fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
a.units.nameplate4.dead = true
HK(a, 50)
a.units.nameplate4 = nil
check(Hunts(ka, "Anna Stone") == 2 and not ka:Bounty("Corpse Carl"), "a bounty target dying on a nameplate counts")
Die(a, "Prey Paul")
check(BountyAsked(a), "after a hunt the next death can put a new bounty on them")
for i = 1, 8 do
  ka:SetBounty("Prey" .. i, "")
  Kill(a, "Prey" .. i, 50)
end
check(Hunts(ka, "Anna Stone") == 10 and a.printedMatch("Anna Stone earned the title Bounty Hunter."), "ten hunts: Bounty Hunter")
check(ka:GuildStore("hunters")["Anna Stone"].hunts == 10, "the purse is kept in the saved variables")
sched:advance(120)
check(Hunts(kb, "Anna Stone") == 10 and b.printedMatch("Anna Stone trägt jetzt den Titel Kopfgeldjäger."), "and the guild hears about it")
check(WithinGameLimits("Anna Stone"), "within the game's send limits")
check(#a.errors == 0 and #b.errors == 0 and #late.errors == 0, "no Lua errors")

section("A guildmate who was offline learns the hunters' purses on login")
local away = Kit.Client(sched, bus, "Ella Away", Opts("deDE", 66))
away.login()
sched:advance(1500)
local ke = away.module("Rabenfutter")
check(Hunts(ke, "Anna Stone") == 10 and Pennies(ke, "Anna Stone") == Pennies(ka, "Anna Stone") and Hunts(ke, "Dana Late") == 1
  and Pennies(ke, "Bert Hill") == Pennies(kb, "Bert Hill"), "Ella knows every purse earned while she was away")
check(ke.PurseLine(ke:Hunter("Anna Stone")) == kb.PurseLine(kb:Hunter("Anna Stone")), "and sees the same title and purse as Bert")
check(not away.printedMatch("hat das Kopfgeld auf") and not away.printedMatch("trägt jetzt den Titel"),
  "claims and titles she caught up on are not announced")
check(WithinGameLimits("Anna Stone") and WithinGameLimits("Bert Hill") and WithinGameLimits("Dana Late")
  and WithinGameLimits("Ella Away"), "within the game's send limits")
check(#away.errors == 0, "no Lua errors")
local function OldPurse(env, cl)
  World(env, cl)
  env.RavenquillExpeditionRabenfutterDB = { v = 1, guilds = { ["Testgilde@Realm"] = {
    hunters = { ["Finn Old"] = { pennies = 7, hunts = 3, t = 1763100000 } } } } }
end
local finn = Kit.Client(sched, bus, "Finn Old", { locale = "enUS", addons = { ADDON }, setup = OldPurse, random = Kit.Random(77) })
finn.login()
sched:advance(120)
local kf = finn.module("Rabenfutter")
check(Hunts(kf, "Finn Old") == 3 and Pennies(kf, "Finn Old") == 7 and kf:Hunter("Finn Old").by == "Finn Old",
  "a purse saved before the purses were synced keeps its hunts and pennies")
HK(finn, 120)
sched:advance(71)
check(Pennies(ka, "Finn Old") == 8 and Hunts(ke, "Finn Old") == 3, "and the guild learns it with the next penny")
check(#finn.errors == 0, "no Lua errors")

section("Bounty hunters in /rq and in tooltips")
local hunters = ka:Hunters()
check(#hunters == 4 and hunters[1].key == "Anna Stone" and hunters[2].key == "Finn Old" and hunters[3].key == "Dana Late"
  and hunters[4].key == "Bert Hill", "the bounty hunters, most hunts first")
local annaCells = ka.PageView.HunterCells(hunters[1], 1)
check(#annaCells == 4 and annaCells[1] == "1." and annaCells[2] == "Anna Stone" and annaCells[3] == "10"
  and annaCells[4] == tostring(Pennies(ka, "Anna Stone")), "a row: place, name, hunts, blood pennies; no title column")
check(ka.PurseLine(ka:Hunter("Anna Stone")) == ("Bounty Hunter · 10 hunts · %d blood pennies"):format(Pennies(ka, "Anna Stone"))
  and kb.PurseLine(kb:Hunter("Dana Late")) == "Spurenleser · 1 Jagd · 2 Blut-Groschen"
  and ka.PurseLine(ka:Hunter("Bert Hill")) == "2 blood pennies", "the purse in one line, in English and German")
check(#a.tipHooks == 1 and a.tipHooks[1].kind == 2, "unit tooltips are hooked once")
local function Hover(name)
  a.units.mouseover = { name = name }
  a.tip.lines = {}
  a.tip.GetUnit = function() return name, "mouseover" end
  a.tipHooks[1].fn(a.tip)
  a.units.mouseover = nil
  return a.tip.lines
end
check(Hover("Dana Late")[1] == "Tracker · 1 hunt · 2 blood pennies", "a guildmate's tooltip shows title, hunts and purse")
ka:SetBounty("Tip Tim", "")
check(Hover("Tip Tim")[1] == "Bounty: 1 blood penny", "an enemy with a bounty shows it in the tooltip")
check(#Hover("Nobody Known") == 0, "other players get no line")
a.tip.GetUnit = function() return nil, nil end
a.tip.lines = {}
a.tipHooks[1].fn(a.tip)
check(#a.tip.lines == 0 and #a.errors == 0, "a tooltip without a unit is left alone")

section("Right-click menu and note popup")
check(ka.MenuTarget({ name = "Evil Guy" }) == "Evil Guy", "a chat name becomes a menu target")
a.units.target = { name = "Red Rex", class = "WARRIOR", race = 2, level = 58 }
local key, info = ka.MenuTarget({ unit = "target" })
check(key == "Red Rex" and info.class == "WARRIOR" and info.race == 2 and info.level == 58,
  "a unit becomes a target with class, race and level")
check(ka.MenuTarget({ name = "Bert Hill" }) == nil and ka.MenuTarget({ unit = "player" }) == nil, "not for yourself or guildmates")
a.units.target = { name = "Hogger", npc = true }
check(ka.MenuTarget({ unit = "target", name = "Hogger" }) == nil, "not for an NPC, even though its menu carries a name")
local function Root()
  local r = { buttons = {} }
  function r.CreateDivider() end
  function r.CreateButton(_, text, fn) r.buttons[#r.buttons + 1] = { text = text, fn = fn } end
  return r
end
local root = Root()
ka.FillMenu(root, "Red Rex", info)
check(#root.buttons == 2 and root.buttons[1].text == "Put on the Raven Food list" and root.buttons[2].text == "Put a bounty on them",
  "unlisted: add, or put a bounty on them")
local popupsBefore = #a.popups
a.env.GetSubZoneText = function() return "Goldshire" end
root.buttons[1].fn()
local asked = a.popups[#a.popups]
check(#a.popups == popupsBefore + 1 and asked.which == "RAVENQUILL_RABENFUTTER_NOTE" and asked.arg1 == "Red Rex"
  and not ka:IsListed("Red Rex"), "adding from the menu asks for a reason first")
local function EditBox(text)
  local box = { text = text or "stale" }
  function box.SetText(s, v) s.text = v end
  function box.GetText(s) return s.text end
  function box.HighlightText(s) s.selected = true end
  return box
end
local reasonBox = EditBox()
ka.popups.ShowNote({ editBox = reasonBox }, asked.data)
check(reasonBox.text == "", "the box starts empty, for the reason only")
a.env.GetSubZoneText = function() return "Northshire Abbey" end
reasonBox.text = "camps the inn"
ka.popups.AcceptNote({ editBox = reasonBox }, asked.data)
a.env.GetSubZoneText = nil
local rex = ka:Entry("Red Rex")
check(rex and rex.note == "camps the inn" and rex.place == "Goldshire, Elwynn Forest",
  "the note is the reason, the place is where you were when you started adding")
check(rex and rex.class == "WARRIOR" and rex.race == 2 and rex.level == 58, "class, race and level are stored")
sched:advance(30)
local bRex = kb:Entry("Red Rex")
check(bRex and bRex.class == "WARRIOR" and bRex.race == 2 and bRex.level == 58 and bRex.place == "Goldshire, Elwynn Forest",
  "and shared with the guild, place included")
root = Root()
ka.FillMenu(root, "Red Rex")
check(#root.buttons == 3 and root.buttons[2].text == "Take off the Raven Food list" and root.buttons[3].text == "Put a bounty on them",
  "listed: edit, remove, or put a bounty on them")
root.buttons[1].fn()
local shown = a.popups[#a.popups]
check(shown and shown.which == "RAVENQUILL_RABENFUTTER_NOTE" and shown.arg1 == "Red Rex", "edit asks for the note")
local editBox = EditBox()
ka.popups.ShowNote({ editBox = editBox }, shown.data)
check(editBox.text == "camps the inn" and editBox.selected, "editing shows the note, highlighted")
local box = { text = "hides in the barn" }
function box.GetText(s) return s.text end
a.zone = "Westfall"
ka.popups.AcceptNote({ editBox = box }, shown.data)
a.zone = "Elwynn Forest"
rex = ka:Entry("Red Rex")
check(rex.note == "hides in the barn" and rex.class == "WARRIOR" and rex.level == 58 and rex.place == "Goldshire, Elwynn Forest",
  "the note is stored, the rest kept, the place too")
sched:advance(30)
check(kb:Entry("Red Rex").note == "hides in the barn" and kb:Entry("Red Rex").place == "Goldshire, Elwynn Forest",
  "the guild keeps the place with the new note")
sched:advance(301)
a.units.target = { name = "Red Rex", class = "WARRIOR", race = 2, level = 60 }
a.fire("PLAYER_TARGET_CHANGED")
check(ka:Entry("Red Rex").level == 60 and ka:Entry("Red Rex").t == rex.t, "seeing a listed player updates the level locally")
check(ka.PageView.Who(ka:Entry("Red Rex")) == "Ork Krieger" and ka.PageView.Level(ka:Entry("Red Rex")) == "60"
  and ka.PageView.Level({}) == "?", "the page shows race, class and level")
root.buttons[2].fn()
check(not ka:IsListed("Red Rex"), "remove works")
local bountyRoot = Root()
ka.FillMenu(bountyRoot, "Menu Mike", { class = "ROGUE", level = 55 })
local menuPopups = #a.popups
bountyRoot.buttons[2].fn()
check(ka:Bounty("Menu Mike") and ka:Entry("Menu Mike").class == "ROGUE" and ka:Entry("Menu Mike").level == 55
  and a.printedMatch("Anna Stone put a bounty on Menu Mike: 1 blood penny.") and #a.popups == menuPopups,
  "the menu puts a bounty on a player right away, listing them too")
sched:advance(30)
check(kb:Bounty("Menu Mike"), "and the guild gets it")
bountyRoot = Root()
ka.FillMenu(bountyRoot, "Menu Mike")
check(#bountyRoot.buttons == 3 and bountyRoot.buttons[2].text == "Take off the Raven Food list"
  and bountyRoot.buttons[3].text == "Withdraw my bounty", "with a bounty open the menu offers no second one, but lets me withdraw mine")
box.text = "Name From Box"
ka.popups.AcceptName({ editBox = box })
local fromBox = a.popups[#a.popups]
check(fromBox.arg1 == "Name From Box" and fromBox.data.info.place == "Elwynn Forest",
  "the add button asks for a name, then for the note, keeping where you are")

section("Page in /rq")
local overviewWindow = a.env.CreateFrame("Frame", nil, a.env.UIParent)
local parent = a.env.CreateFrame("Frame", nil, a.env.CreateFrame("Frame", nil, overviewWindow))
a.frameMethods.SetPoint = function(f, point, rel, relPoint, x, y) f._anchor = { point, rel, relPoint, x, y } end
local okBuild = pcall(ka.BuildPage, ka, parent)
a.frameMethods.SetPoint = nil
local function SelectedTab(tabs)
  local on, looks = {}, {}
  for _, view in ipairs({ "list", "bounties", "hunters" }) do
    if tabs[view].selected then on[#on + 1] = view end
    looks[#looks + 1] = view .. "=" .. tostring(tabs[view]._look)
  end
  return #on == 1 and tabs[on[1]]._look == "selected" and on[1] or nil, table.concat(looks, " ")
end
if okBuild and parent.list then
  parent:Show()
  check(parent.list.data and parent.list.data[1] and parent.list.data[1].t >= parent.list.data[#parent.list.data].t, "newest entries first")
  check(parent.note:GetText() == ka.L.PAGE_HINT, "hint under a non-empty list")
  local tabs = parent.tabs or {}
  local function Press(tab) tab:GetScript("OnClick")(tab) end
  check(tabs.list and tabs.bounties and tabs.hunters and tabs.list:GetText() == "Raven Food list"
    and tabs.bounties:GetText() == "Open bounties" and tabs.hunters:GetText() == "Bounty hunters",
    "three tabs switch between the list, the open bounties and the bounty hunters")
  check(parent.tabsTemplated and tabs.list._resized and tabs.hunters._resized and tabs.list._name == "RavenquillExpeditionRabenfutterTab1",
    "they are Blizzard's panel tabs, sized to their labels")
  local anchor = tabs.list._anchor or {}
  local second = tabs.bounties._anchor or {}
  check(anchor[1] == "TOPLEFT" and anchor[2] == overviewWindow and anchor[3] == "BOTTOMLEFT"
    and second[1] == "LEFT" and second[2] == tabs.list and second[3] == "RIGHT",
    "they hang under the /rq window's bottom edge, side by side, like a Blizzard window's tabs")
  local look, looks = SelectedTab(tabs)
  check(look == "list" and tabs.bounties._look == "open" and tabs.hunters._look == "open"
    and not parent.hunters:IsShown() and not parent.bounties:IsShown(), "the list shows first, its tab selected (" .. looks .. ")")
  Press(tabs.hunters)
  check(parent.hunters:IsShown() and not parent.list:IsShown() and not parent.add:IsShown() and SelectedTab(tabs) == "hunters"
    and parent.hunters.data[1].key == "Anna Stone" and parent.note:GetText() == ka.L.HUNTERS_HINT,
    "the hunters view: ranking and hint")
  Press(tabs.bounties)
  local open = parent.bounties.data or {}
  local allOpen = #open > 0
  for _, row in ipairs(open) do allOpen = allOpen and ka:Bounty(row.key) ~= nil end
  check(parent.bounties:IsShown() and not parent.hunters:IsShown() and not parent.list:IsShown() and SelectedTab(tabs) == "bounties"
    and allOpen and open[1].key == "Menu Mike" and parent.note:GetText() == ka.L.BOUNTIES_HINT,
    "the open bounties view: only open bounties, newest first, with a hint how to claim them")
  local cells = ka.PageView.BountyCells(open[1])
  check(cells[1] == "Menu Mike" and cells[4] == "Anna Stone" and cells[5] == "30 d", "a row: name, level, race and class, set by, days left")
  Press(tabs.list)
  check(parent.list:IsShown() and not parent.hunters:IsShown() and not parent.bounties:IsShown() and parent.add:IsShown()
    and SelectedTab(tabs) == "list", "and back")
  Press(tabs.info)
  check(tabs.info:GetText() == "How it works" and parent.info:IsShown() and not parent.list:IsShown()
    and not parent.add:IsShown() and parent.note:GetText() == "" and tabs.info.selected and not tabs.list.selected,
    "a fourth tab explains how it works")
  local explained = true
  for _, part in ipairs(ka.PageView.INFO) do
    for _, k in ipairs(part) do explained = explained and type(ka.L[k]) == "string" and type(kb.L[k]) == "string" and ka.L[k] ~= kb.L[k] end
  end
  check(explained, "in English and German")
  Press(tabs.list)
  local createFrame = a.env.CreateFrame
  a.env.CreateFrame = function(kind, name, at, template)
    if template == "PanelTabButtonTemplate" then error("no such template") end
    return createFrame(kind, name, at, template)
  end
  local plain = createFrame("Frame")
  local okPlain = pcall(ka.BuildPage, ka, plain)
  a.env.CreateFrame = createFrame
  plain:Show()
  local plainTabs = plain.tabs or {}
  check(okPlain and not plain.tabsTemplated and plainTabs.list and plainTabs.list:GetText() == "Raven Food list"
    and plainTabs.list.selected and not plainTabs.hunters.selected, "without the tab template: plain buttons, the list's lit")
  if plainTabs.hunters then Press(plainTabs.hunters) end
  check(plain.hunters:IsShown() and plainTabs.hunters.selected and not plainTabs.list.selected, "and they switch views too")
  parent:SetHeight(482)
  parent:GetScript("OnSizeChanged")(parent)
  check(parent.list.viewH == 19 * 22 and parent.bounties.viewH == 19 * 22 and parent.hunters.viewH == 19 * 22,
    "the lists fill the page down to the hint and the add button")
  parent:SetHeight(560)
  parent:GetScript("OnSizeChanged")(parent)
  check(parent.list.viewH == 23 * 22, "and grow with it")
  ka.page = parent
else
  Kit.skip("page", "the testkit frames can't build the scroll list")
end
check(ka.PageView.Ago(a.env.time() - 3 * 86400) == "3 d ago" and kb.PageView.Ago(b.env.time() - 7200) == "vor 2 Std.", "ages in both languages")
check(ka:OverviewStatus() == ("%d on the list · %d blood pennies"):format(ka:Count(), Pennies(ka, "Anna Stone"))
  and kb:OverviewStatus() == ("%d auf der Liste · 2 Blut-Groschen"):format(kb:Count()), "status line for the overview, with your purse")

section("Withdrawing a bounty")
ka:SetBounty("Sorry Sam", "")
sched:advance(30)
check(kb:Bounty("Sorry Sam") and not kb:CanWithdraw("Sorry Sam") and ka:CanWithdraw("Sorry Sam"),
  "only whoever set a bounty may withdraw it")
check(not kb:WithdrawBounty("Sorry Sam") and kb:Bounty("Sorry Sam"), "a guildmate's withdraw does nothing")
local withdrawRoot = Root()
kb.FillMenu(withdrawRoot, "Sorry Sam")
for _, button in ipairs(withdrawRoot.buttons) do check(button.text ~= kb.L.MENU_WITHDRAW, "no withdraw entry for someone else's bounty") end
check(ka:WithdrawBounty("Sorry Sam") and not ka:Bounty("Sorry Sam") and ka:IsListed("Sorry Sam")
  and a.printedMatch("Anna Stone withdrew the bounty on Sorry Sam."), "withdrawing closes the bounty, the player stays listed")
sched:advance(30)
check(not kb:Bounty("Sorry Sam") and kb.Withdrawn(kb:Entry("Sorry Sam")),
  "the guild learns it")
local openKeys = {}
for _, row in ipairs(kb:OpenBounties()) do openKeys[row.key] = true end
check(not openKeys["Sorry Sam"], "and it leaves the open bounties")
sched:advance(5)
ka:SetBounty("Sorry Sam", "")
sched:advance(30)
check(ka:Bounty("Sorry Sam") and kb:Bounty("Sorry Sam"), "a new bounty can be set again later")
check(#a.errors == 0 and #b.errors == 0, "no Lua errors")

section("Bounty targets that don't fall at once")
local hunts0, pennies0 = Hunts(ka, "Anna Stone"), Pennies(ka, "Anna Stone")
local huntLines, rqTrace = {}, a.RQ.Trace
a.RQ.Trace = function(_, cat, msg) if cat == "rf.hunt" then huntLines[#huntLines + 1] = msg end end
local function Traced(text)
  for _, traced in ipairs(huntLines) do if traced:find(text, 1, true) then return true end end
end
ka:SetBounty("Holy Hans", "")
a.units.target = { name = "Holy Hans" }
a.fire("PLAYER_TARGET_CHANGED")
a.units.target.buffs = { 1234, 27827 }
HK(a, 60)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == hunts0 + 1 and not ka:Bounty("Holy Hans") and Pennies(ka, "Anna Stone") == pennies0 + 2,
  "a priest in the Spirit of Redemption counts as fallen, though the game says they are alive")
ka:SetBounty("Slow Sam", "")
a.units.target = { name = "Slow Sam" }
a.fire("PLAYER_TARGET_CHANGED")
HK(a, 60)
check(Hunts(ka, "Anna Stone") == hunts0 + 1 and ka:Bounty("Slow Sam"), "honor while the bounty target still stands: no claim yet")
check(Traced("Slow Sam as target: not dead"), "the dev log says why")
sched:advance(8)
a.units.target.dead = true
sched:advance(2)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == hunts0 + 2 and not ka:Bounty("Slow Sam") and Pennies(ka, "Anna Stone") == pennies0 + 4
  and a.printedMatch("Anna Stone claimed the bounty on Slow Sam: 1 blood penny."),
  "but when they fall a few seconds later the bounty is claimed, and the kill isn't paid twice")
check(Traced("after the honor message: Slow Sam"), "the dev log says it was a late claim")
ka:SetBounty("Later Lou", "")
a.units.target = { name = "Later Lou" }
a.fire("PLAYER_TARGET_CHANGED")
HK(a, 60)
sched:advance(20)
a.units.target.dead = true
sched:advance(2)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == hunts0 + 2 and ka:Bounty("Later Lou"), "one falling long after the honor message is not claimed")
check(Traced("no bounty for a kill"), "and the dev log says so")
ka:SetBounty("Long Fight Liv", "")
a.units.target = { name = "Long Fight Liv" }
a.fire("PLAYER_TARGET_CHANGED")
sched:advance(400)
a.units.target.dead = true
HK(a, 60)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == hunts0 + 3 and not ka:Bounty("Long Fight Liv"),
  "a bounty target kept in sight for a long fight still counts as seen alive")
huntLines = {}
HK(a, 60)
check(Traced("no bounty target in sight"), "honor with no bounty target around: the dev log says so")
local function CountScans(fn)
  local calls, isPlayer = 0, a.env.UnitIsPlayer
  a.env.UnitIsPlayer = function(u) calls = calls + 1 return isPlayer(u) end
  fn()
  a.env.UnitIsPlayer = isPlayer
  return calls
end
local function Sight(who, unit)
  unit = unit or "target"
  a.units[unit] = { name = who }
  a.fire(unit == "target" and "PLAYER_TARGET_CHANGED" or "NAME_PLATE_UNIT_ADDED", unit)
  return a.units[unit]
end
sched:advance(30)
local h1, p1 = Hunts(ka, "Anna Stone"), Pennies(ka, "Anna Stone")
ka:SetBounty("Twice Tom", "")
local twice = Sight("Twice Tom")
HK(a, 60)
local timers = #sched.timers
HK(a, 60)
check(#sched.timers == timers, "a second honor message while looking again starts no second loop")
sched:advance(3)
twice.dead = true
sched:advance(20)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == h1 + 1 and Pennies(ka, "Anna Stone") == p1 + 3 and not ka:Bounty("Twice Tom"),
  "two kills and a late bounty: two kill pennies and one bounty penny")
check(CountScans(function() sched:advance(5) end) <= #ka.IN_SIGHT, "and the loop stops after the window")

local h2, p2 = Hunts(ka, "Anna Stone"), Pennies(ka, "Anna Stone")
ka:SetBounty("Quick Quinn", "")
local quinn = Sight("Quick Quinn")
HK(a, 60)
sched:advance(2)
quinn.dead = true
HK(a, 60)
sched:advance(20)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == h2 + 1 and Pennies(ka, "Anna Stone") == p2 + 3,
  "a bounty claimed at its own honor message while still looking again is not claimed a second time")

local h3, p3 = Hunts(ka, "Anna Stone"), Pennies(ka, "Anna Stone")
ka:SetBounty("Early Ed", "")
local ed = Sight("Early Ed")
HK(a, 60)
sched:advance(2)
ed.dead = true
sched:advance(1)
HK(a, 60)
sched:advance(20)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == h3 + 1 and Pennies(ka, "Anna Stone") == p3 + 3,
  "a late claim before the target's own honor message: that message pays only the kill")

local h4 = Hunts(ka, "Anna Stone")
ka:SetBounty("Pair Pia", "")
ka:SetBounty("Pair Pete", "")
local pia, pete = Sight("Pair Pia", "nameplate1"), Sight("Pair Pete", "nameplate2")
HK(a, 60)
HK(a, 60)
sched:advance(3)
pia.dead = true
sched:advance(2)
pete.dead = true
sched:advance(20)
a.units.nameplate1, a.units.nameplate2 = nil, nil
check(Hunts(ka, "Anna Stone") == h4 + 2 and not ka:Bounty("Pair Pia") and not ka:Bounty("Pair Pete"),
  "two honor messages and two bounty targets falling late: both are claimed")

local h5 = Hunts(ka, "Anna Stone")
ka:SetBounty("Spirit Sue", "")
local sue = Sight("Spirit Sue")
sched:advance(100)
sue.buffs = { 27827 }
sched:advance(310)
huntLines = {}
HK(a, 60)
sched:advance(20)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == h5 and ka:Bounty("Spirit Sue") and Traced("Spirit Sue as target: last seen alive"),
  "a priest in the spirit is not seen alive by the ticker")

ka:SetBounty("Ghost Gil", "")
local gil = Sight("Ghost Gil")
gil.buffs = { 27827 }
huntLines = {}
a.fire("PLAYER_TARGET_CHANGED")
sched:advance(20)
HK(a, 60)
sched:advance(20)
check(not Traced("Ghost Gil as target: not dead"), "a priest in the spirit never shows as not dead")
gil.buffs = nil
a.units.target = nil

local SECRET = {}
a.env.issecretvalue = function(v) return rawequal(v, SECRET) end
local getAura = a.env.C_UnitAuras.GetAuraDataByIndex
a.env.C_UnitAuras.GetAuraDataByIndex = function(u, i, f)
  if a.units[u] and i <= 2 then return { spellId = SECRET } end
  return getAura(u, i, f)
end
local h6, errors6 = Hunts(ka, "Anna Stone"), #a.errors
ka:SetBounty("Hidden Hal", "")
local hal = Sight("Hidden Hal")
hal.buffs = { 1, 2, 27827 }
HK(a, 60)
sched:advance(20)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == h6 + 1 and #a.errors == errors6, "secret spell ids are skipped, the spirit after them still counts")
a.env.C_UnitAuras.GetAuraDataByIndex = function() return SECRET end
ka:SetBounty("Secret Sid", "")
Sight("Secret Sid")
HK(a, 60)
sched:advance(20)
a.units.target = nil
check(ka:Bounty("Secret Sid") and #a.errors == errors6, "a secret aura table counts as no spirit, without an error")
a.env.C_UnitAuras.GetAuraDataByIndex = getAura
a.env.issecretvalue = nil

local throwing = setmetatable({}, { __index = function() error("secret table") end })
local function Throwing() return throwing end
local errors7 = #a.errors
ka:SetBounty("Throwing Theo", "")
Sight("Throwing Theo")
local p7 = Pennies(ka, "Anna Stone")
a.env.C_UnitAuras.GetAuraDataByIndex = Throwing
HK(a, 60)
a.env.C_UnitAuras.GetAuraDataByIndex = getAura
check(Pennies(ka, "Anna Stone") == p7 + 1 and #a.errors == errors7,
  "an aura table that can't be read costs no kill penny and raises no error")
a.units.target = nil
sched:advance(20)
for i = #a.errors, errors7 + 1, -1 do a.errors[i] = nil end
ka:SetBounty("Stuck Stan", "")
Sight("Stuck Stan")
HK(a, 60)
a.env.C_UnitAuras.GetAuraDataByIndex = Throwing
sched:advance(2)
a.env.C_UnitAuras.GetAuraDataByIndex = getAura
a.units.target = nil
sched:advance(30)
for i = #a.errors, errors7 + 1, -1 do a.errors[i] = nil end
local h8 = Hunts(ka, "Anna Stone")
ka:SetBounty("After Error Al", "")
local al = Sight("After Error Al")
HK(a, 60)
sched:advance(2)
al.dead = true
sched:advance(20)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == h8 + 1, "after an error in the loop late claims still work")

a.env.C_UnitAuras = nil
a.env.UnitBuff = function(u, i)
  local buffs = a.units[u] and a.units[u].buffs
  if buffs and buffs[i] then return "Buff", nil, 0, nil, 0, 0, nil, false, false, buffs[i] end
end
local h9 = Hunts(ka, "Anna Stone")
ka:SetBounty("Old Client Olga", "")
local olga = Sight("Old Client Olga")
olga.buffs = { 5, 27827 }
HK(a, 60)
sched:advance(20)
a.units.target = nil
check(Hunts(ka, "Anna Stone") == h9 + 1, "without C_UnitAuras the spirit is found with UnitBuff")
a.env.C_UnitAuras = { GetAuraDataByIndex = getAura }
a.env.UnitBuff = nil

local scansBefore = CountScans(function() sched:advance(30) end)
ka:HuntLogin()
local scansAfter = CountScans(function() sched:advance(30) end)
check(scansAfter == scansBefore, "logging in again starts no second ticker (" .. scansBefore .. " vs " .. scansAfter .. ")")
check(#a.errors == 0, "no Lua errors in the extra checks")
a.RQ.Trace = rqTrace
check(#a.errors == 0, "no Lua errors")

section("Places on the wire and with older versions")
local function Wire(needle)
  local found
  for _, e in ipairs(bus.log) do if e.prefix == "RQE1" and e.msg:find(needle, 1, true) then found = e.msg end end
  return found
end
local rexWire = Wire(";hides in the barn;")
check(rexWire and rexWire:find(";hides in the barn;Goldshire, Elwynn Forest$") ~= nil, "the place rides at the end of the entry message")
local OldChannel = setmetatable({ tag = "RF", version = 1, types = {}, handlers = {},
  stats = { sent = 0, received = 0, rejected = {} } }, getmetatable(ka.channel))
OldChannel:Define("e", { fields = { { "who", "key" }, { "by", "key" }, { "t", "time" }, { "on", "flag" },
  { "class", "class", opt = true }, { "race", "int", 1, 255, opt = true }, { "level", "int", 1, 100, opt = true },
  { "re", "key", opt = true }, { "note", "text", 120 } } })
local oldTyp, oldMsg = OldChannel:Decode("Anna Stone", rexWire and rexWire:match("^RF;(.*)$"))
check(oldTyp == "e" and oldMsg.who == "Red Rex" and oldMsg.note == "hides in the barn" and oldMsg.class == "WARRIOR",
  "a version without places reads the message as before and skips the place")
check(ka.channel:Encode("e", { who = "Plain Pete", by = "Anna Stone", t = 1763100000, on = true, note = "no place" })
  == "RF;1;e;Plain Pete;Anna Stone;1763100000;1;;;;;no place", "an entry without a place sends the same bytes as before")
ka:Mark("Placed Paul", "steals ore", { place = "Stormwind City" })
sched:advance(30)
b.fire("CHAT_MSG_ADDON", "RQE1", "RF;1;e;Placed Paul;Cora Vale;" .. (b.env.time() + 2) .. ";1;;;;;steals herbs", "GUILD", "Cora Vale-Realm")
check(kb:Entry("Placed Paul").note == "steals herbs" and kb:Entry("Placed Paul").place == "Stormwind City",
  "a newer note from a version without places keeps the place")
local longKey = "Longnamedfellow-" .. string.rep("Farawayrealm", 4)
local longNote = string.rep("n", ka.C.NOTE_MAX)
ka:Mark(longKey, longNote, { place = string.rep("p", 80) })
sched:advance(30)
local longWire = Wire(";" .. longNote .. ";") or ""
local longPlace = longWire:match(";" .. longNote .. ";(p+)$") or ""
check(#longWire <= 250 and #longPlace >= 1 and #longPlace < ka.C.PLACE_MAX and ka:Entry(longKey).place == string.rep("p", ka.C.PLACE_MAX)
  and kb:Entry(longKey) and kb:Entry(longKey).note == longNote,
  ("a long note goes out whole; the place takes what room is left (%d bytes, place %d)"):format(#longWire, #longPlace))
local Page = ka.PageView
local stop, inOrder = 0, true
for _, col in ipairs(Page.COLUMNS) do
  inOrder = inOrder and col[2] >= stop
  stop = col[2] + col[3]
end
check(Page.COLUMNS[4][1] == "COL_WHERE" and inOrder and stop == Page.LIST_W and ka.L.COL_WHERE == "Place" and kb.L.COL_WHERE == "Ort",
  "a Place column after race and class; the columns fill the list without overlapping")
local paulRow
for _, row in ipairs(ka:Entries()) do if row.key == "Placed Paul" then paulRow = row end end
local listRow = Page.CreateRow(a.env.CreateFrame("Frame"))
Page.RenderRow(listRow, paulRow)
check(listRow.cells[4]:GetText() == "Stormwind City" and listRow.cells[5]:GetText() == "" and listRow.cells[6]:GetText() == "steals ore",
  "a row shows the place, no kills yet, then the note")
listRow:GetScript("OnEnter")(listRow)
local tipHasPlace = false
for _, tipLine in ipairs(a.tip.lines) do if tipLine == "Place: Stormwind City" then tipHasPlace = true end end
check(tipHasPlace, "and its tooltip names the place")

section("Kill notes from before places move into the place, for everybody")
local OLD_T = 1763100000
local function OldKillNotes(env, cl)
  World(env, cl)
  env.RavenquillExpeditionRabenfutterDB = { v = 2, guilds = { ["Testgilde@Realm"] = { list = {
    ["Killer En"] = { t = OLD_T + 10, by = "Anna Stone", on = true, note = "Killed me in Duskwood" },
    ["Killer De"] = { t = OLD_T + 20, by = "Bert Hill", on = true, note = "Hat mich in Dun Morogh getötet" },
    ["Killer Placed"] = { t = OLD_T + 30, by = "Anna Stone", on = true, note = "Killed me in Westfall", place = "Moonbrook, Westfall" },
    ["Rude Rob"] = { t = OLD_T + 40, by = "Bert Hill", on = true, note = "camps the bank" },
  } } } }
end
local gina = Kit.Client(sched, bus, "Gina Old", { locale = "enUS", addons = { ADDON }, setup = OldKillNotes, random = Kit.Random(88) })
local ginaStart = #bus.log
gina.login()
sched:advance(5)
local kg = gina.module("Rabenfutter")
local en, de, placed, rude = kg:Entry("Killer En"), kg:Entry("Killer De"), kg:Entry("Killer Placed"), kg:Entry("Rude Rob")
check(en and en.note == "Killed me" and en.place == "Duskwood", "an English kill note becomes \"Killed me\", its zone the place")
check(de and de.note == "Hat mich getötet" and de.place == "Dun Morogh", "a German one stays German")
check(placed and placed.note == "Killed me" and placed.place == "Moonbrook, Westfall", "a place already there is kept")
check(rude and rude.note == "camps the bank" and rude.place == nil, "other notes stay as they are")
check(en.t == OLD_T + 10 and en.by == "Anna Stone" and de.t == OLD_T + 20 and de.by == "Bert Hill" and kg.db.v == 3,
  "time and author unchanged, the store marked as done")
local ginaSent = 0
for i = ginaStart + 1, #bus.log do if bus.log[i].sender == "Gina Old" and bus.log[i].msg:find("^RF;1;e;") then ginaSent = ginaSent + 1 end end
check(ginaSent == 0 and next(kg.sync.pending) == nil, "nothing is sent for it")
kg.migrations[3](kg.db)
check(kg:Entry("Killer En").note == "Killed me" and kg:Entry("Killer En").place == "Duskwood"
  and kg:Entry("Killer De").note == "Hat mich getötet" and kg:Entry("Killer De").place == "Dun Morogh", "running it again changes nothing")
gina.fire("CHAT_MSG_ADDON", "RQE1", "RF;1;e;Killer En;Anna Stone;" .. (OLD_T + 10) .. ";1;;;;;Killed me in Duskwood", "GUILD", "Anna Stone-Realm")
check(kg:Entry("Killer En").note == "Killed me" and kg:Entry("Killer En").t == OLD_T + 10,
  "an older version sending the same entry again doesn't undo it")
gina.fire("CHAT_MSG_ADDON", "RQE1", "RF;1;e;Killer De;Bert Hill;" .. gina.env.time() .. ";1;;;;;Hat mich in Dun Morogh getötet", "GUILD", "Bert Hill-Realm")
check(kg:Entry("Killer De").note == "Hat mich getötet" and kg:Entry("Killer De").place == "Dun Morogh",
  "a newer write of an old kill note from an older version is split the same way")
sched:advance(600)
check(#gina.errors == 0, "no Lua errors")

section("Only who listed a player, or the guild's keeper, takes them off")
do
ka:Mark("Rude Rick", "spits on the mailbox")
sched:advance(20)
kb:Mark("Rude Rick", "spits on the mailbox and dances")
sched:advance(20)
local rick = ka:Store()["Rude Rick"]
check(rick and rick.by == "Bert Hill" and rick.note == "spits on the mailbox and dances" and ka.Owner(rick) == "Anna Stone"
  and kb.Owner(kb:Store()["Rude Rick"]) == "Anna Stone", "a guildmate editing the note keeps who listed him, for both")
local rickWire = Wire(";spits on the mailbox and dances;")
check(rickWire and rickWire:find(";Anna Stone$") ~= nil, "the edit carries who listed him at the end of the message")
local firstRick
for _, e in ipairs(bus.log) do if e.prefix == "RQE1" and e.msg:find(";spits on the mailbox$") then firstRick = e.msg end end
check(firstRick ~= nil,
  "an entry sent by who listed him has no extra field, so its bytes stay as before")
local rickRow
for _, row in ipairs(kb:Entries()) do if row.key == "Rude Rick" then rickRow = row end end
local rickCells = Page.CreateRow(b.env.CreateFrame("Frame"))
Page.RenderRow(rickCells, rickRow)
check(rickCells.cells[7]:GetText() == "Anna Stone", "the By column names who listed him, not who edited last")
check(not kb:CanRemove("Rude Rick") and ka:CanRemove("Rude Rick"), "only Anna may take him off")
local bertRoot = Root()
kb.FillMenu(bertRoot, "Rude Rick")
local offered = false
for _, button in ipairs(bertRoot.buttons) do offered = offered or button.text == "Take off the Raven Food list" end
check(not offered, "Bert's menu doesn't offer to take him off")
kb:Unmark("Rude Rick")
sched:advance(20)
check(kb:IsListed("Rude Rick") and ka:IsListed("Rude Rick") and b.printedMatch("Nur Anna Stone kann Rude Rick von der Liste nehmen.") ~= nil,
  "Bert trying anyway is told who can, and nothing changes")
check(ka:Apply("Rude Rick", { t = a.env.time() + 5, by = "Bert Hill", on = false, note = "" }) == false and ka:IsListed("Rude Rick"),
  "a removal by someone else from an older version is ignored")
ka:Apply("Rude Rick", { t = a.env.time() + 6, by = "Cora Vale", on = true, note = "old version edit" })
check(ka.Owner(ka:Store()["Rude Rick"]) == "Anna Stone", "an edit from an older version without the field keeps who listed him")
check(ka:Apply("Rude Rick", { t = a.env.time() + 7, by = "Ängis Eisenbach", on = false, note = "" }) == true
  and not ka:IsListed("Rude Rick"), "the guild's keeper may take anyone off")
ka:Mark("Rude Rick", "back again")
sched:advance(20)
kb.REMOVERS["Bert Hill"] = true
check(kb:CanRemove("Rude Rick"), "a keeper's own client offers it too")
kb.REMOVERS["Bert Hill"] = nil
ka:Unmark("Rude Rick")
sched:advance(20)
check(not ka:IsListed("Rude Rick") and not kb:IsListed("Rude Rick"), "who listed him takes him off, for the guild too")
kb:Mark("Rude Rick", "Bert's turn")
sched:advance(20)
check(ka.Owner(ka:Store()["Rude Rick"]) == "Bert Hill" and kb:CanRemove("Rude Rick") and not ka:CanRemove("Rude Rick"),
  "listed again, he belongs to whoever listed him this time")
end

section("How often a listed player was killed")
do
ka:Mark("Killable Kurt", "ganks herbalists")
sched:advance(20)
local function KurtKills(k) return (k:Store()["Killable Kurt"] or {}).kills end
Kill(a, "Killable Kurt", 20)
sched:advance(30)
check(KurtKills(ka) == 1 and KurtKills(kb) == 1, "Anna killing him counts once, for the guild too")
Kill(b, "Killable Kurt", 20)
sched:advance(30)
check(KurtKills(ka) == 1 and KurtKills(kb) == 1, "Bert getting honor for the same kill doesn't count it again")
sched:advance(200)
Kill(b, "Killable Kurt", 20)
sched:advance(30)
local kurt = ka:Store()["Killable Kurt"]
check(KurtKills(ka) == 2 and KurtKills(kb) == 2 and kurt.note == "ganks herbalists" and ka.Owner(kurt) == "Anna Stone",
  "a later kill counts again, and the note and who listed him stay")
local kurtWire
for _, e in ipairs(bus.log) do if e.prefix == "RQE1" and e.msg:find(";Killable Kurt;", 1, true) then kurtWire = e.msg end end
check(kurtWire and kurtWire:find(";Anna Stone;2;" .. kurt.killed .. "$") ~= nil, "the count rides at the end of the entry message")
ka:Apply("Killable Kurt", { t = a.env.time() + 10, by = "Cora Vale", on = true, note = "edited", kills = 1, killed = kurt.killed - 300 })
check(KurtKills(ka) == 2 and ka:Store()["Killable Kurt"].note == "edited", "an edit that missed a kill keeps the higher count")
ka:Apply("Killable Kurt", { t = a.env.time() + 11, by = "Cora Vale", on = true, note = "older version" })
check(KurtKills(ka) == 2, "an edit from an older version without the count keeps it")
local kurtRow
for _, row in ipairs(ka:Entries()) do if row.key == "Killable Kurt" then kurtRow = row end end
check(kurtRow and kurtRow.kills == 2, "the list knows how often he was killed")
local unlistedBefore = ka:Store()["Never Listed"]
Kill(a, "Never Listed", 20)
check(unlistedBefore == nil and ka:Store()["Never Listed"] == nil, "killing someone not on the list counts nothing")
sched:advance(200)
ka:Unmark("Killable Kurt")
ka:Mark("Killable Kurt", "back")
local relisted
for _, row in ipairs(ka:Entries()) do if row.key == "Killable Kurt" then relisted = row end end
check(relisted and relisted.kills == 0, "taken off and listed again, he starts from zero")
end

section("Sorting the list by its columns")
do
ka:Apply("Many Deaths", { t = a.env.time() + 30, by = "Cora Vale", on = true, note = "", kills = 7, killed = a.env.time() })
local function Ordered(data, value, desc)
  for i = 2, #data do
    local earlier, later = value(data[i - 1]), value(data[i])
    if earlier ~= later and (earlier == "" or later == "") then
      if earlier == "" then return false end
    elseif desc and earlier < later or (not desc and earlier > later) then
      return false
    end
  end
  return #data > 1
end
if okBuild and parent.list then
  parent.tabs.list:GetScript("OnClick")(parent.tabs.list)
  local heads = parent.heads.list.buttons
  local function Click(column) heads[column]:GetScript("OnClick")(heads[column]) end
  check(heads.COL_KILLS and heads.COL_KILLS.Text:GetText() == "Kills" and heads.COL_NAME.Text:GetText() == "Name",
    "the list has a Kills column and a header button per column")
  local function Arrows()
    local sorted = {}
    for column, button in pairs(heads) do if button.Arrow:IsShown() then sorted[#sorted + 1] = column end end
    return table.concat(sorted, " ")
  end
  check(Arrows() == "COL_WHEN" and heads.COL_WHEN.Arrow._atlas == "auctionhouse-ui-sortarrow",
    "the Auction House sort arrow marks the sorted column, When as the list opens (" .. Arrows() .. ")")
  local r, g, bl = heads.COL_NAME.Text:GetTextColor()
  heads.COL_NAME:GetScript("OnEnter")(heads.COL_NAME)
  local hr, hg, hb = heads.COL_NAME.Text:GetTextColor()
  heads.COL_NAME:GetScript("OnLeave")(heads.COL_NAME)
  check(r == 1 and g == 0.82 and bl == 0 and hr == 1 and hg == 1 and hb == 1,
    "headers are gold like Blizzard's list headers and turn white under the mouse")
  local soundsBeforeSort = #a.sounds
  Click("COL_NAME")
  check(Ordered(parent.list.data, function(e) return e.key:lower() end, false) and #a.sounds == soundsBeforeSort + 1,
    "a click on Name sorts A to Z, with Blizzard's click sound")
  local upRotation = heads.COL_NAME.Arrow._rotation
  check(Arrows() == "COL_NAME" and upRotation == math.pi, "the arrow moves to Name and points up for A to Z")
  Click("COL_NAME")
  check(Ordered(parent.list.data, function(e) return e.key:lower() end, true) and heads.COL_NAME.Arrow._rotation == 0,
    "a second click sorts Z to A, the arrow pointing down")
  Click("COL_KILLS")
  check(parent.list.data[1].key == "Many Deaths" and Ordered(parent.list.data, function(e) return e.kills end, true),
    "Kills sorts the most killed first")
  ka:RefreshPage()
  check(parent.list.data[1].key == "Many Deaths", "and stays sorted when the list changes")
  Click("COL_WHERE")
  check(Ordered(parent.list.data, function(e) return (e.place or ""):lower() end, false), "Place sorts A to Z, players without a place last")
  Click("COL_WHEN")
  check(Ordered(parent.list.data, function(e) return e.t end, true), "When sorts the newest first, as the list opens")
end
local deathsRow
for _, row in ipairs(ka:Entries()) do if row.key == "Many Deaths" then deathsRow = row end end
local deathsCells = Page.CreateRow(a.env.CreateFrame("Frame"))
Page.RenderRow(deathsCells, deathsRow)
check(deathsCells.cells[5]:GetText() == "7", "a row shows how often he was killed")
deathsCells:GetScript("OnEnter")(deathsCells)
local tipKills = false
for _, tipLine in ipairs(a.tip.lines) do tipKills = tipKills or tipLine == "Killed by the guild: 7×" end
check(tipKills, "and its tooltip says it too")
end

section("A store that stays small")
local store = ka:Store()
store["Ancient Gone"] = { t = a.env.time() - 100 * 86400, by = "Anna Stone", on = false, note = "" }
store["Ancient Kept"] = { t = a.env.time() - 100 * 86400, by = "Anna Stone", on = true, note = "still bad" }
store["Broken"] = "nope"
ka:Prune()
check(store["Ancient Gone"] == nil and store["Broken"] == nil and store["Ancient Kept"], "old tombstones and junk go, old marks stay")
for i = 1, 520 do store["Filler" .. i] = { t = i, by = "Anna Stone", on = true, note = "" } end
ka:Prune()
check(Count(ka:Store()) == 500 and store["Evil Guy"], ("capped at 500 entries, oldest dropped first (%d)"):format(Count(ka:Store())))

section("Sharing off")
kb:Option("share").set(false)
local sent = #bus:sentBy("Bert Hill")
kb:Mark("Private Pat", "mine")
sched:advance(60)
check(#bus:sentBy("Bert Hill") == sent and not ka:IsListed("Private Pat"), "nothing goes out")
check(#a.errors == 0 and #b.errors == 0 and #c.errors == 0 and #d.errors == 0, "no Lua errors")
Kit.finish()
