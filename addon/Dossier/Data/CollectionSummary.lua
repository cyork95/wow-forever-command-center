local _, ns = ...

local C = ns.constants

local CollectionSummary = {}

-- Collection completion summary from AllTheThings: per-category counts
-- for this character plus the account-wide source count. Counts only, no
-- percentages: the SavedVariables record what has been collected, not
-- the totals. Reuses the existing AllTheThings switch. With the switch
-- off, AllTheThings not loaded, or no character data, this collects
-- nothing and the section stays out of the export entirely.
function CollectionSummary:Collect()
    local companions = ns.Companions
    local data = nil

    if companions
        and type(companions.IsEnabled) == "function"
        and companions:IsEnabled("allthethings")
    then
        data = companions:Read("allthethings", "ReadSummary")
    end

    local categories = {}
    local accountSources = nil

    if type(data) == "table" then
        if type(data.categories) == "table" then
            categories = data.categories
        end

        accountSources = data.accountSources
    end

    return {
        key = C.SECTIONS.COLLECTION_SUMMARY,
        title = C.SECTION_LABELS[C.SECTIONS.COLLECTION_SUMMARY],
        companionTitle = "AllTheThings",
        companionActive = #categories > 0,
        categories = categories,
        accountSources = accountSources,
    }
end

ns.Data = ns.Data or {}
ns.Data.CollectionSummary = CollectionSummary
ns:RegisterModule("Data.CollectionSummary", CollectionSummary)
