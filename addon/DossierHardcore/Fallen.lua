local _, ns = ...

-- The Fallen (WP-A): account-wide memorial. Each death is recorded live
-- from 2.0 onward, gated on the character's Hardcore mode (Step 0.1) -
-- a non-hardcore death is never recorded. Entries carry name, level,
-- class, race, zone, date, time alive, and the character's close-call
-- count at death. There is no killer field: on this client generation
-- the death event (PLAYER_DEAD) carries no killer and the combat log
-- carries no source GUIDs, so a killer would be inference, not data -
-- and inference is never written here. The memorial starts empty and
-- says so honestly until the first recorded death.
local function AccountState()
    if type(DossierHardcoreDB) ~= "table" then
        DossierHardcoreDB = {}
    end

    return DossierHardcoreDB
end

function ns.GetFallen()
    local db = AccountState()

    if type(db.fallen) ~= "table" then
        db.fallen = {}
    end

    return db.fallen
end

-- Records one death. Returns the entry, or nil plus a reason when the
-- gate is closed ("not a hardcore character") or the entry is unusable.
function ns.RecordFallenDeath(info)
    if ns.IsHardcoreMode == nil or ns:IsHardcoreMode() ~= true then
        return nil, "not a hardcore character"
    end

    if type(info) ~= "table" then
        return nil, "no death information"
    end

    if type(info.name) ~= "string" or info.name == "" then
        return nil, "no character name"
    end

    local entry = {
        name = tostring(info.name),
        level = tonumber(info.level) or 0,
        class = type(info.class) == "string" and info.class or "?",
        race = type(info.race) == "string" and info.race or "?",
        zone = type(info.zone) == "string" and info.zone or "?",
        date = type(info.date) == "string" and info.date or "?",
        timeAliveSec = tonumber(info.timeAliveSec) or 0,
        closeCalls = tonumber(info.closeCalls) or 0,
    }

    local fallen = ns.GetFallen()
    fallen[#fallen + 1] = entry

    return entry
end

function ns.FormatFallenCompact(entry)
    if type(entry) ~= "table" then
        return nil
    end

    return tostring(entry.name or "?")
        .. " - level " .. tostring(entry.level or 0)
        .. " " .. tostring(entry.class or "?")
        .. ", died in " .. tostring(entry.zone or "?")
        .. " (" .. tostring(entry.date or "?") .. ")"
end
