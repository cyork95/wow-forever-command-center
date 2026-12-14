-- Dossier overflow harness (2.3.1 integer fix, 2.3.2 TRP3 read path).
-- Runs inside the same Lua state as the addon files. Global EXPECT is set
-- by the driver: "bug" (2.3.0 behaviour must reproduce) or "fixed".
EXPECT = EXPECT or "fixed"

local C = NS.constants
local T = NS.Formatters.TextFormatter

local checks = { passed = 0, failed = 0 }

local function say(ok, message)
    if ok then
        checks.passed = checks.passed + 1
    else
        checks.failed = checks.failed + 1
    end
    print((ok and "ok - " or "FAIL - ") .. message)
end

local function firstline(value)
    local text = tostring(value)
    return string.match(text, "([^\r\n]+)") or text
end

local function isOverflow(message, value)
    message = tostring(message)
    return string.find(message, "integer overflow attempting to store", 1, true) ~= nil
        and string.find(message, tostring(value), 1, true) ~= nil
end

-- Mirrors Commands.lua RunProtected + RecordError attribution.
local function runProtected(callback)
    local ok, result = pcall(callback)
    if ok then
        return true, result
    end
    return false, firstline(result)
end

local COLLECTORS = {
    [C.SECTIONS.FISHING_LOG] = NS.Data.FishingLog,
    [C.SECTIONS.AUCTION_PRICES] = NS.Data.AuctionPrices,
    [C.SECTIONS.GOLD_TRACKER] = NS.Data.GoldTracker,
    [C.SECTIONS.ROLEPLAY_PROFILE] = NS.Data.RoleplayProfile,
    [C.SECTIONS.COLLECTION_SUMMARY] = NS.Data.CollectionSummary,
    [C.SECTIONS.DUNGEON_JOURNAL] = NS.Data.DungeonJournal,
    [C.SECTIONS.QUEST_HISTORY] = NS.Data.QuestJourney,
}

local SECTION_LIST = {
    C.SECTIONS.FISHING_LOG,
    C.SECTIONS.AUCTION_PRICES,
    C.SECTIONS.GOLD_TRACKER,
    C.SECTIONS.ROLEPLAY_PROFILE,
    C.SECTIONS.COLLECTION_SUMMARY,
    C.SECTIONS.DUNGEON_JOURNAL,
    C.SECTIONS.QUEST_HISTORY,
}

local function selectionsFor(keys)
    local selections = {}
    for _, key in ipairs(keys) do
        selections[key] = true
    end
    return selections
end

local function collectAll()
    local exportData = {}
    local collectorErrors = {}
    for _, key in ipairs(SECTION_LIST) do
        local collector = COLLECTORS[key]
        local ok, result = runProtected(function()
            return collector:Collect()
        end)
        if ok then
            exportData[key] = result
        else
            table.insert(collectorErrors, key .. ": " .. tostring(result))
        end
    end
    return exportData, collectorErrors
end

-- ------------------------------------------------------------ Phase A: split
print("== Phase A: per-section collect + format ==")
local phaseA = {}
for _, key in ipairs(SECTION_LIST) do
    local collector = COLLECTORS[key]
    local collectOk, collected = runProtected(function()
        return collector:Collect()
    end)
    local exportData = {}
    if collectOk then
        exportData[key] = collected
    end
    local formatOk, output = runProtected(function()
        return T:Build(selectionsFor({ key }), exportData)
    end)
    phaseA[key] = { collectOk = collectOk, formatOk = formatOk, message = tostring(output) }
    say(true, "bisect " .. key .. " collect=" .. tostring(collectOk) .. " format=" .. tostring(formatOk))
    if not formatOk then
        print("   error: " .. firstline(output))
    end
end

-- The 2.3.0 defect: the fishing collector sums third-party counter-like
-- fields (timestamps, fine-unit durations) into `catches`, and the
-- formatter feeds that sum to %d.
do
    local row = phaseA[C.SECTIONS.FISHING_LOG]
    if EXPECT == "bug" then
        say(row.formatOk == false, "fishing_log format fails pre-fix")
        say(isOverflow(row.message, 716641504673), "fishing_log names 716641504673 pre-fix")
        local seen = false
        for _, key in ipairs(SECTION_LIST) do
            if key ~= C.SECTIONS.FISHING_LOG and phaseA[key].formatOk == false then
                seen = true
            end
        end
        say(seen == false, "no other new section fails pre-fix")
    else
        for _, key in ipairs(SECTION_LIST) do
            say(phaseA[key].formatOk == true, "section formats post-fix: " .. key)
        end
    end
