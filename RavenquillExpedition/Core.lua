local ADDON, ns = ...

local GS = {}
_G.RavenquillExpedition = GS
GS.API = 2

local function IsSecret(v)
  if issecretvalue and issecretvalue(v) then return true end
  if canaccessvalue and v ~= nil and not canaccessvalue(v) then return true end
  return false
end
GS.IsSecret = IsSecret

function GS.Plain(v, typ)
  if v == nil or IsSecret(v) then return nil end
  if typ and type(v) ~= typ then return nil end
  return v
end

function GS.Bool(v)
  if IsSecret(v) then return false end
  return v and true or false
end

local function pack(...) return { n = select("#", ...), ... } end

local function SafeCall(fn, ...)
  if type(fn) ~= "function" then return end
  local r = pack(pcall(fn, ...))
  if not r[1] then return end
  return unpack(r, 2, r.n)
end
GS.SafeCall = SafeCall

function GS:AddOnVersion(addon)
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  return GS.Plain(SafeCall(get, addon, "Version"), "string") or "dev"
end
GS.version = GS:AddOnVersion(ADDON)

local function ReleaseParts(v)
  if type(v) ~= "string" then return end
  local major, minor, patch, pre = v:match("^(%d+)%.(%d+)%.(%d+)%-?([%w%.]*)$")
  if major then return { tonumber(major), tonumber(minor), tonumber(patch), pre } end
end

function GS.IsRelease(v) return ReleaseParts(v) ~= nil end

function GS.NewerVersion(a, b)
  local x, y = ReleaseParts(a), ReleaseParts(b)
  if not (x and y) then return false end
  for i = 1, 3 do
    if x[i] ~= y[i] then return x[i] > y[i] end
  end
  if x[4] == y[4] then return false end
  if x[4] == "" or y[4] == "" then return x[4] == "" end
  return x[4] > y[4]
end

function GS:Trace(cat, msg, data) end

function GS:Call(fn, ...)
  if type(fn) ~= "function" then return end
  local args = pack(...)
  local r = pack(xpcall(function() return fn(unpack(args, 1, args.n)) end, function(err)
    local msg = tostring(err)
    local trace = debugstack and debugstack(2, 8, 4)
    GS:Trace("err", msg, trace)
    if GS.db then GS.db.lastError = { t = time(), msg = msg, trace = trace } end
    local h = geterrorhandler and geterrorhandler()
    if h then pcall(h, msg) end
    return msg
  end))
  if not r[1] then return end
  return unpack(r, 2, r.n)
end

GS.CHAT = { OWN = "ffc69cff", SUITE = "Ravenquill", GUILD = "Guild", GUILD_RGB = { 0.25, 1, 0.25 } }

local function Joined(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
  return table.concat(parts, " ")
end

local function Head(channel, tag)
  if tag then return "[" .. channel .. "] [" .. tag .. "]:" end
  return "[" .. channel .. "]:"
end

local function Tap(line)
  if GS.chatTap then GS.chatTap(line) end
end

function GS.Print(tag, ...)
  local line = "|c" .. GS.CHAT.OWN .. Head(GS.CHAT.SUITE, tag) .. "|r " .. Joined(...)
  Tap(line)
  print(line)
end

local function GuildColor()
  local info = type(ChatTypeInfo) == "table" and ChatTypeInfo.GUILD
  local r = type(info) == "table" and GS.Plain(info.r, "number")
  local g = r and GS.Plain(info.g, "number")
  local b = g and GS.Plain(info.b, "number")
  if b then return r, g, b end
  return unpack(GS.CHAT.GUILD_RGB)
end

function GS.PrintGuild(tag, ...)
  local channel = GS.Plain(CHAT_MSG_GUILD, "string") or GS.CHAT.GUILD
  local line = Head(channel, tag) .. " " .. Joined(...)
  Tap(line)
  local frame = DEFAULT_CHAT_FRAME
  if not (frame and frame.AddMessage) then return print(line) end
  frame:AddMessage(line, GuildColor())
end

local build = select(4, GetBuildInfo()) or 0
GS.IS_FOREVER = build >= 16000 and build < 20000

function GS:Now()
  local t = GS.Plain(SafeCall(GetServerTime), "number")
  return t or time()
end

function GS:InInstance()
  local inside = SafeCall(IsInInstance)
  return (GS.Plain(inside) and true) or false
end

function GS:MaxLevel()
  return math.max(60, GS.Plain(SafeCall(GetMaxPlayerLevel), "number") or 60)
end

function GS.FormatToPattern(fmt)
  fmt = GS.Plain(fmt, "string")
  if not fmt then return end
  local f = fmt:gsub("%%(%d+)%$([sd])", "%%%2")
  local out, i = {}, 1
  while i <= #f do
    local c = f:sub(i, i)
    if c == "%" then
      local n = f:sub(i + 1, i + 1)
      if n == "s" then out[#out + 1] = "(.+)"
      elseif n == "d" then out[#out + 1] = "(%d+)"
      elseif n == "%" then out[#out + 1] = "%%"
      else return end
      i = i + 2
    else
      out[#out + 1] = c:find("[%(%)%.%[%]%*%+%-%?%^%$]") and ("%" .. c) or c
      i = i + 1
    end
  end
  local p = "^" .. table.concat(out) .. "$"
  if not pcall(string.match, "", p) then return end
  return p
end

function GS.Cut(s, n)
  if type(s) ~= "string" then return "" end
  if #s <= n then return s end
  s = s:sub(1, n)
  local i = #s
  while i > 0 and s:byte(i) >= 0x80 and s:byte(i) < 0xC0 do i = i - 1 end
  if i > 0 and s:byte(i) >= 0xC0 then
    local need = s:byte(i) >= 0xF0 and 4 or s:byte(i) >= 0xE0 and 3 or 2
    if #s - i + 1 < need then s = s:sub(1, i - 1) end
  end
  return s
end

ns.GS = GS
