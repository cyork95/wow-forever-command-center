local _, ns = ...

local U = ns.utils

-- Reads Auctionator's PriceTracker price database. The live database grows
-- with auction house use, so on a fresh install it is small; the history
-- table can be entirely absent (nil) and is handled gracefully. Never dumps
-- the database: callers look up only items the character actually holds.
-- The SavedVariables file is named Auctionator_PriceTracker.lua, so those
-- are the folder names tried first.
local PRICE_TABLE_NAMES = {
    "AUCTIONATOR_PRICETRACKER_DB",
    "AUCTIONATOR_PRICETRACKER_HISTORY_DB",
}

-- Candidate fields that may hold a copper price inside one database entry.
local PRICE_FIELDS = {
    "price",
    "minBuyout",
    "marketValue",
    "lastSold",
    "historicalValue",
    "scanPrice",
    "value",
}

local function ExtractPrice(entry)
    local direct = U.ToSafeNumber(entry)

    if direct ~= nil and direct > 0 then
        return math.floor(direct)
    end

    if type(entry) ~= "table" then
        return nil
    end

    for _, field in ipairs(PRICE_FIELDS) do
        local price = U.ToSafeNumber(entry[field])

        if price ~= nil and price > 0 then
            return math.floor(price)
        end
    end

    return nil
end

local function FindPriceTable()
    for _, name in ipairs(PRICE_TABLE_NAMES) do
        local tableValue = _G and _G[name]

        if type(tableValue) == "table" then
            return tableValue, name
        end
    end

    return nil, nil
end

local function LookupPrice(db, itemID)
    if type(db) ~= "table" then
        return nil
    end

    local id = U.ToSafeNumber(itemID)

    if id == nil then
        return nil
    end

    return ExtractPrice(db[id])
        or ExtractPrice(db[tostring(id)])
end

local function ReadPrices(H)
    local db, source = FindPriceTable()

    if not db then
        return nil
    end

    local count = H.Count(db)

    if count == 0 then
        return nil
    end

    return {
        source = source,
        entries = count,
        LookupPrice = function(itemID)
            return LookupPrice(db, itemID)
        end,
    }
end

ns.Companions:Register({
    id = "pricetracker",
    title = "PriceTracker (Auctionator)",
    addons = { "Auctionator_PriceTracker", "Auctionator" },
    adds = "Auction prices for items in your bags and bank, plus your most valuable held items, as its own export section.",

    ReadPrices = function(_, H)
        return ReadPrices(H)
    end,

    Collect = function(_, H)
        local data = ReadPrices(H)

        if not data then
            return {}
        end

        return {
            string.format(
                "Price database ready: %s with prices for %s. Scan the auction house with Auctionator to grow it.",
                tostring(data.source),
                H.Plural(data.entries, "item")
            ),
        }
    end,
})
