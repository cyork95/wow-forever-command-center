local _, ns = ...

-- Long Life (WP-D): time-alive per character, accumulated across
-- sessions in plain seconds (time()), plus a timestamp per level-up and
-- a time-alive snapshot at each 10-level milestone. Milestones are 10,
-- 20, 30, 40, 50, 60. Banking happens on logout, level-up, and manual
-- checks, so a crash loses at most the current session's tail, never
-- the banked total. Death seals the final total for the Fallen entry.
ns.LONG_LIFE_MILESTONES = { 10, 20, 30, 40, 50, 60 }

local function CharState()
    if type(DossierHardcoreDBChar) ~= "table" then
        DossierHardcoreDBChar = {}
    end

    return DossierHardcoreDBChar
end

function ns.LongLifeState()
    local db = CharState()

    if type(db.longLife) ~= "table" then
        db.longLife = {}
    end

    return db.longLife
end

local function IsMilestone(level)
    for _, milestone in ipairs(ns.LONG_LIFE_MILESTONES) do
        if tonumber(level) == milestone then
            return true
        end
    end

    return false
end

-- Current banked-plus-open total without writing anything.
function ns.LongLifeTotal(now)
    local state = ns.LongLifeState()
    local total = tonumber(state.totalAliveSec) or 0

    if type(state.sessionStart) == "number" and type(now) == "number" and now >= state.sessionStart then
        total = total + (now - state.sessionStart)
    end

    return total
end

function ns.LongLifeSessionStart(now)
    local state = ns.LongLifeState()

    if state.firstSeen == nil and type(now) == "number" then
        state.firstSeen = now
    end

    if type(now) == "number" then
        state.sessionStart = now
    end
end

-- Banks the open session chunk and reopens the session at now.
function ns.LongLifeBank(now)
    local state = ns.LongLifeState()

    if type(state.sessionStart) == "number" and type(now) == "number" and now >= state.sessionStart then
        state.totalAliveSec = (tonumber(state.totalAliveSec) or 0) + (now - state.sessionStart)
        state.sessionStart = now
    end
end

-- Records a level-up: banks time first, stamps the level, and snapshots
-- milestones the moment they are reached.
function ns.LongLifeLevelUp(level, now, timestamp)
    ns.LongLifeBank(now)

    local state = ns.LongLifeState()

    if type(state.levelTimes) ~= "table" then
        state.levelTimes = {}
    end

    local number = tonumber(level)

    if number ~= nil then
        state.levelTimes[tostring(number)] = type(timestamp) == "string" and timestamp or "?"

        if IsMilestone(number) then
            if type(state.milestones) ~= "table" then
                state.milestones = {}
            end

            state.milestones[tostring(number)] = tonumber(state.totalAliveSec) or 0
        end
    end
end

-- Seals the final total at death for the Fallen entry.
function ns.LongLifeSeal(now)
    ns.LongLifeBank(now)
    local state = ns.LongLifeState()
    state.dead = true

    return tonumber(state.totalAliveSec) or 0
end

function ns.FormatDuration(totalSec)
    local total = math.floor(tonumber(totalSec) or 0)

    if total < 0 then
        total = 0
    end

    local hours = math.floor(total / 3600)
    local minutes = math.floor((total % 3600) / 60)

    return tostring(hours) .. "h " .. tostring(minutes) .. "m"
end
