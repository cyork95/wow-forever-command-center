local _, ns = ...

local U = ns.utils

-- Reads Auctionator's PriceTracker price database. Verified shape (owner's
-- file, Dec 2026):
--   AUCTIONATOR_PRICETRACKER_DB = { version = 2, schema = 2,
--     items = { [itemKey] = { days = { [dayNumber] = {
--       rawDay = dayNumber, minSeen = <copper>, maxSeen = <copper>,
--       upstreamMin = <copper>, upstreamMax = <copper>,
--       available = <peak listed quantity that day>, samples = { ... } } } },
--     watch = {}, legacyImported = false }
-- AUCTIONATOR_PRICETRACKER_HISTORY_DB is the legacy v1 import source only;
-- it stays nil in practice, so the days map above is the history source.
-- Never dumps the database: callers look up only items the character
-- actually holds (plus, for buy-to-disenchant deals, items PriceTracker
-- has seen prices for). Read-only toward PriceTracker's data, always.
-- The SavedVariables file is named Auctionator_PriceTracker.lua, so those
-- are the folder names tried first.
local PRICE_TABLE_NAMES = {
    "AUCTIONATOR_PRICETRACKER_DB",
    "AUCTIONATOR_PRICETRACKER_HISTORY_DB",
}

-- Candidate fields that may hold a copper price inside a legacy flat
-- database entry (the simplified shape older fixtures use).
local PRICE_FIELDS = {
    "price",
    "minBuyout",
    "marketValue",
    "lastSold",
    "historicalValue",
    "scanPrice",
    "value",
}

-- Day numbers count from SCAN_DAY_0 (Auctionator's own epoch): local
-- midnight on 2020-01-01. The owner's day 2522 is 2026-11-27.
local function ScanDayZero()
    if type(time) ~= "function" then
        return nil
    end

    local ok, origin = pcall(time, { year = 2020, month = 1, day = 1 })

    if not ok then
        return nil
    end

    return U.ToSafeNumber(origin)
end

local function CurrentDay()
    local origin = ScanDayZero()

    if origin == nil or type(time) ~= "function" then
        return nil
    end

    local ok, now = pcall(time)

    if not ok then
        return nil
    end

    now = U.ToSafeNumber(now)

    if now == nil then
        return nil
    end

    return math.floor((now - origin) / 86400)
end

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

-- One day's listed price, mirroring Auctionator's own series rule: the
-- median of intraday samples when present, else upstreamMin, else minSeen.
local function SamplePrices(samples)
    local prices = {}

    if type(samples) ~= "table" then
        return prices
    end

    for _, sample in pairs(samples) do
        local price = nil

        if type(sample) == "table" then
            price = U.ToSafeNumber(sample.price)
                or U.ToSafeNumber(sample.minSeen)
                or U.ToSafeNumber(sample.upstreamMin)
                or U.ToSafeNumber(sample.value)
        else
            price = U.ToSafeNumber(sample)
        end

        if price ~= nil and price > 0 then
            table.insert(prices, price)
        end
    end

    return prices
end

local function DailyPrice(dayEntry)
    if type(dayEntry) ~= "table" then
        return nil
    end

    local samples = SamplePrices(dayEntry.samples)

    if #samples > 0 then
        table.sort(samples)

        local middle = math.floor(#samples / 2) + 1

        if #samples % 2 == 1 then
            return samples[middle]
        end

        return (samples[middle - 1] + samples[middle]) / 2
    end

    local upstream = U.ToSafeNumber(dayEntry.upstreamMin)

    if upstream ~= nil and upstream > 0 then
        return upstream
    end

    local seen = U.ToSafeNumber(dayEntry.minSeen)

    if seen ~= nil and seen > 0 then
        return seen
    end

    return nil
end

local function DailyAvailable(dayEntry)
    if type(dayEntry) ~= "table" then
        return nil
    end

    return U.ToSafeNumber(dayEntry.available)
end

local function FindItemsTable()
    for _, name in ipairs(PRICE_TABLE_NAMES) do
        local tableValue = _G and _G[name]

        if type(tableValue) == "table" then
            if type(tableValue.items) == "table" then
                return tableValue.items, name
            end

            return tableValue, name
        end
    end

    return nil, nil
end

-- Join rule (verified against Auctionator's own code): non-gear items key
-- by plain item ID; Forever suffixed gear keys by "gr:<itemID>:<suffix>"
-- and must never fall back to the plain ID (a suffix changes the item, so
-- the plain price would be wrong); battle pets key by "p:<speciesID>".
-- The suffixed key is always tried first (PriceTracker's first-key-wins).
local function CandidateKeys(itemID, suffixID, speciesID)
    if speciesID ~= nil then
        return { "p:" .. tostring(speciesID) }
    end

    local id = U.ToSafeNumber(itemID)

    if id == nil then
        return {}
    end

    if suffixID ~= nil then
        return { "gr:" .. tostring(id) .. ":" .. tostring(suffixID) }
    end

    return { tostring(id), id }
end

local function LatestDayPrice(items, key)
    local entry = items[key]

    if type(entry) ~= "table" or type(entry.days) ~= "table" then
        return nil
    end

    local bestDay = nil
    local bestPrice = nil

    for rawDay, dayEntry in pairs(entry.days) do
        local day = U.ToSafeNumber(rawDay)
        local price = DailyPrice(dayEntry)

        if day ~= nil and price ~= nil and (bestDay == nil or day > bestDay) then
            bestDay = day
            bestPrice = price
        end
    end

    if bestPrice == nil then
        return nil
    end

    return bestPrice, bestDay
end

local function LookupPriceIn(items, linkOrID, suffixID, speciesID)
    if type(items) ~= "table" then
        return nil
    end

    local link = type(linkOrID) == "string" and linkOrID or nil
    local itemID = U.ToSafeNumber(linkOrID) or U.ToSafeInteger(linkOrID)

    if itemID == nil and link ~= nil then
        itemID = U.GetItemIDFromLink(link)
    end

    if suffixID == nil and link ~= nil then
        suffixID = U.GetItemSuffixFromLink(link)
    end

    if speciesID == nil and link ~= nil then
        speciesID = U.GetBattlePetSpeciesFromLink(link)
    end

    for _, key in ipairs(CandidateKeys(itemID, suffixID, speciesID)) do
        local price, _ = LatestDayPrice(items, key)

        if price ~= nil then
            return price
        end

        local flat = ExtractPrice(items[key])

        if flat ~= nil then
            return flat
        end
    end

    return nil
end

local function ReadPrices(H)
    local items, source = FindItemsTable()

    if not items then
        return nil
    end

    local count = H.Count(items)

    if count == 0 then
        return nil
    end

    return {
        source = source,
        entries = count,
        LookupPrice = function(linkOrID, suffixID, speciesID)
            return LookupPriceIn(items, linkOrID, suffixID, speciesID)
        end,
    }
end

-- Full history access for Auction House Advice: the items map itself plus
-- the daily-price helpers, so the advice collector can build per-item
-- price series without ever writing to PriceTracker's data.
local function ReadPriceHistory(H)
    local items, source = FindItemsTable()

    if not items then
        return nil
    end

    local count = H.Count(items)

    if count == 0 then
        return nil
    end

    return {
        source = source,
        entries = count,
        items = items,
        DayPrice = DailyPrice,
        DayAvailable = DailyAvailable,
        FlatPrice = ExtractPrice,
        CandidateKeys = CandidateKeys,
        CurrentDay = CurrentDay,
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

    ReadPriceHistory = function(_, H)
        return ReadPriceHistory(H)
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

ns.Companions:Register({
    id = "auctionadvice",
    title = "Auction House Advice",
    addons = { "Auctionator_PriceTracker", "Auctionator" },
    defaultEnabled = false,
    adds = "Advises, item by item, what to sell on the auction house this week, what to sell to a vendor, and what to keep: 7-day listed-price averages, conversion advice, and expected disenchant value. Needs several days of PriceTracker data before its advice is well-founded.",
})
