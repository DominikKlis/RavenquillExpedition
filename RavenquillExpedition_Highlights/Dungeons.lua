local ADDON, ns = ...
local H = ns.H

H.DUNGEONS = {
  { "Ragefire Chasm", "Ragefireabgrund" },
  { "Deadmines", "Todesminen" },
  { "Wailing Caverns", "Höhlen des Wehklagens" },
  { "Shadowfang Keep", "Burg Shadowfang" },
  { "Blackfathom Deeps", "Blackfathom-Tiefe" },
  { "Stormwind Stockade", "Verlies von Stormwind" },
  { "Razorfen Kraul", "Kral von Razorfen" },
  { "Scarlet Monastery", "Scharlachrotes Kloster" },
  { "Razorfen Downs", "Hügel von Razorfen" },
  { "Sunken Temple", "Versunkener Tempel" },
  { "Blackrock Depths", "Blackrocktiefen" },
  { "Blackrock Spire", "Blackrockspitze" },
  { "Dire Maul", "Düsterbruch" },
  { "Caverns of Time", "Höhlen der Zeit" },
  { "The Searing Basin", "Das Sengende Becken" },
  { "Demon Fall Canyon", "Demonfall-Canyon" },
  { "Shadow Hold", "Schattenfeste" },
  { "Burning of Andorhal", "Brand von Andorhal" },
  { "Starfall Barrow Den", "Grabhügel von Starfall" },
  { "Deadwind Pass", "Gebirgspass der Totenwinde" },
  { "Karazhan Crypts", "Karazhangruften" },
  { "The Scarab Dais", "Die Skarabäushöhe" },
  { "City of Dalaran", "Dalaran" },
  { "Excavation Site: Wetlands", "Ausgrabungsstätte: Sumpfland" },
  { "Ruins of Lordaeron", "Ruinen von Lordaeron" },
  { "The Hall of Thanes", "Die Halle der Thanen" },
  { "Manor Mistmantle", "Anwesen der Mistmantles" },
  { "The Drowned City", "Die Versunkene Stadt" },
  { "Krol'dok Stronghold", "Feste Krol'dok" },
  { "Alcaz Prison", "Gefängnis von Alcaz" },
  { "Blackmaw Hold", "Die Schwarzschlundfeste" },
  { "The Shaper's Terrace", "Die Terrasse des Formers" },
}

local dungeonKey = {}
for _, names in ipairs(H.DUNGEONS) do
  for _, name in ipairs(names) do dungeonKey[name] = names[1] end
end

function H.SameDungeon(a, b) return (dungeonKey[a] or a) == (dungeonKey[b] or b) end

H.WINGED = { ["Scarlet Monastery"] = true, ["Dire Maul"] = true }
function H.Winged(name) return H.WINGED[dungeonKey[name] or name] == true end

H.DUNGEON_FINALE = {}
for _, id in ipairs({
  433, 2735, 167, 2747, 592, 471, 2755, 226, 2767, 2910, 382, 443, 2778, 445, 447, 448, 450, 437, 2785, 554, 600, 429,
  493, 245, 275, 280, 3069, 346, 361, 368, 478, 484, 2801,
  3496, 3303, 3482, 3479, 3451, 3354,
}) do H.DUNGEON_FINALE[id] = true end
