local _, ns = ...

-- The Survival Guide (WP-G): six level bands, each with target stocks
-- (potions, bandages, food, water for mana classes) and 1-3 short
-- survival notes in plain player language. Guidance, not mechanics: no
-- numbers beyond the targets themselves, nothing Forever-specific that
-- the client cannot show. The 20-29 band keeps the v1 fixed minimums,
-- so the v1 checks behave exactly as before at the levels the v1
-- harness pins.
ns.SURVIVAL_BANDS = {
    {
        min = 1, max = 9, potion = 2, bandage = 3, food = 5, water = 3,
        notes = {
            "Repair every time you pass an anvil - broken gear kills.",
            "Eat and drink to full between pulls; downtime is cheaper than death.",
            "Run early. Nothing in the starting zones is worth dying over.",
        },
    },
    {
        min = 10, max = 19, potion = 3, bandage = 5, food = 8, water = 5,
        notes = {
            "Keep bandages on you and use them the moment a fight turns.",
            "Green quests pay; red ones collect corpses.",
        },
    },
    {
        min = 20, max = 29, potion = 3, bandage = 5, food = 5, water = 5,
        notes = {
            "Repair at every town stop; check durability, not just bags.",
            "A potion on cooldown is a potion wasted - drink early.",
            "Two mobs is a plan; three is a funeral.",
        },
    },
    {
        min = 30, max = 39, potion = 5, bandage = 8, food = 10, water = 8,
        notes = {
            "Elites hit different. Read the quest text - it warns you.",
            "Keep a full stack of food even when you feel safe.",
        },
    },
    {
        min = 40, max = 49, potion = 5, bandage = 10, food = 10, water = 10,
        notes = {
            "Dungeons start asking for groups. Go with one.",
            "Patrols and runners end more runs than bosses do.",
        },
    },
    {
        min = 50, max = 60, potion = 8, bandage = 10, food = 10, water = 10,
        notes = {
            "Finish green quests before chasing upgrades.",
            "Log out rested and come back sharp - tired play kills.",
        },
    },
}

-- The band for a level, or nil when the level is unreadable.
function ns.BandForLevel(level)
    local number = tonumber(level)

    if number == nil then
        return nil
    end

    for _, band in ipairs(ns.SURVIVAL_BANDS) do
        if number >= band.min and number <= band.max then
            return band
        end
    end

    return nil
end

function ns.BandLabel(band)
    if type(band) ~= "table" then
        return nil
    end

    return tostring(band.min) .. "-" .. tostring(band.max)
end

-- The full guide text: every band with its targets and notes, the
-- player's own band marked. The tab renders this; the report quotes it.
function ns.GuideText(playerLevel)
    local mine = ns.BandForLevel(playerLevel)
    local mineLabel = ns.BandLabel(mine)
    local lines = {}

    lines[#lines + 1] = "Survival Guide - target stocks by level."
    lines[#lines + 1] = "Water targets are for mana classes."

    for _, band in ipairs(ns.SURVIVAL_BANDS) do
        local label = ns.BandLabel(band)
        local marker = ""

        if mineLabel ~= nil and label == mineLabel then
            marker = " (your band)"
        end

        lines[#lines + 1] = ""
        lines[#lines + 1] = "Levels " .. label .. marker .. ": "
            .. tostring(band.potion) .. " potions, "
            .. tostring(band.bandage) .. " bandages, "
            .. tostring(band.food) .. " food, "
            .. tostring(band.water) .. " water."

        for _, note in ipairs(band.notes or {}) do
            lines[#lines + 1] = "- " .. tostring(note)
        end
    end

    return table.concat(lines, "\n")
end
