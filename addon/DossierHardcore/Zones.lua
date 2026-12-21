local _, ns = ...

-- Static zone level ranges for the v1 zone check. There is no client API
-- for a zone's level range, so this table is the source. Keys must match
-- GetZoneText output exactly; a zone missing from this table reports
-- "unknown zone - no verdict", never a guess. Scope: starting zones through
-- the 50s, plus the six vanilla capitals (marked safe: always pass).
-- TBC and later zones are out of scope for v1.
ns.ZONES = {
    ["Elwynn Forest"] = { min = 1, max = 10 },
    ["Durotar"] = { min = 1, max = 10 },
    ["Tirisfal Glades"] = { min = 1, max = 10 },
    ["Dun Morogh"] = { min = 1, max = 10 },
    ["Teldrassil"] = { min = 1, max = 10 },
    ["Mulgore"] = { min = 1, max = 10 },
    ["Westfall"] = { min = 10, max = 20 },
    ["Loch Modan"] = { min = 10, max = 20 },
    ["Silverpine Forest"] = { min = 10, max = 20 },
    ["Darkshore"] = { min = 10, max = 20 },
    ["The Barrens"] = { min = 10, max = 25 },
    ["Redridge Mountains"] = { min = 15, max = 25 },
    ["Stonetalon Mountains"] = { min = 15, max = 25 },
    ["Ashenvale"] = { min = 18, max = 30 },
    ["Hillsbrad Foothills"] = { min = 20, max = 30 },
    ["Duskwood"] = { min = 20, max = 30 },
    ["Wetlands"] = { min = 20, max = 30 },
    ["Thousand Needles"] = { min = 25, max = 35 },
    ["Alterac Mountains"] = { min = 30, max = 40 },
    ["Arathi Highlands"] = { min = 30, max = 40 },
    ["Desolace"] = { min = 30, max = 40 },
    ["Stranglethorn Vale"] = { min = 30, max = 45 },
    ["Dustwallow Marsh"] = { min = 35, max = 45 },
    ["Badlands"] = { min = 35, max = 45 },
    ["Swamp of Sorrows"] = { min = 35, max = 45 },
    ["Feralas"] = { min = 40, max = 50 },
    ["Tanaris"] = { min = 40, max = 50 },
    ["Blasted Lands"] = { min = 45, max = 55 },
    ["Searing Gorge"] = { min = 45, max = 50 },
    ["Felwood"] = { min = 48, max = 55 },
    ["Azshara"] = { min = 45, max = 55 },
    ["Un'Goro Crater"] = { min = 50, max = 55 },
    ["Burning Steppes"] = { min = 52, max = 58 },
    ["Western Plaguelands"] = { min = 51, max = 58 },
    ["Stormwind City"] = { safe = true },
    ["Ironforge"] = { safe = true },
    ["Darnassus"] = { safe = true },
    ["Orgrimmar"] = { safe = true },
    ["Thunder Bluff"] = { safe = true },
    ["Undercity"] = { safe = true },
}
