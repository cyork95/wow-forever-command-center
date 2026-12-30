local _, ns = ...

-- F6/F7 (Dossier Hardcore 2.4.0): read-only Deathlog integration.
--
-- Reads Deathlog 0.7.4's real saved tables and nothing else:
--   deathlog_data[realm][checksum] = { name, level, date (unix),
--       guild, class_id, race_id, map_pos ("x,y" or {x=,y=}),
--       source_id, map_id, instance_id, played (seconds),
--       last_words }
--   deathlog_personal_data[key] = same shape plus
--       extra_data = { realm = ..., ... }
--   Deathlog_GetSourceNameById(source_id, pvp_source_name) resolves a
--   killer name when Deathlog itself is loaded; C_Map.GetMapInfo(map_id)
--   resolves a zone name when the client offers it.
--
-- Strictly read-only: this file never assigns into Deathlog's tables,
-- never creates SavedVariables, and never fabricates a name, level,
-- zone, or killer. Anything unresolvable renders as an ID or an
-- honest "Unknown ...". Deathlog entries carry no reporter field, so
-- rows carry none either. Empty tables stay empty: both panels render
-- an honest empty state instead of inventing deaths.

local PERSONAL_KEY = "__personal__"

-- The pull window: "last deaths" per source. The All Deaths band lists
-- every pulled death, so the pull is bounded where "last" is defined
-- (three per realm, three personal) instead of at the panel.
local PULL_WINDOW = 3

local function takeLatest(rows)
    if #rows <= PULL_WINDOW then
        return rows
    end
    local out = {}
    for i = 1, PULL_WINDOW do
        out[i] = rows[i]
    end
    return out
end

local function isTable(v)
    return type(v) == "table"
end

local function globalTable(name)
    if type(_G) ~= "table" then
        return nil
    end
    local g = _G[name]
    if isTable(g) then
        return g
    end
    return nil
end

local function num(v)
    return tonumber(v)
end

-- Parse a map_pos that may be a string "x,y" or a table {x=, y=} / {x, y}.
local function parseMapPos(mp)
    if type(mp) == "string" then
        local x, y = string.match(mp, "^%s*([%d%.%-]+)%s*,%s*([%d%.%-]+)%s*$")
        return tonumber(x), tonumber(y)
    end
    if isTable(mp) then
        local x = tonumber(mp.x ~= nil and mp.x or mp[1])
        local y = tonumber(mp.y ~= nil and mp.y or mp[2])
        if x ~= nil and y ~= nil then
            return x, y
        end
    end
    return nil, nil
end

local function killerName(sourceId, extra)
    if sourceId == nil then
        return nil
    end
    local resolver = type(_G) == "table" and _G.Deathlog_GetSourceNameById or nil
    if type(resolver) == "function" then
        local pvp = isTable(extra) and extra.pvp_source_name or nil
        local ok, name = pcall(resolver, sourceId, pvp)
        if ok and type(name) == "string" and name ~= "" then
            return name
        end
    end
    return nil
end

local function zoneName(mapId)
    if mapId == nil then
        return nil
    end
    if type(C_Map) == "table" and type(C_Map.GetMapInfo) == "function" then
        local ok, info = pcall(C_Map.GetMapInfo, mapId)
        if ok and isTable(info) and type(info.name) == "string" and info.name ~= "" then
            return info.name
        end
    end
    return nil
end

function ns.FormatDeathlogDate(ts)
    local t = tonumber(ts)
    if t == nil then
        return "?"
    end
    return date("%Y-%m-%d %H:%M", t)
end

-- Normalize one Deathlog entry into a panel row. Returns nil when the
-- entry is unusable (not a table, or no usable date).
function ns.NormalizeDeathlogEntry(entry, realm)
    if not isTable(entry) then
        return nil
    end
    local d = num(entry.date)
    if d == nil then
        return nil
    end
    local sourceId = entry.source_id
    local mapId = num(entry.map_id)
    local x, y = parseMapPos(entry.map_pos)
    local extra = entry.extra_data
    return {
        realm = type(realm) == "string" and realm or "?",
        name = type(entry.name) == "string" and entry.name ~= "" and entry.name or "?",
        level = num(entry.level) or 0,
        date = d,
        guild = type(entry.guild) == "string" and entry.guild or nil,
        killerId = sourceId,
        killer = killerName(sourceId, extra),
        zoneId = mapId,
        zone = zoneName(mapId),
        x = x,
        y = y,
        played = num(entry.played),
        lastwords = type(entry.last_words) == "string" and entry.last_words or nil,
    }
