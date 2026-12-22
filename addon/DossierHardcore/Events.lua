local _, ns = ...

-- Live event hub (WP-B/C/D). One frame, guarded registrations, one
-- guarded dispatch: every handler body runs inside pcall so a live
-- event can never throw a UI error. Vanilla-era API throughout
-- (UnitHealth/UnitHealthMax, UnitAffectingCombat, PLAYER_DEAD,
-- PLAYER_LEVEL_UP, ZONE_CHANGED_NEW_AREA, BAG_UPDATE,
-- PLAYER_REGEN_DISABLED/ENABLED where the client offers them,
-- UPDATE_INVENTORY_ALERTS as a hint) with layered fallbacks, so the
-- absence of any one event degrades coverage, never the addon.
local function SafeZone()
    if type(GetZoneText) == "function" then
        local ok, zone = pcall(GetZoneText)

        if ok and type(zone) == "string" and zone ~= "" then
            return zone
        end
    end

    return "?"
end

local function SafeLevel()
    if type(UnitLevel) == "function" then
        local ok, level = pcall(UnitLevel, "player")

        if ok then
            return tonumber(level)
        end
    end

    return nil
end

local function SafeTime()
    if type(time) == "function" then
        local ok, now = pcall(time)

        if ok then
            return tonumber(now)
        end
    end

    return nil
end

local function SafeDate()
    if type(date) == "function" then
        local ok, stamp = pcall(date, "%Y-%m-%d %H:%M")

        if ok and type(stamp) == "string" then
            return stamp
        end
    end

    return "?"
end

local function InCombatNow()
    if type(UnitAffectingCombat) == "function" then
        local ok, affected = pcall(UnitAffectingCombat, "player")

        if ok then
            return affected == true or affected == 1
        end
    end

    if type(InCombatLockdown) == "function" then
        local ok, locked = pcall(InCombatLockdown)

        if ok then
            return locked == true
        end
    end

    return ns._regenCombat == true
end

local function Warn(text)
    if type(ns.Say) == "function" then
        ns.Say("[Dossier Hardcore] " .. tostring(text))
    end
end

-- Guard discipline (2.1.2): the "event problem" line prints at most
-- once per distinct event per session. Repeat failures count
-- silently and tracking continues, so a hot event like UNIT_HEALTH
-- can never fill chat no matter what the client delivers.
local eventErrorSeen = {}
local eventErrorCount = {}

local function NoteEventProblem(event)
    local key = tostring(event)
    eventErrorCount[key] = (eventErrorCount[key] or 0) + 1

    if not eventErrorSeen[key] then
        eventErrorSeen[key] = true
        Warn("event problem (" .. key .. ") - tracking continues.")
    end
end

function ns.EventErrorCount(event)
    return eventErrorCount[tostring(event)] or 0
end

local function GuardianRun(event)
    if type(ns.GuardianWanted) ~= "function" then
        return
    end

    -- 2.1.2: same pattern as the health path - these used to call
    -- straight through, so a client-only failure became per-event
    -- chat spam through the dispatch guard.
    local okWanted, wanted = pcall(ns.GuardianWanted)

    if not okWanted then
        NoteEventProblem(event)
        return
    end

    if wanted ~= true then
        return
    end

    if type(ns.RunCheck) ~= "function" then
        return
    end

    if type(ns.GuardianEvaluate) ~= "function" then
        return
    end

    local ok, result = pcall(ns.RunCheck, ns)

    if not ok or result == nil then
        return
    end

    local okEval = pcall(ns.GuardianEvaluate, result, Warn)

    if not okEval then
        NoteEventProblem(event)
    end
end

local function OnPlayerDead()
    local zone = SafeZone()
    local when = SafeDate()
    local now = SafeTime()

    local timeAlive = 0

    if type(ns.LongLifeSeal) == "function" then
        local ok, sealed = pcall(ns.LongLifeSeal, now)

        if ok then
            timeAlive = tonumber(sealed) or 0
        end
    end

    if type(ns.CloseCallReset) == "function" then
        pcall(ns.CloseCallReset)
    end

    local level = SafeLevel()
    local name = nil
    local class = nil
    local race = nil

    if type(UnitName) == "function" then
        local ok, value = pcall(UnitName, "player")

        if ok and type(value) == "string" then
            name = value
        end
    end

    if type(UnitClass) == "function" then
        local ok, value = pcall(UnitClass, "player")

        if ok and type(value) == "string" then
            class = value
        end
    end

    if type(UnitRace) == "function" then
        local ok, value = pcall(UnitRace, "player")

        if ok and type(value) == "string" then
            race = value
        end
    end

    local closeCount = 0

    if type(ns.GetCloseCalls) == "function" then
        local ok, calls = pcall(ns.GetCloseCalls)

        if ok and type(calls) == "table" then
            closeCount = #calls
        end
    end

    if type(ns.RecordFallenDeath) == "function" then
        local ok, entry = pcall(ns.RecordFallenDeath, {
            name = name or "?",
            level = level,
            class = class,
            race = race,
            zone = zone,
            date = when,
            timeAliveSec = timeAlive,
            closeCalls = closeCount,
        })

        if ok and entry ~= nil then
            Warn("Recorded in the Fallen: "
                .. tostring(entry.name) .. " - level "
                .. tostring(entry.level) .. " " .. tostring(entry.class)
                .. ", died in " .. tostring(entry.zone) .. ".")
        end
    end

    if type(ns.DangerNote) == "function" then
        pcall(ns.DangerNote, zone, "death")
    end
