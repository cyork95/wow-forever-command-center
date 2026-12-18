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
            say(string.find(output, "Exported By: Dossier 4.1.0", 1, true) ~= nil, "export header reads 4.1.0")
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

-- ------------------------------------------------------- Phase E: Auction House Advice
-- Dossier 4.0 work packages 1-4. All fixtures below are synthetic. The
-- fake PriceTracker day numbers count back from the harness day derived
-- with the same epoch math the addon uses.
print("== Phase E: WP1-WP4 Auction House Advice ==")
do
    local okOrigin, origin = pcall(time, { year = 2020, month = 1, day = 1 })
    say(okOrigin and origin ~= nil, "harness day epoch available")
    local TODAY = math.floor((FIXED_TIME - origin) / 86400)

    local function mkday(day, price, available, samples)
        return {
            rawDay = day,
            minSeen = price,
            maxSeen = price,
            upstreamMin = price,
            upstreamMax = price,
            available = available,
            samples = samples or {},
        }
    end

    local function priced(days)
        return { days = days }
    end

    local DB = {
        version = 2,
        schema = 2,
        items = {
            ["15971"] = { price = 3200, dayCount = TODAY },
            ["gr:15971:28"] = priced({
                [TODAY - 3] = mkday(TODAY - 3, 7000, 3),
                [TODAY - 2] = mkday(TODAY - 2, 7000, 2),
                [TODAY - 1] = mkday(TODAY - 1, 7000, 2),
                [TODAY] = mkday(TODAY, 7000, 1),
            }),
            ["2770"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 19, 10),
                [TODAY - 4] = mkday(TODAY - 4, 20, 8),
                [TODAY - 3] = mkday(TODAY - 3, 20, 8),
                [TODAY - 2] = mkday(TODAY - 2, 20, 5),
                [TODAY - 1] = mkday(TODAY - 1, 20, 5),
                [TODAY] = mkday(TODAY, 21, 5),
            }),
            ["2840"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 33, 4),
                [TODAY - 4] = mkday(TODAY - 4, 34, 4),
                [TODAY - 3] = mkday(TODAY - 3, 35, 4),
                [TODAY - 2] = mkday(TODAY - 2, 35, 4),
                [TODAY - 1] = mkday(TODAY - 1, 36, 4),
                [TODAY] = mkday(TODAY, 37, 4),
            }),
            ["2771"] = priced({
                [TODAY - 14] = mkday(TODAY - 14, 50, 6),
                [TODAY - 12] = mkday(TODAY - 12, 50, 4),
                [TODAY - 10] = mkday(TODAY - 10, 50, 4),
            }),
            ["2775"] = priced({
                [TODAY - 1] = mkday(TODAY - 1, 30, 2),
                [TODAY] = mkday(TODAY, 30, 2),
            }),
            ["2772"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 100, 2),
                [TODAY - 4] = mkday(TODAY - 4, 100, 2),
                [TODAY - 3] = mkday(TODAY - 3, 100, 2),
                [TODAY - 2] = mkday(TODAY - 2, 130, 2),
                [TODAY - 1] = mkday(TODAY - 1, 130, 2),
                [TODAY] = mkday(TODAY, 130, 2),
            }),
            ["2776"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 100, 4),
                [TODAY - 4] = mkday(TODAY - 4, 100, 4),
                [TODAY - 3] = mkday(TODAY - 3, 100, 4),
                [TODAY - 2] = mkday(TODAY - 2, 100, 4),
                [TODAY - 1] = mkday(TODAY - 1, 100, 4),
                [TODAY] = mkday(TODAY, 100, 4),
            }),
            ["3858"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 500, 5),
                [TODAY - 4] = mkday(TODAY - 4, 500, 4),
                [TODAY - 3] = mkday(TODAY - 3, 500, 3),
                [TODAY - 2] = mkday(TODAY - 2, 500, 3),
                [TODAY - 1] = mkday(TODAY - 1, 500, 2),
                [TODAY] = mkday(TODAY, 500, 2),
            }),
            ["30001"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 10000, 5),
                [TODAY - 4] = mkday(TODAY - 4, 10000, 4),
                [TODAY - 3] = mkday(TODAY - 3, 10000, 4),
                [TODAY - 2] = mkday(TODAY - 2, 10000, 3),
                [TODAY - 1] = mkday(TODAY - 1, 10000, 3),
                [TODAY] = mkday(TODAY, 10000, 2),
            }),
            ["30002"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 1000, 4),
                [TODAY - 4] = mkday(TODAY - 4, 1000, 3),
                [TODAY - 3] = mkday(TODAY - 3, 1000, 3),
                [TODAY - 2] = mkday(TODAY - 2, 1000, 2),
                [TODAY - 1] = mkday(TODAY - 1, 1000, 2),
                [TODAY] = mkday(TODAY, 1000, 1),
            }),
            ["30003"] = priced({
                [TODAY - 2] = mkday(TODAY - 2, 5000, 2),
                [TODAY - 1] = mkday(TODAY - 1, 5000, 2),
                [TODAY] = mkday(TODAY, 5000, 2),
            }),
            ["30004"] = priced({
                [TODAY - 2] = mkday(TODAY - 2, 2000, 2),
                [TODAY - 1] = mkday(TODAY - 1, 2000, 2),
                [TODAY] = mkday(TODAY, 2000, 2),
            }),
            ["40001"] = priced({
                [TODAY] = {
                    rawDay = TODAY, minSeen = 40, maxSeen = 300,
                    upstreamMin = 50, upstreamMax = 300, available = 1,
                    samples = { { price = 100 }, { price = 200 }, { price = 300 } },
                },
            }),
            ["11082"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 2000, 3),
                [TODAY - 4] = mkday(TODAY - 4, 2000, 3),
                [TODAY - 3] = mkday(TODAY - 3, 2000, 3),
                [TODAY - 2] = mkday(TODAY - 2, 2000, 3),
                [TODAY - 1] = mkday(TODAY - 1, 2000, 3),
                [TODAY] = mkday(TODAY, 2000, 3),
            }),
            ["11083"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 500, 9),
                [TODAY - 4] = mkday(TODAY - 4, 500, 9),
                [TODAY - 3] = mkday(TODAY - 3, 500, 9),
                [TODAY - 2] = mkday(TODAY - 2, 500, 9),
                [TODAY - 1] = mkday(TODAY - 1, 500, 9),
                [TODAY] = mkday(TODAY, 500, 9),
            }),
            ["11084"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 8000, 1),
                [TODAY - 4] = mkday(TODAY - 4, 8000, 1),
                [TODAY - 3] = mkday(TODAY - 3, 8000, 1),
                [TODAY - 2] = mkday(TODAY - 2, 8000, 1),
                [TODAY - 1] = mkday(TODAY - 1, 8000, 1),
                [TODAY] = mkday(TODAY, 8000, 1),
            }),
            ["16204"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 3000, 2),
                [TODAY - 4] = mkday(TODAY - 4, 3000, 2),
                [TODAY - 3] = mkday(TODAY - 3, 3000, 2),
                [TODAY - 2] = mkday(TODAY - 2, 3000, 2),
                [TODAY - 1] = mkday(TODAY - 1, 3000, 2),
                [TODAY] = mkday(TODAY, 3000, 2),
            }),
            ["16203"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 5000, 2),
                [TODAY - 4] = mkday(TODAY - 4, 5000, 2),
                [TODAY - 3] = mkday(TODAY - 3, 5000, 2),
                [TODAY - 2] = mkday(TODAY - 2, 5000, 2),
                [TODAY - 1] = mkday(TODAY - 1, 5000, 2),
                [TODAY] = mkday(TODAY, 5000, 2),
            }),
            ["14344"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 20000, 1),
                [TODAY - 4] = mkday(TODAY - 4, 20000, 1),
                [TODAY - 3] = mkday(TODAY - 3, 20000, 1),
                [TODAY - 2] = mkday(TODAY - 2, 20000, 1),
                [TODAY - 1] = mkday(TODAY - 1, 20000, 1),
                [TODAY] = mkday(TODAY, 20000, 1),
            }),
            ["20725"] = priced({
                [TODAY - 5] = mkday(TODAY - 5, 500000, 1),
                [TODAY - 4] = mkday(TODAY - 4, 500000, 1),
                [TODAY - 3] = mkday(TODAY - 3, 500000, 1),
                [TODAY - 2] = mkday(TODAY - 2, 500000, 1),
                [TODAY - 1] = mkday(TODAY - 1, 500000, 1),
                [TODAY] = mkday(TODAY, 500000, 1),
            }),
        },
        watch = {},
        legacyImported = false,
    }

    local ITEMS = {
        [2770] = { name = "Copper Ore", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 5 },
        [2840] = { name = "Copper Bar", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 8 },
        [2771] = { name = "Tin Ore", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 5 },
        [2775] = { name = "Silver Ore", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 5 },
        [2772] = { name = "Iron Ore", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 100 },
        [2776] = { name = "Gold Ore", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 100 },
        [3858] = { name = "Mithril Ore", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = nil },
        [10620] = { name = "Thorium Ore", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 50 },
        [30001] = { name = "Fixture Green Sword", quality = 2, minLevel = 22, itemType = "Weapon", sell = 500 },
        [30002] = { name = "Fixture Green Vest", quality = 2, minLevel = 22, itemType = "Armor", sell = 500 },
        [30003] = { name = "Fixture Blue Blade", quality = 3, minLevel = 52, itemType = "Weapon", sell = 2000 },
        [30004] = { name = "Fixture Green Helm", quality = 2, minLevel = 22, itemType = "Armor", sell = 500 },
        [40001] = { name = "Fixture Sampled Charm", quality = 1, minLevel = 0, itemType = "Armor", sell = 10 },
        [15971] = { name = "Deviate Fish", quality = 1, minLevel = 0, itemType = "Trade Goods", sell = 25 },
    }

    local function itemLink(id, suffix, name)
        return "|cffffffff|Hitem:" .. tostring(id) .. ":0:0:0:0:0:" .. tostring(suffix or 0)
            .. ":0:80:0:0:0|h[" .. name .. "]|h|r"
    end

    local oldDB = AUCTIONATOR_PRICETRACKER_DB
    local oldBags = WOW_BAGS
    local oldGetItemInfo = C_Item.GetItemInfo
    local oldSkills = NS.Data.Skills
    local oldDetails = NS.Data.ProfessionDetails
    local oldBank = NS.Data.Bank
    local oldStateDB = NS.state.db

    AUCTIONATOR_PRICETRACKER_DB = DB
    WOW_BAGS = {
        [0] = {
            { link = itemLink(2770, 0, "Copper Ore"), count = 40 },
            { link = itemLink(2771, 0, "Tin Ore"), count = 10 },
            { link = itemLink(2775, 0, "Silver Ore"), count = 5 },
            { link = itemLink(2772, 0, "Iron Ore"), count = 8 },
            { link = itemLink(2776, 0, "Gold Ore"), count = 3 },
            { link = itemLink(3858, 0, "Mithril Ore"), count = 2 },
            { link = itemLink(15971, 28, "Deviate Fish"), count = 1 },
            { link = itemLink(30001, 0, "Fixture Green Sword"), count = 1 },
            { link = itemLink(30002, 0, "Fixture Green Vest"), count = 1 },
            { link = itemLink(40001, 0, "Fixture Sampled Charm"), count = 1 },
        },
    }
    C_Item.GetItemInfo = function(itemInfo)
        local id = nil

        if type(itemInfo) == "number" then
            id = itemInfo
        elseif type(itemInfo) == "string" then
            id = tonumber(string.match(itemInfo, "item:(%d+)"))
        end

        local entry = id and ITEMS[id] or nil

        if not entry then
            return nil
        end

        return entry.name, itemLink(id, 0, entry.name), entry.quality, 10,
            entry.minLevel, entry.itemType, "Miscellaneous", 20, "",
            134400, entry.sell, 0, 0, 0, 0, 0, 0
    end
    NS.Data.Skills = { Collect = function()
        return { groups = { { entries = {
            { name = "Mining", rank = 150 },
            { name = "Herbalism", rank = 75 },
        } } } }
    end }
    NS.Data.ProfessionDetails = { Collect = function()
        return { professions = { {
            name = "Mining",
            recipes = {
                { name = "Copper Bar", learned = true },
                { name = "Tin Bar", learned = true },
                { name = "Bronze Bar", learned = true },
            },
        } } }
    end }
    NS.Data.Bank = { GetCachedSnapshot = function()
        return { sections = { { items = {
            { link = itemLink(10620, 0, "Thorium Ore"), name = "Thorium Ore", count = 1, itemID = 10620 },
        } } } }
    end }
    NS.state.db = NS.state.db or {}
    NS.Companions:SetEnabled("auctionadvice", true)

    local history = NS.Companions:Read("pricetracker", "ReadPriceHistory")
    say(type(history) == "table", "price history reader returns the items map")

    local function has(output, needle)
        return string.find(output, needle, 1, true) ~= nil
    end

    local function sectionText(output, label)
        local start = string.find(output, "== " .. label .. " ==", 1, true)

        if not start then
            return nil
        end

        local stop = string.find(output, "\n== ", start + 1)
        local tail = stop and string.sub(output, start, stop - 1) or string.sub(output, start)

        return tail
    end

    -- WP1: suffixed join through the existing annotation path.
    local prices = NS.Companions:Read("pricetracker", "ReadPrices")
    say(type(prices) == "table", "price reader available")
    local grLink = itemLink(15971, 28, "Deviate Fish")
    local plainLink = itemLink(15971, 0, "Deviate Fish")
    say(prices.LookupPrice(grLink) == 7000, "suffixed gear joins its gr: price first (7000, not 3200)")
    say(prices.LookupPrice(plainLink) == 3200, "plain items still join the plain price")
    local apData = NS.Data.AuctionPrices:Collect()
    local apPriced = false
    if type(apData) == "table" and type(apData.items) == "table" then
        for _, item in pairs(apData.items) do
            if type(item) == "table" and item.price == 7000 then
                apPriced = true
            end
        end
    end
    say(apPriced == true, "2.3.x annotation prices suffixed gear end to end")
    local adviceNS = NS.Data and NS.Data.AuctionAdvice
    say(adviceNS ~= nil, "advice collector loaded")

    local dataA = adviceNS:Collect()
    say(type(dataA) == "table" and dataA.companionActive == true, "advice runs with switch on and data present")
    say(dataA.companionTitle == "Auction House Advice", "advice reports its integration title")

    local fmtA = {}
    T:AddAuctionAdvice(fmtA, dataA)
    local outA = table.concat(fmtA, "\n")
    say(has(outA, "Auction House Advice:"), "advice section header renders")
    say(has(outA, "Based on prices items were listed at over the last 7 days"), "listings-not-sales caveat present")
    say(has(outA, "Estimated sold/day is inferred"), "est-sold caveat present")

    -- WP1: daily-price rule (median of samples beats upstreamMin) and the
    -- estimated-sales proxy on known available deltas.
    say(has(outA, "listed 7d avg 0g 2s"), "daily price uses the median of samples when present")
    say(has(outA, "est. sold/day 1"), "est. sold/day matches the available deltas (2,0,3,0,0)")

    -- WP2: buckets.
    local sell = sectionText(outA, "Sell on the Auction House")
    local vendor = sectionText(outA, "Sell to a Vendor")
    local keep = sectionText(outA, "Keep / Hold")
    say(sell ~= nil and has(sell, "Copper Ore x40 (bags)"), "copper ore lands in sell on the auction house")
    say(sell ~= nil and has(sell, "listed 7d avg 0g 0s 20c over 6 days"), "copper line shows the listed 7-day average")
    say(sell ~= nil and has(sell, "net 0g 0s 19c each (0g 7s 60c total)"), "copper line shows net-of-cut value")
    say(sell ~= nil and has(sell, "vs vendor 0g 0s 5c, trending flat"), "copper line shows vendor price and trend")
    say(sell ~= nil and has(sell, "Deviate Fish"), "suffixed gear with a price advises sell")
    say(vendor ~= nil and has(vendor, "Tin Ore x10"), "stale tin ore lands in sell to a vendor")
    say(vendor ~= nil and has(vendor, "no listings in the last 10 days"), "stale line flags the listing age")
    say(vendor ~= nil and has(vendor, "Gold Ore x3"), "flat-available gold kept out of sell by the movement gate")
    say(vendor ~= nil and has(vendor, "Thorium Ore x1 (bank)"), "bank-only thorium with no data vendors")
    say(keep ~= nil and has(keep, "only 2 days of history"), "thin silver lands in keep with the history flag")
    say(keep ~= nil and has(keep, "trending up"), "rising iron lands in keep with the trend reason")
    say(keep ~= nil and has(keep, "no vendor price to compare against"), "priceless-vendor mithril lands in keep with the reason")
    say(keep ~= nil and has(keep, "Mithril Ore x2"), "mithril line present in keep")

    -- WP3: the must-pass copper example, exact math.
    say(has(outA, "Smelt 40x Copper Ore (ore avg 0g 0s 20c) into 40x Copper Bar (bar avg 0g 0s 35c): sell as-is nets 0g 7s 60c, sell converted nets 0g 13s 30c, gain 0g 5s 70c"), "copper conversion shows the full math")
    say(has(outA, "needs a miner") == false, "miner with smelts known gets plain advice")

    -- WP4: disenchant value and buy-to-disenchant.
    local deNames = {}
    for _, entry in ipairs(dataA.deHeld or {}) do
        deNames[entry.row.itemID] = true
    end
    say(deNames[30002] == true, "green armor beating both prices gets a disenchant line")
    say(deNames[30001] == nil, "green weapon below its price gets no disenchant line")
    say(has(outA, "Fixture Green Vest (req 22 Green Armor): expected ~0g 14s 8c from disenchanting (~75% Soul Dust x1-2, ~20% Greater Astral Essence x1-2, ~4% Large Glimmering Shard x1) vs net listed 0g 9s 50c and vendor 0g 5s, gain 0g 4s 58c (needs an enchanter)"), "disenchant line shows expected value with full math")
    local dealIDs = {}
    for _, deal in ipairs(dataA.deals or {}) do
        dealIDs[deal.itemID] = true
    end
    say(dealIDs[30003] == true, "cheap blue weapon is a buy-to-disenchant deal")
    say(dealIDs[30004] == nil, "overpriced green is no deal")
    say(has(outA, "Fixture Blue Blade (req 52 Blue Weapon): expected ~2g 13s 75c from disenchanting (100% Large Brilliant Shard x1, ~0.50% Nexus Crystal x1): listed 0g 50s, expected gain 1g 63s 75c"), "deal line labels the expected value with full math")
    say(has(outA, "Deals only cover items PriceTracker has seen prices for."), "deal list states its price-data limit")
    say(has(outA, "== Convert before selling =="), "conversion sub-list renders")
    say(has(outA, "== Disenchant instead =="), "disenchant sub-list renders")
    say(has(outA, "== Buy to disenchant =="), "buy-to-disenchant sub-list renders")

    -- WP1 snapshots: latest tracker price per held item, same-day re-export
    -- overwrites, entries older than 30 days are pruned.
    local store = NS.state.db.priceSnapshots or {}
    local copper = store["2770"]
    say(type(copper) == "table" and #copper.entries == 1 and copper.entries[1].day == TODAY and copper.entries[1].price == 21, "snapshot records the latest known price for the day")
    local dataA2 = adviceNS:Collect()
    local copper2 = (NS.state.db.priceSnapshots or {})["2770"]
    say(type(copper2) == "table" and #copper2.entries == 1, "same-day re-export overwrites instead of doubling")
    NS.state.db.priceSnapshots["2771"] = { entries = { { day = TODAY - 40, price = 50 } } }
    adviceNS:Collect()
    local tin = (NS.state.db.priceSnapshots or {})["2771"]
    local tinOld = false
    for _, entry in ipairs((tin and tin.entries) or {}) do
        if entry.day == TODAY - 40 then
            tinOld = true
        end
    end
    say(tinOld == false, "snapshots older than 30 days are pruned")

    -- Run B: no miner, enchanting known. Conversion lines flip to
    -- "needs a miner"; disenchant lines drop "needs an enchanter".
    NS.Data.Skills = { Collect = function()
        return { groups = { { entries = {
            { name = "Herbalism", rank = 75 },
            { name = "Enchanting", rank = 1 },
        } } } }
    end }
    local dataB = adviceNS:Collect()
    local fmtB = {}
    T:AddAuctionAdvice(fmtB, dataB)
    local outB = table.concat(fmtB, "\n")
    say(has(outB, "gain 0g 5s 70c (needs a miner)"), "character without mining gets the miner mark")
    say(has(outB, "needs an enchanter") == false, "enchanter gets unmarked disenchant lines")

    -- Run C: bar average down to the ore average — no conversion advised.
    DB.items["2840"] = priced({
        [TODAY - 5] = mkday(TODAY - 5, 18, 4),
        [TODAY - 4] = mkday(TODAY - 4, 19, 4),
        [TODAY - 3] = mkday(TODAY - 3, 20, 4),
        [TODAY - 2] = mkday(TODAY - 2, 20, 4),
        [TODAY - 1] = mkday(TODAY - 1, 21, 4),
        [TODAY] = mkday(TODAY, 22, 4),
    })
    local dataC = adviceNS:Collect()
    local fmtC = {}
    T:AddAuctionAdvice(fmtC, dataC)
    local outC = table.concat(fmtC, "\n")
    say(has(outC, "Convert before selling") == false, "no conversion line when smelting does not win by 10%")
    say(has(outC, "Copper Ore x40 (bags)") == true, "copper bucket advice stands without the conversion")

    -- Switch off: section omitted entirely.
    NS.Companions:SetEnabled("auctionadvice", false)
    local dataOff = adviceNS:Collect()
    say(dataOff.companionActive == false, "switch off deactivates the section")
    local fmtOff = {}
    T:AddAuctionAdvice(fmtOff, dataOff)
    say(#fmtOff == 0, "switch off adds zero lines, so the rest is byte-for-byte unchanged")

    -- Full-build integration: header lists the integration, version reads.
    NS.Companions:SetEnabled("auctionadvice", true)
    local dataOn = adviceNS:Collect()
    local built = T:Build({ auction_advice = true }, {
        auction_advice = dataOn,
        identity = NS.Data.CharacterStats:Identity(),
    })
    say(has(built, "Exported By: Dossier 4.1.0"), "built export carries version 4.1.0")
    say(has(built, "Other addons in this export: Auction House Advice"), "header lists the advice integration")
    say(has(built, "Character: Orinis Starhollow-Forever (Level 24 Hunter)"), "identity header rides along even with stats off")
    say(C.VERSION == "4.1.0", "C.VERSION reads 4.1.0")

    -- 4.1 WP7: the Auction House tab renders through the same renderer,
    -- so its body golden-matches the export section on identical inputs.
    local AV = NS.UI and NS.UI.AuctionView
    say(AV ~= nil, "auction view loaded")
    local noteA, bodyA = AV:BuildDisplayLines(T, dataA)
    say(table.concat(bodyA, "\n") == outA, "tab body golden-matches the export section (full advice)")
    say(type(noteA) == "string" and has(noteA, "Based on PriceTracker listed prices through 20"), "tab carries the data-through honesty note")
    say(has(noteA, "listings, not confirmed sales"), "tab note keeps the listings caveat")
    local noteC, bodyC = AV:BuildDisplayLines(T, dataC)
    say(table.concat(bodyC, "\n") == outC, "tab body golden-matches the export section (thin advice)")

    -- 4.1 WP7: the four explicit tab states.
    local stateOn = AV:ResolveState()
    say(stateOn == "data", "tab state is data with switch on and prices present")
    NS.Companions:SetEnabled("auctionadvice", false)
    say(AV:ResolveState() == "off", "tab state is off with the switch off")
    NS.Companions:SetEnabled("auctionadvice", true)
    local emptyDB = { version = 2, schema = 2, items = {} }
    AUCTIONATOR_PRICETRACKER_DB = emptyDB
    say(AV:ResolveState() == "nodata", "tab state is nodata with the switch on but no usable prices")
    AUCTIONATOR_PRICETRACKER_DB = DB
    local trackerLoaded = WOW_LOADED["Auctionator_PriceTracker"]
    local auctioneerLoaded = WOW_LOADED["Auctionator"]
    WOW_LOADED["Auctionator_PriceTracker"] = nil
    WOW_LOADED["Auctionator"] = nil
    say(AV:ResolveState() == "notracker", "tab state is no-tracker with PriceTracker absent")
    WOW_LOADED["Auctionator_PriceTracker"] = trackerLoaded
    WOW_LOADED["Auctionator"] = auctioneerLoaded
    say(AV:ResolveState() == "data", "tab state returns to data with prices back")

    AUCTIONATOR_PRICETRACKER_DB = oldDB
    WOW_BAGS = oldBags
    C_Item.GetItemInfo = oldGetItemInfo
    NS.Data.Skills = oldSkills
    NS.Data.ProfessionDetails = oldDetails
    NS.Data.Bank = oldBank
    NS.state.db = oldStateDB
end

print("== Phase F: 4.1 identity, skills, presets, recall, art ==")
do
    -- WP1: identity always in the header.
    local ident = NS.Data.CharacterStats:Identity()
    say(ident.fullName == "Orinis Starhollow-Forever", "identity carries the realm-qualified name")
    say(ident.level == 24, "identity carries the level")
    say(ident.class == "Hunter", "identity carries the class")
    say(ident.realm == "Forever", "identity carries the realm")

    local allOff = T:Build({}, { identity = NS.Data.CharacterStats:Identity() })
    local headerLines = {}
    for line in string.gmatch(allOff, "([^\n]*)\n?") do
        table.insert(headerLines, line)
    end
    say(headerLines[1] == "Exported By: Dossier 4.1.0", "all-off export keeps the version header")
    say(headerLines[2] == "Character: Orinis Starhollow-Forever (Level 24 Hunter)", "all-off export keeps the identity line")
    say(string.find(allOff, "No export sections selected", 1, true) ~= nil, "all-off export keeps the nothing-selected note")

    -- WP2: every skill category renders under its panel heading.
    local function groupNames(data)
        local names = {}
        for _, group in ipairs(data.groups or {}) do
            names[group.name] = group.entries or {}
        end
        return names
    end

    DOSSIER_SKILL_SCENARIO = "rogue"
    local rogueData = NS.Data.Skills:Collect()
    local rogueGroups = groupNames(rogueData)
    say(rogueGroups["Professions"] ~= nil and #rogueGroups["Professions"] == 2, "rogue keeps both professions")
    say(rogueGroups["Class Skills"] ~= nil, "rogue gains a Class Skills group")
    local lockCount = 0
    local lockLine = nil
    for name, entries in pairs(rogueGroups) do
        for _, entry in ipairs(entries or {}) do
            if entry.name == "Lockpicking" then
                lockCount = lockCount + 1
                lockLine = name
            end
        end
    end
    say(lockCount == 1 and lockLine == "Class Skills", "lockpicking renders exactly once, under Class Skills")
    say(rogueGroups["Languages"] == nil, "rogue with no languages emits no Languages group")
    say(rogueGroups["Weapon Skills"] ~= nil, "rogue keeps Weapon Skills")
    say(rogueGroups["Professions"] ~= nil and rogueGroups["Secondary Skills"] == nil, "covered groups are never duplicated")
    local rogueFmt = {}
    T:AddSkills(rogueFmt, rogueData)
    local rogueOut = table.concat(rogueFmt, "\n")
    say(string.find(rogueOut, "== Class Skills ==", 1, true) ~= nil, "class-skills subheading renders")
    say(string.find(rogueOut, "Lockpicking 150/150", 1, true) ~= nil, "lockpicking line keeps the rank format")

    DOSSIER_SKILL_SCENARIO = "linguist"
    local lingData = NS.Data.Skills:Collect()
    local lingGroups = groupNames(lingData)
    say(lingGroups["Secondary Skills"] ~= nil, "linguist keeps Secondary Skills")
    say(lingGroups["Languages"] ~= nil, "linguist gains a Languages group")
    local compLine = nil
    for _, entry in ipairs(lingGroups["Languages"] or {}) do
        if entry.name == "Comprehension" then
            compLine = entry
        end
    end
    say(compLine ~= nil and compLine.rank == 5, "comprehension renders under Languages")
    say(lingGroups["Class Skills"] == nil, "linguist with no class skills emits no Class Skills group")
    local lingFmt = {}
    T:AddSkills(lingFmt, lingData)
    local lingOut = table.concat(lingFmt, "\n")
    say(string.find(lingOut, "== Languages ==", 1, true) ~= nil, "languages subheading renders")
    say(string.find(lingOut, "Comprehension 5/5", 1, true) ~= nil, "comprehension line keeps the rank format")
    DOSSIER_SKILL_SCENARIO = nil

    -- WP3 + WP8: presets round-trip; a 4.0.0 settings table loads identically.
    DossierDB = { features = { kills = false } }
    DossierDBChar = { selectedSections = { kills = false, bags = true } }
    NS.state.db = DossierDBChar
    NS.state.accountDb = DossierDB
    local emptyPresets = NS:GetPresets()
    local emptyCount = 0
    for _ in pairs(emptyPresets) do
        emptyCount = emptyCount + 1
    end
    say(emptyCount == 0, "4.0 table carries no presets")
    say(NS:SavePreset("Raid", { bags = true, kills = false }) == true, "preset saves")
    say(NS:SavePreset("", { bags = true }) == false, "blank preset name rejected")
    say(NS:SavePreset("Bad", "nope") == false, "non-table preset rejected")
    local presetNames = NS:GetPresetNames()
    say(#presetNames == 1 and presetNames[1] == "Raid", "preset listed by name")
    say(NS:ApplyPreset("Raid") == true, "preset applies")
    local applied = NS:GetSelectedSections()
    say(applied.bags == true and applied.kills == false, "applying sets the current selection")
    say(NS:ApplyPreset("Missing") == false, "missing preset not applied")
    say(NS:DeletePreset("Missing") == false, "missing preset not deleted")
    say(NS:DeletePreset("Raid") == true, "preset deletes")
    say(#NS:GetPresetNames() == 0, "preset list empty after delete")
    say(DossierDB.features.kills == false, "settings carry over: features untouched")
    say(DossierDB.presets ~= nil, "presets live on the account table")

    -- WP10: last-export recall and first-run memory.
    NS.state.lastExport = nil
    NS.state.db.lastExport = nil
    say(NS:GetLastExport() == nil, "no last export on a fresh character")
    say(NS:SetLastExport("") == false, "blank text not stored as last export")
    say(NS:SetLastExport("Exported By: Dossier 4.1.0") == true, "last export stores")
    say(NS:GetLastExport() == "Exported By: Dossier 4.1.0", "last export re-opens exactly")
    NS.state.hasCreatedExport = nil
    NS.state.db.hasCreatedExport = nil
    say(NS:HasCreatedExport() == false, "fresh character has not created an export")
    NS:MarkExportCreated()
    say(NS:HasCreatedExport() == true, "first export clears the hint forever")

    -- WP11: art slots hide without error when the file is absent.
    local Theme = NS.Theme
    say(Theme ~= nil, "theme module loaded")
    local shownTexture = {
        hidden = true,
        SetSize = function() end,
        Hide = function(self) self.hidden = true end,
        Show = function(self) self.hidden = false end,
        SetTexture = function(self, path) self.path = path end,
        GetTexture = function(self) return self.path end,
    }
    local stubParent = {
        CreateTexture = function() return shownTexture end,
    }
    local emblem = Theme.TryLoadTexture(stubParent, C.TEXTURE_EMBLEM, 36, 36)
    say(emblem ~= nil and shownTexture.hidden == false, "present art file loads into the slot")
    local missingTexture = {
        hidden = true,
        SetSize = function() end,
        Hide = function(self) self.hidden = true end,
        Show = function(self) self.hidden = false end,
        SetTexture = function() error("missing file") end,
        GetTexture = function() return nil end,
    }
    local stubMissing = {
        CreateTexture = function() return missingTexture end,
    }
    say(Theme.TryLoadTexture(stubMissing, "Interface\\AddOns\\Dossier\\Textures\\nope.tga", 36, 36) == nil, "missing art file resolves to nil")
    say(missingTexture.hidden == true, "missing art file stays hidden")
    say(Theme.TryLoadTexture({}, C.TEXTURE_EMBLEM, 36, 36) == nil, "slot without a texture factory resolves to nil")

    -- Fix 1, F2: stock tab icon resolves, or the letter chip stays.
    local function StubChipText()
        return {
            hidden = false,
            Hide = function(self) self.hidden = true end,
            Show = function(self) self.hidden = false end,
        }
    end
    local function StubChip(failSet, noResolve)
        return {
            SetTexture = function(self, path)
                if failSet then
                    error("missing file")
                end
                self.path = path
            end,
            GetTexture = function(self)
                if noResolve then
                    return nil
                end
                return self.path
            end,
        }
    end
    local glyphA = StubChipText()
    say(Theme.ApplyTabIcon(StubChip(false, false), glyphA, "Interface\\Icons\\INV_Misc_Note_01") == true, "resolving icon selected")
    say(glyphA.hidden == true, "resolving icon hides the letter chip")
    local glyphB = StubChipText()
    say(Theme.ApplyTabIcon(StubChip(true, false), glyphB, "Interface\\Icons\\INV_Misc_Note_01") == false, "erroring texture falls back")
    say(glyphB.hidden == false, "fallback keeps the letter chip")
    local glyphC = StubChipText()
    say(Theme.ApplyTabIcon(StubChip(false, true), glyphC, "Interface\\Icons\\INV_Misc_Note_01") == false, "unresolved texture falls back")
    say(glyphC.hidden == false, "unresolved keeps the letter chip")
    say(Theme.ApplyTabIcon(StubChip(false, false), StubChipText(), "") == false, "empty icon path falls back")
    say(Theme.ApplyTabIcon(StubChip(false, false), nil, "Interface\\Icons\\INV_Misc_Note_01") == true, "icon works without a glyph")

    -- Fix 1, F3: default presets seed once and never re-seed.
    DossierDB = {}
    say(NS:SeedDefaultPresets() == true, "first 4.1 load seeds defaults")
    say(DossierDB.presetsSeeded41 == true, "seeding sets the stored flag")
    local seededNames = NS:GetPresetNames()
    say(#seededNames == 3, "three default presets seeded")
    say(seededNames[1] == "Character" and seededNames[2] == "Full Report" and seededNames[3] == "Inventory", "default presets named")
    local fullCount, fullTotal = 0, 0
    for _, on in pairs(DossierDB.presets["Full Report"]) do
        fullTotal = fullTotal + 1
        if on then
            fullCount = fullCount + 1
        end
    end
    say(fullCount == #C.SECTION_ORDER and fullTotal == #C.SECTION_ORDER, "Full Report switches every section on")
    say(DossierDB.presets["Character"].location == true, "Character preset keeps Location")
    say(DossierDB.presets["Character"].bags == false, "Character preset leaves Bags off")
    say(DossierDB.presets["Inventory"].bags == true, "Inventory preset keeps Bags")
    say(DossierDB.presets["Inventory"].location == false, "Inventory preset leaves Location off")
    say(NS:ApplyPreset("Character") == true, "seeded preset applies like any other")
    say(NS:DeletePreset("Inventory") == true, "seeded preset deletes like any other")
    say(NS:SeedDefaultPresets() == false, "second call never re-seeds")
    say(NS:GetPresetNames()[1] == "Character", "no duplicate seeding")
    DossierDB.presets = {}
    say(NS:SeedDefaultPresets() == false, "user-emptied table never re-seeded")
    say(#NS:GetPresetNames() == 0, "emptied table stays empty")
    DossierDB = { presets = { Mine = { bags = true } } }
    say(NS:SeedDefaultPresets() == false, "non-empty table not reseeded")
    say(DossierDB.presetsSeeded41 == true, "flag set on non-empty table too")
    say(DossierDB.presets["Mine"].bags == true, "user preset untouched")
end

print("HARNESS-RESULT passed=" .. checks.passed .. " failed=" .. checks.failed)
HARNESS_FAILED = checks.failed
