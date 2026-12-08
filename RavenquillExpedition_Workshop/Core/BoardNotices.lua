local ADDON, ns = ...
local GCA, L = ns.GCA, ns.L
local RQ = GCA.RQ
local ORDERS_ICON = "Interface\\Icons\\INV_Misc_Note_01"

function GCA:OrderChatOn()
  local s = self:Settings()
  return not (s and s.orderChatOff)
end

function GCA:OrderItemText(o)
  local r = self:RecipeRow(o.prof, o.spell)
  local info = r and r.itemID and self:GetInfo(r.itemID)
  return o.qty .. "× " .. (info and (info.link or info.name) or (r and r.name) or "?")
end

local function Changed(o, old, field) return not old or old[field] ~= o[field] end

local NOTICES = {
  { key = "NOTICE_NEW", who = "requester", when = function(self, o, old, me)
    return old == nil and o.state == "open" and o.requester ~= me and self:OrderChatOn() and self:IsKnown(o.spell, o.prof)
  end },
  { key = "NOTICE_CLAIMED", who = "crafter", when = function(_, o, old, me)
    return o.requester == me and o.state == "claimed" and (Changed(o, old, "state") or Changed(o, old, "crafter"))
  end },
  { key = "NOTICE_CRAFTED", who = "crafter", when = function(_, o, old, me)
    return o.requester == me and o.state == "crafted" and Changed(o, old, "state")
  end },
  { key = "NOTICE_CANCELLED", who = "requester", when = function(_, o, old, me)
    return old ~= nil and old.crafter == me and o.state == "cancelled" and old.state ~= "cancelled"
  end },
  { key = "NOTICE_TAKEN", who = "crafter", when = function(_, o, old, me)
    return old ~= nil and old.crafter == me and o.crafter ~= nil and o.crafter ~= me
  end },
}

function GCA:NoticeOrder(o, old, sender, relayed)
  local me = RQ:PlayerKey()
  if relayed or not me or sender == me then return end
  for _, n in ipairs(NOTICES) do
    if n.when(self, o, old, me) then return self:Print(string.format(L[n.key], o[n.who], self:OrderItemText(o))) end
  end
end

local WAITING = { { "craftable", "ENTRY_ORDERS_CRAFTABLE" }, { "jobs", "ENTRY_ORDERS_JOBS" }, { "confirm", "ENTRY_ORDERS_CONFIRM" } }

function GCA:OrdersWaitingLines(n)
  local lines = {}
  for _, w in ipairs(WAITING) do
    if n[w[1]] > 0 then lines[#lines + 1] = string.format(L[w[2]], n[w[1]]) end
  end
  return lines
end

local OPENS = { { "jobs", "jobs" }, { "confirm", "mine" }, { "craftable", "craftable" } }

local function FirstList(n)
  for _, w in ipairs(OPENS) do
    if n[w[1]] > 0 then return w[2] end
  end
end

function GCA:OverviewNow()
  if not self.db then return end
  local n = self:OrdersWaiting()
  if n.total == 0 then return {} end
  local list = FirstList(n)
  return { { icon = ORDERS_ICON, title = L.VIEW_ORDERS, line = table.concat(self:OrdersWaitingLines(n), " · "), action = L.NOW_VIEW,
    open = function()
      self:OpenView("orders")
      self.UI:SelectOrderList(list)
    end } }
end
