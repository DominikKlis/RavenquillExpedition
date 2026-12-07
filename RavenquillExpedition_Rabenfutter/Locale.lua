local ADDON, ns = ...

local L = {
  TITLE = "Raven Food",
  OV_STATUS = "%d on the list",

  MENU_ADD = "Put on the Raven Food list",
  MENU_EDIT = "Edit Raven Food note",
  MENU_REMOVE = "Take off the Raven Food list",
  POPUP_NOTE = "Why is %s raven food?",
  POPUP_NAME = "Who becomes raven food?",
  ACCEPT = "OK", CANCEL = "Cancel",

  ADDED = "%s is now on the list.",
  REMOVED = "%s is no longer on the list.",
  GUILD_ADDED = "%s put %s on the list: %s",
  GUILD_ADDED_PLAIN = "%s put %s on the list.",
  KILLED_BY_OFFER = "%s killed you. %s",
  KILLER_WHO = "%s (%s)", LINK_ADD = "Put on the list", OFFER_GONE = "%s is already on the list.",
  KILLED_BY_LISTED = "%s killed you (already on the list).",
  NOTE_KILLED = "Killed me in %s",
  ZONE_UNKNOWN = "an unknown place",

  ALERT = "Raven food: %s",
  ALERT_NOTE = "Raven food: %s (%s)",
  SEEN_TARGET = "your target", SEEN_MOUSEOVER = "under your mouse", SEEN_NAMEPLATE = "nameplate",
  ALERT_WHERE = "%s spotted (%s)",

  COL_NAME = "Name", COL_LEVEL = "Lvl", COL_WHO = "Race / class", COL_NOTE = "Note", COL_BY = "By", COL_WHEN = "When",
  TIP_WHO = "Level %s %s",
  PAGE_EMPTY = "Nobody on the list yet. Right-click a player: Put on the Raven Food list.",
  PAGE_HINT = "Click a name: edit the note · right-click: more",
  ADD_BUTTON = "Add player",
  DAYS_AGO = "%d d ago", HOURS_AGO = "%d h ago", JUST_NOW = "just now",

  HEADER_GUILD = "Guild",
  SETTING_SHARE = "Share my list with the guild",
  TT_SHARE = "Players you add or remove go to guildmates who run Raven Food, and you answer when they log in and ask what they missed.",
  SETTING_ANNOUNCE = "Tell me when guildmates add someone",
  HEADER_ALERT = "When a listed player shows up",
  SETTING_BANNER = "Warning in the middle of the screen",
  SETTING_SOUND = "Warning sound",
  SETTING_SKULL = "Mark them with a skull",
  TT_SKULL = "A skull, like the raid marker, on their nameplate and on the target frame. Only you see it; a real raid marker on your target takes its place.",
  SETTING_GAP = "Warn again about the same player after",
  TT_GAP = "Minutes until the same player can warn you again.",
  GAP_FORMAT = "%d min",
  HEADER_DEATH = "After a PvP death",
  SETTING_KILLERS = "Offer to list whoever killed me",
  TT_KILLERS = "After a player kills you, the chat names them with a [Put on the list] link. Only in the open world, not in battlegrounds or dungeons. The note says where it happened; you can change it on the list.",
}

local deDE = {
  TITLE = "Rabenfutter",
  OV_STATUS = "%d auf der Liste",

  MENU_ADD = "Auf die Rabenfutter-Liste",
  MENU_EDIT = "Rabenfutter-Notiz bearbeiten",
  MENU_REMOVE = "Von der Rabenfutter-Liste nehmen",
  POPUP_NOTE = "Warum wird %s Rabenfutter?",
  POPUP_NAME = "Wer wird Rabenfutter?",
  ACCEPT = "OK", CANCEL = "Abbrechen",

  ADDED = "%s steht jetzt auf der Liste.",
  REMOVED = "%s steht nicht mehr auf der Liste.",
  GUILD_ADDED = "%s hat %s auf die Liste gesetzt: %s",
  GUILD_ADDED_PLAIN = "%s hat %s auf die Liste gesetzt.",
  KILLED_BY_OFFER = "%s hat dich getötet. %s",
  KILLER_WHO = "%s (%s)", LINK_ADD = "Auf die Liste", OFFER_GONE = "%s steht schon auf der Liste.",
  KILLED_BY_LISTED = "%s hat dich getötet (steht schon auf der Liste).",
  NOTE_KILLED = "Hat mich in %s getötet",
  ZONE_UNKNOWN = "einem unbekannten Gebiet",

  ALERT = "Rabenfutter: %s",
  ALERT_NOTE = "Rabenfutter: %s (%s)",
  SEEN_TARGET = "dein Ziel", SEEN_MOUSEOVER = "unter der Maus", SEEN_NAMEPLATE = "Namensplakette",
  ALERT_WHERE = "%s gesichtet (%s)",

  COL_NAME = "Name", COL_LEVEL = "Lvl", COL_WHO = "Volk / Klasse", COL_NOTE = "Notiz", COL_BY = "Von", COL_WHEN = "Wann",
  TIP_WHO = "Stufe %s %s",
  PAGE_EMPTY = "Noch niemand auf der Liste. Rechtsklick auf einen Spieler: Auf die Rabenfutter-Liste.",
  PAGE_HINT = "Klick auf einen Namen: Notiz bearbeiten · Rechtsklick: mehr",
  ADD_BUTTON = "Spieler hinzufügen",
  DAYS_AGO = "vor %d T.", HOURS_AGO = "vor %d Std.", JUST_NOW = "gerade eben",

  HEADER_GUILD = "Gilde",
  SETTING_SHARE = "Meine Liste mit der Gilde teilen",
  TT_SHARE = "Wen du einträgst oder entfernst, erfahren Gildenmitglieder mit Rabenfutter; und du antwortest, wenn sie sich einloggen und fragen, was sie verpasst haben.",
  SETTING_ANNOUNCE = "Melden, wenn Gildenmitglieder jemanden eintragen",
  HEADER_ALERT = "Wenn ein Spieler von der Liste auftaucht",
  SETTING_BANNER = "Warnung in der Bildschirmmitte",
  SETTING_SOUND = "Warnton",
  SETTING_SKULL = "Mit Totenkopf markieren",
  TT_SKULL = "Ein Totenkopf wie das Schlachtzugssymbol auf ihrer Namensplakette und am Zielfenster. Nur du siehst ihn; ein echtes Schlachtzugssymbol auf deinem Ziel ersetzt ihn.",
  SETTING_GAP = "Erneut vor demselben Spieler warnen nach",
  TT_GAP = "Minuten, bis derselbe Spieler dich wieder warnen kann.",
  GAP_FORMAT = "%d Min.",
  HEADER_DEATH = "Nach einem PvP-Tod",
  SETTING_KILLERS = "Anbieten, wer mich getötet hat einzutragen",
  TT_KILLERS = "Wenn dich ein Spieler tötet, nennt der Chat ihn mit einem Link [Auf die Liste]. Nur in der offenen Welt, nicht in Schlachtfeldern oder Dungeons. Die Notiz sagt, wo es passiert ist; du kannst sie auf der Liste ändern.",
}

ns.Locales = { enUS = L, deDE = deDE }
ns.L = RavenquillExpedition.NewLocale(ns.Locales)