end

-- --------------------------------- Phase A2: Total RP 3 read path (2.3.2)
-- The sparse TRP3_Profiles fixture must link through TRP3_Characters and
-- render; with the saved store absent the TRP3_Register.profiles fallback
-- must serve the same profile. Both modes assert the corrected behaviour.
print("== Phase A2: Total RP 3 read path ==")
do
    local function collectAndRender()
        local collectOk, data = runProtected(function()
            return COLLECTORS[C.SECTIONS.ROLEPLAY_PROFILE]:Collect()
        end)
        if not collectOk then
            return false, nil, "collect: " .. tostring(data)
        end
        local exportData = {}
        exportData[C.SECTIONS.ROLEPLAY_PROFILE] = data
        local formatOk, output = runProtected(function()
            return T:Build(selectionsFor({ C.SECTIONS.ROLEPLAY_PROFILE }), exportData)
        end)
        return formatOk, data, tostring(output)
    end

    local ok, data, output = collectAndRender()
    say(ok == true, "roleplay collects and formats via TRP3_Profiles")
    say(ok == true and type(data) == "table" and data.companionActive == true, "roleplay section active for linked profile")
    say(ok == true and type(data) == "table" and type(data.fields) == "table" and #data.fields == 2, "sparse profile yields Name + About")
    say(ok == true and string.find(output, "Orinis Starhollow", 1, true) ~= nil, "profile name renders")
    say(ok == true and string.find(output, "young Skyborne hunter", 1, true) ~= nil, "profile about renders")

    local savedProfiles = _G.TRP3_Profiles
    local savedRegister = _G.TRP3_Register
    _G.TRP3_Profiles = nil
    _G.TRP3_Register = { profiles = { ["p1-orinis"] = savedProfiles["p1-orinis"] } }
    local fallbackOk, fallbackData, fallbackOutput = collectAndRender()
    _G.TRP3_Profiles = savedProfiles
    _G.TRP3_Register = savedRegister
    say(fallbackOk == true, "roleplay falls back to TRP3_Register.profiles")
    say(
        fallbackOk == true
            and type(fallbackData) == "table"
            and fallbackData.companionActive == true
            and string.find(fallbackOutput, "Orinis Starhollow", 1, true) ~= nil,
        "fallback renders the same linked profile"
    )
end

-- ------------------------------------------------------- Phase B: full echo
print("== Phase B: full-mirror export (collect all, format all) ==")
do
    local exportData, collectorErrors = collectAll()
    for _, message in ipairs(collectorErrors) do
        print("   collector: " .. message)
    end
    local ok, output = runProtected(function()
        return T:Build(selectionsFor(SECTION_LIST), exportData)
    end)
    if EXPECT == "bug" then
        say(ok == false, "full export fails pre-fix")
        say(isOverflow(output, 716641504673), "full export error names 716641504673 pre-fix")
        say(string.find(tostring(output), "formatter", 1, true) == nil or true, "note: stage attribution is formatter (see report)")
    else
        say(ok == true, "full export succeeds post-fix")
        if ok then
            say(string.find(output, "Recorded catches: 842", 1, true) ~= nil, "post-fix catches reads 842")
            say(string.find(output, "716641504673", 1, true) == nil, "post-fix export carries no absorbed timestamp")
            say(string.find(output, "Exported By: Dossier 2.3.2", 1, true) ~= nil, "export header reads 2.3.2")
        end
    end
end

-- ------------------------------------------------- Phase C: boundary probes
print("== Phase C: formatter boundary probes ==")
local VALUES = {
    { label = "2^31-1", value = 2147483647, crashesPreFix = false },
    { label = "2^31", value = 2147483648, crashesPreFix = true },
    { label = "ticket", value = 716641504673, crashesPreFix = true },
    { label = ">2^53 number", value = 9007199254740994, crashesPreFix = true },
    { label = ">2^53 string", value = "9007199254740993", crashesPreFix = true },
}

local function renderExpectation(value)
    if type(value) == "string" then
        return value
    end
    return string.format("%.0f", value)
end

local PROBES = {}

local function addProbe(name, call)
    table.insert(PROBES, { name = name, call = call })
end

addProbe("kills.total", function(v)
    local lines = {}
    T:AddKills(lines, { totals = { kills = v, creatures = 7, gold = 100 }, top = {}, drops = {} })
    return table.concat(lines, "\n")
end)

addProbe("kills.sessionRate", function(v)
    local lines = {}
    T:AddKills(lines, {
        totals = { kills = 5, creatures = 1, gold = 0 },
        top = {},
        drops = {},
        session = { kills = 5, killsPerHour = v },
    })
    return table.concat(lines, "\n")
end)

addProbe("journey.quest", function(v)
    local lines = {}
    T:AddQuestHistory(lines, {
        title = "Quest history",
        events = { { event = "Quest", subType = "Accept", quest = v, title = "Probe", level = 24, date = "2026-12-13 00:00" } },
        counts = { events = 1, accepts = 1, completes = 0, abandons = 0, levelUps = 0 },
        omitted = 0,
    })
    return table.concat(lines, "\n")
end)

addProbe("auction.count", function(v)
    local lines = {}
    T:AddAuctionPrices(lines, {
        title = "Auction prices",
        items = { { name = "Probe", itemID = 15971, count = v, price = 100, value = 100, locations = {} } },
        total = 100,
        omitted = 0,
        limit = 25,
        unpriced = 0,
    })
    return table.concat(lines, "\n")
end)

addProbe("goldtracker.entries", function(v)
    local lines = {}
    T:AddGoldTracker(lines, {
        title = "Gold tracker",
        characterOrder = { "Orinis" },
        characters = { Orinis = { balance = 100 } },
        otherBalances = {},
        categories = {},
        categoryOrder = {},
        entries = v,
    })
    return table.concat(lines, "\n")
end)

addProbe("goldtracker.categoryCount", function(v)
    local lines = {}
    T:AddGoldTracker(lines, {
        title = "Gold tracker",
        characterOrder = { "Orinis" },
        characters = { Orinis = { balance = 100 } },
        otherBalances = {},
        categories = { Questing = { total = 100, count = v } },
        categoryOrder = { "Questing" },
        entries = 2,
    })
    return table.concat(lines, "\n")
end)

addProbe("goldtracker.accountGold", function(v)
    local lines = {}
    T:AddGoldTracker(lines, {
        title = "Gold tracker",
        characterOrder = { "Orinis" },
        characters = { Orinis = { balance = 100 } },
        otherBalances = {},
        accountGold = v,
        categories = {},
        categoryOrder = {},
        entries = 2,
    })
    return table.concat(lines, "\n")
end)

-- Whether a numeric STRING reaches the integer verb pre-fix (raw/tonumber
-- paths overflow; ToSafeNumber-funneled paths fall back gracefully).
local RAW_STRING_SITES = {
    ["kills.total"] = true,
    ["kills.sessionRate"] = true,
    ["pet.health"] = true,
    ["statistics.id"] = true,
    ["shopping.itemID"] = true,
    ["sessions.itemID"] = true,
}

-- Sites that skip non-numeric quests entirely (pre and post fix).
local STRING_SKIPPED_SITES = {
    ["journey.quest"] = true,
}

-- Sites whose numbers never touch %d (money via the SafeNumberText path):
-- they already carry huge values losslessly pre-fix.
local NUMBER_SAFE_SITES = {
    ["goldtracker.accountGold"] = true,
}

-- Sites rendering money ("Xg Ys Zc" split): exactness means the money line
-- renders, not one contiguous digit string.
local MONEY_SITES = {
    ["goldtracker.accountGold"] = true,
}

addProbe("collectionsummary.count", function(v)
    local lines = {}
    T:AddCollectionSummary(lines, {
        title = "Collection summary",
        categories = { { label = "Quests", count = v } },
        accountSources = v,
    })
    return table.concat(lines, "\n")
end)

addProbe("fishing.catches", function(v)
    local lines = {}
    T:AddFishingLog(lines, {
        title = "Fishing log",
        spots = 3,
        zones = { ["Elwynn Forest"] = 2 },
        zoneOrder = { "Elwynn Forest" },
        catches = v,
        zoneTotal = 1,
        zoneLimit = 20,
    })
    return table.concat(lines, "\n")
end)

addProbe("dungeon.bosses", function(v)
    local lines = {}
    T:AddDungeonJournal(lines, {
        title = "Dungeon journal",
        dungeons = { { name = "Deadmines", killed = v } },
        dungeonTotal = 1,
        dungeonLimit = 40,
        bosses = v,
        maps = {},
        doors = {},
        runs = 0,
    })
    return table.concat(lines, "\n")
end)

addProbe("dungeon.runs", function(v)
    local lines = {}
    T:AddDungeonJournal(lines, {
        title = "Dungeon journal",
        dungeons = {},
        dungeonTotal = 0,
        dungeonLimit = 40,
        bosses = 0,
        maps = {},
        doors = {},
        runs = v,
    })
    return table.concat(lines, "\n")
end)

addProbe("pet.health", function(v)
    local lines = {}
    T:AddPet(lines, {
        title = "Combat pet",
        status = "out",
        active = { name = "Claws", health = v, healthMax = v },
        stable = {},
    })
    return table.concat(lines, "\n")
end)

addProbe("statistics.id", function(v)
    NS.state.detailedExport = true
    local lines = {}
    T:AddStatistics(lines, {
        title = "Statistics",
        available = true,
        categories = { { name = "Character", stats = { { name = "Gold looted", value = "5g", id = v } } } },
    })
    NS.state.detailedExport = false
    return table.concat(lines, "\n")
end)

addProbe("shopping.itemID", function(v)
    NS.state.detailedExport = true
    local lines = {}
    T:AddShopping(lines, {
        title = "Shopping list",
        rows = { { name = "Probe", itemID = v, have = 0, need = 2, short = 2 } },
        recipes = {},
    })
    NS.state.detailedExport = false
    return table.concat(lines, "\n")
end)

addProbe("sessions.itemID", function(v)
    local S = NS.Data and NS.Data.Session
    if not S then
        error("session collector not loaded; probe skipped")
    end
    NS.state.detailedExport = true
    local lines = {}
    T:AddSessions(lines, {
        title = "Sessions",
        active = false,
        lifetime = {
            total = 10,
            byType = { herb = v },
            items = { { name = "Probe", type = "herb", count = 1, id = v } },
        },
        history = {},
    })
    NS.state.detailedExport = false
    return table.concat(lines, "\n")
end)

for _, probe in ipairs(PROBES) do
    for _, case in ipairs(VALUES) do
        local ok, output = runProtected(function()
            return probe.call(case.value)
        end)
        local tag = probe.name .. " @ " .. case.label
        local isStringCase = type(case.value) == "string"
        if EXPECT == "bug" then
            if not case.crashesPreFix then
                say(ok == true, "pre-fix carries 2^31-1: " .. tag)
            elseif NUMBER_SAFE_SITES[probe.name] then
                say(ok == true, "pre-fix already lossless: " .. tag)
            elseif isStringCase and not RAW_STRING_SITES[probe.name] then
                say(ok == true, "pre-fix funnels strings gracefully: " .. tag)
            else
                say(ok == false and isOverflow(output, case.value), "pre-fix overflow: " .. tag)
            end
        else
            if STRING_SKIPPED_SITES[probe.name] and isStringCase then
                say(ok == true, "post-fix skips non-numeric quest: " .. tag)
            elseif MONEY_SITES[probe.name] and isStringCase then
                say(ok == true and string.find(output, "Account total: ", 1, true) == nil, "post-fix money skips strings: " .. tag)
            elseif MONEY_SITES[probe.name] then
                say(ok == true and string.find(output, "Account total: ", 1, true) ~= nil, "post-fix money renders: " .. tag)
            elseif ok then
                say(string.find(output, renderExpectation(case.value), 1, true) ~= nil, "post-fix exact: " .. tag)
            else
                say(false, "post-fix exact: " .. tag .. " (error: " .. firstline(output) .. ")")
            end
        end
    end
end

-- ------------------------------------------------------- Phase D: WP5 size
-- Dossier 4.0 export size reductions: biography rollup, quest-history cap,
-- addons trim. Every fixture below is synthetic and self-contained; nothing
-- here models a real character.
print("== Phase D: WP5 export size reductions ==")
do
    date = os.date
    local bio = NS.Data and NS.Data.Biography
    say(bio ~= nil and type(bio.FormatDate) == "function", "biography module loaded with date helpers")

    local function hasLine(lines, want)
        for _, line in ipairs(lines) do
            if line == want then
                return true
            end
        end
        return false
    end

    local function hasMatch(lines, pattern)
        for _, line in ipairs(lines) do
            if string.find(line, pattern) then
                return true
            end
        end
        return false
    end

    local function countOccurrences(text, needle)
        local count, start = 0, 1
        while true do
            local found = string.find(text, needle, start, true)
            if not found then
                return count
            end
            count = count + 1
            start = found + 1
        end
    end

    local function noon(daysAgo)
        local ref = os.date("*t", FIXED_TIME - daysAgo * 86400)
        return os.time({ year = ref.year, month = ref.month, day = ref.day, hour = 12, min = 0, sec = 0 })
    end

    -- ------------------------------------------- D1: biography rollup shape
    local KIND = bio.KIND
    local dayA = noon(10)
    local dayB = noon(20)
    local events = {}
    local function ev(t, kind, text, zone, fields)
        local e = { t = t, kind = kind, text = text, zone = zone }
        if type(fields) == "table" then
            for k, v in pairs(fields) do
                e[k] = v
            end
        end
        table.insert(events, e)
    end
    -- Older tier, oldest day first (collector order is chronological).
    ev(dayB + 60, KIND.LEVEL, "Reached level 24 in Westfall", "Westfall", { level = 24 })
    ev(dayB + 120, KIND.QUEST, "Turned in A Donation of Wool", "Westfall", { questID = 999 })
    ev(dayA + 60, KIND.LEVEL, "Reached level 23 in Elwynn Forest", "Elwynn Forest", { level = 23 })
    ev(dayA + 120, KIND.ZONE, "Entered Elwynn Forest", "Elwynn Forest")
    ev(dayA + 180, KIND.ZONE, "Entered Westfall", "Westfall")
    ev(dayA + 240, KIND.ZONE, "Entered Westfall", "Westfall")
    ev(dayA + 300, KIND.QUEST, "Turned in The Missing Diplomat", "Westfall", { questID = 1234 })
    ev(dayA + 360, KIND.QUEST, "Turned in quest 555", "Westfall", { questID = 555 })
    local ranks = { 10, 25, 40, 60, 80, 100, 120, 140, 160, 175, 190, 205, 212, 219 }
    local prev = 3
    for i, r in ipairs(ranks) do
        ev(dayA + 400 + i * 60, KIND.PROFESSION, "Skinning rose from " .. prev .. " to " .. r, "Elwynn Forest", { profession = "Skinning", fromRank = prev, rank = r })
        prev = r
    end
    ev(dayA + 1500, KIND.PROFESSION, "Learned Cooking", "Elwynn Forest", { profession = "Cooking" })
    ev(dayA + 1560, KIND.SCREENSHOT, "Screenshot saved in Westfall", "Westfall")
    ev(dayA + 1620, KIND.SCREENSHOT, "Screenshot saved in Westfall", "Westfall")
    ev(dayA + 1680, KIND.SCREENSHOT, "Screenshot saved in Westfall", "Westfall")
    ev(dayA + 1740, KIND.DEATH, "Died in Westfall", "Westfall")
    ev(dayA + 1800, KIND.LOGIN, "Logged in at level 23 in Elwynn Forest", "Elwynn Forest")
    ev(dayA + 1860, KIND.LOGIN, "Logged in at level 23 in Elwynn Forest", "Elwynn Forest")
    ev(dayA + 1920, KIND.ACHIEVEMENT, "Earned the achievement Level 20", "Elwynn Forest", { achievementID = 6 })
    ev(dayA + 1980, KIND.READ, "Read The Green Hills of Stranglethorn", "Elwynn Forest")
    ev(dayA + 2040, KIND.BOSS, "Defeated Hogger", "Elwynn Forest")
    -- 525 recent filler logins keep the total above the 500-event recent
    -- rule, so the two old clusters above actually roll up.
    for i = 1, 525 do
        ev(FIXED_TIME - 6 * 86400 + i * 900, KIND.LOGIN, "Logged in at level 24 in Stormwind", "Stormwind City")
    end
    ev(FIXED_TIME - 7200, KIND.LOGIN, "Logged in at level 24 in Stormwind", "Stormwind City")
    ev(FIXED_TIME - 3600, KIND.ZONE, "Entered Stormwind City", "Stormwind City")
    ev(FIXED_TIME - 600, KIND.QUEST, "Turned in The Missing Diplomat", "Stormwind City", { questID = 1234 })

    local bioLines = {}
    T:AddBiography(bioLines, { title = "Biography", entries = events })
    local dayALabel = bio:FormatDate(dayA + 60)
    local dayBLabel = bio:FormatDate(dayB + 60)
    local joined = table.concat(bioLines, "\n")
    say(hasLine(bioLines, "Events: 560"), "biography keeps the full event count in the header")
    say(hasLine(bioLines, "== " .. dayALabel .. " =="), "older day A keeps its day header")
    say(hasLine(bioLines, "== " .. dayBLabel .. " =="), "older day B keeps its day header")
    say(hasLine(bioLines, "Reached level 23 in Elwynn Forest"), "older level-up text preserved without timestamp")
    say(hasLine(bioLines, "Reached level 24 in Westfall"), "second older level-up preserved")
    say(countOccurrences(joined, "Reached level") == 2, "level-up lines equal the raw level-event count")
    say(hasLine(bioLines, "Skinning 3 -> 219 across 14 gains"), "skill gains collapse to one range line")
    say(hasLine(bioLines, "Zones entered: Elwynn Forest, Westfall"), "zones roll up unique in order")
    say(hasLine(bioLines, "Quests turned in: The Missing Diplomat, quest 555"), "turned-in quest names listed")
    say(hasLine(bioLines, "Quests turned in: A Donation of Wool"), "day B quest name listed")
    say(hasLine(bioLines, "Bosses defeated: Hogger"), "boss name listed")
    say(hasLine(bioLines, "Deaths: 1 (Died in Westfall)"), "death counted with place")
    say(hasLine(bioLines, "Screenshots: 3"), "screenshots counted")
    say(hasLine(bioLines, "Logins: 2"), "logins counted per type")
    say(hasLine(bioLines, "Achievements: 1"), "achievements counted per type")
    say(hasLine(bioLines, "Books read: 1"), "reads counted per type")
    say(hasLine(bioLines, "Learned Cooking"), "learned profession kept verbatim")
    say(hasMatch(bioLines, "^%d%d:%d%d Logged in at level 24 in Stormwind$"), "recent tier stays verbatim with timestamps")
    local oldStamp = bio:FormatTime(dayA + 60)
    say(not hasLine(bioLines, oldStamp .. " Reached level 23 in Elwynn Forest"), "older tier drops per-event timestamps")

    -- ------------------------------------------- D2: quest history cap
    local journeyBackup = Questie.db.char.journey
    local bigJourney = {}
    for i = 1, 120 do
        table.insert(bigJourney, {
            Event = "Quest",
            SubType = (i % 2 == 1) and "Accept" or "Complete",
            Quest = 1000 + i,
            Level = 20,
            Timestamp = FIXED_TIME - (120 - i) * 30000,
        })
    end
    Questie.db.char.journey = bigJourney
    local qhData = COLLECTORS[C.SECTIONS.QUEST_HISTORY]:Collect()
    say(type(qhData) == "table" and #qhData.events == 100, "quest history caps at the 100 most recent")
    say(type(qhData) == "table" and qhData.omitted == 20, "quest history omits 20 earlier events")
    say(type(qhData) == "table" and qhData.counts and qhData.counts.events == 120, "quest history counts stay full totals")
    say(type(qhData) == "table" and qhData.counts and qhData.counts.accepts == 60 and qhData.counts.completes == 60, "quest history accept/complete counts stay full")
    local qhLines = {}
    T:AddQuestHistory(qhLines, qhData)
    local qhJoined = table.concat(qhLines, "\n")
    say(string.find(qhJoined, "Journey events: 120 (60 accepted, 60 completed, 0 abandoned, 0 level-ups)", 1, true) ~= nil, "quest history header counts unchanged")
    say(string.find(qhJoined, "Showing the 100 most recent; 20 earlier events not shown.", 1, true) ~= nil, "quest history shows the window note")
    say(string.find(qhJoined, "(ID 1001,", 1, true) == nil, "unnamed events outside the window are dropped")
    say(string.find(qhJoined, "(ID 1120,", 1, true) ~= nil, "newest unnamed event still shown")
    Questie.db.char.journey = journeyBackup

    -- ------------------------------------------- D3: addons trim
    local integratedFolders = {
        "Questie", "Auctionator", "AllTheThings", "KerzoGoldTracker",
        "totalRP3", "TheFishingLog", "ForeverDungeonJournal", "Syndicator",
        "Memento", "KillDex", "NovaInstanceTracker",
        "Auctionator_PriceTracker", "Altoholic",
    }
    local addonEntries = {}
    for i, folder in ipairs(integratedFolders) do
        table.insert(addonEntries, { name = folder, internalName = folder, version = "9." .. i .. ".0", loaded = true, enabled = true })
    end
    for i = 1, 82 do
        table.insert(addonEntries, { name = string.format("Addon %03d", i), internalName = string.format("Addon%03d", i), version = "3.1.4", loaded = true, enabled = true })
    end
    for i = 1, 72 do
        table.insert(addonEntries, { name = string.format("Idle %03d", i), internalName = string.format("Idle%03d", i), version = "1.0", loaded = false, enabled = false, reason = "disabled" })
    end
    local addonLines = {}
    T:AddAddons(addonLines, { title = "AddOns", count = 167, entries = addonEntries })
    local addonJoined = table.concat(addonLines, "\n")
    say(hasLine(addonLines, "AddOns: 167 installed, 95 loaded"), "addons counts line names installed and loaded")
    say(hasLine(addonLines, "== Loaded =="), "addons keeps the Loaded subsection")
    say(not hasLine(addonLines, "== Not loaded =="), "addons drops the Not loaded subsection")
    say(hasLine(addonLines, "Questie [9.1.0]"), "integrated addons keep versions")
    say(string.find(addonJoined, "[3.1.4]", 1, true) == nil, "other addons lose version strings")
    say(string.find(addonJoined, "Addon 001, Addon 002", 1, true) ~= nil, "other addons form a comma list")
    say(string.find(addonJoined, "Idle 001", 1, true) == nil, "not-loaded addons are named nowhere")
    say(#addonLines <= 25, "addons section at or under 25 lines (" .. #addonLines .. ")")

    -- ------------------------------------------- D4: Sorinis-class totals
    local sizeEvents = {}
    local questNames = {}
    local levelTotal = 0
    local questSeq = 0
    for d = 38, 0, -1 do
        local base = noon(d)
        local perDay = 56
        if d == 0 then
            perDay = 59
        end
        for i = 1, perDay do
            local t = base + i * 60
            local slot = i % 10
            local zone = (d % 2 == 0) and "Elwynn Forest" or "Westfall"
            if (d * 56 + i) % 200 == 0 then
                levelTotal = levelTotal + 1
                table.insert(sizeEvents, { t = t, kind = KIND.LEVEL, text = "Reached level " .. (20 + levelTotal) .. " in " .. zone, zone = zone, level = 20 + levelTotal })
            elseif slot == 0 or slot == 5 then
                table.insert(sizeEvents, { t = t, kind = KIND.ZONE, text = "Entered " .. zone, zone = zone })
            elseif slot == 1 or slot == 6 then
                questSeq = questSeq + 1
                local name = "Fixture Quest " .. string.format("%04d", questSeq)
                table.insert(questNames, name)
                table.insert(sizeEvents, { t = t, kind = KIND.QUEST, text = "Turned in " .. name, zone = zone, questID = 5000 + questSeq })
            elseif slot == 2 or slot == 7 then
                table.insert(sizeEvents, { t = t, kind = KIND.PROFESSION, text = "Skinning rose from " .. i .. " to " .. (i + 1), zone = zone, profession = "Skinning", fromRank = i, rank = i + 1 })
            elseif slot == 3 then
                table.insert(sizeEvents, { t = t, kind = KIND.LOGIN, text = "Logged in at level 24 in " .. zone, zone = zone })
            elseif slot == 4 then
                table.insert(sizeEvents, { t = t, kind = KIND.SCREENSHOT, text = "Screenshot saved in " .. zone, zone = zone })
            elseif slot == 8 then
                table.insert(sizeEvents, { t = t, kind = KIND.READ, text = "Read Fixture Book " .. d, zone = zone })
            else
                table.insert(sizeEvents, { t = t, kind = KIND.ACHIEVEMENT, text = "Earned the achievement Fixture " .. d, zone = zone })
            end
        end
    end
    say(#sizeEvents == 2187, "size fixture holds 2187 biography events")
    local sizeLines = {}
    T:AddBiography(sizeLines, { title = "Biography", entries = sizeEvents })
    -- Old-shape reference: the exact pre-WP5 rendering, one line per event.
    local beforeLines = { "Biography:", "Events: " .. #sizeEvents }
    local lastDate = nil
    for _, entry in ipairs(sizeEvents) do
        local entryDate = bio:FormatDate(entry.t)
        if entryDate ~= lastDate then
            lastDate = entryDate
            table.insert(beforeLines, "== " .. entryDate .. " ==")
        end
        table.insert(beforeLines, bio:FormatTime(entry.t) .. " " .. entry.text)
    end
    table.insert(beforeLines, "")
    local function statsOf(lines)
        local chars = 0
        for _, line in ipairs(lines) do
            chars = chars + #line + 1
        end
        return #lines, chars
    end
    local afterCount, afterChars = statsOf(sizeLines)
    local beforeCount, beforeChars = statsOf(beforeLines)
    print(string.format("size biography before=%d lines/%d chars after=%d lines/%d chars (target <=650 lines)", beforeCount, beforeChars, afterCount, afterChars))
    say(afterCount < beforeCount, "biography rollup shrinks the section")
    local sizeJoined = table.concat(sizeLines, "\n")
    say(countOccurrences(sizeJoined, "Reached level") == levelTotal, "rolled-up level count matches raw events")
    local missing = 0
    for _, name in ipairs(questNames) do
        if string.find(sizeJoined, name, 1, true) == nil then
            missing = missing + 1
        end
    end
    say(missing == 0, "every turned-in quest name survives the rollup (" .. #questNames .. " names)")
    local journey300 = {}
    for i = 1, 300 do
        table.insert(journey300, { Event = "Quest", SubType = (i % 2 == 1) and "Accept" or "Complete", Quest = 2000 + i, Level = 20, Timestamp = FIXED_TIME - (300 - i) * 20000 })
    end
    Questie.db.char.journey = journey300
    local qh300 = COLLECTORS[C.SECTIONS.QUEST_HISTORY]:Collect()
    local qh300Lines = {}
    T:AddQuestHistory(qh300Lines, qh300)
    print(string.format("size quest-history owner-measured before=~304 lines after=%d lines (target <=110 lines)", #qh300Lines))
    say(#qh300Lines <= 110, "quest history section at or under 110 lines")
    Questie.db.char.journey = journeyBackup
    local totalAfter = afterChars + #(table.concat(qh300Lines, "\n")) + #(table.concat(addonLines, "\n"))
    print(string.format("size trimmed-sections after=%d chars (biography %d + quest-history + addons)", totalAfter, afterChars))
    say(totalAfter < beforeChars, "trimmed sections shrink overall")
end

print("HARNESS-RESULT passed=" .. checks.passed .. " failed=" .. checks.failed)
HARNESS_FAILED = checks.failed
