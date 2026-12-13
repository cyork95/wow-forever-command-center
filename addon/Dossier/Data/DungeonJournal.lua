local _, ns = ...

local C = ns.constants

local DungeonJournal = {}

-- Dungeon progression from ForeverDungeonJournal: per dungeon, bosses
-- killed; unlocked maps; Scarlet Monastery doors discovered; runs
-- logged. Boss entries are NPC IDs and the journal's own name tables
-- are not available here, so the export reports dungeons and kill
-- counts rather than raw IDs. Gated on the Other-addons feature switch
-- and the per-addon ForeverDungeonJournal switch, like the Questie
-- journey: with either off, the journal not loaded, or nothing
-- recorded, this collects nothing and the section stays out of the
-- export entirely.
function DungeonJournal:Collect()
    local companions = ns.Companions
    local data = nil

    if companions
        and type(companions.IsEnabled) == "function"
        and companions:IsEnabled("dungeonjournal")
    then
        data = companions:Read("dungeonjournal", "ReadDungeons")
    end

    local dungeons = {}
    local bosses = 0
    local maps = {}
    local doors = {}
    local runs = 0

    if type(data) == "table" then
        if type(data.dungeons) == "table" then
            local limit = data.dungeonLimit or 40

            for index, row in ipairs(data.dungeons) do
                if index > limit then
                    break
                end

                table.insert(dungeons, row)
            end
        end

        bosses = data.bosses or 0

        if type(data.maps) == "table" then
            maps = data.maps
        end

        if type(data.doors) == "table" then
            doors = data.doors
        end

        runs = data.runs or 0
    end

    return {
        key = C.SECTIONS.DUNGEON_JOURNAL,
        title = C.SECTION_LABELS[C.SECTIONS.DUNGEON_JOURNAL],
        companionTitle = "ForeverDungeonJournal",
        companionActive = #dungeons > 0 or #maps > 0 or #doors > 0 or runs > 0,
        dungeons = dungeons,
        dungeonTotal = (type(data) == "table" and data.dungeons) and #data.dungeons or 0,
        dungeonLimit = (type(data) == "table" and data.dungeonLimit) or 40,
        bosses = bosses,
        maps = maps,
        doors = doors,
        runs = runs,
    }
end

ns.Data = ns.Data or {}
ns.Data.DungeonJournal = DungeonJournal
ns:RegisterModule("Data.DungeonJournal", DungeonJournal)
