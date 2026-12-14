local _, ns = ...

local C = ns.constants
local U = ns.utils

local AuctionAdvice = {}

-- Auction House Advice (Dossier 4.0 work packages 1-4). Advisory text only:
-- never posts auctions, moves items, or touches the auction house UI.
-- Read-only toward PriceTracker's data; Dossier's own snapshots live in
-- DossierDBChar and are never dumped into the export.

local DAY_SECONDS = 86400

local function WindowDays()
    return U.ToSafeNumber(C.AUCTION_ADVICE_WINDOW_DAYS) or 7
end

local function SnapshotDays()
    return U.ToSafeNumber(C.AUCTION_ADVICE_SNAPSHOT_DAYS) or 30
end

local function PriceMargin()
    return tonumber(C.AUCTION_ADVICE_PRICE_MARGIN) or 0.10
end

local function TrendPct()
    return tonumber(C.AUCTION_ADVICE_TREND_PCT) or 0.05
end

local function MinHistoryDays()
    return U.ToSafeNumber(C.AUCTION_ADVICE_MIN_HISTORY_DAYS) or 3
end

local function BucketLimit()
    return U.ToSafeNumber(C.AUCTION_ADVICE_BUCKET_LIMIT) or 15
end

local function DealLimit()
    return U.ToSafeNumber(C.AUCTION_ADVICE_DEAL_LIMIT) or 10
end

local function AuctionCut()
    return tonumber(C.AUCTION_ADVICE_AH_CUT) or 0.05
end

-- Smelting table. Ore and bar IDs are the Forever values from the
-- Profession Master extract (data/professions.json: Copper Bar 2840 from
-- 2770, Bronze Bar 2841 with `makes: 2`, Iron Bar 3575 from 2772, and so
-- on); names follow the spec's conversion table. No invented yields.
local SMELT_CONVERSIONS = {
    { oreName = "Copper Ore", oreID = 2770, barName = "Copper Bar", barID = 2840, barsMade = 1 },
    { oreName = "Tin Ore", oreID = 2771, barName = "Tin Bar", barID = 3576, barsMade = 1 },
    { oreName = "Silver Ore", oreID = 2775, barName = "Silver Bar", barID = 2842, barsMade = 1 },
    { oreName = "Iron Ore", oreID = 2772, barName = "Iron Bar", barID = 3575, barsMade = 1 },
    { oreName = "Gold Ore", oreID = 2776, barName = "Gold Bar", barID = 3577, barsMade = 1 },
    { oreName = "Mithril Ore", oreID = 3858, barName = "Mithril Bar", barID = 3860, barsMade = 1 },
    { oreName = "Thorium Ore", oreID = 10620, barName = "Thorium Bar", barID = 12359, barsMade = 1 },
    -- Bronze is a two-input smelt: Copper Bar + Tin Bar -> 2 Bronze Bars.
    { bronze = true, barName = "Bronze Bar", barID = 2841, inputAID = 2840, inputAName = "Copper Bar", inputBID = 3576, inputBName = "Tin Bar", barsMade = 2 },
    -- Steel (Iron Bar + Coal) is deliberately not advised: Coal is
    -- vendor-bought and the game reports no buy price Dossier can read,
    -- so the convert-vs-sell math cannot be built fairly.
}

-- Disenchant table, keyed by the item's required level. Rows follow
-- wow-professions (authoritative where the two Forever sources disagree:
-- forevermastery renders the same row contents one bracket higher, so
-- every bracket edge below is the wow-professions edge). Material IDs are
-- Forever-verified (ahledger/foreverhead/wclbox item records). Chances and
-- counts follow the verified rules: green armor dust ~75% / essence ~20% /
-- shard ~3-5%; green weapon essence ~75% / dust ~20% / shard ~3-5%; blue
-- always exactly one shard (plus a Nexus Crystal ~0.5% at req 51-60);
-- purple shards up to req 50, a Nexus Crystal above. Shard chance uses 4%,
-- the midpoint of 3-5%.
local NEXUS_CRYSTAL = { id = 20725, name = "Nexus Crystal" }

