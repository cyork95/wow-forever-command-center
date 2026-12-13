local _, ns = ...

local C = ns.constants

local FishingLog = {}

-- Fishing summary from TheFishingLog: spots fished per zone (counts,
-- never a coordinate dump) plus catch totals. Gated on the Other-addons
-- feature switch and the per-addon TheFishingLog switch, like the Questie
-- journey: with either off, TheFishingLog not loaded, or nothing
-- recorded, this collects nothing and the section stays out of the
-- export entirely.
function FishingLog:Collect()
    local companions = ns.Companions
    local data = nil

    if companions
        and type(companions.IsEnabled) == "function"
        and companions:IsEnabled("fishinglog")
    then
        data = companions:Read("fishinglog", "ReadFishing")
    end

    local spots = 0
    local zones = {}
    local zoneOrder = {}
    local catches = 0

    if type(data) == "table" then
        spots = data.spots or 0
        catches = data.catches or 0

        if type(data.zones) == "table" and type(data.zoneOrder) == "table" then
            local limit = data.zoneLimit or 20

            for index, zone in ipairs(data.zoneOrder) do
                if index > limit then
                    break
                end

                table.insert(zoneOrder, zone)
                zones[zone] = data.zones[zone]
            end
        end
    end

    return {
        key = C.SECTIONS.FISHING_LOG,
        title = C.SECTION_LABELS[C.SECTIONS.FISHING_LOG],
        companionTitle = "TheFishingLog",
        companionActive = spots > 0 or catches > 0,
        spots = spots,
        zones = zones,
        zoneOrder = zoneOrder,
        catches = catches,
        zoneTotal = (type(data) == "table" and data.zoneOrder) and #data.zoneOrder or 0,
        zoneLimit = (type(data) == "table" and data.zoneLimit) or 20,
    }
end

ns.Data = ns.Data or {}
ns.Data.FishingLog = FishingLog
ns:RegisterModule("Data.FishingLog", FishingLog)
