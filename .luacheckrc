std = "lua51"
max_line_length = false
codes = true
exclude_files = { "**/libs/**", "**/Data/**", "**/dev/fixtures/**", ".cache/**" }
ignore = { "212", "542", "211/ADDON", "211/ns" }

globals = {
  "RQDevInbox", "RavenquillExpedition", "RavenquillExpeditionWorkshopDB", "RavenquillExpeditionDB",
  "RavenquillExpeditionBankDB", "RavenquillExpeditionDevDB", "RavenquillExpeditionHighlightsCharDB", "RavenquillExpeditionHighlightsDB", "RavenquillExpeditionHonorCharDB", "RavenquillExpeditionHonorDB", "RavenquillExpeditionRabenfutterDB", "StaticPopupDialogs",
  "RavenquillExpeditionMap", "RavenquillExpeditionMapDB", "RavenquillExpedition_Workshop_OnCompartmentClick",
  "RavenquillExpedition_OnCompartmentClick", "SLASH_RAVENQUILL1", "SLASH_RAVENQUILL2", "SlashCmdList",
}

read_globals = {
  "Ambiguate", "AutoLootMailItem", "BACKSLOT", "BANK_CONTAINER", "ButtonFrameTemplate_HideButtonBar",
  "ButtonFrameTemplate_HidePortrait", "CHESTSLOT", "CLASS_ICON_TCOORDS", "CUSTOM_CLASS_COLORS", "C_AddOns",
  "C_CVar", "C_ChatInfo", "C_ClassTalents", "C_Container", "C_DateAndTime", "C_GuildInfo", "C_Item", "C_Map", "C_PartyInfo", "C_QuestLog",
  "C_Reputation", "C_Spell", "C_SpellBook", "C_SuperTrack", "C_Texture", "C_Timer", "C_TooltipInfo",
  "C_TradeSkillUI", "C_Traits", "C_UnitAuras", "C_XMLUtil", "CanInspect", "ChatEdit_GetActiveWindow", "ChatFontNormal",
  "ChatFrameUtil", "ChatFrame_OpenChat", "ChatFrame_SendTell", "CheckInteractDistance", "ClearSendMail", "Constants", "CreateColor", "CreateFrame",
  "DEFAULT_CHAT_FRAME", "Enum", "FEETSLOT", "FINGER0SLOT", "FINGER1SLOT", "GameFontHighlightSmall", "GameTooltip",
  "GameTooltip_Hide", "GameTooltip_ShowCompareItem", "GetAddOnInfo", "GetAddOnMetadata", "GetBuildInfo",
  "GetCoinTextureString", "GetContainerItemLink", "GetContainerNumSlots", "GetCursorPosition",
  "GetDetailedItemLevelInfo", "GetFileIDFromPath", "GetGuildInfo", "GetGuildRosterInfo", "GetGuildRosterMOTD", "GetInstanceInfo",
  "GetInventoryItemLink", "GetInventorySlotInfo", "GetItemCount", "GetItemInfo", "GetItemInfoInstant",
  "GetItemStats", "GetLocale", "GetMaxPlayerLevel", "GetMoneyString", "GetNormalizedRealmName",
  "GetNumGroupMembers", "GetNumGuildMembers", "GetNumQuestLogEntries", "GetNumSubgroupMembers",
  "GetNumTradeSkills", "GetPVPLifetimeStats", "GetPVPSessionStats", "GetPVPYesterdayStats", "GetProfessionInfo", "GetProfessions", "GetQuestLogTitle", "GetQuestTagInfo",
  "GetRealZoneText", "GetPhysicalScreenSize", "GetScreenHeight", "GetSendMailCOD", "GetSendMailMoney", "Screenshot", "GetRealmName", "GetServerTime", "GetSpellInfo", "GetTime", "debugprofilestop", "GetTradeSkillItemLink",
  "GetTradeSkillLine", "GetTradeSkillRecipeLink", "GuildRoster", "HANDSSLOT", "HBD_PINS_WORLDMAP_SHOW_WORLD",
  "HEADSLOT", "HandleModifiedItemClick", "ITEM_CLASSES_ALLOWED", "ITEM_QUALITY_COLORS", "ITEM_REQ_SKILL",
  "InCombatLockdown", "InboxFrame", "InboxFrame_OnClick", "InspectFrame", "InspectUnit", "InviteUnit", "IsAddOnLoaded", "IsControlKeyDown", "IsInGroup", "IsInGuild", "IsInInstance", "IsInRaid",
  "IsIndoors", "IsModifiedClick", "IsPlayerSpell", "IsShiftKeyDown", "LEGSSLOT", "LOCALIZED_CLASS_NAMES_FEMALE",
  "LOCALIZED_CLASS_NAMES_MALE", "LOOT_ITEM", "LOOT_ITEM_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE",
  "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED_SELF_MULTIPLE", "IsMounted", "GetUnitSpeed",
  "GetBattlefieldWinner",
  "ChatTypeInfo", "CHAT_MSG_GUILD", "TooltipDataProcessor", "EventRegistry", "C_DeathRecap", "C_CreatureInfo", "C_NamePlate", "TargetFrame", "GetRaidTargetIndex", "UnitExists", "GetPlayerInfoByGUID", "UnitRace", "GetZoneText", "GetSubZoneText", "Menu", "RaidNotice_AddMessage", "RaidWarningFrame",
  "SOUNDKIT", "StaticPopup_Show",
  "ERR_TRADE_COMPLETE", "GetInboxHeaderInfo", "GetInboxItem", "GetInboxNumItems", "GetTradeTargetItemInfo", "GetTradeTargetItemLink",
  "C_MajorFactions", "GetText", "PlaySound", "UnitSex",
  "LibStub", "LoadAddOn", "MAINHANDSLOT", "MailFrame", "MenuUtil", "MinimalSliderWithSteppersMixin", "Minimap", "MoneyInputFrame_GetCopper", "NECKSLOT",
  "NUM_BAG_SLOTS", "NUM_BANKBAGSLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "NineSliceUtil", "NotifyInspect",
  "OpenMailFrame", "OpenMail_Update", "OpenWorldMap", "PanelTemplates_DeselectTab", "PanelTemplates_SelectTab", "PanelTemplates_TabResize", "ReloadUI", "CreateVector2D", "UnitPosition", "GetFactionInfoByID",
  "ProfessionsFrame", "RAID_CLASS_COLORS", "RANGEDSLOT", "SECONDARYHANDSLOT", "SHOULDERSLOT", "SPEED",
  "ScrollUtil", "SendChatMessage", "SendMail", "SendMailFrame", "SendMailMoney", "SendMailNameEditBox", "SetItemRef", "SetSendMailMoney", "ShoppingTooltip1", "ShoppingTooltip2", "ShowUIPanel",
  "SHIRTSLOT", "TABARDSLOT", "TakeInboxMoney",
  "TRINKET0SLOT", "TRINKET1SLOT", "ToggleWorldMap", "UIParent", "UISpecialFrames", "UNKNOWNOBJECT", "UiMapPoint",
  "UnitBuff", "UnitClass", "UnitFactionGroup", "UnitGUID", "UnitIsDeadOrGhost", "UnitIsInMyGuild", "UnitIsPlayer",
  "UnitIsUnit", "UnitLevel", "UnitName", "UnitNameUnmodified", "UnitOnTaxi", "UnitTokenFromGUID", "WAISTSLOT",
  "WOW_PROJECT_CAMELOT", "WOW_PROJECT_CLASSIC", "WOW_PROJECT_ID", "WOW_PROJECT_MAINLINE", "WRISTSLOT",
  "WorldMapFrame", "canaccessvalue", "date", "debugstack", "geterrorhandler", "hooksecurefunc", "issecretvalue",
  "strsplit", "time", "tinsert", "wipe",
}

files["**/dev/**"] = { std = "max", ignore = { "1" } }
files["scripts/**"] = { std = "max" }
files["templates/**"] = { std = "lua51" }