local DISENCHANT_ROWS = {
    { minLevel = 1, maxLevel = 10,
      dust = { id = 10940, name = "Strange Dust", low = 1, high = 2 },
      essence = { id = 10938, name = "Lesser Magic Essence", low = 1, high = 2 },
      shard = nil },
    { minLevel = 11, maxLevel = 15,
      dust = { id = 10940, name = "Strange Dust", low = 2, high = 3 },
      essence = { id = 10939, name = "Greater Magic Essence", low = 1, high = 2 },
      shard = { id = 10978, name = "Small Glimmering Shard" } },
    { minLevel = 16, maxLevel = 20,
      dust = { id = 10940, name = "Strange Dust", low = 4, high = 6 },
      essence = { id = 10998, name = "Lesser Astral Essence", low = 1, high = 2 },
      shard = { id = 10978, name = "Small Glimmering Shard" } },
    { minLevel = 21, maxLevel = 25,
      dust = { id = 11083, name = "Soul Dust", low = 1, high = 2 },
      essence = { id = 11082, name = "Greater Astral Essence", low = 1, high = 2 },
      shard = { id = 11084, name = "Large Glimmering Shard" } },
    { minLevel = 26, maxLevel = 30,
      dust = { id = 11083, name = "Soul Dust", low = 2, high = 5 },
      essence = { id = 11134, name = "Lesser Mystic Essence", low = 1, high = 2 },
      shard = { id = 11138, name = "Small Glowing Shard" } },
    { minLevel = 31, maxLevel = 35,
      dust = { id = 11137, name = "Vision Dust", low = 1, high = 2 },
      essence = { id = 11135, name = "Greater Mystic Essence", low = 1, high = 2 },
      shard = { id = 11139, name = "Large Glowing Shard" } },
    { minLevel = 36, maxLevel = 40,
      dust = { id = 11137, name = "Vision Dust", low = 2, high = 5 },
      essence = { id = 11174, name = "Lesser Nether Essence", low = 1, high = 2 },
      shard = { id = 11177, name = "Small Radiant Shard" } },
    { minLevel = 41, maxLevel = 45,
      dust = { id = 11176, name = "Dream Dust", low = 1, high = 2 },
      essence = { id = 11175, name = "Greater Nether Essence", low = 1, high = 2 },
      shard = { id = 11178, name = "Large Radiant Shard" } },
    { minLevel = 46, maxLevel = 50,
      dust = { id = 11176, name = "Dream Dust", low = 2, high = 5 },
      essence = { id = 16202, name = "Lesser Eternal Essence", low = 1, high = 2 },
      shard = { id = 14343, name = "Small Brilliant Shard" } },
    { minLevel = 51, maxLevel = 55,
      dust = { id = 16204, name = "Illusion Dust", low = 1, high = 2 },
      essence = { id = 16203, name = "Greater Eternal Essence", low = 1, high = 2 },
      shard = { id = 14344, name = "Large Brilliant Shard" }, nexus = true },
    { minLevel = 56, maxLevel = 60,
      dust = { id = 16204, name = "Illusion Dust", low = 2, high = 5 },
      essence = { id = 16203, name = "Greater Eternal Essence", low = 1, high = 3 },
      shard = { id = 14344, name = "Large Brilliant Shard" }, nexus = true },
}

local function FindDisenchantRow(requiredLevel)
    local level = U.ToSafeNumber(requiredLevel)

    if level == nil then
        return nil
    end

    for _, row in ipairs(DISENCHANT_ROWS) do
        if level >= row.minLevel and level <= row.maxLevel then
            return row
        end
    end

    return nil
end

-- PriceTracker day numbers count from its SCAN_DAY_0 epoch, but the
-- current day can also be derived from the wall clock. When the clock is
-- unavailable, recency checks degrade to relative logic (latest data day
-- counts as current).
local function WallClockDay()
    if type(time) ~= "function" then
        return nil
    end

    local ok, origin = pcall(time, { year = 2020, month = 1, day = 1 })

    if not ok then
        return nil
    end

    origin = U.ToSafeNumber(origin)

    local okNow, now = pcall(time)

    if not okNow then
        return nil
    end

    now = U.ToSafeNumber(now)

    if origin == nil or now == nil then
        return nil
    end

    return math.floor((now - origin) / DAY_SECONDS)
end

