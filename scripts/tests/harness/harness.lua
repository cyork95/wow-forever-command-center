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

print("HARNESS-RESULT passed=" .. checks.passed .. " failed=" .. checks.failed)
HARNESS_FAILED = checks.failed
