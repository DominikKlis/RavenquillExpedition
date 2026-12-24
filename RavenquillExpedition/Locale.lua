local ADDON, ns = ...
local GS = ns.GS

function GS.NewLocale(tables)
  tables = type(tables) == "table" and tables or {}
  local client = GS.Plain(GS.SafeCall(GetLocale), "string") or "enUS"
  local own, en = tables[client] or {}, tables.enUS or {}
  return setmetatable({}, { __index = function(t, k)
    local v = own[k]
    if v == nil then v = en[k] end
    if v == nil then v = k end
    rawset(t, k, v)
    return v
  end })
end

GS.OverviewL = GS.NewLocale({
  enUS = {
    TITLE = "Ravenquill Expedition", CRAFT_TITLE = "Guild Workshop", HONOR_TITLE = "Hall of Honor",
    OPEN = "Open", OPEN_WINDOW = "Open %s", BACK = "« Back", OVERVIEW = "Overview", SETTINGS = "Settings",
    ENABLE_HINT = "Disabled – enable it in the AddOns list at character select.",
    MISSING = "Not installed.", DISABLED = "Disabled", NOT_INSTALLED = "Not installed",
    SYNC = "Guild sync: %s", SYNC_OK = "|cff33ff33ok|r",
    SYNC_SLOW = "|cffff8800slow – our messages don't come back|r", SYNC_IDLE = "|cffaaaaaanothing sent yet|r",
    SYNC_LOCKED = "|cffff8800waiting for the boss fight to end|r",
    SLOW_WARNING = "guild sync: our messages don't come back – sending slowly now (1 per 5 min). /rq: \"Try again now\".",
    SYNC_RETRY = "Try again now",
    SYNC_DETAIL = "%d delivered, %d waiting", PEERS = "With Ravenquill: %d in the guild, %d online",
    GUILD_MOTD = "Guild message",
    NO_GUILD = "no guild", LEGACY = "older version – update it to get its options here", LOADED = "loaded",
    NO_OPTIONS = "This module has no options.",
    COPY_HINT = "Ctrl+A, then Ctrl+C to copy. Esc closes.", SHOW_LAUNCHER = "Show the minimap button",
    COPY_DIAG = "Copy diagnostics",
    NEWER_VERSION = "%s runs a newer version (%s, you have %s). Update with CurseForge or WowUp.",
    NEWER_FORMAT = "%s sends guild data in a newer format than this version reads. Update with CurseForge or WowUp.",
    UPDATE_TO = "|cffff8800update to %s|r", UPDATE_ANY = "|cffff8800update available|r",
    PEER_VERSIONS = "Guildmates with Ravenquill Expedition",
    CONFIRM = "Click again to confirm",
    API_TOO_OLD = "%s needs a newer Ravenquill Expedition core (API %d, this one has %d). Update the core addon.",
    NOW_TITLE = "Now in the guild", ONLINE_TITLE = "Online now", ONLINE_MORE = "… and %d more",
    GOAL_TITLE = "Next raid", GOAL_SET = "Set the next raid", GOAL_SET_BY = "Set by %s.",
    GOAL_PICK_TITLE = "Set the next raid",
    GOAL_PICK_HINT = "Everyone with Ravenquill sees it until an officer sets another one.",
    GOAL_RAID_LABEL = "Raid", GOAL_APPLY = "Set as the next raid",
    RAID_zg = "Zul'Gurub", RAID_mc = "Molten Core", RAID_ony = "Onyxia's Lair", RAID_bwl = "Blackwing Lair",
    RAID_aq20 = "Ruins of Ahn'Qiraj", RAID_aq40 = "Temple of Ahn'Qiraj", RAID_naxx = "Naxxramas",
    RAID_barrow = "The Barrow Deeps", RAID_hyjal = "Hyjal Summit",
    GOAL_PICK_TITLE_DATE = "Plan the next raid",
    GOAL_PICK_HINT_DATE = "Everyone with Ravenquill sees raid and date until an officer sets something else.",
    GOAL_DAY_LABEL = "Day", GOAL_TIME_LABEL = "Time", GOAL_NO_DATE = "no date yet", GOAL_APPLY_DATE = "Set",
    GOAL_DATE = "%s, %d %s", GOAL_TIME = "%d:%02d", GOAL_TODAY = "today", GOAL_TOMORROW = "tomorrow", GOAL_IN_DAYS = "in %d days",
    WEEKDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" },
    MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" },
  },
  deDE = {
    CRAFT_TITLE = "Gildenwerkstatt", HONOR_TITLE = "Ehrenhalle",
    OPEN = "Öffnen", OPEN_WINDOW = "%s öffnen", BACK = "« Zurück", OVERVIEW = "Übersicht", SETTINGS = "Einstellungen",
    ENABLE_HINT = "Deaktiviert – in der AddOn-Liste bei der Charakterauswahl einschalten.",
    MISSING = "Nicht installiert.", DISABLED = "Deaktiviert", NOT_INSTALLED = "Nicht installiert",
    SYNC = "Gilden-Sync: %s", SYNC_OK = "|cff33ff33ok|r",
    SYNC_SLOW = "|cffff8800langsam – unsere Nachrichten kommen nicht zurück|r", SYNC_IDLE = "|cffaaaaaanoch nichts gesendet|r",
    SYNC_LOCKED = "|cffff8800wartet auf das Ende des Bosskampfs|r",
    SLOW_WARNING = "Gilden-Sync: unsere Nachrichten kommen nicht zurück – sende jetzt langsam (1 alle 5 Min.). /rq: \"Jetzt erneut versuchen\".",
    SYNC_RETRY = "Jetzt erneut versuchen",
    SYNC_DETAIL = "%d zugestellt, %d wartend", PEERS = "Mit Ravenquill: %d in der Gilde, %d online",
    GUILD_MOTD = "Gildennachricht",
    NO_GUILD = "keine Gilde", LEGACY = "ältere Version – aktualisieren, dann erscheinen ihre Optionen hier", LOADED = "geladen",
    NO_OPTIONS = "Dieses Modul hat keine Optionen.",
    COPY_HINT = "Strg+A, dann Strg+C zum Kopieren. Esc schließt.", SHOW_LAUNCHER = "Minimap-Knopf zeigen",
    COPY_DIAG = "Diagnose kopieren",
    NEWER_VERSION = "%s nutzt eine neuere Version (%s, du hast %s). Bitte mit CurseForge oder WowUp aktualisieren.",
    NEWER_FORMAT = "%s sendet Gildendaten in einem neueren Format, als diese Version lesen kann. Bitte mit CurseForge oder WowUp aktualisieren.",
    UPDATE_TO = "|cffff8800Update auf %s|r", UPDATE_ANY = "|cffff8800Update verfügbar|r",
    PEER_VERSIONS = "Gildenmitglieder mit Ravenquill Expedition",
    CONFIRM = "Zum Bestätigen erneut klicken",
    API_TOO_OLD = "%s braucht einen neueren Ravenquill-Expedition-Kern (API %d, dieser hat %d). Bitte den Kern aktualisieren.",
    NOW_TITLE = "Jetzt in der Gilde", ONLINE_TITLE = "Gerade online", ONLINE_MORE = "… und %d weitere",
    GOAL_TITLE = "Nächster Schlachtzug", GOAL_SET = "Nächsten Schlachtzug festlegen", GOAL_SET_BY = "Festgelegt von %s.",
    GOAL_PICK_TITLE = "Nächsten Schlachtzug festlegen",
    GOAL_PICK_HINT = "Alle mit Ravenquill sehen ihn, bis ein Offizier einen anderen festlegt.",
    GOAL_RAID_LABEL = "Schlachtzug", GOAL_APPLY = "Als nächsten Schlachtzug festlegen",
    RAID_zg = "Zul'Gurub", RAID_mc = "Geschmolzener Kern", RAID_ony = "Onyxias Hort", RAID_bwl = "Pechschwingenhort",
    RAID_aq20 = "Ruinen von Ahn'Qiraj", RAID_aq40 = "Tempel von Ahn'Qiraj", RAID_naxx = "Naxxramas",
    RAID_barrow = "The Barrow Deeps", RAID_hyjal = "Hyjal Summit",
    GOAL_PICK_TITLE_DATE = "Nächsten Schlachtzug planen",
    GOAL_PICK_HINT_DATE = "Alle mit Ravenquill sehen Raid und Termin, bis ein Offizier etwas anderes festlegt.",
    GOAL_DAY_LABEL = "Tag", GOAL_TIME_LABEL = "Uhrzeit", GOAL_NO_DATE = "noch kein Termin", GOAL_APPLY_DATE = "Festlegen",
    GOAL_DATE = "%s, %d. %s", GOAL_TIME = "%d:%02d Uhr", GOAL_TODAY = "heute", GOAL_TOMORROW = "morgen", GOAL_IN_DAYS = "in %d Tagen",
    WEEKDAYS = { "So", "Mo", "Di", "Mi", "Do", "Fr", "Sa" },
    MONTHS = { "Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez" },
  },
})
