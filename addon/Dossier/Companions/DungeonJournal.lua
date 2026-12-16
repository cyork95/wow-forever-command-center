local _, ns = ...

local U = ns.utils

-- Reads ForeverDungeonJournal's account data. Boss kills live in
-- rpgAccount.rpgBosses: per dungeon name, a set of boss NPC IDs marked
-- true. rpgAccount.rpgMaps holds unlocked maps, scarletDoors holds
-- discovered Scarlet Monastery wing doors (with map/x/y/wing), and
-- runLogNames counts logged runs. Boss entries are NPC IDs; resolving
-- them needs the journal addon's own data tables, which are not
-- available here, so the export reports dungeons and kill counts rather
-- than raw IDs. The SavedVariables file is named
-- ForeverDungeonJournal.lua.
local DUNGEON_LIMIT = 40

local function Account()
    local db = _G and _G.ForeverDungeonJournalDB

    if type(db) ~= "table" then
        return nil
    end

    if type(db.rpgAccount) == "table" then
        return db.rpgAccount
    end

    return nil
end

local function CountTrue(set)
    local count = 0

    if type(set) ~= "table" then
        return 0
    end

    for _, value in pairs(set) do
        if value == true then
            count = count + 1
        end
    end

    return count
end

local function ReadDungeons(H)
    local account = Account()

    if not account then
        return nil
    end

    local dungeons = {}
    local dungeonOrder = {}
    local bosses = 0

    if type(account.rpgBosses) == "table" then
        for dungeon, set in pairs(account.rpgBosses) do
            local killed = CountTrue(set)

            if killed > 0 and U.IsNonEmptyString(dungeon) then
                bosses = bosses + killed
                table.insert(dungeonOrder, { name = dungeon, killed = killed })
            end
        end
    end

    table.sort(dungeonOrder, function(a, b)
        if a.killed ~= b.killed then
            return a.killed > b.killed
        end

        return a.name < b.name
    end)

    for _, row in ipairs(dungeonOrder) do
        table.insert(dungeons, row)
    end

    local maps = {}

    if type(account.rpgMaps) == "table" then
        for name, value in pairs(account.rpgMaps) do
            if value == true and U.IsNonEmptyString(name) then
                table.insert(maps, name)
            end
        end
    end

    table.sort(maps)

    local doors = {}

    if type(account.scarletDoors) == "table" then
        for key, door in pairs(account.scarletDoors) do
            if type(door) == "table" then
                local wing = U.IsNonEmptyString(door.wing) and door.wing or tostring(key)

                table.insert(doors, wing)
            elseif door == true and U.IsNonEmptyString(key) then
                table.insert(doors, key)
            end
        end
    end

    table.sort(doors)

    local runs = 0

    if type(account.runLogNames) == "table" then
        runs = H.Count(account.runLogNames)
    elseif U.ToSafeNumber(account.runLogNames) ~= nil then
        runs = U.ToSafeNumber(account.runLogNames) or 0
    end

    if #dungeons == 0 and #maps == 0 and #doors == 0 and runs == 0 then
        return nil
    end

    return {
        dungeons = dungeons,
        bosses = bosses,
        maps = maps,
        doors = doors,
        runs = runs,
        dungeonLimit = DUNGEON_LIMIT,
    }
end

ns.Companions:Register({
    id = "dungeonjournal",
    title = "ForeverDungeonJournal",
    addons = { "ForeverDungeonJournal" },
    adds = "Dungeon progression per dungeon, unlocked maps, and special discoveries, as its own export section.",

    ReadDungeons = function(_, H)
        return ReadDungeons(H)
    end,

    Collect = function(_, H)
        local data = ReadDungeons(H)

        if not data then
            return {}
        end

        return {
            string.format(
                "Dungeon journal ready: %s across %s.",
                H.Plural(data.bosses, "boss kill"),
                H.Plural(#data.dungeons, "dungeon")
            ),
        }
    end,
})
