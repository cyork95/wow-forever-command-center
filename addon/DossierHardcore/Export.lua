local _, ns = ...

-- Targeted export (WP8): the verdict first, then the flag list, then only
-- the evidence the checks used. Nothing else - no biography, no quests,
-- no collections. This is not Dossier.
local function FlagLines(flags)
    if #flags == 0 then
        return { "No flags. All five checks pass." }
    end

    local lines = {}
    for _, flag in ipairs(flags) do
        lines[#lines + 1] = "- " .. tostring(flag.text)
    end
    return lines
end

function ns.BuildExport(result, inputs)
    local details = result.details or {}
    local lines = {}

    lines[#lines + 1] = "Dossier Hardcore " .. tostring(ns.VERSION or "?")
    lines[#lines + 1] = string.format("Character: %s (Level %s %s)",
        tostring(inputs.name or "Unknown"),
        tostring(inputs.level or "?"),
        tostring(inputs.class or "Unknown"))
    lines[#lines + 1] = "Exported: " .. tostring(inputs.timestamp or "unknown time")
    lines[#lines + 1] = ""
    lines[#lines + 1] = ns.QUESTION
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Verdict: " .. tostring(result.verdict)

    for _, line in ipairs(FlagLines(result.flags or {})) do
        lines[#lines + 1] = line
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== Gear =="
    lines[#lines + 1] = string.format("Equipped average item level %.1f across %d counted slots.",
        tonumber(details.gearAverage) or 0, tonumber(details.gearCountedSlots) or 0)
    if details.gearWorstSlot ~= nil then
        lines[#lines + 1] = string.format("Worst slot: %s (%d behind level %d).",
            tostring(details.gearWorstSlot),
            tonumber(details.gearWorstLag) or 0, tonumber(inputs.level) or 0)
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== Zone =="
    lines[#lines + 1] = string.format("Zone: %s. Character level: %s. Range: %s.",
        tostring(details.zone or "unknown"),
        tostring(inputs.level or "?"),
        (details.zoneMin ~= nil and details.zoneMax ~= nil)
            and string.format("%d-%d", details.zoneMin, details.zoneMax)
            or "unknown")
    if details.zoneNote ~= nil then
        lines[#lines + 1] = tostring(details.zoneNote)
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== Consumables =="
    local counts = details.consumables or {}
    lines[#lines + 1] = string.format("Health potions: %d. Bandages: %d. Food: %d. Water/drink: %d.",
        tonumber(counts.potion) or 0, tonumber(counts.bandage) or 0,
        tonumber(counts.food) or 0, tonumber(counts.water) or 0)

    -- WP-G (sanctioned change): the check compares the current level
    -- band's targets, so the evidence line cites your band's targets.
    -- This is the one sanctioned delta inside the original block.
    if type(ns.BandForLevel) == "function" and inputs.level ~= nil then
        local band = ns.BandForLevel(inputs.level)

        if band ~= nil then
            lines[#lines + 1] = string.format(
                "Targets for levels %d-%d: %d potions, %d bandages, %d food, %d water (water for mana classes).",
                tonumber(band.min) or 0, tonumber(band.max) or 0,
                tonumber(band.potion) or 0, tonumber(band.bandage) or 0,
                tonumber(band.food) or 0, tonumber(band.water) or 0)
        end
    end

    if details.waterSkipped ~= nil then
        lines[#lines + 1] = "Water check skipped (" .. tostring(details.waterSkipped) .. ")."
    end

    -- 2.3: pet, ammo, shard, and hearthstone evidence rides the tab
    -- report and the flag list, never these lines: hand-built inputs
    -- that predate a check must leave the frozen export byte-identical.
    -- The one new export line is the talent-count route, and only when
    -- the run actually resolved it.
    lines[#lines + 1] = ""
    lines[#lines + 1] = "== Talents =="
    if details.unspent == nil then
        lines[#lines + 1] = "Unspent talent points: unreadable - no talent verdict."
    elseif type(details.talentSource) == "string"
        and (details.talentSource == "client" or details.talentSource == "derived")
    then
        local route = details.talentSource == "client"
            and "client API" or "level and spent trees"
        lines[#lines + 1] = string.format("Unspent talent points: %d (%s).",
            details.unspent, route)
    else
        lines[#lines + 1] = string.format("Unspent talent points: %d.", details.unspent)
    end
    if details.talentNote ~= nil then
        lines[#lines + 1] = tostring(details.talentNote)
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== Durability =="
    if details.lowestDurabilitySlot ~= nil and details.lowestDurabilityPct ~= nil then
        lines[#lines + 1] = string.format("Lowest equipped durability: %s at %d%%.",
            tostring(details.lowestDurabilitySlot),
            math.floor(details.lowestDurabilityPct * 100))
    else
        lines[#lines + 1] = "No durability-bearing gear found."
    end

    -- WP-F: everything below appends after the original block, and only
    -- when the data exists. Omitted sections leave no trace.
    if type(ns.AppendExportHistory) == "function" then
        local extra = ns.AppendExportHistory(result, inputs)

        if type(extra) == "table" and #extra > 0 then
            lines[#lines + 1] = ""

            for _, line in ipairs(extra) do
                lines[#lines + 1] = line
            end
        end
    end

    return table.concat(lines, "\n")
end

-- New sections for WP-D (Long Life), WP-C (Close Calls), WP-A (Fallen),
-- WP-B (Guardian state), and WP-H (Danger Ledger). Each appears only
-- when its data exists; otherwise the export ends above, exactly as
-- 1.x wrote it.
function ns.AppendExportHistory(result, inputs)
    local lines = {}
    local function blank()
        if #lines > 0 then
            lines[#lines + 1] = ""
        end
    end

    if type(ns.LongLifeState) == "function" then
        local state = ns.LongLifeState()
        local total = tonumber(state.totalAliveSec) or 0
        local hasLevels = type(state.levelTimes) == "table" and next(state.levelTimes) ~= nil

        if total > 0 or hasLevels then
            blank()
            lines[#lines + 1] = "== Long Life =="
            lines[#lines + 1] = "Time alive banked: " .. tostring(
                (type(ns.FormatDuration) == "function" and ns.FormatDuration(total))
                or (tostring(total) .. "s"))

            if hasLevels then
                local levels = {}

                for level in pairs(state.levelTimes) do
                    levels[#levels + 1] = level
                end

                table.sort(levels, function(a, b) return tonumber(a) < tonumber(b) end)
                lines[#lines + 1] = "Levels reached with timestamps: " .. table.concat(levels, ", ") .. "."
            end

            if type(state.milestones) == "table" then
                local reached = {}

                for _, milestone in ipairs(ns.LONG_LIFE_MILESTONES or {}) do
                    if state.milestones[tostring(milestone)] ~= nil then
                        reached[#reached + 1] = tostring(milestone)
                    end
                end

                if #reached > 0 then
                    lines[#lines + 1] = "Milestones banked (time alive at each): "
                        .. table.concat(reached, ", ") .. "."
                end
            end
        end
    end

    if type(ns.GetCloseCalls) == "function" then
        local calls = ns.GetCloseCalls()

        if #calls > 0 then
            blank()
            lines[#lines + 1] = "== Close Calls (" .. tostring(#calls) .. ") =="

            for i = math.max(1, #calls - 2), #calls do
                local formatted = type(ns.FormatCloseCallCompact) == "function"
                    and ns.FormatCloseCallCompact(calls[i]) or nil

                lines[#lines + 1] = "- " .. tostring(formatted or "?")
            end
        end
    end

    if type(ns.GetFallen) == "function" then
        local fallen = ns.GetFallen()

        if #fallen > 0 then
            blank()
            lines[#lines + 1] = "== The Fallen (" .. tostring(#fallen) .. ") =="

            for _, entry in ipairs(fallen) do
                local formatted = type(ns.FormatFallenCompact) == "function"
                    and ns.FormatFallenCompact(entry) or nil

                lines[#lines + 1] = "- " .. tostring(formatted or "?")
            end
        end
    end

    if type(ns.GuardianWanted) == "function" then
        local wanted = ns.GuardianWanted()
        local active = type(ns.GuardianActiveFlags) == "function"
            and ns.GuardianActiveFlags() or {}

        if wanted ~= true or #active > 0 then
            blank()
            lines[#lines + 1] = "== Guardian =="

            if wanted ~= true then
                lines[#lines + 1] = "Guardian: off - no warnings will print."
            else
                lines[#lines + 1] = "Guardian: on, " .. tostring(#active)
                    .. " active warning(s) from the last evaluation:"
            end

            for _, text in ipairs(active) do
                lines[#lines + 1] = "- " .. tostring(text)
            end
        end
    end

    if type(ns.DangerSummaryText) == "function" then
        local dangerLines = ns.DangerSummaryText(5)

        if #dangerLines > 0 then
            blank()
            lines[#lines + 1] = "== Danger Ledger =="

            for _, line in ipairs(dangerLines) do
                lines[#lines + 1] = "- " .. tostring(line)
            end
        end
    end

    return lines
end
