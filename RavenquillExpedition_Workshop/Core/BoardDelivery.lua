local ADDON, ns = ...
local GCA, L = ns.GCA, ns.L
local RQ = GCA.RQ
local SafeCall = RQ.SafeCall
local TRADE_SLOTS, MAIL_SLOTS = 6, 16

local handedOver, trade, mailHooked = {}, nil, false

local function ItemIdOf(link)
  link = GCA.Plain(link, "string")
  return link and tonumber(link:match("item:(%d+)")) or nil
end

local function FromCrafter(o, sender)
  if sender == o.crafter then return true end
  local given = sender .. RQ.SurnameSeparator()
  return o.crafter:sub(1, #given) == given
end

local function AwaitedFrom(sender, itemID)
  local out = {}
  for _, o in ipairs(GCA:OrderLists().mine) do
    local recipe = GCA:RecipeRow(o.prof, o.spell)
    if o.state == "crafted" and recipe and recipe.itemID == itemID and FromCrafter(o, sender) then out[#out + 1] = o end
  end
  table.sort(out, function(a, b) return a.t < b.t end)
  return out
end

local function Confirm(self, o)
  handedOver[GCA.OrderKey(o)] = nil
  if self:ActOnOrder(o, "done") then self:Print(string.format(L.NOTICE_DELIVERED, o.crafter, self:OrderItemText(o))) end
end

function GCA:ReceiveOrderItems(sender, itemID, count)
  sender = RQ:NormName(sender)
  if not (sender and type(itemID) == "number" and type(count) == "number" and count > 0) then return end
  for _, o in ipairs(AwaitedFrom(sender, itemID)) do
    local key = GCA.OrderKey(o)
    local had = handedOver[key] or 0
    local used = math.min(o.qty - had, count)
    handedOver[key], count = had + used, count - used
    if handedOver[key] >= o.qty then Confirm(self, o) end
    if count <= 0 then return end
  end
end

local function TradeTargetItems()
  local items = {}
  for slot = 1, TRADE_SLOTS do
    local itemID = ItemIdOf(SafeCall(GetTradeTargetItemLink, slot))
    local count = select(3, SafeCall(GetTradeTargetItemInfo, slot))
    if itemID and type(count) == "number" then items[#items + 1] = { itemID, count } end
  end
  return items
end

local function NoteTradeItems()
  if trade then trade.items = TradeTargetItems() end
end

GCA:RegisterEvent("TRADE_SHOW", function() trade = { partner = RQ:UnitKey("NPC"), items = {} } end)
GCA:RegisterEvent("TRADE_TARGET_ITEM_CHANGED", NoteTradeItems)
GCA:RegisterEvent("TRADE_ACCEPT_UPDATE", NoteTradeItems)
GCA:RegisterEvent("UI_INFO_MESSAGE", function(self, _, message)
  if not (trade and message ~= nil and message == ERR_TRADE_COMPLETE) then return end
  local done = trade
  trade = nil
  for _, item in ipairs(done.items) do self:ReceiveOrderItems(done.partner, item[1], item[2]) end
end)

local function MailItemTaken(index, slot)
  local sender = select(3, SafeCall(GetInboxHeaderInfo, index))
  local _, itemID, _, count = SafeCall(GetInboxItem, index, slot)
  GCA:ReceiveOrderItems(sender, itemID, count)
end

GCA:RegisterEvent("MAIL_SHOW", function()
  if mailHooked or type(hooksecurefunc) ~= "function" then return end
  mailHooked = true
  hooksecurefunc("TakeInboxItem", function(index, slot) RQ:Call(MailItemTaken, index, slot) end)
  hooksecurefunc("AutoLootMailItem", function(index)
    for slot = 1, MAIL_SLOTS do RQ:Call(MailItemTaken, index, slot) end
  end)
end)