end

local function OnHealth(event, unit)
    if unit ~= "player" then
        return
    end

    if type(UnitHealth) ~= "function" or type(UnitHealthMax) ~= "function" then
        return
    end

    local okHealth, health = pcall(UnitHealth, "player")
    local okMax, maxHealth = pcall(UnitHealthMax, "player")

    if not okHealth or not okMax then
        return
    end

    health = tonumber(health) or 0
    maxHealth = tonumber(maxHealth) or 0

    if maxHealth <= 0 then
        return
    end

    if type(ns.CloseCallNote) ~= "function" then
        return
    end

    -- 2.1.2: the one direct addon-state call on this path. It runs on
    -- every player-health tick, so any client-only failure here used
    -- to become per-tick chat spam through the dispatch guard.
    local noteOk, entry = pcall(ns.CloseCallNote,
        (health / maxHealth) * 100,
        SafeZone(),
        SafeLevel(),
        SafeDate(),
        InCombatNow())

    if not noteOk then
        NoteEventProblem(event)
        return
    end

    if entry ~= nil then
        if type(ns.DangerNote) == "function" then
            pcall(ns.DangerNote, entry.zone or SafeZone(), "close")
        end

        Warn("Close call - down to " .. tostring(entry.pct)
            .. "% in " .. tostring(entry.zone) .. ". Bank it and recover.")
    end
end

local function OnZoneChanged()
    GuardianRun("ZONE_CHANGED_NEW_AREA")

    if type(ns.GuardianWanted) == "function"
        and ns.GuardianWanted() == true
        and type(ns.DangerZoneNote) == "function"
    then
        local ok, note = pcall(ns.DangerZoneNote, SafeZone())

        if ok and type(note) == "string" then
            Warn(note)
        end
    end
end

local handlers = {
    PLAYER_LOGIN = function()
        if type(ns.LongLifeSessionStart) == "function" then
            pcall(ns.LongLifeSessionStart, SafeTime())
        end
    end,
    PLAYER_LOGOUT = function()
        if type(ns.LongLifeBank) == "function" then
            pcall(ns.LongLifeBank, SafeTime())
        end
    end,
    PLAYER_LEVEL_UP = function(newLevel)
        if type(ns.LongLifeLevelUp) == "function" then
            pcall(ns.LongLifeLevelUp, tonumber(newLevel), SafeTime(), SafeDate())
        end

        GuardianRun("PLAYER_LEVEL_UP")
    end,
    PLAYER_DEAD = function()
        OnPlayerDead()
    end,
    UNIT_HEALTH = function(unit)
        OnHealth("UNIT_HEALTH", unit)
    end,
    UNIT_MAXHEALTH = function(unit)
        OnHealth("UNIT_MAXHEALTH", unit)
    end,
    PLAYER_REGEN_DISABLED = function()
        ns._regenCombat = true
    end,
    PLAYER_REGEN_ENABLED = function()
        ns._regenCombat = false

        if type(ns.CloseCallSeal) == "function" then
            local ok, entry = pcall(ns.CloseCallSeal, SafeDate())

            if ok and entry ~= nil then
                if type(ns.DangerNote) == "function" then
                    pcall(ns.DangerNote, entry.zone or SafeZone(), "close")
                end

                Warn("Close call - down to " .. tostring(entry.pct)
                    .. "% in " .. tostring(entry.zone) .. ". Bank it and recover.")
            end
        end

        GuardianRun("PLAYER_REGEN_ENABLED")
    end,
    ZONE_CHANGED_NEW_AREA = function()
        OnZoneChanged()
    end,
    BAG_UPDATE = function()
        GuardianRun("BAG_UPDATE")
    end,
    UPDATE_INVENTORY_ALERTS = function()
        GuardianRun("UPDATE_INVENTORY_ALERTS")
    end,
}

function ns.HandleHardcoreEvent(event, arg1)
    if type(event) ~= "string" then
        return nil
    end

    local handler = handlers[event]

    if type(handler) ~= "function" then
        return nil
    end

    local ok, result = pcall(handler, arg1)

    if not ok then
        NoteEventProblem(event)
    end

    return result
end

if type(CreateFrame) == "function" then
    local frame = CreateFrame("Frame")

    if frame ~= nil then
        if type(frame.RegisterEvent) == "function" then
            for event in pairs(handlers) do
                pcall(frame.RegisterEvent, frame, event)
            end
        end

        if type(frame.SetScript) == "function" then
            pcall(frame.SetScript, frame, "OnEvent", function(_, event, arg1)
                ns.HandleHardcoreEvent(event, arg1)
            end)
        end
    end
end