end

local function rowOrder(a, b)
    if a.date ~= b.date then
        return a.date > b.date
    end
    if a.name ~= b.name then
        return a.name < b.name
    end
    if a.realm ~= b.realm then
        return a.realm < b.realm
    end
    return (a.killerId or 0) < (b.killerId or 0)
end

local function sortRows(rows)
    table.sort(rows, rowOrder)
    return rows
end

-- True when Deathlog's account tables are reachable at all.
function ns.DeathlogAvailable()
    return globalTable("deathlog_data") ~= nil
        or globalTable("deathlog_personal_data") ~= nil
end

-- Sorted realm names holding death tables, excluding the personal view.
function ns.DeathlogRealms()
    local data = globalTable("deathlog_data")
    local out = {}
    if data == nil then
        return out
    end
    for realm, bucket in pairs(data) do
        if type(realm) == "string" and realm ~= PERSONAL_KEY and isTable(bucket) then
            out[#out + 1] = realm
        end
    end
    table.sort(out)
    return out
end

-- Latest-first normalized deaths for one realm (at most the pull
-- window). Empty when unreachable.
function ns.DeathlogRealmDeaths(realm)
    local out = {}
    local data = globalTable("deathlog_data")
    if data == nil or type(realm) ~= "string" then
        return out
    end
    local bucket = data[realm]
    if not isTable(bucket) then
        return out
    end
    for _, entry in pairs(bucket) do
        local row = ns.NormalizeDeathlogEntry(entry, realm)
        if row ~= nil then
            out[#out + 1] = row
        end
    end
    return takeLatest(sortRows(out))
end

-- Latest-first normalized personal deaths (at most the pull window).
-- Empty when unreachable.
function ns.DeathlogPersonalDeaths()
    local out = {}
    local personal = globalTable("deathlog_personal_data")
    if personal == nil then
        return out
    end
    for _, entry in pairs(personal) do
        local realm = isTable(entry.extra_data)
            and type(entry.extra_data.realm) == "string"
            and entry.extra_data.realm or "?"
        local row = ns.NormalizeDeathlogEntry(entry, realm)
        if row ~= nil then
            row.personal = true
            out[#out + 1] = row
        end
    end
    return takeLatest(sortRows(out))
end

-- The All Deaths pull: realm deaths first (every realm, latest first
-- within each realm, realms in name order), personal deaths last
-- (latest first). Returns { realms, realmRows, personalRows }.
function ns.DeathlogAllDeaths()
    local realms = ns.DeathlogRealms()
    local realmRows = {}
    for _, realm in ipairs(realms) do
        local rows = ns.DeathlogRealmDeaths(realm)
        for _, row in ipairs(rows) do
            realmRows[#realmRows + 1] = row
        end
    end
    local personalRows = ns.DeathlogPersonalDeaths()
    return { realms = realms, realmRows = realmRows, personalRows = personalRows }
end

local function displayKiller(row)
    if type(row.killer) == "string" and row.killer ~= "" then
        return row.killer
    end
    if row.killerId ~= nil then
        return "Source " .. tostring(row.killerId)
    end
    return "Unknown killer"
end

-- Playtime through Deathlog's own formatter when it is loaded, raw
-- seconds otherwise; nil when the entry stores none. Mirrors the
-- killer/zone fallback pattern: resolve, else stay truthful.
local function playtimeText(played)
    local seconds = tonumber(played)
    if seconds == nil or seconds <= 0 then
        return nil
    end
    if type(DeathNotificationLib) == "table"
        and type(DeathNotificationLib.FormatPlaytime) == "function" then
        local ok, text = pcall(DeathNotificationLib.FormatPlaytime, seconds)
        if ok and type(text) == "string" and text ~= "" then
            return text
        end
    end
    return tostring(seconds) .. "s"
end

local function displayZone(row)
    if type(row.zone) == "string" and row.zone ~= "" then
        return row.zone
    end
    if row.zoneId ~= nil then
        return "Map " .. tostring(row.zoneId)
    end
    return "Unknown zone"
end

-- F7: The Deadliest over a pull. Killers rank by kill count, ties
-- prefer the smaller zone; each entry names its top killer first and
-- carries Killer and Zone labels, its preferred killer-vs-zone pair,
-- and full counts (total plus the per-zone breakdown).
function ns.DeathlogDeadliest(all)
    local rows = {}
    if isTable(all) then
        for _, row in ipairs(all.realmRows or {}) do
            rows[#rows + 1] = row
        end
        for _, row in ipairs(all.personalRows or {}) do
            rows[#rows + 1] = row
        end
    end
    local byKiller = {}
    for _, row in ipairs(rows) do
        if isTable(row) then
            local key = row.killerId ~= nil and ("id:" .. tostring(row.killerId)) or "unknown"
            local agg = byKiller[key]
            if agg == nil then
                agg = { killer = displayKiller(row), zones = {}, kills = 0 }
                byKiller[key] = agg
            end
            local zkey = row.zoneId ~= nil and ("map:" .. tostring(row.zoneId)) or "unknown"
            local z = agg.zones[zkey]
            if z == nil then
                z = { zone = displayZone(row), zoneId = row.zoneId, kills = 0 }
                agg.zones[zkey] = z
            end
            z.kills = z.kills + 1
            agg.kills = agg.kills + 1
        end
    end
    local entries = {}
    for _, agg in pairs(byKiller) do
        local topZone, topKills, topId = nil, -1, nil
        for _, z in pairs(agg.zones) do
            local zid = z.zoneId ~= nil and z.zoneId or math.huge
            local tid = topId ~= nil and topId or math.huge
            if z.kills > topKills or (z.kills == topKills and zid < tid) then
                topZone, topKills, topId = z.zone, z.kills, zid
            end
        end
        local breakdown = {}
        for _, z in pairs(agg.zones) do
            breakdown[#breakdown + 1] = { zone = z.zone, kills = z.kills }
        end
        table.sort(breakdown, function(a, b)
            if a.kills ~= b.kills then
                return a.kills > b.kills
            end
            return a.zone < b.zone
        end)
        entries[#entries + 1] = {
            killer = agg.killer,
            zone = topZone,
            topZoneId = topId ~= math.huge and topId or nil,
            kills = agg.kills,
            zones = breakdown,
        }
    end
    table.sort(entries, function(a, b)
        if a.kills ~= b.kills then
            return a.kills > b.kills
        end
        local az = a.topZoneId ~= nil and a.topZoneId or math.huge
        local bz = b.topZoneId ~= nil and b.topZoneId or math.huge
        if az ~= bz then
            return az < bz
        end
        return a.killer < b.killer
    end)
    return { entries = entries }
end

-- One All Deaths line. Only fields Deathlog actually stores appear;
-- anything missing is omitted, never invented.
function ns.FormatDeathlogRow(row)
    if not isTable(row) then
        return nil
    end
    local text = tostring(row.name or "?") .. " - level " .. tostring(tonumber(row.level) or 0)
    if type(row.guild) == "string" and row.guild ~= "" then
        text = text .. " (" .. row.guild .. ")"
    end
    text = text .. " - slain by " .. displayKiller(row)
        .. " in " .. displayZone(row)
        .. " (" .. ns.FormatDeathlogDate(row.date) .. ")"
    if row.x ~= nil and row.y ~= nil then
        text = text .. " at " .. tostring(row.x) .. "," .. tostring(row.y)
    end
    if type(row.lastwords) == "string" and row.lastwords ~= "" then
        text = text .. '. Last words: "' .. row.lastwords .. '"'
    end
    local pt = playtimeText(row.played)
    if pt ~= nil then
        text = text .. "; played " .. pt
    end
    return text
end

function ns.FormatDeadliestEntry(entry)
    if not isTable(entry) then
        return nil
    end
    local text = "Killer: " .. tostring(entry.killer or "?")
        .. " - " .. tostring(tonumber(entry.kills) or 0) .. " deaths"
        .. ". Zone: " .. tostring(entry.zone or "?")
    if isTable(entry.zones) and #entry.zones > 1 then
        local parts = {}
        for _, z in ipairs(entry.zones) do
            parts[#parts + 1] = tostring(z.zone) .. " (" .. tostring(tonumber(z.kills) or 0) .. ")"
        end
        text = text .. ". All zones: " .. table.concat(parts, ", ")
    end
    return text
end
