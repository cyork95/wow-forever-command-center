local _, ns = ...

local C = ns.constants

local GoldTracker = {}

-- Latest known gold per character, the account total, and a summary by
-- category from Kerzo's Gold Tracker. Gated on the Other-addons feature
-- switch and the per-addon Kerzo switch, like the Questie journey: with
-- either off, Kerzo not loaded, or no ledger entries, this collects
-- nothing and the section stays out of the export entirely.
function GoldTracker:Collect()
    local companions = ns.Companions
    local data = nil

    if companions
        and type(companions.IsEnabled) == "function"
        and companions:IsEnabled("kerzogold")
    then
        data = companions:Read("kerzogold", "ReadLedger")
    end

    local characters = {}
    local characterOrder = {}
    local accountGold = nil
    local categories = {}
    local categoryOrder = {}
    local entries = 0

    local otherBalances = {}
    local netCount = 0

    if type(data) == "table" then
        if type(data.characters) == "table" then
            for name, row in pairs(data.characters) do
                if type(row) == "table" then
                    characters[name] = {
                        balance = row.balance,
                        time = row.time,
                        net = row.net,
                    }
                    table.insert(characterOrder, name)
                end
            end

            table.sort(characterOrder)
        end

        if type(data.otherBalances) == "table" then
            otherBalances = data.otherBalances
        end

        netCount = data.netCount or 0
        accountGold = data.accountGold
        entries = data.entries or 0

        if type(data.categories) == "table" and type(data.categoryOrder) == "table" then
            local limit = C.GOLD_TRACKER_EXPORT_CATEGORIES or 10

            for index, category in ipairs(data.categoryOrder) do
                if index > limit then
                    break
                end

                table.insert(categoryOrder, category)
                categories[category] = data.categories[category]
            end
        end
    end

    return {
        key = C.SECTIONS.GOLD_TRACKER,
        title = C.SECTION_LABELS[C.SECTIONS.GOLD_TRACKER],
        companionTitle = "Kerzo's Gold Tracker",
        companionActive = entries > 0 and (#characterOrder > 0 or #otherBalances > 0),
        characters = characters,
        characterOrder = characterOrder,
        accountGold = accountGold,
        otherBalances = otherBalances,
        netCount = netCount,
        categories = categories,
        categoryOrder = categoryOrder,
        entries = entries,
    }
end

ns.Data = ns.Data or {}
ns.Data.GoldTracker = GoldTracker
ns:RegisterModule("Data.GoldTracker", GoldTracker)
