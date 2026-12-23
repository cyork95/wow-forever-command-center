local _, ns = ...

-- Hardcore prompt builder (WP-E): five types, each assembling a finished
-- prompt from real addon data - never a manifest. Block order is fixed:
-- (1) the Hardcore context block, (2) the Forever context verbatim,
-- (3) the core block (identity, spec/talents, mode), (4) the type's
-- content with real data inlined, (5) the player's question when one
-- was typed. Core identity, spec, talents, and gear come through Core's
-- export-grade routes; mode comes from the Hardcore gate (Step 0.1).
-- Nothing here is "unknown" for data the export has; anything genuinely
-- unreadable says so in words.
ns.HARDCORE_CONTEXT = table.concat({
    "You are advising a World of Warcraft Forever Hardcore player. They have one life, death is permanent, judge every recommendation by survival first.",
    "Answer with survival first. If a plan risks this character, say so plainly and offer the safer line.",
    "Never invent deaths, close calls, gear, or locations: use only the character data pasted below.",
}, "\n")

ns.FOREVER_CONTEXT = "Context: this character is played on WoW Forever, a custom World of Warcraft server — not retail WoW and not Blizzard's Classic. The world is vanilla-era Azeroth (level cap 60) with custom features and tuning layered on top, so details can differ from any official version. Trust the character data in this prompt over assumptions from other versions of the game."

-- Type icons: one stock client texture each, from the same pool Core
-- renders for its own builder types (so every path resolves on the
-- client). The tab buttons fall back to their letter chip when a
-- texture fails to load, through Core's CreateTab path.
ns.PROMPT_TYPE_ICONS = {
    keep_going = "Interface\\Icons\\INV_Misc_Map02",
    level_route = "Interface\\Icons\\INV_Misc_Map_01",
    gear_survival = "Interface\\Icons\\INV_Misc_Gear_01",
    nearly_died = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
    next_session = "Interface\\Icons\\INV_Misc_Note_03",
}

ns.PROMPT_TYPES = {
    keep_going = { label = "Should I keep going?", icon = ns.PROMPT_TYPE_ICONS.keep_going },
    level_route = { label = "Safest way to level from here", icon = ns.PROMPT_TYPE_ICONS.level_route },
    gear_survival = { label = "Gear for survival", icon = ns.PROMPT_TYPE_ICONS.gear_survival },
    nearly_died = { label = "What nearly killed me", icon = ns.PROMPT_TYPE_ICONS.nearly_died },
    next_session = { label = "Plan my next session", icon = ns.PROMPT_TYPE_ICONS.next_session },
}

ns.PROMPT_TYPE_ORDER = {
    "keep_going",
    "level_route",
    "gear_survival",
    "nearly_died",
    "next_session",
}

local function NonBlank(value)
    if type(value) == "string" and value ~= "" then
        return value
    end

    return nil
end

