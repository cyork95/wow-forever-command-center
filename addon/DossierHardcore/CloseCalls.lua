local _, ns = ...

-- Close Calls (WP-C): the current character, testable now on any
-- character - no Hardcore gate, because a near-death is worth noting
-- whoever survives it. A close call is 10% health or below while in
-- combat, sealed when the character leaves combat alive or recovers
-- above 50%. Death instead produces a Fallen entry via the death flow,
-- never a close call here. Latest 50 kept; the log starts empty.
ns.CLOSE_CALL_MAX = 10
ns.CLOSE_CALL_RECOVER = 50
ns.CLOSE_CALL_KEEP = 50

local function CharState()
    if type(DossierHardcoreDBChar) ~= "table" then
        DossierHardcoreDBChar = {}
    end

    return DossierHardcoreDBChar
end

function ns.CloseCallReset()
    ns._closeTracker = nil
end

-- Notes one health reading. Only in-combat readings move the tracker;
-- anything else seals a pending run when the character is out of danger.
function ns.CloseCallNote(pct, zone, level, timestamp, inCombat)
    local number = tonumber(pct)

    if number == nil then
        return nil
    end

    if inCombat == true then
        if number > ns.CLOSE_CALL_RECOVER then
            return ns.CloseCallSeal(timestamp)
        end

        local tracker = ns._closeTracker

        if tracker == nil then
            tracker = { min = number }
            ns._closeTracker = tracker
        elseif number < tracker.min then
            tracker.min = number
        end

        tracker.zone = type(zone) == "string" and zone or tracker.zone or "?"
        tracker.level = tonumber(level) or tracker.level or 0

        if type(timestamp) == "string" then
            tracker.timestamp = timestamp
        end

        return nil
    end

    return ns.CloseCallSeal(timestamp)
end

-- Seals the pending run: records it only when the lowest point reached
-- the close-call line, then always clears the tracker.
function ns.CloseCallSeal(timestamp)
    local tracker = ns._closeTracker
    ns._closeTracker = nil

    if type(tracker) ~= "table" then
        return nil
    end

    local lowest = tonumber(tracker.min)

    if lowest == nil or lowest > ns.CLOSE_CALL_MAX then
        return nil
    end

    local db = CharState()

    if type(db.closeCalls) ~= "table" then
        db.closeCalls = {}
    end

    local entry = {
        pct = lowest,
        zone = tracker.zone or "?",
        level = tracker.level or 0,
        date = type(tracker.timestamp) == "string" and tracker.timestamp or (
            type(timestamp) == "string" and timestamp or "?"),
    }

    db.closeCalls[#db.closeCalls + 1] = entry

    while #db.closeCalls > ns.CLOSE_CALL_KEEP do
        table.remove(db.closeCalls, 1)
    end

    return entry
end

function ns.GetCloseCalls()
    local db = CharState()

    if type(db.closeCalls) ~= "table" then
        db.closeCalls = {}
    end

    return db.closeCalls
end

function ns.FormatCloseCallCompact(entry)
    if type(entry) ~= "table" then
        return nil
    end

    return "Down to " .. tostring(entry.pct or "?") .. "% in "
        .. tostring(entry.zone or "?")
        .. " at level " .. tostring(entry.level or 0)
        .. " (" .. tostring(entry.date or "?") .. ")"
end
