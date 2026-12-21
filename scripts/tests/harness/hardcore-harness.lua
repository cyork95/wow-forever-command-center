-- Dossier Hardcore check fixtures. Drives the pure check logic
-- (NS.Evaluate) and the export builder with canned inputs.
HARNESS_FAILED = 0

local passed = 0

local function say(ok, message)
    if ok then
        passed = passed + 1
        print("ok - " .. message)
    else
        HARNESS_FAILED = HARNESS_FAILED + 1
        print("FAIL - " .. message)
    end
end

local SLOT_LABELS = {
    "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard",
    "Wrist", "Hands", "Waist", "Legs", "Feet", "Finger 1", "Finger 2",
    "Trinket 1", "Trinket 2", "Main Hand", "Off Hand",
}

local function goodItem(ilvl)
    return { itemLevel = ilvl, equipLoc = "INVTYPE_WEAPON", durabilityCurrent = 100, durabilityMax = 100 }
end

local function gearFixture(ilvl, overrides)
    overrides = overrides or {}
    local slots = {}
    for _, label in ipairs(SLOT_LABELS) do
        local slot = { label = label, item = nil }
        if label ~= "Shirt" and label ~= "Tabard" then
            slot.item = goodItem(ilvl)
        end
        if overrides[label] ~= nil then
            if overrides[label] == false then
                slot.item = nil
            else
                slot.item = overrides[label]
            end
        end
        slots[#slots + 1] = slot
    end
    return slots
end

local function bagsFixture(potion, bandage, food, water)
    return { [929] = potion, [1251] = bandage, [4540] = food, [15954] = water }
end

local function baseInputs(overrides)
    local inputs = {
        name = "Hardcorin",
        realm = "Forever",
        level = 24,
        class = "Hunter",
        timestamp = "2026-12-21 12:00",
        gearSlots = gearFixture(22),
        zone = "Redridge Mountains",
        bags = bagsFixture(5, 8, 10, 6),
        unspent = 0,
    }
    if overrides ~= nil then
        for key, value in pairs(overrides) do
            inputs[key] = value
        end
    end
    return inputs
end

local function flagText(result)
    local out = {}
    for _, flag in ipairs(result.flags) do
        out[#out + 1] = flag.text
    end
    return table.concat(out, " | ")
end

-- 1. All good: READY, no flags.
do
    local result = NS.Evaluate(baseInputs())
    say(result.verdict == "READY", "all-good character is READY")
    say(#result.flags == 0, "all-good character raises no flags")
end

-- 2. Undergeared: average lag plus worst slot, worst first.
do
    local slots = gearFixture(15, { Feet = false })
    local result = NS.Evaluate(baseInputs({ level = 30, gearSlots = slots }))
    say(result.verdict == "FIX BEFORE CONTINUING", "undergeared character must fix")
    say(#result.flags >= 2, "undergeared raises average and worst-slot flags")
    say(string.find(result.flags[1].text, "Feet is empty", 1, true) ~= nil,
        "worst flag first: the empty slot leads")
end

-- 3. Too low for the zone.
do
    local slots = gearFixture(19)
    local result = NS.Evaluate(baseInputs({
        level = 20, gearSlots = slots, zone = "Stranglethorn Vale",
    }))
    say(result.verdict == "FIX BEFORE CONTINUING", "too-low character must fix")
    say(string.find(flagText(result), "below the minimum", 1, true) ~= nil,
        "low zone flags below-minimum")
end

-- 4. Empty bags: all four consumable flags for a mana class.
do
    local result = NS.Evaluate(baseInputs({
        class = "Shaman", bags = bagsFixture(0, 2, 3, 0),
    }))
    say(result.verdict == "FIX BEFORE CONTINUING", "empty bags must fix")
    local text = flagText(result)
    say(string.find(text, "Health potions: 0", 1, true) ~= nil, "empty bags flag potions")
    say(string.find(text, "Bandages: 2", 1, true) ~= nil, "empty bags flag bandages")
    say(string.find(text, "Food: 3", 1, true) ~= nil, "empty bags flag food")
    say(string.find(text, "Water/drink: 0", 1, true) ~= nil, "empty bags flag water")
end

-- 5. Unspent talent points flag; unreadable means no verdict, never a flag.
do
    local flagged = NS.Evaluate(baseInputs({ unspent = 3 }))
    say(flagged.verdict == "FIX BEFORE CONTINUING", "banked points must fix")
    say(string.find(flagText(flagged), "Unspent talent points: 3", 1, true) ~= nil,
        "unspent count is named")
    local unknownInputs = baseInputs()
    unknownInputs.unspent = nil
    local unknown = NS.Evaluate(unknownInputs)
    local text = flagText(unknown)
    say(string.find(text, "Unspent", 1, true) == nil, "unreadable points raise no flag")
    say(unknown.details.talentNote ~= nil, "unreadable points record a note")
end

-- 6. Broken item leads in stronger wording; worn gear also flags.
do
    local slots = gearFixture(22, {
        ["Main Hand"] = { itemLevel = 22, equipLoc = "INVTYPE_WEAPON", durabilityCurrent = 0, durabilityMax = 100 },
        Feet = { itemLevel = 22, equipLoc = "INVTYPE_FEET", durabilityCurrent = 15, durabilityMax = 100 },
    })
    local result = NS.Evaluate(baseInputs({ gearSlots = slots }))
    say(result.verdict == "FIX BEFORE CONTINUING", "broken gear must fix")
    say(string.find(result.flags[1].text, "is broken (0 durability)", 1, true) ~= nil,
        "broken item leads in stronger wording")
    say(string.find(flagText(result), "Feet durability is at 15%", 1, true) ~= nil,
        "worn gear flags below 20%")
end

-- 7. Unknown zone: no verdict, never a guess.
do
    local result = NS.Evaluate(baseInputs({ zone = "The Twilight Zone" }))
    say(result.verdict == "READY", "unknown zone raises no zone flag")
    say(result.details.zoneNote ~= nil, "unknown zone records a note")
end

-- 8. Thin margin at the bottom of a range flags.
do
    local result = NS.Evaluate(baseInputs({ level = 16, gearSlots = gearFixture(15) }))
    say(string.find(flagText(result), "thin", 1, true) ~= nil, "thin zone margin flags")
end

-- 9. Water is for mana classes only.
do
    local result = NS.Evaluate(baseInputs({ class = "Warrior", bags = bagsFixture(5, 8, 10, 0) }))
    say(string.find(flagText(result), "Water", 1, true) == nil, "warrior with no water raises no flag")
    say(result.details.waterSkipped ~= nil, "skipped water records why")
end

-- 10. Two-hander means no off hand to fill; shirt and tabard never count.
do
    local slots = gearFixture(22, {
        ["Main Hand"] = { itemLevel = 22, equipLoc = "INVTYPE_2HWEAPON", durabilityCurrent = 100, durabilityMax = 100 },
        ["Off Hand"] = false,
    })
    local result = NS.Evaluate(baseInputs({ gearSlots = slots }))
    say(string.find(flagText(result), "Off Hand", 1, true) == nil,
        "empty off hand with a two-hander raises no flag")
    say(result.details.gearCountedSlots == 15, "shirt, tabard, and 2H off hand stay out of the average")
end

-- 11. Capitals pass.
do
    local result = NS.Evaluate(baseInputs({ level = 5, gearSlots = gearFixture(5), zone = "Stormwind City" }))
    say(string.find(flagText(result), "expects level", 1, true) == nil, "capitals pass without a range check")
end

-- 12. Export carries the question and the verdict verbatim.
do
    local good = NS.Evaluate(baseInputs())
    local goodText = NS.BuildExport(good, baseInputs())
    say(string.find(goodText, NS.QUESTION, 1, true) ~= nil, "export prints the question verbatim")
    say(string.find(goodText, "Verdict: READY", 1, true) ~= nil, "clean export prints Verdict: READY")
    local bad = NS.Evaluate(baseInputs({ unspent = 2 }))
    local badText = NS.BuildExport(bad, baseInputs({ unspent = 2 }))
    say(string.find(badText, "Verdict: FIX BEFORE CONTINUING", 1, true) ~= nil,
        "flagged export prints Verdict: FIX BEFORE CONTINUING")
    say(string.find(badText, "Unspent talent points: 2", 1, true) ~= nil,
        "flagged export carries the flag list")
    say(string.find(badText, "== Gear ==", 1, true) ~= nil
        and string.find(badText, "== Durability ==", 1, true) ~= nil,
        "export carries one evidence section per check")
end

-- 13. Without Dossier loaded the addon disables cleanly.
do
    say(NS:IsEnabled() == false, "hardcore disables cleanly with no Dossier global")
    local inputs, reason = NS.CollectInputs()
    say(inputs == nil and reason ~= nil, "collection refuses without Dossier: " .. tostring(reason))
    say(SlashCmdList["DHARDCORE"] == nil, "no slash registered while disabled")
end

print("passed: " .. tostring(passed))
