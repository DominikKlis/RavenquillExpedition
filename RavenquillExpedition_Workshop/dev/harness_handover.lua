local DEV = (arg[0]:gsub("[^/\\]*$", ""))
local Kit = dofile(DEV .. "../../RavenquillExpedition/dev/testkit.lua")
local check, section = Kit.check, Kit.section
local TocFiles = dofile(Kit.ADDONS .. "RavenquillExpedition/dev/toc.lua")

local LEFTOVER, WORKSHOP = "RavenquillExpedition_CraftAdvisor", "RavenquillExpedition_Workshop"

local function Copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = Copy(x) end
  return out
end

local function Login(saved)
  local c = Kit.Client(Kit.Scheduler(), nil, "Anna Stone", { addons = { LEFTOVER, WORKSHOP }, setup = function(env)
    env.RavenquillExpeditionCraftDB = saved.old
    env.RavenquillExpeditionWorkshopDB = saved.new
  end })
  c.login()
  return c, c.module("Craft")
end

local function TocField(addon, field)
  for line in io.lines(Kit.ADDONS .. addon .. "/" .. addon .. ".toc") do
    local value = line:match("^##%s*" .. field .. ":%s*(.-)%s*$")
    if value then return value end
  end
end

section("The game loads the leftover folder's SavedVariables before the Workshop")
check(TocField(LEFTOVER, "SavedVariables") == "RavenquillExpeditionCraftDB" and #TocFiles(Kit.ADDONS .. LEFTOVER) == 0,
  "the leftover Craft Advisor folder declares the old SavedVariables and runs no code")
check(TocField(WORKSHOP, "SavedVariables") == "RavenquillExpeditionWorkshopDB"
  and (TocField(WORKSHOP, "OptionalDeps") or ""):find(LEFTOVER, 1, true) ~= nil,
  "the Workshop saves under its own name and loads after the leftover folder")

section("First login after the rename: the Craft Advisor's data becomes the Workshop's")
local dora = { time = 5, class = "WARRIOR", level = 35, items = { [5] = "item:2300::::" } }
local A, craftA = Login({ old = { settings = { guildOnly = false }, members = { ["Dora Field"] = dora } } })
local savedA = A.env.RavenquillExpeditionWorkshopDB
check(craftA and craftA.db == savedA and savedA.members["Dora Field"] == dora and craftA.settings.guildOnly == false,
  "the guildmate's gear and the settings are in the Workshop and in what it saves")
check(A.env.RavenquillExpeditionCraftDB == nil, "the old global is cleared, so the leftover folder saves an empty file")
check(#A.errors == 0, "no Lua error: " .. tostring(A.errors[1]))

section("Next login: the handover does nothing")
local loaded = Copy(savedA)
local B, craftB = Login({ new = loaded })
check(craftB.db == loaded and B.env.RavenquillExpeditionWorkshopDB == loaded and loaded.members["Dora Field"] ~= nil
  and craftB.settings.guildOnly == false, "the Workshop keeps the table it loaded from its own file")
check(B.env.RavenquillExpeditionCraftDB == nil, "the old global stays empty")

section("Both files have data: the Workshop's own wins, the old file is left alone")
local own = { settings = { guildOnly = true }, members = { ["Bert Hill"] = { time = 9, class = "DRUID", level = 30, items = {} } } }
local leftover = { settings = { guildOnly = false }, members = { ["Dora Field"] = Copy(dora) } }
local C, craftC = Login({ old = leftover, new = own })
check(craftC.db == own and own.members["Bert Hill"] and own.members["Dora Field"] == nil and craftC.settings.guildOnly == true,
  "an existing Workshop db is never overwritten")
check(C.env.RavenquillExpeditionCraftDB == leftover and leftover.members["Dora Field"] ~= nil,
  "the old data it did not take stays in the old file")

Kit.finish()
