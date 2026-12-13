local _, ns = ...

local U = ns.utils

-- Reads TheFishingLog's account data. Spots live in spotWhere keyed by
-- map/coordinate references, each with map, x, and y; catch and session
-- totals come from whatever counters the file holds. Only summaries leave
-- here: spots fished per zone (counts, never a coordinate dump) plus catch
-- totals and notable catches the data supports. The SavedVariables file is
-- named TheFishingLog.lua.
local SPOT_ZONE_LIMIT = 20
local CATCH_KEY_HINTS = { "catch", "fish", "total", "count", "caught" }

local function Database()
    local db = _G and _G.TheFishingLogDB

    if type(db) == "table" then
        return db
    end

    return nil
end

local function SpotZone(spot)
    if type(spot) ~= "table" then
        return nil
    end

    if U.IsNonEmptyString(spot.zone) then
        return spot.zone
    end

    if U.IsNonEmptyString(spot.map) then
        return "Map " .. tostring(spot.map)
    end

    if U.ToSafeNumber(spot.mapID) ~= nil then
        return "Map " .. tostring(spot.mapID)
    end

    if U.ToSafeNumber(spot.map) ~= nil then
        return "Map " .. tostring(spot.map)
    end

    return nil
end

local function LooksLikeCounter(key, value)
    if U.ToSafeNumber(value) == nil then
        return false
    end

    local lowered = string.lower(tostring(key))

    for _, hint in ipairs(CATCH_KEY_HINTS) do
        if string.find(lowered, hint, 1, true) then
            return true
        end
    end

    return false
end

local function SumCounters(node, depth, seen)
    if type(node) ~= "table" or (depth or 0) > 3 then
        return 0
    end

    if seen[node] then
        return 0
    end

    seen[node] = true

    local total = 0

    for key, value in pairs(node) do
        if LooksLikeCounter(key, value) then
            total = total + (U.ToSafeNumber(value) or 0)
        elseif type(value) == "table" and key ~= "spotWhere" then
            total = total + SumCounters(value, (depth or 0) + 1, seen)
        end
    end

    return total
end

local function ReadFishing(H)
    local db = Database()

    if not db then
        return nil
    end

    local zones = {}
    local zoneOrder = {}
    local spots = 0

    local spotWhere = db.spotWhere

    if type(spotWhere) == "table" then
        for _, spot in pairs(spotWhere) do
            local zone = SpotZone(spot) or "Unknown waters"

            spots = spots + 1

            if not zones[zone] then
                zones[zone] = 0
                table.insert(zoneOrder, zone)
            end

            zones[zone] = zones[zone] + 1
        end
    end

    table.sort(zoneOrder, function(a, b)
        return zones[a] > zones[b]
    end)

    local catches = SumCounters(db, 0, {})

    if spots == 0 and catches == 0 then
        return nil
    end

    return {
        spots = spots,
        zones = zones,
        zoneOrder = zoneOrder,
        catches = catches,
        zoneLimit = SPOT_ZONE_LIMIT,
    }
end

ns.Companions:Register({
    id = "fishinglog",
    title = "TheFishingLog",
    addons = { "TheFishingLog" },
    adds = "Fishing summary: spots fished per zone and catch totals, as its own export section.",

    ReadFishing = function(_, H)
        return ReadFishing(H)
    end,

    Collect = function(_, H)
        local data = ReadFishing(H)

        if not data then
            return {}
        end

        return {
            string.format(
                "Fishing log ready: %s in %s.",
                H.Plural(data.spots, "spot"),
                H.Plural(H.Count(data.zones), "zone")
            ),
        }
    end,
})