-- Dossier's own price snapshots: per item key, a list of { day, price }
-- entries with at most one entry per day (a second export the same day
-- overwrites that day's entry), pruned to the most recent 30 days.
-- Internal state only; only computed averages reach the export.
local function SnapshotStore(create)
    local db = ns.state and ns.state.db

    if type(db) ~= "table" then
        return nil
    end

    if create and type(db.priceSnapshots) ~= "table" then
        db.priceSnapshots = {}
    end

    if type(db.priceSnapshots) ~= "table" then
        return nil
    end

    return db.priceSnapshots
end

local function RecordSnapshot(store, itemKey, day, price, keepDays)
    if type(store) ~= "table" or type(itemKey) ~= "string" or itemKey == "" then
        return
    end

    day = U.ToSafeNumber(day)
    price = U.ToSafeNumber(price)

    if day == nil or price == nil or price <= 0 then
        return
    end

    local row = store[itemKey]

    if type(row) ~= "table" or type(row.entries) ~= "table" then
        row = { entries = {} }
        store[itemKey] = row
    end

    local replaced = false

    for _, entry in ipairs(row.entries) do
        if U.ToSafeNumber(entry.day) == day then
            entry.price = price
            replaced = true
            break
        end
    end

    if not replaced then
        table.insert(row.entries, { day = day, price = price })
    end

    table.sort(row.entries, function(a, b)
        return (U.ToSafeNumber(a.day) or 0) < (U.ToSafeNumber(b.day) or 0)
    end)

    while #row.entries > 0 do
        local oldest = U.ToSafeNumber(row.entries[1].day)

        if oldest ~= nil and oldest > day - keepDays then
            break
        end

        table.remove(row.entries, 1)
    end

    while #row.entries > keepDays do
        table.remove(row.entries, 1)
    end

    if #row.entries == 0 then
        store[itemKey] = nil
    end
end

-- Builds one item's merged daily price series: PriceTracker days win on
-- conflicts, Dossier snapshots fill days PriceTracker never saw.
-- Returns the day map plus the ascending day numbers inside the window.
local function BuildSeries(history, snapshots, candidates, currentDay, windowDays)
    local days = {}

    if type(history) == "table" and type(history.items) == "table" then
        for _, key in ipairs(candidates or {}) do
            local entry = history.items[key]
            local filled = false

            if type(entry) == "table" and type(entry.days) == "table" then
                for rawDay, dayEntry in pairs(entry.days) do
                    local day = U.ToSafeNumber(rawDay)
                    local price = history.DayPrice(dayEntry)

                    if day ~= nil and price ~= nil and price > 0 and days[day] == nil then
                        days[day] = {
                            price = price,
                            available = history.DayAvailable(dayEntry),
                        }
                        filled = true
                    end
                end
            elseif entry ~= nil then
                local price = history.FlatPrice(entry)

                if price ~= nil and price > 0 then
                    local day = U.ToSafeNumber(entry.dayCount) or currentDay

                    if day ~= nil and days[day] == nil then
                        days[day] = { price = price, available = nil }
                        filled = true
                    end
                end
            end

            if filled then
                break
            end
        end
    end

    if type(snapshots) == "table" then
        for _, key in ipairs(candidates or {}) do
            local row = snapshots[key]
            local filled = false

            if type(row) == "table" and type(row.entries) == "table" then
                for _, snap in ipairs(row.entries) do
                    local day = U.ToSafeNumber(snap.day)
                    local price = U.ToSafeNumber(snap.price)

                    if day ~= nil and price ~= nil and price > 0 and days[day] == nil then
                        days[day] = { price = price, available = nil, snapshot = true }
                        filled = true
                    end
                end
            end

            if filled then
                break
            end
        end
    end

    local ordered = {}
    local latestAll = nil

    for day in pairs(days) do
        if latestAll == nil or day > latestAll then
            latestAll = day
        end

        if currentDay == nil or day > currentDay - windowDays then
            table.insert(ordered, day)
        end
    end

    table.sort(ordered)

    return days, ordered, latestAll
end

-- Latest known PriceTracker price for snapshots: most recent day with a
-- daily price, tracker data only (no feedback from old snapshots).
local function TrackerLatest(history, candidates)
    if type(history) ~= "table" or type(history.items) ~= "table" then
        return nil, nil
    end

    local bestDay = nil
    local bestPrice = nil

    for _, key in ipairs(candidates or {}) do
        local entry = history.items[key]

        if type(entry) == "table" and type(entry.days) == "table" then
            for rawDay, dayEntry in pairs(entry.days) do
                local day = U.ToSafeNumber(rawDay)
                local price = history.DayPrice(dayEntry)

                if day ~= nil and price ~= nil and price > 0
                    and (bestDay == nil or day > bestDay) then
                    bestDay = day
                    bestPrice = price
                end
            end

            if bestPrice ~= nil then
                break
            end
        elseif entry ~= nil then
            local price = history.FlatPrice(entry)

            if price ~= nil and price > 0 then
                return price, U.ToSafeNumber(entry.dayCount)
            end
        end
    end

    return bestPrice, bestDay
end

-- Per-item summary: 7-day rolling average over the up-to-7 most recent
-- days with data, day count, most recent day, trend, and the estimated
-- daily sales proxy. estSold compares each window day's peak listed
-- quantity against the previous day WITH data (which may sit outside the
-- window); listings also leave by expiring or being cancelled while new
-- listings mask sales, so the figure overstates on expiry/cancel-heavy
-- days and understates on relist-heavy days. It is a net-movement proxy,
-- never confirmed sales.
local function Summarize(days, ordered, latestAll)
    local count = #ordered

    if count == 0 then
        return nil
    end

    local sum = 0

    for _, day in ipairs(ordered) do
        sum = sum + days[day].price
    end

    local average = sum / count
    local latest = ordered[count]
    local trend = "thin"

    if count >= 4 then
        local recentSum = 0

        for index = count - 2, count do
            recentSum = recentSum + days[ordered[index]].price
        end

        local earlierSum = 0

        for index = 1, count - 3 do
            earlierSum = earlierSum + days[ordered[index]].price
        end

        local recentAvg = recentSum / 3
        local earlierAvg = earlierSum / (count - 3)

        if earlierAvg > 0 then
            local change = (recentAvg - earlierAvg) / earlierAvg
            local band = TrendPct()

            if change > band then
                trend = "rising"
            elseif change < -band then
                trend = "falling"
            else
                trend = "flat"
            end
        else
            trend = "flat"
        end
    end

    -- Availability chain over ALL data days (not just the window) so the
    -- first window day still compares against the previous data day.
    local allDays = {}

    for day in pairs(days) do
        table.insert(allDays, day)
    end

    table.sort(allDays)

    local previous = nil
    local soldSum = 0
    local soldCount = 0
    local inWindow = {}

    for _, day in ipairs(ordered) do
        inWindow[day] = true
    end

    for _, day in ipairs(allDays) do
        local available = days[day].available

        if inWindow[day] and previous ~= nil and available ~= nil then
            local before = days[previous].available

            if before ~= nil then
                soldSum = soldSum + math.max(0, before - available)
                soldCount = soldCount + 1
            end
        end

        previous = day
    end

    return {
        average = average,
        days = count,
        latest = latest,
        latestAll = latestAll,
        trend = trend,
        estSold = soldCount > 0 and (soldSum / soldCount) or 0,
    }
end

-- Held inventory enriched for advice: item link, quantity, vendor price,
-- quality, required level, and weapon-vs-armor from the game's own item
-- data (never Auctionator's merchant-price cache).
local function CanUseBags()
    if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
        return true
    end

    return type(GetContainerNumSlots) == "function"
end

local function BagSlots(bag)
    if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
        local ok, count = pcall(C_Container.GetContainerNumSlots, bag)
        return (ok and U.ToSafeNumber(count)) or 0
    end

    local ok, count = pcall(GetContainerNumSlots, bag)

    return (ok and U.ToSafeNumber(count)) or 0
end

local function BagSlotLink(bag, slot)
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)

        if ok and type(info) == "table" then
            return info.hyperlink, U.ToSafeNumber(info.stackCount) or 1
        end

        return nil
    end

    if type(GetContainerItemInfo) == "function" then
        local ok, _, count, _, _, _, _, link = pcall(GetContainerItemInfo, bag, slot)

        if ok then
            return link, U.ToSafeNumber(count) or 1
        end
    end

    return nil
end

local BAG_COUNT = NUM_BAG_SLOTS or 4

local function AddHeldRow(held, order, itemID, name, count, location, link)
    local id = U.ToSafeInteger(itemID)

    if id == nil then
        return nil
    end

    local suffix = type(link) == "string" and U.GetItemSuffixFromLink(link) or nil
    local species = type(link) == "string" and U.GetBattlePetSpeciesFromLink(link) or nil
    local key = nil

    if species ~= nil then
        key = "p:" .. tostring(species)
    elseif suffix ~= nil then
        key = "gr:" .. tostring(id) .. ":" .. tostring(suffix)
    else
        key = "plain:" .. tostring(id)
    end

    local row = held[key]

    if row == nil then
        row = {
            key = key,
            itemID = id,
            suffix = suffix,
            species = species,
            name = name,
            link = link,
            count = 0,
            locations = {},
        }
        held[key] = row
        table.insert(order, row)
    end

    row.count = row.count + (U.ToSafeNumber(count) or 1)

    if row.name == nil and name ~= nil then
        row.name = name
    end

    if row.link == nil and type(link) == "string" then
        row.link = link
    end

    row.locations[location] = true

    return row
end

local function ScanHeld()
    local held = {}
    local order = {}

    if CanUseBags() then
        for bag = 0, BAG_COUNT do
            for slot = 1, BagSlots(bag) do
                local link, count = BagSlotLink(bag, slot)

                if type(link) == "string" and link ~= "" then
                    AddHeldRow(held, order, U.GetItemIDFromLink(link), U.GetItemNameFromLink(link), count, "bags", link)
                end
            end
        end
    end

    local bank = ns.Data and ns.Data.Bank

    if bank and type(bank.GetCachedSnapshot) == "function" then
        local ok, snapshot = pcall(bank.GetCachedSnapshot, bank)

        if ok and type(snapshot) == "table" and type(snapshot.sections) == "table" then
            for _, section in ipairs(snapshot.sections) do
                if type(section) == "table" and type(section.items) == "table" then
                    for _, item in ipairs(section.items) do
                        if type(item) == "table" and type(item.link) == "string" then
                            AddHeldRow(held, order, item.itemID or U.GetItemIDFromLink(item.link), item.name, item.count, "bank", item.link)
                        end
                    end
                end
            end
        end
    end

    for _, row in ipairs(order) do
        local metadata = U.GetItemMetadata(row.link or row.itemID) or {}
        row.vendor = U.ToSafeNumber(metadata.sellPrice)
        row.quality = U.ToSafeNumber(metadata.quality)
        row.minLevel = U.ToSafeNumber(metadata.minLevel)
        row.itemType = metadata.itemType
        row.itemSubType = metadata.itemSubType

        if row.vendor ~= nil and row.vendor <= 0 then
            row.vendor = nil
        end
    end

    return order
end

-- What the exporting character can do: profession names and ranks plus the
-- learned recipe names from Dossier's own Skills and ProfessionDetails
-- data (saved copies included). Smelting needs Mining plus the smelt
-- learned; disenchanting needs Enchanting (skill 1 suffices).
local function ReadProfessions()
    local info = { professions = {}, recipes = {}, smelt = {} }

    local skills = ns.Data and ns.Data.Skills

    if skills and type(skills.Collect) == "function" then
        local ok, data = pcall(skills.Collect, skills)

        if ok and type(data) == "table" and type(data.groups) == "table" then
            for _, group in ipairs(data.groups) do
                if type(group) == "table" and type(group.entries) == "table" then
                    for _, entry in ipairs(group.entries) do
                        if type(entry) == "table" and U.IsNonEmptyString(entry.name) then
                            info.professions[string.lower(entry.name)] = U.ToSafeNumber(entry.rank) or 0
                        end
                    end
                end
            end
        end
    end

    local details = ns.Data and ns.Data.ProfessionDetails

    if details and type(details.Collect) == "function" then
        local ok, data = pcall(details.Collect, details)

        if ok and type(data) == "table" and type(data.professions) == "table" then
            for _, profession in ipairs(data.professions) do
                if type(profession) == "table" and type(profession.recipes) == "table" then
                    for _, recipe in ipairs(profession.recipes) do
                        if type(recipe) == "table" and U.IsNonEmptyString(recipe.name) and recipe.learned == true then
                            local name = string.lower(recipe.name)
                            info.recipes[name] = true

                            if string.find(name, "smelt", 1, true) then
                                table.insert(info.smelt, name)
                            end
                        end
                    end
                end
            end
        end
    end

    return info
end

local function HasProfession(info, name)
    return type(info) == "table"
        and type(info.professions) == "table"
        and info.professions[string.lower(name)] ~= nil
end

local function SmeltKnown(info, barName, oreName)
    if type(info) ~= "table" or type(info.recipes) ~= "table" then
        return false
    end

    local bar = string.lower(barName or "")

    if bar ~= "" and info.recipes[bar] then
        return true
    end

    local oreWord = string.lower(oreName or "")
    oreWord = string.gsub(oreWord, "%s+ore%s*$", "")
    oreWord = U.Trim(oreWord)

    if oreWord == "" then
        return false
    end

    for _, name in ipairs(info.smelt or {}) do
        if string.find(name, oreWord, 1, true) then
            return true
        end
    end

    return false
end

local function WhereText(row)
    if row.locations.bags and row.locations.bank then
        return "bags and bank"
    elseif row.locations.bank then
        return "bank"
    end

    return "bags"
end

-- Exactly one bucket per held item. A high est. sold/day never overrides
-- the price margin: it only confirms demand. Recency uses the latest day
-- with data of any age, so stale items keep their age flag even though
-- only in-window days feed the average.
local function AssignBucket(row, summary, currentDay, latestAll)
    local hasVendor = row.vendor ~= nil
    local hasAH = summary ~= nil
    local net = hasAH and (summary.average * (1 - AuctionCut())) or nil
    local minDays = MinHistoryDays()

    local recentDay = (summary and summary.latest) or latestAll or nil
    local staleAge = nil

    if recentDay ~= nil and currentDay ~= nil then
        staleAge = currentDay - recentDay
    end

    local stale = (not hasAH) or (staleAge ~= nil and staleAge > (WindowDays() - 1))
    local thin = hasAH and summary.days < minDays
    local rising = hasAH and summary.trend == "rising"
    local soldOut = hasAH and (summary.estSold or 0) <= 0
    local margin = hasVendor and hasAH
        and net ~= nil and row.vendor ~= nil
        and net >= row.vendor * (1 + PriceMargin())

    if thin then
        return "keep",
            "only " .. tostring(summary.days) .. " day" .. (summary.days == 1 and "" or "s") .. " of history",
            net
    end

    if stale then
        local ageNote = nil

        if staleAge ~= nil then
            ageNote = "no listings in the last " .. tostring(staleAge) .. " days"
        elseif hasAH or latestAll ~= nil then
            ageNote = "no recent listings"
        end

        if hasVendor then
            return "vendor", ageNote or "no recent listings", net
        end

        if latestAll ~= nil then
            return "keep", ageNote or "no recent listings", net
        end

        return "keep", "no auction data and no vendor price", net
    end

    if rising then
        return "keep", "trending up", net
    end

    if soldOut then
        if hasVendor and net ~= nil and net <= row.vendor then
            return "vendor", nil, net
        end

        return "keep", "listed but no estimated sales in the last 7 days", net
    end

    if margin then
        return "sell", nil, net
    end

    if hasVendor then
        return "vendor", nil, net
    end

    return "keep", "no vendor price to compare against", net
end

local function FreshEnough(summary, currentDay)
    if summary == nil then
        return false
    end

    if summary.days < MinHistoryDays() then
        return false
    end

    if currentDay ~= nil and (currentDay - summary.latest) > (WindowDays() - 1) then
        return false
    end

    return true
end

local function ConversionCandidates(history, snapshots, heldByID, currentDay, windowDays, profInfo)
    local lines = {}
    local mining = HasProfession(profInfo, "Mining")

    local function oreQty(id)
        return U.ToSafeNumber(heldByID[id]) or 0
    end

    local function seriesFor(id)
        local cands = { tostring(id), id }
        local days, ordered, latestAll = BuildSeries(history, snapshots, cands, currentDay, windowDays)
        return Summarize(days, ordered, latestAll), days, ordered
    end

    for _, conv in ipairs(SMELT_CONVERSIONS) do
        if conv.bronze then
            local pairs = math.min(oreQty(conv.inputAID), oreQty(conv.inputBID))

            if pairs > 0 then
                local summaryA = seriesFor(conv.inputAID)
                local summaryB = seriesFor(conv.inputBID)
                local summaryBar = seriesFor(conv.barID)

                if FreshEnough(summaryA, currentDay)
                    and FreshEnough(summaryB, currentDay)
                    and FreshEnough(summaryBar, currentDay) then
                    local cut = 1 - AuctionCut()
                    local sellBars = pairs * (summaryA.average + summaryB.average) * cut
                    local sellSmelted = pairs * conv.barsMade * summaryBar.average * cut

                    if sellSmelted >= sellBars * (1 + PriceMargin()) then
                        table.insert(lines, {
                            kind = "bronze",
                            inputAName = conv.inputAName,
                            inputBName = conv.inputBName,
                            pairs = pairs,
                            inputAvg = (summaryA.average + summaryB.average) / 2,
                            avgA = summaryA.average,
                            avgB = summaryB.average,
                            barName = conv.barName,
                            barsMade = conv.barsMade,
                            barAvg = summaryBar.average,
                            sellAsIs = sellBars,
                            sellConverted = sellSmelted,
                            gain = sellSmelted - sellBars,
                            needsMiner = not (mining and SmeltKnown(profInfo, conv.barName, "bronze")),
                        })
                    end
                end
            end
        else
            local qty = oreQty(conv.oreID)

            if qty > 0 then
                local summaryOre = seriesFor(conv.oreID)
                local summaryBar = seriesFor(conv.barID)

                if FreshEnough(summaryOre, currentDay) and FreshEnough(summaryBar, currentDay) then
                    local cut = 1 - AuctionCut()
                    local sellAsIs = qty * summaryOre.average * cut
                    local sellSmelted = qty * conv.barsMade * summaryBar.average * cut

                    if sellSmelted >= sellAsIs * (1 + PriceMargin()) then
                        table.insert(lines, {
                            kind = "smelt",
                            oreName = conv.oreName,
                            qty = qty,
                            oreAvg = summaryOre.average,
                            barName = conv.barName,
                            barsMade = conv.barsMade,
                            barAvg = summaryBar.average,
                            sellAsIs = sellAsIs,
                            sellConverted = sellSmelted,
                            gain = sellSmelted - sellAsIs,
                            needsMiner = not (mining and SmeltKnown(profInfo, conv.barName, conv.oreName)),
                        })
                    end
                end
            end
        end
    end

    return lines
end

local function QualityName(quality)
    if quality == 2 then
        return "green"
    elseif quality == 3 then
        return "blue"
    elseif quality == 4 then
        return "purple"
    end

    return nil
end

-- Possible materials for one disenchant, in display order.
local function DisenchantChances(row, qualityName, isWeapon)
    local chances = {}

    if qualityName == "green" then
        if isWeapon then
            table.insert(chances, { mat = row.essence, chance = 0.75 })
            table.insert(chances, { mat = row.dust, chance = 0.20 })
        else
            table.insert(chances, { mat = row.dust, chance = 0.75 })
            table.insert(chances, { mat = row.essence, chance = 0.20 })
        end

        if row.shard then
            table.insert(chances, { mat = row.shard, chance = 0.04 })
        end
    elseif qualityName == "blue" then
        if row.shard then
            table.insert(chances, { mat = row.shard, chance = 1.0 })
        end

        if row.nexus then
            table.insert(chances, { mat = NEXUS_CRYSTAL, chance = 0.005 })
        end
    elseif qualityName == "purple" then
        if row.maxLevel <= 50 then
            if row.shard then
                table.insert(chances, { mat = row.shard, chance = 1.0 })
            end
        else
            table.insert(chances, { mat = NEXUS_CRYSTAL, chance = 1.0 })
        end
    end

    return chances
end

-- Expected disenchant value: sum over possible materials of chance times
-- average count times the material's 7-day average, net of the 5% auction
-- cut. An average over many disenchants, never a guaranteed return. If any
-- material in the row lacks price data, there is no line: no expected
-- value is computed from partial prices.
local function ExpectedDisenchant(history, snapshots, chances, currentDay, windowDays)
    local parts = {}
    local value = 0
    local thin = false
    local cut = 1 - AuctionCut()

    for _, chance in ipairs(chances) do
        local mat = chance.mat

        if mat == nil or U.ToSafeNumber(mat.id) == nil then
            return nil
        end

        local cands = { tostring(mat.id), U.ToSafeInteger(mat.id) }
        local days, ordered, latestAll = BuildSeries(history, snapshots, cands, currentDay, windowDays)
        local summary = Summarize(days, ordered, latestAll)

        if summary == nil then
            return nil
        end

        local count = 1

        if mat.low ~= nil and mat.high ~= nil then
            count = (mat.low + mat.high) / 2
        end

        value = value + chance.chance * count * summary.average

        if summary.days < MinHistoryDays() then
            thin = true
        end

        table.insert(parts, {
            mat = mat,
            chance = chance.chance,
            count = count,
            average = summary.average,
            days = summary.days,
        })
    end

    if #parts == 0 then
        return nil
    end

    return value * cut, parts, thin
end

local function DisenchantableInfo(row)
    if type(row) ~= "table" then
        return nil
    end

    local qualityName = QualityName(row.quality)

    if qualityName == nil then
        return nil
    end

    local isWeapon = row.itemType == "Weapon"

    if row.itemType ~= "Weapon" and row.itemType ~= "Armor" then
        return nil
    end

    local deRow = FindDisenchantRow(row.minLevel)

    if deRow == nil then
        return nil
    end

    return {
        qualityName = qualityName,
        isWeapon = isWeapon,
        deRow = deRow,
    }
end

local function LatestTrackerPrice(history, candidates)
    if type(history) ~= "table" or type(history.items) ~= "table" then
        return nil
    end

    local bestDay = nil
    local bestPrice = nil

    for _, key in ipairs(candidates or {}) do
        local entry = history.items[key]

        if type(entry) == "table" and type(entry.days) == "table" then
            for rawDay, dayEntry in pairs(entry.days) do
                local day = U.ToSafeNumber(rawDay)
                local price = history.DayPrice(dayEntry)

                if day ~= nil and price ~= nil and price > 0
                    and (bestDay == nil or day > bestDay) then
                    bestDay = day
                    bestPrice = price
                end
            end
        elseif entry ~= nil then
            local price = history.FlatPrice(entry)

            if price ~= nil and price > 0 then
                local day = U.ToSafeNumber(entry.dayCount) or bestDay

                if bestPrice == nil or (day ~= nil and (bestDay == nil or day >= bestDay)) then
                    bestPrice = price
                    bestDay = day
                end
            end
        end
    end

    return bestPrice, bestDay
end

-- "Buy to disenchant": green/blue/purple weapons and armor the player does
-- NOT hold whose latest listed price sits below their expected disenchant
-- value net of cut by at least 10%. Candidates are limited to items
-- PriceTracker has seen prices for.
local function DealCandidates(history, snapshots, heldIDs, currentDay, windowDays)
    local deals = {}
    local seenIDs = {}

    if type(history) ~= "table" or type(history.items) ~= "table" then
        return deals
    end

    for key in pairs(history.items) do
        local raw = nil

        if type(key) == "string" then
            raw = string.match(key, "^gr:(%d+):")
                or string.match(key, "^(%d+)$")
        else
            raw = key
        end

        local id = U.ToSafeInteger(raw)

        if id ~= nil and not heldIDs[id] and not seenIDs[id] then
            seenIDs[id] = true

            local metadata = U.GetItemMetadata(id) or {}
            local qualityName = QualityName(U.ToSafeNumber(metadata.quality))
            local itemType = metadata.itemType

            if qualityName ~= nil and (itemType == "Weapon" or itemType == "Armor") then
                local deRow = FindDisenchantRow(metadata.minLevel)

                if deRow ~= nil then
                    local chances = DisenchantChances(deRow, qualityName, itemType == "Weapon")
                    local expected, parts, thin = ExpectedDisenchant(history, snapshots, chances, currentDay, windowDays)

                    if expected ~= nil then
                        local cands = { tostring(id), id }
                        local latest = LatestTrackerPrice(history, cands)

                        if latest ~= nil and latest > 0
                            and latest < expected * (1 - PriceMargin()) then
                            local name = U.GetItemDisplayName(id, id) or ("Item " .. tostring(id))
                            local minLevel = U.ToSafeInteger(metadata.minLevel)

                            table.insert(deals, {
                                itemID = id,
                                name = name,
                                row = { itemID = id, name = name, minLevel = minLevel },
                                qualityName = qualityName,
                                isWeapon = itemType == "Weapon",
                                minLevel = minLevel,
                                listed = latest,
                                expected = expected,
                                gain = expected - latest,
                                parts = parts,
                                thin = thin,
                            })
                        end
                    end
                end
            end
        end
    end

    table.sort(deals, function(a, b) return a.gain > b.gain end)

    return deals
end

function AuctionAdvice:Collect()
    local inactive = {
        key = C.SECTIONS.AUCTION_ADVICE,
        title = C.SECTION_LABELS[C.SECTIONS.AUCTION_ADVICE],
        companionTitle = "Auction House Advice",
        companionActive = false,
    }

    local companions = ns.Companions

    if not companions
        or type(companions.IsEnabled) ~= "function"
        or not companions:IsEnabled("auctionadvice") then
        return inactive
    end

    local history = companions:Read("pricetracker", "ReadPriceHistory")

    if type(history) ~= "table" or type(history.items) ~= "table" then
        return inactive
    end

    local currentDay = nil

    if type(history.CurrentDay) == "function" then
        local ok, day = pcall(history.CurrentDay)

        if ok then
            currentDay = U.ToSafeNumber(day)
        end
    end

    if currentDay == nil then
        currentDay = WallClockDay()
    end

    local windowDays = WindowDays()
    local held = ScanHeld()

    if #held == 0 then
        return inactive
    end

    -- Snapshot the latest known tracker price per held item, then build
    -- the merged series (tracker days win, snapshots fill the gaps).
    local snapshots = SnapshotStore(true)

    if snapshots ~= nil and currentDay ~= nil then
        for _, row in ipairs(held) do
            local candidates = history.CandidateKeys(row.itemID, row.suffix, row.species)
            local price, day = TrackerLatest(history, candidates)

            if price ~= nil and day ~= nil then
                RecordSnapshot(snapshots, candidates[1], day, price, SnapshotDays())
            end
        end

        snapshots = SnapshotStore(false)
    end

    local profInfo = ReadProfessions()
    local enchanting = HasProfession(profInfo, "Enchanting")
    local buckets = { sell = {}, vendor = {}, keep = {} }
    local heldByID = {}
    local heldIDs = {}
    local usable = false

    for _, row in ipairs(held) do
        local candidates = history.CandidateKeys(row.itemID, row.suffix, row.species)
        row.candidates = candidates

        local days, ordered, latestAll = BuildSeries(history, snapshots, candidates, currentDay, windowDays)
        local summary = Summarize(days, ordered, latestAll)
        row.summary = summary
        row.latestAll = latestAll

        if summary ~= nil then
            usable = true
        end

        if type(row.name) ~= "string" or row.name == "" then
            row.name = "Item " .. tostring(row.itemID)
        end

        heldByID[row.itemID] = (U.ToSafeNumber(heldByID[row.itemID]) or 0) + (U.ToSafeNumber(row.count) or 0)
        heldIDs[row.itemID] = true

        local bucket, reason, net = AssignBucket(row, summary, currentDay, row.latestAll)
        local total = (U.ToSafeNumber(row.count) or 0)
            * (net or row.vendor or 0)

        table.insert(buckets[bucket], {
            row = row,
            summary = summary,
            net = net,
            reason = reason,
            total = total,
            where = WhereText(row),
        })
    end

    if not usable then
        return inactive
    end

    local limit = BucketLimit()

    for _, list in pairs(buckets) do
        table.sort(list, function(a, b) return a.total > b.total end)

        if #list > limit then
            local omitted = #list - limit

            while #list > limit do
                table.remove(list)
            end

            list.omitted = omitted
        else
            list.omitted = 0
        end
    end

    local conversions = ConversionCandidates(history, snapshots, heldByID, currentDay, windowDays, profInfo)

    table.sort(conversions, function(a, b) return a.gain > b.gain end)

    local deHeld = {}

    for _, bucket in pairs(buckets) do
        for _, entry in ipairs(bucket) do
            local row = entry.row
            local info = DisenchantableInfo(row)

            if info ~= nil then
                local chances = DisenchantChances(info.deRow, info.qualityName, info.isWeapon)
                local expected, parts, thin = ExpectedDisenchant(history, snapshots, chances, currentDay, windowDays)

                if expected ~= nil then
                    local vendor = row.vendor or 0
                    local net = entry.net or 0
                    local beatsVendor = row.vendor ~= nil and expected >= row.vendor * (1 + PriceMargin())
                    local beatsAH = entry.net == nil or expected >= entry.net * (1 + PriceMargin())

                    if beatsVendor and beatsAH then
                        local baseline = math.max(net, vendor)

                        table.insert(deHeld, {
                            row = row,
                            qualityName = info.qualityName,
                            isWeapon = info.isWeapon,
                            summary = entry.summary,
                            net = entry.net,
                            expected = expected,
                            gain = expected - baseline,
                            parts = parts,
                            thin = thin,
                            needsEnchanter = not enchanting,
                        })
                    end
                end
            end
        end
    end

    table.sort(deHeld, function(a, b) return a.gain > b.gain end)

    local deals = DealCandidates(history, snapshots, heldIDs, currentDay, windowDays)
    local dealLimit = DealLimit()

    while #deals > dealLimit do
        table.remove(deals)
    end

    return {
        key = C.SECTIONS.AUCTION_ADVICE,
        title = C.SECTION_LABELS[C.SECTIONS.AUCTION_ADVICE],
        companionTitle = "Auction House Advice",
        companionActive = true,
        currentDay = currentDay,
        windowDays = windowDays,
        buckets = buckets,
        conversions = conversions,
        deHeld = deHeld,
        deals = deals,
        enchanting = enchanting,
    }
end

ns.Data = ns.Data or {}
ns.Data.AuctionAdvice = AuctionAdvice
ns:RegisterModule("Data.AuctionAdvice", AuctionAdvice)