-- Spec/talents line through Core's export-grade Talents route: the
-- specialization name and role when the collector has them, always with
-- the per-tree point spread the export prints from the same trees.
local function SpecSummary(collectResult)
    if type(collectResult) ~= "table" then
        return nil
    end

    local spec = collectResult.specialization
    local name = nil

    if type(spec) == "table"
        and type(spec.name) == "string"
        and spec.name ~= ""
    then
        name = spec.name
    end

    local parts = {}

    if type(collectResult.trees) == "table" then
        for _, tree in ipairs(collectResult.trees) do
            if type(tree) == "table"
                and type(tree.name) == "string"
                and tree.name ~= ""
                and tree.type == "Talent Tree"
            then
                parts[#parts + 1] = tree.name .. " " .. tostring(tonumber(tree.points) or 0)
            end
        end
    end

    local spread = #parts > 0 and table.concat(parts, " / ") or nil

    if name == nil then
        return spread
    end

    if spread ~= nil then
        return name .. ": " .. spread
    end

    return name
end

-- The core block: identity, spec/talents, mode. Every line is real
-- collected data; a missing collector yields an honest note, never a
-- placeholder for data the export has.
local function CoreBlock(data)
    local lines = {}
    local identity = type(data) == "table" and data.identity or nil

    if type(identity) == "table" and NonBlank(identity.name) ~= nil then
        local headline = "Character: " .. tostring(identity.name)

        if tonumber(identity.level) ~= nil then
            headline = headline .. " - Level " .. tostring(identity.level)
        end

        if NonBlank(data.race) ~= nil then
            headline = headline .. " " .. tostring(data.race)
        end

        if NonBlank(identity.class) ~= nil then
            headline = headline .. " " .. tostring(identity.class)
        end

        if NonBlank(identity.realm) ~= nil then
            headline = headline .. " (" .. tostring(identity.realm) .. ")"
        end

        lines[#lines + 1] = headline
    else
        lines[#lines + 1] = "Character: unreadable - identity could not be read, no verdict on identity."
    end

    local spec = type(data) == "table" and SpecSummary(data.talents) or nil

    if spec ~= nil then
        lines[#lines + 1] = "Spec/talents: " .. spec
    else
        lines[#lines + 1] = "Spec/talents: not collected yet on this character."
    end

    lines[#lines + 1] = "Mode: " .. tostring(
        (type(ns.HardcoreModeText) == "function" and ns.HardcoreModeText())
        or "Unreadable")

    return lines
end

-- Live data through Core's export-grade routes, guarded one call at a
-- time so a missing collector degrades one section, never the prompt.
function ns.BuildPromptData()
    local data = {}
    local core = _G.Dossier

    local stats = core
        and type(core.GetModule) == "function"
        and core:GetModule("Data.CharacterStats")
        or nil

    if stats ~= nil then
        if type(stats.Identity) == "function" then
            local ok, identity = pcall(stats.Identity, stats)

            if ok and type(identity) == "table" then
                data.identity = identity

                if tonumber(identity.level) ~= nil then
                    data.level = tonumber(identity.level)
                end
            end
        end

        if type(stats.Collect) == "function" then
            local ok, collected = pcall(stats.Collect, stats)

            if ok and type(collected) == "table" then
                if NonBlank(collected.race) ~= nil then
                    data.race = collected.race
                end

                data.itemLevel = collected.itemLevel
            end
        end
    end

    local talents = core
        and type(core.GetModule) == "function"
        and core:GetModule("Data.Talents")
        or nil

    if talents ~= nil and type(talents.Collect) == "function" then
        local ok, collected = pcall(talents.Collect, talents)

        if ok and type(collected) == "table" then
            data.talents = collected
        end
    end

    local equipment = core
        and type(core.GetModule) == "function"
        and core:GetModule("Data.Equipment")
        or nil

    if equipment ~= nil and type(equipment.Collect) == "function" then
        local ok, collected = pcall(equipment.Collect, equipment)

        if ok and type(collected) == "table" then
            data.equipment = collected
        end
    end

    return data
end

local function GearLines(equipment)
    local lines = {}

    if type(equipment) ~= "table" or type(equipment.slots) ~= "table" then
        return lines
    end

    for _, slot in ipairs(equipment.slots) do
        if type(slot) == "table" and NonBlank(slot.slot) ~= nil then
            local text = "- " .. tostring(slot.slot) .. ": "

            if type(slot.item) == "table" then
                text = text .. tostring(slot.item.name or slot.item.link or "equipped")
            else
                text = text .. "empty"
            end

            if slot.meta ~= nil and tonumber(slot.meta.durability) ~= nil then
                text = text .. " (" .. tostring(slot.meta.durability) .. "% durability)"
            end

            lines[#lines + 1] = text
        end
    end

    return lines
end

local function ZoneStanding(zone, level)
    if type(zone) ~= "string" or zone == "" or type(ns.ZONES) ~= "table" then
        return nil
    end

    local range = ns.ZONES[zone]

    if type(range) ~= "table" then
        return "I am in " .. zone .. " (range unknown - no verdict on this zone)."
    end

    if range.safe == true then
        return "I am in " .. zone .. " (a capital - always safe)."
    end

    local number = tonumber(level)

    if number == nil then
        return "I am in " .. zone .. " (range "
            .. tostring(range.min) .. "-" .. tostring(range.max) .. ")."
    end

    local standing = "inside the range"

    if number < tonumber(range.min) then
        standing = "below the range"
    elseif number > tonumber(range.max) then
        standing = "above the range"
    end

    return "I am in " .. zone .. " (range "
        .. tostring(range.min) .. "-" .. tostring(range.max)
        .. "; level " .. tostring(number) .. " is " .. standing .. ")."
end

local function TypeContent(typeId, data, checkText)
    local lines = {}
    local check = type(checkText) == "string" and checkText ~= "" and checkText or nil

    if typeId == "keep_going" then
        lines[#lines + 1] = "Tell me plainly: should I keep going, or do I need to fix something first? Quote the exact flags that decide your answer."

        if check ~= nil then
            lines[#lines + 1] = ""
            lines[#lines + 1] = check
        else
            lines[#lines + 1] = ""
            lines[#lines + 1] = "The survival check could not run, so judge only from the character data below."
        end
    elseif typeId == "level_route" then
        lines[#lines + 1] = "What is the safest way to level from here?"

        local standing = ZoneStanding(
            type(data) == "table" and data.zone or nil,
            type(data) == "table" and data.level or nil)

        if standing ~= nil then
            lines[#lines + 1] = ""
            lines[#lines + 1] = standing
        end

        local band = nil

        if type(ns.BandForLevel) == "function" and type(data) == "table" then
            band = ns.BandForLevel(data.level)
        end

        if band ~= nil then
            lines[#lines + 1] = ""
            lines[#lines + 1] = "My level band targets: "
                .. tostring(band.potion) .. " potions, "
                .. tostring(band.bandage) .. " bandages, "
                .. tostring(band.food) .. " food, "
                .. tostring(band.water) .. " water (water for mana classes)."
        end

        if check ~= nil then
            lines[#lines + 1] = ""
            lines[#lines + 1] = check
        end
    elseif typeId == "gear_survival" then
        lines[#lines + 1] = "Which gear slots put me at risk, and what should I replace first? Survivability over stats."

        local gear = GearLines(data ~= nil and data.equipment or nil)

        lines[#lines + 1] = ""

        if #gear > 0 then
            for _, line in ipairs(gear) do
                lines[#lines + 1] = line
            end
        else
            lines[#lines + 1] = "Gear could not be read, so judge from the check below."
        end

        if check ~= nil then
            lines[#lines + 1] = ""
            lines[#lines + 1] = check
        end
    elseif typeId == "nearly_died" then
        lines[#lines + 1] = "What nearly killed me? Tell me what went wrong and what changes before I go back."

        local calls = type(ns.GetCloseCalls) == "function" and ns.GetCloseCalls() or {}

        lines[#lines + 1] = ""

        if #calls > 0 then
            lines[#lines + 1] = "Close calls on this character (" .. tostring(#calls) .. "):"

            for i = math.max(1, #calls - 4), #calls do
                local formatted = type(ns.FormatCloseCallCompact) == "function"
                    and ns.FormatCloseCallCompact(calls[i]) or nil

                lines[#lines + 1] = "- " .. tostring(formatted or "?")
            end
        else
            lines[#lines + 1] = "No close calls are recorded on this character."
        end

        local fallen = type(ns.GetFallen) == "function" and ns.GetFallen() or {}

        lines[#lines + 1] = ""

        if #fallen > 0 then
            lines[#lines + 1] = "The Fallen (" .. tostring(#fallen) .. ", latest "
                .. tostring(math.min(3, #fallen)) .. "):"

            for i = math.max(1, #fallen - 2), #fallen do
                local formatted = type(ns.FormatFallenCompact) == "function"
                    and ns.FormatFallenCompact(fallen[i]) or nil

                lines[#lines + 1] = "- " .. tostring(formatted or "?")
            end
        else
            lines[#lines + 1] = "The Fallen is empty - no deaths recorded."
        end
    elseif typeId == "next_session" then
        lines[#lines + 1] = "Plan my next session: how long have I survived, what pace am I on, and what should I do first when I log in?"

        local state = type(ns.LongLifeState) == "function" and ns.LongLifeState() or nil
        local total = (state ~= nil and tonumber(state.totalAliveSec)) or 0

        lines[#lines + 1] = ""
        lines[#lines + 1] = "Time alive banked: " .. tostring(
            (type(ns.FormatDuration) == "function" and ns.FormatDuration(total)) or (tostring(total) .. "s"))

        if state ~= nil and type(state.levelTimes) == "table" then
            local levels = {}

            for level in pairs(state.levelTimes) do
                levels[#levels + 1] = level
            end

            table.sort(levels, function(a, b) return tonumber(a) < tonumber(b) end)

            if #levels > 0 then
                lines[#lines + 1] = "Levels reached with timestamps: " .. table.concat(levels, ", ") .. "."
            end
        end

        if check ~= nil then
            lines[#lines + 1] = ""
            lines[#lines + 1] = check
        end
    else
        lines[#lines + 1] = "Advise me on my Hardcore character from the data below."
    end

    return lines
end

-- Compact check text for prompt type content: verdict plus one line
-- per flag, from the same check result the tab already ran.
function ns.CompactCheckText(result)
    if type(result) ~= "table" then
        return "No check has run yet."
    end

    local lines = { "Verdict: " .. tostring(result.verdict or "?") }

    if type(result.flags) == "table" then
        for _, flag in ipairs(result.flags) do
            if type(flag) == "table" and type(flag.text) == "string" then
                lines[#lines + 1] = "- " .. flag.text
            end
        end
    end

    return table.concat(lines, "\n")
end

-- Assembles the finished prompt. checkText is the check export text
-- (the same engine as Export); question is the player's typed question
-- and is appended verbatim when present. includeGuide appends the full
-- Survival Guide text as its own block, like any data section; it
-- defaults off, so every existing call assembles exactly as before.
function ns.AssembleHardcorePrompt(typeId, data, checkText, question, includeGuide)
    local known = false

    for _, id in ipairs(ns.PROMPT_TYPE_ORDER) do
        if id == typeId then
            known = true
            break
        end
    end

    if not known then
        typeId = "keep_going"
    end

    local lines = {}
    lines[#lines + 1] = ns.HARDCORE_CONTEXT
    lines[#lines + 1] = ""
    lines[#lines + 1] = ns.FOREVER_CONTEXT
    lines[#lines + 1] = ""

    for _, line in ipairs(CoreBlock(data)) do
        lines[#lines + 1] = line
    end

    lines[#lines + 1] = ""

    for _, line in ipairs(TypeContent(typeId, data, checkText)) do
        lines[#lines + 1] = line
    end

    if includeGuide == true and type(ns.GuideText) == "function" then
        local level = tonumber(type(data) == "table" and data.level) or 1
        local okGuide, guide = pcall(ns.GuideText, level)
        if okGuide and type(guide) == "string" and guide ~= "" then
            lines[#lines + 1] = ""
            lines[#lines + 1] = "== Survival Guide =="
            lines[#lines + 1] = guide
        end
    end

    if NonBlank(question) ~= nil then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "My question: " .. tostring(question)
    end

    return table.concat(lines, "\n")
end
