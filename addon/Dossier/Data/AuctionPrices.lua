local _, ns = ...

local C = ns.constants
local U = ns.utils

local AuctionPrices = {}

local BAG_COUNT = NUM_BAG_SLOTS or 4

local function GetSlots(bag)
    if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
        local ok, count = pcall(C_Container.GetContainerNumSlots, bag)
        if ok then
            return U.ToSafeNumber(count) or 0
        end
        return 0
    end

    if type(GetContainerNumSlots) == "function" then
        local ok, count = pcall(GetContainerNumSlots, bag)
        if ok then
            return U.ToSafeNumber(count) or 0
        end
    end

    return 0
end

local function GetSlotLink(bag, slot)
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

local function AddHeld(held, itemID, name, count, location, link)
    local id = U.ToSafeInteger(itemID)

    if id == nil then
        return
    end

    -- Suffixed gear keys its own price ("gr:<id>:<suffix>") and must never
    -- fall back to the plain item ID, so rows that differ only by suffix
    -- stay separate.
    local suffix = type(link) == "string" and U.GetItemSuffixFromLink(link) or nil
    local species = type(link) == "string" and U.GetBattlePetSpeciesFromLink(link) or nil
    local key = id

    if species ~= nil then
        key = "p:" .. tostring(species)
    elseif suffix ~= nil then
        key = "gr:" .. tostring(id) .. ":" .. tostring(suffix)
    end

    local row = held[key]

    if not row then
        row = { itemID = id, name = name, count = 0, locations = {}, link = link, suffix = suffix, species = species }
        held[key] = row
    end

    row.count = row.count + (U.ToSafeNumber(count) or 1)

    if name ~= nil and row.name == nil then
        row.name = name
    end

    if row.link == nil and type(link) == "string" then
        row.link = link
    end

    row.locations[location] = true
end

local function ScanBags(held)
    for bag = 0, BAG_COUNT do
        for slot = 1, GetSlots(bag) do
            local link, count = GetSlotLink(bag, slot)

            if type(link) == "string" and link ~= "" then
                AddHeld(held, U.GetItemIDFromLink(link), U.GetItemNameFromLink(link), count, "bags", link)
            end
        end
    end
end

local function ScanBankSnapshot(held)
    local bank = ns.Data and ns.Data.Bank

    if not bank or type(bank.GetCachedSnapshot) ~= "function" then
        return false
    end

    local ok, snapshot = pcall(bank.GetCachedSnapshot, bank)

    if not ok or type(snapshot) ~= "table" then
        return false
    end

    local sections = snapshot.sections

    if type(sections) ~= "table" or #sections == 0 then
        return false
    end

    local found = false

    for _, section in ipairs(sections) do
        if type(section) == "table" and type(section.items) == "table" then
            for _, item in ipairs(section.items) do
                if type(item) == "table" and type(item.link) == "string" then
                    AddHeld(held, item.itemID or U.GetItemIDFromLink(item.link), item.name, item.count, "bank", item.link)
                    found = true
                end
            end
        end
    end

    return found
end

-- Prices for what this character holds, from Auctionator's PriceTracker
-- database. Gated on the Other-addons feature switch and the per-addon
-- PriceTracker switch, like the Questie journey: with either off,
-- PriceTracker not loaded, no price database, or nothing held with a
-- known price, this collects nothing and the section stays out of the
-- export. Bag and bank lines themselves are untouched so the site parser
-- keeps reading them.
function AuctionPrices:Collect()
    local companions = ns.Companions
    local lookup = nil
    local source = nil

    if companions
        and type(companions.IsEnabled) == "function"
        and companions:IsEnabled("pricetracker")
    then
        local data = companions:Read("pricetracker", "ReadPrices")

        if type(data) == "table" and type(data.LookupPrice) == "function" then
            lookup = data.LookupPrice
            source = data.source
        end
    end

    local items = {}
    local unpriced = 0

    if lookup then
        local held = {}

        ScanBags(held)
        ScanBankSnapshot(held)

        for _, row in pairs(held) do
            local price = lookup(row.link or row.itemID, row.suffix, row.species)

            if price ~= nil and price > 0 then
                table.insert(items, {
                    name = row.name or ("Item " .. tostring(row.itemID)),
                    itemID = row.itemID,
                    count = row.count,
                    price = price,
                    value = price * row.count,
                    locations = row.locations,
                })
            else
                unpriced = unpriced + 1
            end
        end

        table.sort(items, function(a, b) return a.value > b.value end)
    end

    local total = 0
    for _, item in ipairs(items) do
        total = total + item.value
    end

    local limit = C.AUCTION_PRICES_EXPORT_TOP or 25
    local omitted = 0

    if #items > limit then
        omitted = #items - limit
    end

    return {
        key = C.SECTIONS.AUCTION_PRICES,
        title = C.SECTION_LABELS[C.SECTIONS.AUCTION_PRICES],
        companionTitle = "PriceTracker (Auctionator)",
        companionActive = #items > 0,
        items = items,
        total = total,
        omitted = omitted,
        limit = limit,
        unpriced = unpriced,
        source = source,
    }
end

ns.Data = ns.Data or {}
ns.Data.AuctionPrices = AuctionPrices
ns:RegisterModule("Data.AuctionPrices", AuctionPrices)
