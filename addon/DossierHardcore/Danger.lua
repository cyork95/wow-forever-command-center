local _, ns = ...

-- Danger Ledger (WP-H): per-character zone history. Every recorded
-- death and every close call pins one mark on its zone; the tab shows
-- the most dangerous zones from the player's own history, and the
-- Guardian adds a note when the player enters a ledger zone. This file
-- is the whole layer's record logic: every consumer (export, tab,
-- Guardian) calls these three functions through type guards and omits
-- the ledger entirely when there is nothing in it, so removing the
-- layer means deleting this file plus its guarded call sites.
local function CharState()
    if type(DossierHardcoreDBChar) ~= "table" then
        DossierHardcoreDBChar = {}
    end

    return DossierHardcoreDBChar
end

function ns.DangerNote(zone, kind)
    if type(zone) ~= "string" or zone == "" or zone == "?" then
        return nil
    end

    local db = CharState()

    if type(db.danger) ~= "table" then
        db.danger = {}
    end

    local row = db.danger[zone]

    if type(row) ~= "table" then
        row = { deaths = 0, closes = 0 }
        db.danger[zone] = row
    end

    if kind == "death" then
        row.deaths = (tonumber(row.deaths) or 0) + 1
    else
        row.closes = (tonumber(row.closes) or 0) + 1
    end

    return row
end

-- Most dangerous zones first: deaths weigh heaviest, then close calls.
function ns.DangerTop(count)
    local db = CharState()
    local rows = {}

    if type(db.danger) == "table" then
        for zone, row in pairs(db.danger) do
            if type(row) == "table" then
                rows[#rows + 1] = {
                    zone = tostring(zone),
                    deaths = tonumber(row.deaths) or 0,
                    closes = tonumber(row.closes) or 0,
                }
            end
        end
    end

    table.sort(rows, function(a, b)
        if a.deaths ~= b.deaths then
            return a.deaths > b.deaths
        end

        if a.closes ~= b.closes then
            return a.closes > b.closes
        end

        return a.zone < b.zone
    end)

    local limit = tonumber(count) or 5

    while #rows > limit do
        table.remove(rows)
    end

    return rows
end

function ns.DangerSummaryText(count)
    local top = ns.DangerTop(count)
    local lines = {}

    for _, row in ipairs(top) do
        lines[#lines + 1] = tostring(row.zone)
            .. ": " .. tostring(row.deaths) .. " deaths, "
            .. tostring(row.closes) .. " close calls"
    end

    return lines
end

-- The Guardian's entry note: a line when the zone is in the ledger,
-- nil when it is not (silence, never an empty warning).
function ns.DangerZoneNote(zone)
    if type(zone) ~= "string" or zone == "" or zone == "?" then
        return nil
    end

    local db = CharState()

    if type(db.danger) ~= "table" then
        return nil
    end

    local row = db.danger[zone]

    if type(row) ~= "table" then
        return nil
    end

    local deaths = tonumber(row.deaths) or 0
    local closes = tonumber(row.closes) or 0

    if deaths == 0 and closes == 0 then
        return nil
    end

    return "Careful in " .. zone .. ": your ledger has "
        .. tostring(deaths) .. " deaths and "
        .. tostring(closes) .. " close calls here."
end
