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
    if details.waterSkipped ~= nil then
        lines[#lines + 1] = "Water check skipped (" .. tostring(details.waterSkipped) .. ")."
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== Talents =="
    if details.unspent == nil then
        lines[#lines + 1] = "Unspent talent points: unreadable - no talent verdict."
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

    return table.concat(lines, "\n")
end
