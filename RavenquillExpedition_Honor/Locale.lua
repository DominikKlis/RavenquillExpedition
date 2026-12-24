local ADDON, ns = ...

local L = {
  TITLE = "Hall of Honor",
  OV_STATUS = "%d in hall · %d HKs this week",
  OV_STATUS_EMPTY = "No PvP data yet",

  UNRANKED = "Unranked",
  RANK_FALLBACK = "Rank %d",
  RANK_CELL = "%d · %s",

  COL_PLACE = "#",
  COL_NAME = "Name",
  COL_LEVEL = "Lvl",
  COL_RANK = "PvP Rank",
  COL_WEEK_HK = "Week HKs",
  COL_TOTAL_HK = "Total HKs",

  TIP_RANK = "PvP Rank: %s",
  TIP_RANK_NUM = "PvP Rank %d: %s",
  TIP_WEEK_HK = "This week: %d honorable kills",
  TIP_TOTAL_HK = "Lifetime: %d honorable kills",
  TIP_UPDATED = "Updated %s",
  DAYS_AGO = "%d d ago",
  HOURS_AGO = "%d h ago",
  JUST_NOW = "just now",

  PAGE_HINT = "Click a column header to sort · Guildmates with Ravenquill sync automatically.",
  PAGE_EMPTY = "No guildmates recorded yet. Your PvP stats sync automatically.",

  HEADER_GUILD = "Guild",
  SETTING_SHARE = "Share my PvP stats with the guild",
  TT_SHARE = "Shares your PvP rank, weekly honorable kills and total honorable kills with guildmates who run Hall of Honor.",
  SETTING_ANNOUNCE = "Announce PvP rank-ups and #1 changes",
  TT_ANNOUNCE = "Prints a guild chat line when someone ranks up in PvP, takes #1 in weekly HKs, or holds the highest PvP rank in the guild.",
  ANN_RANK_UP = "%s reached PvP Rank %d (%s)!",
  ANN_TOP_RANK = "%s now holds the highest PvP rank in the guild: Rank %d (%s)!",
  ANN_TOP_WEEK = "%s leads the guild in weekly HKs (%d)!",
  ANN_TOP_WEEK_OVER = "%s took #1 in weekly HKs (%d, ahead of %s)!",
}

local deDE = {
  TITLE = "Ehrenhalle",
  OV_STATUS = "%d in der Halle · %d ES diese Woche",
  OV_STATUS_EMPTY = "Noch keine PvP-Daten",

  UNRANKED = "Ranglos",
  RANK_FALLBACK = "Rang %d",
  RANK_CELL = "%d · %s",

  COL_PLACE = "#",
  COL_NAME = "Name",
  COL_LEVEL = "Lvl",
  COL_RANK = "PvP-Rang",
  COL_WEEK_HK = "Woche (ES)",
  COL_TOTAL_HK = "Gesamt (ES)",

  TIP_RANK = "PvP-Rang: %s",
  TIP_RANK_NUM = "PvP-Rang %d: %s",
  TIP_WEEK_HK = "Diese Woche: %d ehrenhafte Siege",
  TIP_TOTAL_HK = "Gesamt: %d ehrenhafte Siege",
  TIP_UPDATED = "Stand: %s",
  DAYS_AGO = "vor %d T.",
  HOURS_AGO = "vor %d Std.",
  JUST_NOW = "gerade eben",

  PAGE_HINT = "Klick auf eine Spalte zum Sortieren · Gildenmitglieder mit Ravenquill synchronisieren automatisch.",
  PAGE_EMPTY = "Noch keine Gildenmitglieder erfasst. Deine PvP-Werte werden automatisch geteilt.",

  HEADER_GUILD = "Gilde",
  SETTING_SHARE = "Meine PvP-Werte mit der Gilde teilen",
  TT_SHARE = "Teilt deinen PvP-Rang, die ehrenhaften Siege dieser Woche und insgesamt mit Gildenmitgliedern, die die Ehrenhalle nutzen.",
  SETTING_ANNOUNCE = "PvP-Rangaufstiege und Platz-1-Wechsel melden",
  TT_ANNOUNCE = "Zeigt eine Gildenmeldung im Chat, wenn jemand im PvP-Rang aufsteigt, Platz 1 bei den Wochen-ES übernimmt oder den höchsten PvP-Rang der Gilde hält.",
  ANN_RANK_UP = "%s hat PvP-Rang %d (%s) erreicht!",
  ANN_TOP_RANK = "%s hält jetzt den höchsten PvP-Rang der Gilde: Rang %d (%s)!",
  ANN_TOP_WEEK = "%s führt die Gilde bei den Wochen-ES an (%d)!",
  ANN_TOP_WEEK_OVER = "%s übernimmt Platz 1 bei den Wochen-ES (%d, vor %s)!",
}

ns.Locales = { enUS = L, deDE = deDE }
ns.L = RavenquillExpedition.NewLocale(ns.Locales)
