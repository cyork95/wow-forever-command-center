local _, ns = ...

-- F7 historical layer (Dossier Hardcore 2.4.0): aggregate counts only
-- from the Deathlog db_vanilla dataset (snapshot 2026-03-22).
-- No individual death records ship here: only per-creature,
-- per-zone, and per-level-band totals plus the dataset size.

ns.DeathlogHistory = {
    source = "Deathlog db_vanilla (github.com/aaronma37/Deathlog)",
    snapshot = "2026-03-22",
    total = 1237635,
    named = 941653,
    unnamed = 295982,
    creatures = {
        { name = "Kobold Miner", id = 40, kills = 18701, zone = "Elwynn Forest", zoneId = 1429 },
        { name = "Defias Trapper", id = 504, kills = 14516, zone = "Westfall", zoneId = 1436 },
        { name = "Voidwalker Minion", id = 8996, kills = 13399, zone = "Durotar", zoneId = 1411 },
        { name = "Defias Pillager", id = 589, kills = 12067, zone = "Westfall", zoneId = 1436 },
        { name = "Wendigo", id = 1135, kills = 11133, zone = "Dun Morogh", zoneId = 1426 },
        { name = "Lord Melenas", id = 2038, kills = 8530, zone = "Teldrassil", zoneId = 1438 },
        { name = "Harvest Watcher", id = 114, kills = 8486, zone = "Westfall", zoneId = 1436 },
        { name = "Porcine Entourage", id = 390, kills = 7930, zone = "Elwynn Forest", zoneId = 1429 },
        { name = "Rockjaw Bonesnapper", id = 1117, kills = 7838, zone = "Dun Morogh", zoneId = 1426 },
        { name = "Son of Arugal", id = 2529, kills = 7424, zone = "Silverpine Forest", zoneId = 1421 },
    },
    zones = {
        { name = "Elwynn Forest", id = 1429, deaths = 127823 },
        { name = "Westfall", id = 1436, deaths = 110043 },
        { name = "Dun Morogh", id = 1426, deaths = 97612 },
        { name = "Eastern Kingdoms", id = 1415, deaths = 97523 },
        { name = "The Barrens", id = 1413, deaths = 83434 },
        { name = "Durotar", id = 1411, deaths = 78614 },
        { name = "Darkshore", id = 1439, deaths = 77333 },
        { name = "Teldrassil", id = 1438, deaths = 68005 },
        { name = "Loch Modan", id = 1432, deaths = 64635 },
        { name = "Kalimdor", id = 1414, deaths = 63572 },
    },
    bands = {
        { band = "1-9", deaths = 397779 },
        { band = "10-19", deaths = 533178 },
        { band = "20-29", deaths = 186504 },
        { band = "30-39", deaths = 62185 },
        { band = "40-49", deaths = 29697 },
        { band = "50-59", deaths = 16761 },
        { band = "60", deaths = 11531 },
    },
}

-- One historical killer line, mirroring the local Deadliest wording.
function ns.FormatHistoryKiller(row)
    if type(row) ~= "table" then
        return nil
    end
    local text = "Killer: " .. tostring(row.name or "?")
        .. " - " .. tostring(tonumber(row.kills) or 0) .. " deaths"
        .. ". Zone: " .. tostring(row.zone or "?")
    return text
end

-- Dataset credit line shown above the historical killers.
function ns.HistoryCredit()
    local h = ns.DeathlogHistory
    if type(h) ~= "table" then
        return nil
    end
    return "Historical (Deathlog db_vanilla, snapshot "
        .. tostring(h.snapshot or "?") .. "): "
        .. tostring(tonumber(h.total) or 0) .. " deaths."
end
