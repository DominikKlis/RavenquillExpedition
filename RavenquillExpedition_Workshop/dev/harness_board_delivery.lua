local H = dofile((arg[0]:gsub("[^/\\]*$", "")) .. "uikit.lua")
local env, GCA, check, section, advance, fire, ns = H.env, H.GCA, H.check, H.section, H.advance, H.fire, H.ns
H.lateGlobals()

local LW, VEST, HILLMAN = "Leatherworking", 2160, 3762
local roster = { { "Alice Wren", "MAGE", true }, { "Bob Marsh", "WARRIOR", true } }
env.GetNumGuildMembers = function() return #roster end
env.GetGuildRosterInfo = function(i)
  local r = roster[i]
  if r then return r[1], "Member", 1, 40, r[2], "Zone", "", "", r[3], 0, r[2] end
end
GCA.RQ:ReadRoster()
local printed = {}
GCA.Print = function(_, ...) printed[#printed + 1] = table.concat({ ... }, " ") end

local now = GCA.RQ:Now()
local K = GCA.OrderKey
local function Put(m)
  m.note = m.note or ""
  return assert(GCA.board:Apply(K(m), m, m.by, false), "order refused: " .. tostring(m.id))
end
local function state(o) return GCA:Order(K(o)).state end
local hillmanItem = GCA:RecipeRow(LW, HILLMAN).itemID
local vestItem = GCA:RecipeRow(LW, VEST).itemID

local twoVests = Put({ requester = "Me Stone", id = 201, prof = LW, spell = HILLMAN, qty = 2, state = "crafted", crafter = "Alice Wren", seq = 3,
  by = "Alice Wren", t = now - 100 })
local bobsVest = Put({ requester = "Me Stone", id = 202, prof = LW, spell = VEST, qty = 1, state = "crafted", crafter = "Bob Marsh", seq = 3,
  by = "Bob Marsh", t = now - 90 })
local stillClaimed = Put({ requester = "Me Stone", id = 203, prof = LW, spell = VEST, qty = 1, state = "claimed", crafter = "Alice Wren", seq = 2,
  by = "Alice Wren", t = now - 80 })
local forAlice = Put({ requester = "Alice Wren", id = 204, prof = LW, spell = HILLMAN, qty = 1, state = "crafted", crafter = "Bob Marsh", seq = 3,
  by = "Bob Marsh", t = now - 70 })

env.ERR_TRADE_COMPLETE = "Trade complete."
local partner, offered = nil, {}
env.UnitName = function(u)
  if u == "player" then return "Me", "Stone" end
  if u == "NPC" and partner then return partner[1], partner[2] end
end
env.UnitNameUnmodified = env.UnitName
env.GetTradeTargetItemLink = function(i) return offered[i] and ("|Hitem:" .. offered[i][1] .. "::::|h[x]|h") end
env.GetTradeTargetItemInfo = function(i) if offered[i] then return "x", 134, offered[i][2] end end
local function Trade(who, items, completes)
  partner, offered = who, {}
  fire("TRADE_SHOW")
  offered = items
  fire("TRADE_TARGET_ITEM_CHANGED", 1)
  fire("TRADE_ACCEPT_UPDATE", 1, 1)
  fire("TRADE_CLOSED")
  if completes then fire("UI_INFO_MESSAGE", 0, env.ERR_TRADE_COMPLETE) end
  advance(1)
end

section("A completed trade with the crafter confirms the order")
Trade({ "Alice", "Wren" }, { { hillmanItem, 1 } }, false)
check(state(twoVests) == "crafted", "a trade that is closed without completing confirms nothing")
Trade({ "Alice", "Wren" }, { { hillmanItem, 1 } }, true)
check(state(twoVests) == "crafted", "1 of 2 handed over: the order waits for the rest")
Trade({ "Bob", "Marsh" }, { { hillmanItem, 1 } }, true)
check(state(twoVests) == "crafted", "the same item from someone who is not the crafter counts for nothing")
local before = #printed
Trade({ "Alice", "Wren" }, { { hillmanItem, 1 }, { vestItem, 1 } }, true)
check(state(twoVests) == "done", "the second one arrives: the order is Received by itself")
check(state(stillClaimed) == "claimed", "an order the crafter has not marked crafted yet stays as it is")
check(#printed == before + 1 and printed[#printed]:find("Alice Wren", 1, true) ~= nil,
  "one chat line says the order was confirmed: " .. tostring(printed[#printed]))

section("Taking the item from the crafter's mail confirms the order")
local inbox = { { "Carl", vestItem, 1 }, { "Bob", vestItem, 1 } }
env.GetInboxHeaderInfo = function(i) if inbox[i] then return nil, nil, inbox[i][1], "subject", 0, 0, 3, 1 end end
env.GetInboxItem = function(i, slot) if inbox[i] and slot == 1 then return "x", inbox[i][2], 134, inbox[i][3], 2, true end end
env.TakeInboxItem = function() end
env.AutoLootMailItem = function() end
fire("MAIL_SHOW")
fire("MAIL_SHOW")
env.TakeInboxItem(1, 1)
check(state(bobsVest) == "crafted", "the item from someone else's mail counts for nothing")
env.AutoLootMailItem(2)
check(state(bobsVest) == "done", "the crafter's mail, sender shown by first name only: Received by itself")
check(state(forAlice) == "crafted", "another player's order is never confirmed for them")

check(#H.client.errors == 0, "no Lua errors: " .. tostring(H.client.errors[1]))
H.finish()
