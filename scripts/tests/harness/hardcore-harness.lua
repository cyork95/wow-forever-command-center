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
        -- 2.3: the four new check inputs ride every canned fixture.
        -- Bread (4540) feeds the Bread-diet pet; ammo, shards, and the
        -- hearthstone are all carried, so the all-good shape stays
        -- READY and the frozen golden holds.
        pet = { status = "out", name = "Paws", diet = "Bread" },
        ammo = 200,
        shards = 1,
        hearthstone = true,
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

-- 9b. (2.3) New consumables vetoes: pet food, ammo, shards,
-- hearthstone. Every veto flips the verdict; readable abundance
-- passes with its count on record.
do
    local hungry = NS.Evaluate(baseInputs({
        pet = { status = "out", name = "Paws", diet = "Meat" },
    }))
    say(hungry.verdict == "FIX BEFORE CONTINUING", "hungry hunter pet vetoes")
    say(string.find(flagText(hungry), "No pet food", 1, true) ~= nil,
        "pet food veto names the diet")
    local fed = NS.Evaluate(baseInputs())
    say(fed.verdict == "READY", "fed hunter pet passes")
    say(fed.details.petFood == 10, "pet food counts the diet stack")
    local fishy = NS.Evaluate(baseInputs({
        pet = { status = "out", name = "Fins", diet = "Fish" },
    }))
    say(fishy.verdict == "READY", "unmapped diet never vetoes")
    say(fishy.details.petFood == nil and fishy.details.petNote ~= nil,
        "unmapped diet reports by name")
    local ranged = gearFixture(22, {
        ["Main Hand"] = { itemLevel = 22, equipLoc = "INVTYPE_RANGED", durabilityCurrent = 100, durabilityMax = 100 },
    })
    local dry = NS.Evaluate(baseInputs({ gearSlots = ranged, ammo = 0 }))
    say(dry.verdict == "FIX BEFORE CONTINUING", "empty ammo slot vetoes")
    say(string.find(flagText(dry), "ammunition", 1, true) ~= nil,
        "ammo veto names the slot")
    local melee = NS.Evaluate(baseInputs({ ammo = 0 }))
    say(melee.verdict == "READY", "melee hunter skips the ammo verdict")
    local shardless = NS.Evaluate(baseInputs({ class = "Warlock", shards = 0 }))
    say(shardless.verdict == "FIX BEFORE CONTINUING", "shardless warlock vetoes")
    local stocked = NS.Evaluate(baseInputs({ class = "Warlock", shards = 2 }))
    say(stocked.verdict == "READY" and stocked.details.shards == 2,
        "shards count for warlocks")
    local homeless = NS.Evaluate(baseInputs({ hearthstone = false }))
    say(homeless.verdict == "FIX BEFORE CONTINUING", "missing hearthstone vetoes")
end

-- 9b. (2.3.1) The three route-backed additions: bag space vetoes on a
-- genuine zero, the hearthstone cooldown warns without vetoing, and a
-- hunter with no ranged weapon vetoes. Missing fields predate the
-- checks and stay silent; the frozen export never changes shape.
do
    local stocked = baseInputs({ freeBagSlots = 6, hasRanged = true,
        hearthstoneCooldownSec = 0 })
    local stockedResult = NS.Evaluate(stocked)
    say(stockedResult.verdict == "READY" and #(stockedResult.warnings or {}) == 0,
        "stocked hunter passes the new checks with no warnings")
    local full = NS.Evaluate(baseInputs({ freeBagSlots = 0 }))
    say(full.verdict == "FIX BEFORE CONTINUING"
        and string.find(flagText(full), "bag slots", 1, true) ~= nil,
        "zero free bag slots vetoes")
    local cooling = NS.Evaluate(baseInputs({ hearthstoneCooldownSec = 900 }))
    say(cooling.verdict == "READY" and #(cooling.warnings or {}) == 1
        and cooling.warnings[1].check == "hearth",
        "hearthstone cooldown warns without vetoing")
    local noRanged = NS.Evaluate(baseInputs({ hasRanged = false }))
    say(noRanged.verdict == "FIX BEFORE CONTINUING"
        and string.find(flagText(noRanged), "ranged weapon", 1, true) ~= nil,
        "hunter with no ranged weapon vetoes")
    local mage = NS.Evaluate(baseInputs({ class = "Mage", hasRanged = false }))
    say(mage.verdict == "READY", "non-hunters skip the ranged verdict")
    -- The pure route helpers behind the checks. Type-guarded so the
    -- stash-back run fails these lines instead of aborting the suite.
    say(type(NS.FreeBagSlots) == "function"
        and NS.FreeBagSlots({ { numSlots = 16, usedSlots = 10 },
            { numSlots = 6, usedSlots = 6 } }) == 6,
        "free slots sum numSlots minus usedSlots")
    say(type(NS.FreeBagSlots) == "function" and NS.FreeBagSlots(nil) == nil,
        "unreadable sections stay silent")
    say(type(NS.HasRangedEquipped) == "function"
        and NS.HasRangedEquipped({ { label = "Ranged",
            item = { equipLoc = "INVTYPE_RANGED" } } }) == true,
        "ranged slot reads through the equip location")
    say(type(NS.HasRangedEquipped) == "function"
        and NS.HasRangedEquipped({ { label = "Main Hand",
            item = { equipLoc = "INVTYPE_WEAPON" } } }) == false,
        "no ranged slot reads as absent, never as unreadable")
    say(type(NS.HasRangedEquipped) == "function"
        and NS.HasRangedEquipped({ { label = "Ranged",
            item = { equipLoc = "INVTYPE_THROWN" } } }) == true,
        "thrown weapons ride the ranged slot")
end

-- 9d. (2.3.5 H3, Step-0 pinned): slot-scoped ranged row. Core 5.1.8
-- never collects a ranged slot, so in the client the gear scan is
-- always empty; the slot verdict comes from the client instead.
-- Slotless classes carry no ranged model (absent, not Not checked)
-- and the verdict ignores them; a slot with nothing equipped vetoes
-- only hunters. Each proof below fails on the pre-fix tree.
do
    local function modelById(result, id)
        local models = NS.RowModel(result)
        if type(models) ~= "table" then
            return nil, 0
        end
        local found = nil
        for _, model in ipairs(models) do
            if type(model) == "table" and model.id == id then
                found = model
            end
        end
        return found, #models
    end
    local slotless = NS.Evaluate(baseInputs({ class = "Rogue",
        rangedSlot = false, hasRanged = false }))
    say(slotless.verdict == "READY", "slotless rogue ignores the ranged slot")
    say(slotless.details ~= nil and slotless.details.rangedSlot == false,
        "slot verdict rides the details")
    local noRangedModel, modelCount = modelById(slotless, "ranged")
    say(noRangedModel == nil and modelCount == 7,
        "slotless check carries no ranged model (" .. tostring(modelCount) .. "/7)")
    local slotHunter = NS.Evaluate(baseInputs({ rangedSlot = false,
        hasRanged = false }))
    say(slotHunter.verdict == "READY"
        and string.find(flagText(slotHunter), "ranged weapon", 1, true) == nil,
        "slotless hunter carries no ranged veto either")
    local spareRogue = NS.Evaluate(baseInputs({ class = "Rogue",
        rangedSlot = true, hasRanged = false }))
    say(spareRogue.verdict == "READY", "unfilled slot vetoes no non-hunter")
    local spareModel = modelById(spareRogue, "ranged")
    say(type(spareModel) == "table" and spareModel.state == "pass"
        and string.find(tostring(spareModel.reason), "optional loadout", 1, true) ~= nil,
        "unfilled slot passes non-hunters with the optional note")
    local armedRogue = NS.Evaluate(baseInputs({ class = "Rogue",
        rangedSlot = true, hasRanged = true }))
    local armedModel = modelById(armedRogue, "ranged")
    say(type(armedModel) == "table" and armedModel.state == "pass"
        and string.find(tostring(armedModel.reason), "Ranged weapon equipped", 1, true) ~= nil,
        "equipped slot passes non-hunters like hunters")
    local bareHunter = NS.Evaluate(baseInputs({ rangedSlot = true,
        hasRanged = false }))
    local bareModel = modelById(bareHunter, "ranged")
    say(bareHunter.verdict == "FIX BEFORE CONTINUING"
        and type(bareModel) == "table" and bareModel.state == "flag",
        "unfilled slot still vetoes hunters")
end

-- 9c. (2.3) Unspent points quote their route: client API, derived
-- from level and spent trees, or unreadable. The tier rides the
-- details and the export alike.
do
    local derived = NS.Evaluate(baseInputs({ unspent = 2, unspentSource = "derived" }))
    say(derived.details.talentSource == "derived", "talent tier rides the details")
    local derivedText = NS.BuildExport(derived, baseInputs({ unspent = 2, unspentSource = "derived" }))
    say(string.find(derivedText, "Unspent talent points: 2 (level and spent trees).", 1, true) ~= nil,
        "export quotes the derived route")
    local cliented = NS.Evaluate(baseInputs({ unspent = 1, unspentSource = "client" }))
    local clientText = NS.BuildExport(cliented, baseInputs({ unspent = 1, unspentSource = "client" }))
    say(string.find(clientText, "Unspent talent points: 1 (client API).", 1, true) ~= nil,
        "export quotes the client route")
    local unsourced = NS.BuildExport(
        NS.Evaluate(baseInputs({ unspent = 2 })),
        baseInputs({ unspent = 2 }))
    say(string.find(unsourced, "Unspent talent points: 2.", 1, true) ~= nil
        and string.find(unsourced, "Unspent talent points: 2 %(", 1, true) == nil,
        "pre-tier inputs read exactly as 2.2")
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
    -- 2.3.3 (H3, updated line): trinkets sit out too.
    say(result.details.gearCountedSlots == 13, "shirt, tabard, trinkets, and 2H off hand stay out of the average")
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
    -- 12b. Frozen export: the original block stays byte-identical for the
    -- all-good fixture (plus the one sanctioned WP-G targets line).
    -- Any drift in 1.x wording fails here, not in a screenshot.
    local golden = table.concat({
        "Dossier Hardcore 2.4.0",
        "Character: Hardcorin (Level 24 Hunter)",
        "Exported: 2026-12-21 12:00",
        "",
        "Am I in a good state to keep going with Hardcore, or do I need to fix something?",
        "",
        "Verdict: READY",
        "No flags. All five checks pass.",
        "",
        "== Gear ==",
        "Equipped average item level 22.0 across 14 counted slots.",
        "Worst slot: Head (2 behind level 24).",
        "",
        "== Zone ==",
        "Zone: Redridge Mountains. Character level: 24. Range: 15-25.",
        "Redridge Mountains expects level 15-25; level 24 is inside the range.",
        "",
        "== Consumables ==",
        "Health potions: 5. Bandages: 8. Food: 10. Water/drink: 6.",
        "Targets for levels 20-29: 3 potions, 5 bandages, 5 food, 5 water (water for mana classes).",
        "",
        "== Talents ==",
        "Unspent talent points: 0.",
        "",
        "== Durability ==",
        "Lowest equipped durability: Head at 100%.",
    }, "\n")
    say(goodText == golden, "frozen export block is byte-identical")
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

-- 14+. Variant registration through Core's platform (fake Core).
local registeredSpec = nil
local registerCalls = 0
local exportShown = nil
local tabShown = nil
local createdButtons = {}
local createdFrames = {}
local createdToggles = {}

local function stubWidget(extra)
    local w = extra or {}
    w.SetText = function(self, v)
        self._text = v
    end
    w.GetText = function(self)
        return self._text
    end
    w.SetPoint = function(self, point, relativeTo, relativePoint, x, y)
        self._points = self._points or {}
        self._points[#self._points + 1] = point
        self._anchors = self._anchors or {}
        self._anchors[#self._anchors + 1] = {
            point = point,
            relativeTo = relativeTo,
            relativePoint = relativePoint,
            x = x,
            y = y,
        }
    end
    w.GetPoint = function(self, index)
        local list = self._anchors
        local entry = type(list) == "table" and list[tonumber(index) or 1] or nil
        if type(entry) ~= "table" then
            return nil
        end
        return entry.point, entry.relativeTo, entry.relativePoint, entry.x, entry.y
    end
    w.GetParent = function(self)
        return self._parent
    end
    w.SetWordWrap = function()
    end
    w.SetFontObject = function()
    end
    w.SetHeight = function(self, h)
        self._h = h
    end
    w.SetSize = function(self, width, height)
        self._w = width
        self._h = height
    end
    w.SetJustifyH = function(self, v)
        self._justifyH = v
    end
    w.SetJustifyV = function(self, v)
        self._justifyV = v
    end
    w.GetJustifyH = function(self)
        return self._justifyH
    end
    w.GetJustifyV = function(self)
        return self._justifyV
    end
    -- 2.3.1: the client resolves two-point sizing, so the stub does
    -- too. An explicit width wins; otherwise opposite corners pinned
    -- to the same relative size the frame (the width mechanism Step 0
    -- names); a single-anchored text falls back to a string estimate.
    local function anchorPairSpan(self, wantWidth)
        local anchors = self._anchors
        if type(anchors) ~= "table" then
            return nil
        end
        local loPoint, loRelPoint, loOff
        local hiPoint, hiRelPoint, hiOff
        local first = anchors[1]
        if type(first) ~= "table" then
            return nil
        end
        local rel = first.relativeTo
        if type(rel) ~= "table" then
            return nil
        end
        for _, entry in ipairs(anchors) do
            if type(entry) == "table" and entry.relativeTo == rel then
                local isLo, isHi
                if wantWidth then
                    isLo = entry.point == "TOPLEFT" or entry.point == "BOTTOMLEFT"
                        or entry.point == "LEFT"
                    isHi = entry.point == "TOPRIGHT" or entry.point == "BOTTOMRIGHT"
                        or entry.point == "RIGHT"
                else
                    isLo = entry.point == "TOPLEFT" or entry.point == "TOPRIGHT"
                        or entry.point == "TOP"
                    isHi = entry.point == "BOTTOMLEFT" or entry.point == "BOTTOMRIGHT"
                        or entry.point == "BOTTOM"
                end
                if isLo and loPoint == nil then
                    loPoint, loRelPoint, loOff = entry.point, entry.relativePoint,
                        wantWidth and entry.x or entry.y
                elseif isHi and hiPoint == nil then
                    hiPoint, hiRelPoint, hiOff = entry.point, entry.relativePoint,
                        wantWidth and entry.x or entry.y
                end
            end
        end
        if loPoint == nil or hiPoint == nil then
            return nil
        end
        local relSize = nil
        if wantWidth and type(rel.GetWidth) == "function" then
            local ok, value = pcall(rel.GetWidth, rel)
            if ok and tonumber(value) ~= nil then
                relSize = tonumber(value)
            end
        elseif not wantWidth and type(rel.GetHeight) == "function" then
            local ok, value = pcall(rel.GetHeight, rel)
            if ok and tonumber(value) ~= nil then
                relSize = tonumber(value)
            end
        end
        if relSize == nil then
            return nil
        end
        -- The HC convention pins low corners to the relative's left
        -- (or top) corner and high corners to its right (or bottom)
        -- corner; anything else is not a sizing span. Width spans
        -- right minus left; height spans in the negative-down y
        -- convention, hence the mirror.
        local loOk = loRelPoint == "TOPLEFT" or loRelPoint == "BOTTOMLEFT"
            or loRelPoint == "LEFT" or (not wantWidth and loRelPoint == "TOP")
        local hiOk = hiRelPoint == "TOPRIGHT" or hiRelPoint == "BOTTOMRIGHT"
            or hiRelPoint == "RIGHT" or (not wantWidth and hiRelPoint == "BOTTOM")
        if not loOk or not hiOk then
            return nil
        end
        if wantWidth then
            return relSize + (tonumber(hiOff) or 0) - (tonumber(loOff) or 0)
        end
        return relSize + (tonumber(loOff) or 0) - (tonumber(hiOff) or 0)
    end
    w.GetWidth = function(self)
        if tonumber(self._w) ~= nil then
            return self._w
        end
        local span = anchorPairSpan(self, true)
        if span ~= nil then
            return span
        end
        if type(self._text) == "string" and self._text ~= "" then
            return #self._text * 7
        end
        return nil
    end
    w.GetHeight = function(self)
        if tonumber(self._h) ~= nil then
            return self._h
        end
        local span = anchorPairSpan(self, false)
        if span ~= nil then
            return span
        end
        if type(self._text) == "string" then
            -- A blank line still occupies one row, in the client and here.
            local lineHeight = (self._template == "GameFontNormal") and 18 or 14
            local rows = 0
            for segment in string.gmatch(self._text .. "\n", "([^\n]*)\n") do
                rows = rows + math.max(1, math.ceil(#segment / 72))
            end
            if rows > 0 then
                return rows * lineHeight
            end
        end
        return nil
    end
    w.GetVerticalScrollRange = function(self)
        local child = self._scrollChild
        if type(child) ~= "table" or type(child.GetHeight) ~= "function" then
            return 0
        end
        local okC, childH = pcall(child.GetHeight, child)
        local okS, selfH = pcall(self.GetHeight, self)
        if not okC or not okS or tonumber(childH) == nil or tonumber(selfH) == nil then
            return 0
        end
        return math.max(0, tonumber(childH) - tonumber(selfH))
    end
    -- Textures: the stub records the path and anchors, sizes like any
    -- frame, so icon and banner asserts read real geometry.
    w.CreateTexture = function(self, name, layer)
        local t = stubWidget({ _textureName = name, _textureLayer = layer })
        t._parent = self
        t.SetTexture = function(texSelf, path)
            texSelf._path = path
        end
        -- 2.3.3 (H2): record solid colors so the banner asserts read
        -- the exact values the renderer passes to the client.
        t.SetColorTexture = function(texSelf, r, g, b, a)
            texSelf._color = { r, g, b, a }
        end
        return t
    end
    w.SetTexture = function(self, path)
        self._path = path
    end
    w.SetColorTexture = function(self, r, g, b, a)
        self._color = { r, g, b, a }
    end
    w.ClearAllPoints = function(self)
        self._anchors = nil
        self._points = nil
    end
    w.SetFocus = function(self)
        self._focused = true
    end
    w.HighlightText = function(self)
        self._highlighted = true
    end
    -- SetWidth was a dead write (kept _width where GetWidth reads _w).
    -- 2.3.1 makes it real; _width stays for any reader of the old field.
    local baseSetWidth = w.SetWidth
    w.SetWidth = function(self, v)
        self._w = v
        baseSetWidth(self, v)
    end
    w.Hide = function(self)
        self._hidden = true
    end
    w.Show = function(self)
        self._hidden = false
    end
    w.HookScript = function(self, ev, fn)
        self._hooks = self._hooks or {}
        self._hooks[ev] = fn
    end
    -- Every client widget has SetScript; the text stub was missing it.
    w.SetScript = function(self, ev, fn)
        self._scripts = self._scripts or {}
        self._scripts[ev] = fn
    end
    w.GetScript = function(self, ev)
        return self._scripts ~= nil and self._scripts[ev] or nil
    end
    w.IsVisible = function()
        return true
    end
    return w
end

CreateFrame = function(frameType, name, parent, template)
    local w = stubWidget({ _frameType = frameType, _template = template })
    w._parent = parent
    w.SetMultiLine = function()
    end
    w.EnableMouse = function()
    end
    w.EnableKeyboard = function()
    end
    -- 2.3.1: store _w like stubWidget so GetWidth resolves the
    -- explicit size; _width stays for any reader of the old field.
    w.SetWidth = function(self, v)
        self._w = v
        self._width = v
    end
    w.SetScript = function(self, ev, fn)
        self._scripts = self._scripts or {}
        self._scripts[ev] = fn
    end
    w.GetScript = function(self, ev)
        return self._scripts ~= nil and self._scripts[ev] or nil
    end
    w.SetScrollChild = function(self, child)
        self._scrollChild = child
    end
    w.EnableMouseWheel = function()
    end
    w._scrollV = 0
    w.GetVerticalScroll = function(self)
        return self._scrollV or 0
    end
    w.SetVerticalScroll = function(self, v)
        self._scrollV = tonumber(v) or 0
    end
    createdFrames[#createdFrames + 1] = w
    return w
end

-- 2.2: content widgets record their parent, so anchor chains and
-- ancestor visibility resolve in-harness the way they do in the
-- client. Buttons also expose _w for GetWidth.
local fakeTheme = {
    -- 2.3.3 (H2): Core's real palette values, so old-code banner
    -- paints (danger/card) record exactly what the client got.
    Color = function(name)
        local palette = {
            panel = { 0.06, 0.08, 0.10 },
            header = { 0.08, 0.11, 0.13 },
            card = { 0.09, 0.12, 0.14 },
            cardHover = { 0.12, 0.16, 0.19 },
            border = { 0.16, 0.34, 0.36 },
            accent = { 0.25, 0.78, 0.82 },
            accentDim = { 0.14, 0.40, 0.43 },
            text = { 0.92, 0.94, 0.95 },
            muted = { 0.58, 0.63, 0.67 },
            disabled = { 0.36, 0.39, 0.42 },
            warning = { 0.95, 0.74, 0.30 },
            amber = { 0.95, 0.74, 0.30 },
            danger = { 0.95, 0.42, 0.36 },
            dark = { 0.04, 0.05, 0.06 },
        }
        local c = palette[name]
        if c ~= nil then
            return c[1], c[2], c[3]
        end
        return nil
    end,
    CreateText = function(parent, template, color)
        local w = stubWidget()
        w._template = template
        if type(parent) == "table" then
            w._parent = parent
        end
        w.IsObjectType = function(self, objectType)
            return objectType == "FontString"
        end
        return w
    end,
    CreateButton = function(parent, label, width, height, style, handler)
        local b = stubWidget({ _label = label, _handler = handler, _width = width, _w = width, _h = height })
        if type(parent) == "table" then
            b._parent = parent
        end
        b.IsObjectType = function(self, objectType)
            return objectType == "Button"
        end
        b.Click = function(self)
            self._handler()
        end
        createdButtons[#createdButtons + 1] = b
        return b
    end,
    CreateToggle = function(parent, label, handler)
        local t = stubWidget({ _label = label, _handler = handler })
        if type(parent) == "table" then
            t._parent = parent
        end
        t.GetChecked = function(self)
            return self._checked == true
        end
        t.SetChecked = function(self, v)
            self._checked = v == true
        end
        createdToggles[#createdToggles + 1] = t
        return t
    end,
    -- 2.3.1: Core's tab treatment (icon chip plus letter fallback).
    -- The stub records the glyph and icon path the page passes.
    CreateTab = function(parent, label, onClick, glyph, iconPath)
        local b = stubWidget({ _label = label, _handler = onClick,
            _glyph = glyph, _icon = iconPath })
        if type(parent) == "table" then
            b._parent = parent
        end
        b.IsObjectType = function(self, objectType)
            return objectType == "Button"
        end
        b.Click = function(self)
            self._handler()
        end
        -- 2.3.2 (H4): record Core's selected-state drive so the
        -- suite can prove the page marks the active type (which is
        -- what re-tints the icon chip readable in the client).
        b.selected = false
        b.SetSelected = function(self, v)
            self._selected = (v == true)
            self.selected = (v == true)
        end
        createdButtons[#createdButtons + 1] = b
        return b
    end,
    CreatePanel = function(parent, background, border, name)
        local p = stubWidget({ _frameType = "Frame", _panelBackground = background,
            _panelBorder = border, _name = name })
        if type(parent) == "table" then
            p._parent = parent
        end
        createdFrames[#createdFrames + 1] = p
        return p
    end,
    TryLoadTexture = function(parent, path, width, height)
        local t = stubWidget({ _path = path, _w = width or 48, _h = height or 48 })
        if type(parent) == "table" then
            t._parent = parent
        end
        t.SetTexture = function()
        end
        return t
    end,
}

local fakeSlots = {
    { slot = "Head", item = { itemLevel = 22, equipLoc = "INVTYPE_HEAD", durabilityCurrent = 100, durabilityMax = 100 } },
    { slot = "Chest", item = { itemLevel = 22, equipLoc = "INVTYPE_CHEST", durabilityCurrent = 100, durabilityMax = 100 } },
    { slot = "Main Hand", item = { itemLevel = 22, equipLoc = "INVTYPE_WEAPON", durabilityCurrent = 100, durabilityMax = 100 } },
    -- 2.3.1: the stocked fixture hunter carries a ranged weapon, so
    -- the new ranged-slot check passes on the all-good run.
    { slot = "Ranged", item = { itemLevel = 22, equipLoc = "INVTYPE_RANGED", durabilityCurrent = 100, durabilityMax = 100 } },
}

-- Controllable collector routes for the 2.1 data fixes. Both default to
-- "no data", which preserves every pre-2.1 fixture exactly.
fakeLocationParent = nil
fakeTalentTrees = {}

local fakeDossier = {
    PLATFORM_API = 1,
    RegisterVariant = function(self, spec)
        registerCalls = registerCalls + 1
        if registerCalls > 1 then
            return false
        end
        registeredSpec = spec
        return true
    end,
    GetModule = function(self, name)
        if name == "Data.Equipment" then
            return { Collect = function()
                return { slots = fakeSlots }
            end }
        end
        if name == "Data.Bags" then
            return { Collect = function()
                return { sections = { { items = {
                    { itemID = 929, count = 5 },
                    { itemID = 1251, count = 8 },
                    { itemID = 4540, count = 10 },
                    { itemID = 15954, count = 6 },
                    { itemID = 6948, count = 1 },
                } } } }
            end }
        end
        if name == "Data.CharacterStats" then
            return { Identity = function()
                return { name = "Hardcorin", realm = "Forever", level = 24, class = "Hunter" }
            end }
        end
        if name == "Data.Location" then
            return { Collect = function()
                return { parentMap = fakeLocationParent }
            end }
        end
        if name == "Data.Talents" then
            return { Collect = function()
                return { trees = fakeTalentTrees }
            end }
        end
        return nil
    end,
    UI = {
        Theme = fakeTheme,
        MainFrame = {
            ShowTab = function(_, tabId)
                tabShown = tabId
            end,
        },
        ExportFrame = {
            ShowText = function(_, text, title)
                exportShown = { text = text, title = title }
                return true
            end,
        },
    },
}

_G.Dossier = fakeDossier
NS:Initialize()

-- 13b. (2.3.5 H3): the client slot route answers through collection.
-- No slot API: unanswerable, old behavior. Slot resolves: the slot
-- verdict rides along; an equipped link wins, and a resolved empty
-- slot is authoritative over the gear scan.
do
    local savedSlotInfo = _G.GetInventorySlotInfo
    local savedItemLink = _G.GetInventoryItemLink
    local collected0 = NS.CollectInputs()
    say(collected0 ~= nil and collected0.rangedSlot == nil,
        "no slot API leaves the slot verdict unanswerable")
    say(collected0 ~= nil and collected0.hasRanged == true,
        "gear scan still finds the collected ranged item")
    _G.GetInventorySlotInfo = function(name)
        if name == "RangedSlot" then
            return 18
        end
        return nil
    end
    _G.GetInventoryItemLink = function(unit, slot)
        if unit == "player" and tonumber(slot) == 18 then
            return "|Hitem:12345|h[Worn Shortbow]|h"
        end
        return nil
    end
    local collected1 = NS.CollectInputs()
    say(collected1 ~= nil and collected1.rangedSlot == true,
        "resolved slot reports the slot exists")
    say(collected1 ~= nil and collected1.hasRanged == true,
        "equipped link reports the weapon equipped")
    _G.GetInventoryItemLink = function(unit, slot)
        return nil
    end
    local collected2 = NS.CollectInputs()
    say(collected2 ~= nil and collected2.rangedSlot == true
        and collected2.hasRanged == false,
        "resolved empty slot reports nothing equipped")
    _G.GetInventorySlotInfo = function(name)
        return nil
    end
    local collected3 = NS.CollectInputs()
    say(collected3 ~= nil and collected3.rangedSlot == false,
        "unresolved slot reports no ranged slot")
    say(collected3 ~= nil and collected3.hasRanged == true,
        "unresolved slot still falls back to the gear scan")
    _G.GetInventorySlotInfo = savedSlotInfo
    _G.GetInventoryItemLink = savedItemLink
end

-- 14. Guard present: registration carries the spec.
say(NS.registered == true, "platform present selects the tab path")
say(registeredSpec ~= nil, "registration reached Core")
say(registeredSpec.id == "hardcore", "spec id is hardcore")
say(registeredSpec.label == "Hardcore", "spec label is rail-short")
say(registeredSpec.order == 2, "spec takes the second family slot")
say(string.find(registeredSpec.icon, "emblem-hardcore.tga", 1, true) ~= nil,
    "spec icon is the addon emblem texture")
say(type(registeredSpec.buildPage) == "function", "spec carries the page builder")
say(type(registeredSpec.buildSettings) == "function", "spec carries the settings builder")
say(type(registeredSpec.homeCard) == "table"
    and type(registeredSpec.homeCard.route) == "function", "spec carries the home card")
say(type(registeredSpec.onSlash) == "function", "spec carries the slash handler")

-- 15. Tab page model: question, verdict, five rows from a fixture run.
local fakePage = stubWidget()
-- Page height matches the client window math: 580 frame minus the 56px
-- header, 14px chrome top and bottom (MainFrame content area).
fakePage._h = 496
registeredSpec.buildPage(fakePage)
local ui = fakePage.HardcoreUI
say(ui ~= nil, "page builder stores its widgets")
say(ui.question ~= nil and ui.question._text == NS.QUESTION, "question prints verbatim")

DossierHardcoreDBChar.lastResult = NS.Evaluate(baseInputs())
NS:RenderTabPage(fakePage)
say(ui.verdict._text == "Verdict: READY", "clean run renders READY")
local rowText = ""
for _, id in ipairs({ "gear", "zone", "consumables", "talents", "durability",
    "bags", "hearth", "ranged" }) do
    -- Missing rows (pre-2.3.1 trees) contribute nothing: their
    -- absence is proven by the per-row probes, not by a crash here.
    local widget = type(ui.rows) == "table" and ui.rows[id] or nil
    if type(widget) == "table" then
        rowText = rowText .. tostring(widget._text) .. "\n"
    end
end
say(string.find(rowText, "Pass:", 1, true) ~= nil, "clean rows read Pass")
say(string.find(rowText, "FLAGGED:", 1, true) == nil, "clean rows raise no flag")

local badInputs = baseInputs({ unspent = 3 })
DossierHardcoreDBChar.lastResult = NS.Evaluate(badInputs)
NS:RenderTabPage(fakePage)
say(ui.verdict._text == "Verdict: FIX BEFORE CONTINUING", "flagged run renders FIX")
local flagged = tostring(ui.rows.talents._text)
say(string.find(flagged, "FLAGGED:", 1, true) ~= nil
    and string.find(flagged, "Unspent talent points: 3", 1, true) ~= nil,
    "talent row names the flag")

-- Empty state: no fake verdict.
DossierHardcoreDBChar.lastResult = nil
NS:RenderTabPage(fakePage)
say(string.find(tostring(ui.verdict._text), "No check has run yet", 1, true) ~= nil,
    "fresh character sees an honest empty state")

-- 1.0 saves (flags without check tags) render verdict plus a rerun note.
local legacy = NS.Evaluate(baseInputs({ unspent = 1 }))
for _, flag in ipairs(legacy.flags) do
    flag.check = nil
end
DossierHardcoreDBChar.lastResult = legacy
NS:RenderTabPage(fakePage)
say(ui.verdict._text == "Verdict: FIX BEFORE CONTINUING", "legacy save keeps its verdict")
say(string.find(tostring(ui.rows.gear._text), "1.0", 1, true) ~= nil,
    "legacy save asks for a fresh run instead of guessing rows")

-- 16. Run + Export buttons use the real paths. The 2.0 prompt builder
-- adds five type buttons and Copy prompt after them (2.3.2: no Update
-- prompt - typing re-assembles live, like Core's builder).
-- 2.1 appends the section nav (two group headers, four section rows).
say(#createdButtons == 13, "tab wires Run check and Export the answer")

-- 16b. The 1.1.1 button fix: fixed-size buttons take TOPLEFT only, so
-- they keep their CreateButton widths (140 / 160) instead of stretching
-- to the anchor's full width. Text rows still take both anchors.
do
    local runButton, exportButton = createdButtons[1], createdButtons[2]
    say(runButton ~= nil and #(runButton._points or {}) == 1
        and runButton._points[1] == "TOPLEFT",
        "Run check pins TOPLEFT only")
    say(exportButton ~= nil and #(exportButton._points or {}) == 1
        and exportButton._points[1] == "TOPLEFT",
        "Export the answer pins TOPLEFT only")
    say(runButton ~= nil and runButton._width == 140,
        "Run check keeps its 140 width")
    say(exportButton ~= nil and exportButton._width == 160,
        "Export the answer keeps its 160 width")
    say(ui.question ~= nil and #(ui.question._points or {}) == 2,
        "text rows still take both anchors")
end
createdButtons[1]:Click()
say(DossierHardcoreDBChar.lastResult ~= nil
    and DossierHardcoreDBChar.lastResult.verdict == "READY",
    "Run check runs the fixture through Core's collectors")
createdButtons[2]:Click()
say(exportShown ~= nil
    and string.find(exportShown.text, "Verdict: READY", 1, true) ~= nil,
    "Export the answer shows the verdict")
say(exportShown ~= nil and string.find(exportShown.title, "2.4.0", 1, true) ~= nil,
    "export window titles the 2.4.0 version")

-- 16c. (2.3.1) The Core-mirrored prompt builder: five full-width
-- type tabs with stock icons in order over a bare wheel scroll, a
-- search box, the question box, and Copy beside the output.
do
    local expected = { "Should I keep going?", "Safest way to level from here", "Gear for survival", "What nearly killed me", "Plan my next session" }
    local labelsOk, pinsOk, iconsOk = true, true, true
    local seenIcons = {}
    for i = 1, 5 do
        local b = createdButtons[2 + i]
        if b == nil or b._label ~= expected[i] then
            labelsOk = false
        end
        local points = b ~= nil and b._points or {}
        if b == nil or #points ~= 2 or points[1] ~= "TOPLEFT" or points[2] ~= "TOPRIGHT" then
            pinsOk = false
        end
        local icon = b ~= nil and b._icon or nil
        if type(icon) ~= "string"
            or string.find(icon, "Interface\\Icons", 1, true) == nil
            or seenIcons[icon] ~= nil
        then
            iconsOk = false
        elseif seenIcons[icon] == nil then
            seenIcons[icon] = true
        end
    end
    say(labelsOk, "prompt builder lists all five types in order")
    say(pinsOk, "type tabs span the full list width")
    say(iconsOk, "type tabs carry five distinct stock icons")
    -- 2.3.2 (H3): the Update prompt button is gone; Copy prompt
    -- moves up to slot 8 and no created button carries that label.
    local noUpdate = true
    for _, b in ipairs(createdButtons) do
        if type(b) == "table" and b._label == "Update prompt" then
            noUpdate = false
        end
    end
    say(noUpdate, "no Update prompt button exists anywhere")
    local copyButton = createdButtons[8]
    say(copyButton ~= nil and copyButton._label == "Copy prompt", "builder has a Copy prompt button")
    say(copyButton ~= nil and copyButton._width == 160, "Copy prompt keeps its 160 width")
    say(copyButton ~= nil and #(copyButton._points or {}) == 1
        and copyButton._points[1] == "TOPLEFT",
        "Copy prompt pins TOPLEFT only")
    -- No slider templates anywhere on the builder page: the type
    -- list and the output both ride bare wheel scrolls.
    local sliders = 0
    for _, f in ipairs(createdFrames) do
        if f._template == "UIPanelScrollFrameTemplate" then
            sliders = sliders + 1
        end
    end
    say(sliders == 0, "builder carries no visible scroll sliders")
end
do
    local searchBox, outputScroll, questionField = nil, nil, nil
    local templateBoxes = 0
    for _, f in ipairs(createdFrames) do
        if f._template == "InputBoxTemplate" then
            templateBoxes = templateBoxes + 1
        elseif f._frameType == "EditBox" and f._template == nil then
            if f._h == 22 and f._w == 230 and searchBox == nil then
                searchBox = f
            elseif (f._h or 0) >= 3 * 22 and questionField == nil then
                questionField = f
            end
        end
        -- The question entry's own scroll also carries a scroll
        -- child now; the output scroll is the one whose child is
        -- not the question field.
        if f._frameType == "ScrollFrame" and f._scrollChild ~= nil
            and f._scrollChild ~= questionField
        then
            outputScroll = f
        end
    end
    say(searchBox ~= nil, "builder search box rides the list width")
    say(searchBox ~= nil and searchBox._h == 22, "search box keeps Core's single-line height")
    -- 2.3.8 (V2): no input template anywhere on the builder; the
    -- search field is chromeless like the graded pane-top reference.
    say(templateBoxes == 0, "builder fields are chromeless (no input template)")
    say(questionField ~= nil and (questionField._h or 0) >= 3 * 22,
        "question field is text-area tall, not a strip")
    -- 2.3.8 (V1): the entry is a scroll child with explicit insets,
    -- the graded reference construction (pre-fix: free-floating panel
    -- child with no scroll). Width is the column minus both insets.
    local entryScroll = nil
    if questionField ~= nil then
        for _, f in ipairs(createdFrames) do
            if f._frameType == "ScrollFrame" and f._scrollChild == questionField then
                entryScroll = f
            end
        end
    end
    say(entryScroll ~= nil, "question field rides a scroll child")
    local scrollInset = nil
    if entryScroll ~= nil and type(entryScroll._anchors) == "table" then
        for _, a in ipairs(entryScroll._anchors) do
            if type(a) == "table" and a.point == "TOPLEFT" then
                scrollInset = tonumber(a.x)
            end
        end
    end
    say(scrollInset ~= nil and scrollInset > 0
        and questionField ~= nil and questionField._w == 230 - 2 * scrollInset,
        "entry scroll has explicit insets (inset " .. tostring(scrollInset) .. ")")
    local cursorScript = questionField ~= nil and type(questionField.GetScript) == "function"
        and questionField:GetScript("OnCursorChanged") or nil
    say(type(cursorScript) == "function", "entry scroll follows the caret")
    -- 2.3.7 (F1): the question field pins its text block top-left,
    -- like Core's fixed intent box (pre-fix records no justification).
    say(questionField ~= nil and questionField._justifyH == "LEFT"
        and questionField._justifyV == "TOP",
        "question field justifies text top-left")
    -- 2.3.7 (F3): the search box top sits below the title's true
    -- bottom (title anchors at -18 plus its line height), not inside
    -- it — pre-fix parks it at -32, inside the title zone.
    local searchTopY = nil
    if searchBox ~= nil and type(searchBox._anchors) == "table" then
        for _, a in ipairs(searchBox._anchors) do
            if type(a) == "table" and a.point == "TOPLEFT" then
                searchTopY = tonumber(a.y)
            end
        end
    end
    say(searchTopY ~= nil and searchTopY <= -40,
        "search box clears the title (top at " .. tostring(searchTopY) .. ")")
    say(outputScroll ~= nil and outputScroll._scrollChild ~= nil,
        "prompt output rides a bare scroll child")
    local wheelOk = false
    for _, f in ipairs(createdFrames) do
        if f._frameType == "ScrollFrame" and type(f._scripts) == "table"
            and type(f._scripts["OnMouseWheel"]) == "function"
        then
            wheelOk = true
        end
    end
    say(wheelOk, "bare scrolls answer the mouse wheel")
end
-- 16d. (2.3.1) The mirrored metrics: list 230, output at 246, Core's
-- row/box/line heights, and the built output panel matching the
-- metrics within 2px. Old code has no metrics and a fixed 180px box.
-- 2.3.6 (H4): three visible type rows and Core's adaptive question
-- box (340 at the default pane, 96 floor), same structure.
do
    local metricsOk = type(NS.BuilderLayoutMetrics) == "function"
    local ours = metricsOk and NS.BuilderLayoutMetrics(576) or nil
    local small = metricsOk and NS.BuilderLayoutMetrics(576, 300) or nil
    say(metricsOk and ours.listWidth == 230 and ours.outputLeft == 246
        and ours.typeRowHeight == 28 and ours.singleLineHeight == 22
        and ours.typeVisibleRows == 3 and ours.typeListHeight == 84,
        "builder metrics mirror Core's layout")
    say(metricsOk and ours.intentBoxHeight == 328
        and ours.leftColumnFits == true,
        "question box is adaptive and fits at the default pane")
    say(metricsOk and small.intentBoxHeight == 96,
        "question box floors at 96 on small panes")
    local panel = type(ui) == "table" and ui.builderOutputPanel or nil
    local builderPanel = type(ui) == "table" and type(ui.sectionPanels) == "table"
        and ui.sectionPanels.builder or nil
    local rootW = type(builderPanel) == "table" and builderPanel.GetWidth ~= nil
        and tonumber(builderPanel:GetWidth()) or nil
    local builtW = type(panel) == "table" and panel.GetWidth ~= nil
        and tonumber(panel:GetWidth()) or nil
    local expectW = (rootW ~= nil) and (rootW - 246) or nil
    say(builtW ~= nil and expectW ~= nil and math.abs(builtW - expectW) <= 2,
        "built output matches the mirrored width (" .. tostring(builtW)
        .. " vs " .. tostring(expectW) .. ")")
end
createdButtons[3]:Click()
say(ui.builderOutput ~= nil
    and string.find(tostring(ui.builderOutput._text), "You are advising", 1, true) ~= nil,
    "type button builds a prompt from real data")
say(ui.builderOutput ~= nil
    and string.find(tostring(ui.builderOutput._text), "Verdict:", 1, true) ~= nil,
    "built prompt carries the check text")
ui.builderEntry._text = "is STV safe at 32?"
createdButtons[4]:Click()
say(string.find(tostring(ui.builderOutput._text), "is STV safe at 32?", 1, true) ~= nil,
    "typed question joins the prompt verbatim")
say(string.find(tostring(ui.builderOutput._text), "Redridge Mountains", 1, true) ~= nil,
    "level route inlines the real zone")
-- 2.3.2 (H3): typing re-assembles live with no Update control. Drive
-- the real OnTextChanged path: set the entry text, fire the script
-- the client fires per keystroke, and the output must carry it.
ui.builderEntry._text = "is Loch Modan safe at 14?"
local entryScript = ui.builderEntry ~= nil and type(ui.builderEntry.GetScript) == "function"
    and ui.builderEntry:GetScript("OnTextChanged") or nil
say(type(entryScript) == "function", "question box wires a live re-assembly script")
if type(entryScript) == "function" then
    entryScript(ui.builderEntry)
end
say(string.find(tostring(ui.builderOutput._text), "is Loch Modan safe at 14?", 1, true) ~= nil,
    "typing re-assembles the prompt without any Update control")
createdButtons[8]:Click()

-- 16d. (2.1) Full-page guide: page-level scroll, no fixed-height
-- guide slot, every raw line rendered, and no watermark under text.
say(ui.pageScroll ~= nil and ui.pageContent ~= nil, "tab content rides a page-level scroll")
say(ui.watermark == nil, "watermark stays off the tab body")
say(ui.guideScroll == nil, "no fixed-height guide slot remains")
say(type(ui.guideRaw) == "table" and #ui.guideRaw > 0
    and type(ui.guideWidgets) == "table" and #ui.guideWidgets == #ui.guideRaw,
    "guide renders every line on the full page")
-- 2.3.5 (H2): the client selftest is gone; the direct lines above
-- carry the same proof, so no quoter remains.
say(ui.builderOutput ~= nil and ui.builderOutput._focused == true,
    "Copy prompt focuses the output like Core's Copy")
say(ui.builderOutput ~= nil and ui.builderOutput._highlighted == true,
    "Copy prompt selects the full prompt like Core's Copy")

-- 16e. (2.1) Section nav: two groups, four sections, one panel
-- visible. Every lookup tolerates a missing structure so pre-fix
-- code fails these lines instead of aborting the suite.
do
    local panels = ui.sectionPanels or {}
    local navGroups = ui.navGroupButtons or {}
    local navRows = ui.navSectionButtons or {}
    local panelCount = 0
    for _ in pairs(panels) do
        panelCount = panelCount + 1
    end
    say(panelCount == 4, "four section pages exist")
    local function shownPanels()
        local count, which = 0, nil
        for id, panel in pairs(panels) do
            if type(panel) == "table" and panel._hidden ~= true then
                count = count + 1
                which = id
            end
        end
        return count, which
    end
    local startCount = shownPanels()
    say(startCount == 1, "exactly one section panel shows")
    -- Group headers toggle both ways: collapse hides the rows, expand brings them back.
    local survival = navGroups.survival
    say(survival ~= nil and string.find(tostring(survival._text or ""), "SURVIVAL", 1, true) ~= nil,
        "survival group header names the group")
    if survival ~= nil then
        survival:Click()
    end
    say(navRows.records ~= nil and navRows.records._hidden == true, "collapsing a group hides its rows")
    say(survival ~= nil and string.find(tostring(survival._text or ""), "+ SURVIVAL", 1, true) ~= nil,
        "collapsed header marks itself shut")
    if survival ~= nil then
        survival:Click()
    end
    say(navRows.records ~= nil and navRows.records._hidden ~= true, "expanding a group shows its rows again")
    -- Selecting a row shows only its panel; selecting inside a closed
    -- group opens the group first. The lone Check row lives in its
    -- own group to prove single-row groups work too.
    if navGroups.check ~= nil then
        navGroups.check:Click()
    end
    if navRows.check ~= nil then
        navRows.check:Click()
    end
    local count0, which0 = shownPanels()
    say(NS._hardcoreSection == "check" and count0 == 1 and which0 == "check",
        "the lone check row selects its panel")
    say(navGroups.survival ~= nil and navGroups.survival._hidden ~= true, "the other group stays open")
    if navGroups.survival ~= nil then
        navGroups.survival:Click()
    end
    if navRows.records ~= nil then
        navRows.records:Click()
    end
    local count, which = shownPanels()
    say(NS._hardcoreSection == "records" and count == 1 and which == "records",
        "selecting a row shows only its panel")
    say(navRows.builder ~= nil and navRows.builder._hidden ~= true, "selecting opens its group")
    say(panels.check ~= nil and panels.check._hidden == true, "the previous panel hides")
    if navGroups.survival ~= nil then
        navGroups.survival:Click()
    end
    if navGroups.survival ~= nil then
        navGroups.survival:Click()
    end
    local count2, which2 = shownPanels()
    say(count2 == 1 and which2 == "records", "the records panel survives a group toggle")
    if navRows.check ~= nil then
        navRows.check:Click()
    end
    local count3, which3 = shownPanels()
    say(count3 == 1 and which3 == "check", "switching back restores the check panel")
    say(type(NS.SelectHardcoreSection) == "function" and NS:SelectHardcoreSection("nope") == false,
        "unknown sections are refused")
end

-- 16f. (2.1) The no-buttons fallback: text rows with mouse-up scripts
-- select through the same path. Built on a fresh page so the content
-- button order above never shifts.
do
    local savedCreateButton = fakeTheme.CreateButton
    fakeTheme.CreateButton = nil
    local fakePage2 = stubWidget()
    registeredSpec.buildPage(fakePage2)
    local ui2 = fakePage2.HardcoreUI
    local fallbackRow = ui2.navSectionButtons and ui2.navSectionButtons.builder or nil
    say(fallbackRow ~= nil and fallbackRow.IsObjectType ~= nil
        and fallbackRow:IsObjectType("Button") == false,
        "fallback rows are not buttons")
    local fn = fallbackRow ~= nil and type(fallbackRow.GetScript) == "function"
        and fallbackRow:GetScript("OnMouseUp") or nil
    say(type(fn) == "function", "fallback rows carry a mouse-up script")
    if type(fn) == "function" then
        fn()
    end
    say(NS._hardcoreSection == "builder", "fallback rows select through the same path")
    if type(NS.SelectHardcoreSection) == "function" then
        NS:SelectHardcoreSection("check")
    end
    fakeTheme.CreateButton = savedCreateButton
end

-- 16g. (2.1) B1: every stored type button builds its own type and name.
do
    local buttons = ui.typeButtons or {}
    local markers = {
        level_route = "safest way",
        gear_survival = "put me at risk",
        nearly_died = "What nearly killed me",
        next_session = "Plan my next session",
    }
    local b1ok = true
    for _, typeId in ipairs(NS.PROMPT_TYPE_ORDER or {}) do
        local button = buttons[typeId]
        local text = nil
        if button ~= nil then
            button:Click()
            text = ui.builderOutput and ui.builderOutput._text or nil
        end
        local good = type(text) == "string" and #text > 0
            and string.find(text, "Hardcorin", 1, true) ~= nil
        if good and typeId == "keep_going" then
            good = string.find(text, "Verdict:", 1, true) ~= nil
            for _, other in pairs(markers) do
                if string.find(text, other, 1, true) ~= nil then
                    good = false
                end
            end
        elseif good then
            local marker = markers[typeId]
            if marker == nil or string.find(text, marker, 1, true) == nil then
                good = false
            end
        end
        if not good then
            b1ok = false
        end
        -- probe removed
    end
    say(b1ok, "every type button fills the builder with its own type and name")
    -- 2.3.5 (H2): the client selftest is gone; the direct fill loop
    -- above carries the same proof, so no quoter remains.
end

-- V1 (2.1): parent zone resolves the inn; unknown parent keeps the
-- note; subzone never promotes a threat.
fakeLocationParent = "Redridge Mountains"
do
    local innReady = NS.Evaluate(baseInputs({ zone = "Lakeshire Inn", parentZone = "Redridge Mountains", subzone = "Lakeshire Inn" }))
    say(innReady.verdict == "READY" and innReady.details.zone == "Redridge Mountains",
        "parent zone resolves the inn")
    local fallbackZone = NS.Evaluate(baseInputs({ zone = "Redridge Mountains", parentZone = "Azeroth" }))
    say(fallbackZone.verdict == "READY" and fallbackZone.details.zone == "Redridge Mountains",
        "unmapped parent falls back to the zone text")
    local badParent = NS.Evaluate(baseInputs({ zone = "The Twilight Zone", parentZone = "Azeroth" }))
    say(badParent.details.zoneNote ~= nil
        and string.find(badParent.details.zoneNote, "Unknown zone", 1, true) ~= nil
        and badParent.verdict == "READY",
        "unmapped parent keeps the unknown note, never a flag")
    local withSub = NS.Evaluate(baseInputs({ unspent = 3, zone = "Lakeshire Inn", parentZone = "Redridge Mountains", subzone = "Lakeshire Inn" }))
    local withoutSub = NS.Evaluate(baseInputs({ unspent = 3, zone = "Lakeshire Inn", parentZone = "Redridge Mountains" }))
    say(withSub.verdict == withoutSub.verdict and flagText(withSub) == flagText(withoutSub),
        "subzone never promotes a threat")
end
fakeLocationParent = nil

-- V2 (2.1): tiers resolve in order; derived math is exact; empty stays
-- unreadable; the search reports without calling.
do
    if type(NS.ResolveUnspentTalentPoints) ~= "function" then
        say(false, "unspent resolver present")
    else
        _G.GetUnspentTalentPoints = function() return 7 end
        local v, src = NS.ResolveUnspentTalentPoints(24, { trees = {} })
        say(v == 7 and src == "client", "client API answers first")
        _G.GetUnspentTalentPoints = nil
        local dv, dsrc = NS.ResolveUnspentTalentPoints(24, { trees = { { points = 5 }, { points = 5 }, { points = 2 } } })
        say(dv == 3 and dsrc == "derived", "earned-minus-spent derives 3")
        local zv = NS.ResolveUnspentTalentPoints(10, { trees = { { points = 5 } } })
        say(zv == 0, "overspend floors at zero")
        local nv, nsrc = NS.ResolveUnspentTalentPoints(24, { trees = {} })
        say(nv == nil and nsrc == "unreadable", "empty trees stay unreadable")
        local nv2 = NS.ResolveUnspentTalentPoints(24, nil)
        say(nv2 == nil, "missing collector stays unreadable")
        local searched = NS.SearchTalentPointAPIs()
        say(type(searched) == "table", "API search returns its candidate list")
        fakeTalentTrees = { { points = 5 }, { points = 5 }, { points = 2 } }
        local collected = NS.CollectInputs()
        say(collected ~= nil and collected.unspent == 3, "collection derives unspent through the collector")
        fakeTalentTrees = {}
        local collected2 = NS.CollectInputs()
        say(collected2 ~= nil and collected2.unspent == nil, "collection stays unreadable without tree data")
    end
end

-- 17. Settings builder renders without error and advances the cursor.
do
    local card = stubWidget()
    local nextY = registeredSpec.buildSettings(card, 600, -30)
    say(type(nextY) == "number" and nextY < -30, "settings builder advances the card cursor")
end

-- 17b. The 2.0 settings toggles: Hardcore flag plus Guardian warnings,
-- anchored TOPLEFT-only, state from the saved variables.
do
    say(#createdToggles == 2, "settings wire two toggles")
    local flagToggle, guardToggle = createdToggles[1], createdToggles[2]
    say(flagToggle ~= nil and flagToggle._label == "This character is Hardcore",
        "first toggle names the Hardcore flag")
    say(guardToggle ~= nil and guardToggle._label == "Guardian warnings",
        "second toggle names Guardian warnings")
    say(flagToggle ~= nil and #(flagToggle._points or {}) == 1
        and flagToggle._points[1] == "TOPLEFT",
        "Hardcore toggle pins TOPLEFT only")
    say(guardToggle ~= nil and #(guardToggle._points or {}) == 1
        and guardToggle._points[1] == "TOPLEFT",
        "Guardian toggle pins TOPLEFT only")
    say(flagToggle ~= nil and flagToggle:GetChecked() == false,
        "Hardcore flag starts off until the player opts in")
    say(guardToggle ~= nil and guardToggle:GetChecked() == true,
        "Guardian warnings start on")
    flagToggle._checked = true
    flagToggle._handler(flagToggle)
    say(NS:IsHardcoreMode() == true, "Hardcore toggle opts the character in")
    flagToggle._checked = false
    flagToggle._handler(flagToggle)
    say(NS:IsHardcoreMode() == false, "Hardcore toggle opts the character back out")
    guardToggle._checked = false
    guardToggle._handler(guardToggle)
    say(NS.GuardianWanted() == false, "Guardian toggle switches warnings off")
    guardToggle._checked = true
    guardToggle._handler(guardToggle)
    say(NS.GuardianWanted() == true, "Guardian toggle switches warnings back on")
end

-- 18. onSlash + home route.
exportShown = nil
tabShown = nil
say(registeredSpec.onSlash("check") == true, "slash check is consumed")
say(exportShown ~= nil, "slash check shows the export")
exportShown = nil
tabShown = nil
say(registeredSpec.onSlash("") == true, "bare variant arg is consumed")
say(tabShown == "hardcore", "bare variant arg opens the Hardcore tab")
exportShown = nil
tabShown = nil
registeredSpec.homeCard.route()
say(tabShown == "hardcore", "home card routes to the Hardcore tab")
say(exportShown ~= nil, "home card runs and shows the check")

-- 19. Guard absent: no PLATFORM_API means the 1.0 path, never RegisterVariant.
do
    local callsBefore = registerCalls
    _G.Dossier = {}
    say(NS:TryRegisterVariant() == false, "old Core selects the 1.0 fallback")
    say(NS.registered == false, "failed registration leaves the 1.0 path")
    say(registerCalls == callsBefore, "absent platform never reaches RegisterVariant")
    _G.Dossier = { PLATFORM_API = 1 }
    say(NS:TryRegisterVariant() == false, "missing RegisterVariant falls back cleanly")
    _G.Dossier = fakeDossier
    say(NS:TryRegisterVariant() == false, "duplicate registration falls back to 1.0 UX")
    say(NS.registered == false, "duplicate keeps the interim UX")
end

-- 16h. (2.1.1) Client-faithful buttons: real Theme buttons expose the
-- label through the label FontString child, and native SetText has no
-- visible sink - so the stub's storing SetText is swapped for a
-- faithful double with none. Pre-fix paint misses the child, so
-- these label lines fail on 2.1.0; panel lines pass on both and pin
-- the switching behavior as guards.
do
    local savedCreateButton = fakeTheme.CreateButton
    fakeTheme.CreateButton = function(parent, label, width, height, style, handler)
        local text = stubWidget()
        local b = stubWidget()
        b.label = text
        b.SetLabel = function(self, value)
            text._text = tostring(value or "")
        end
        b.IsObjectType = function(self, objectType)
            return objectType == "Button"
        end
        b.Click = function(self)
            if self._handler ~= nil then
                self._handler()
            end
        end
        b._handler = handler
        return b
    end
    NS:SelectHardcoreSection("check")
    local fakePage3 = stubWidget()
    registeredSpec.buildPage(fakePage3)
    local ui3 = fakePage3.HardcoreUI
    local function childText(widget)
        if type(widget) ~= "table" then
            return nil
        end
        if type(widget.label) == "table" then
            return widget.label._text
        end
        return nil
    end
    say(childText(ui3.navGroupButtons.check) == "- CHECK", "faithful group header reads CHECK")
    say(childText(ui3.navGroupButtons.survival) == "- SURVIVAL", "faithful group header reads SURVIVAL")
    say(childText(ui3.navSectionButtons.check) == "> Survival Check",
        "faithful check row reads selected")
    say(childText(ui3.navSectionButtons.records) == "Records", "faithful records row reads plain")
    say(ui3.navSectionButtons.guide == nil, "guide row is withdrawn from the rail")
    say(childText(ui3.navSectionButtons.builder) == "Prompt Builder", "faithful builder row reads plain")
    ui3.navSectionButtons.records:Click()
    say(NS._hardcoreSection == "records", "faithful row click switches section")
    say(childText(ui3.navSectionButtons.records) == "> Records", "faithful row repaints selected")
    say(childText(ui3.navSectionButtons.check) == "Survival Check", "faithful row repaints plain")
    local shown = 0
    local which = nil
    for id, panel in pairs(ui3.sectionPanels or {}) do
        if type(panel) == "table" and panel._hidden ~= true then
            shown = shown + 1
            which = id
        end
    end
    say(shown == 1 and which == "records", "faithful click shows only its panel")
    NS:SelectHardcoreSection("check")
    fakeTheme.CreateButton = savedCreateButton
end

-- 16i. (2.1.2) Event guard discipline: UNIT_HEALTH dispatches through
-- its real path with client-faithful API stubs (numeric health,
-- combat on, zero edges, unflagged character), then forced handler
-- errors prove the guard prints exactly once per event while the
-- silent count keeps every failure. Pre-fix the forced errors print
-- on every dispatch, so the once-only lines fail on 2.1.1.
do
    local savedUnitHealth, savedUnitHealthMax = _G.UnitHealth, _G.UnitHealthMax
    local savedAffecting = _G.UnitAffectingCombat
    local savedZoneFn, savedLevelFn = _G.GetZoneText, _G.UnitLevel
    local savedSay, savedNote, savedWanted = NS.Say, NS.CloseCallNote, NS.GuardianWanted
    local sayLog = {}
    local healthNow, maxNow, combatNow = 3200, 4000, true
    _G.UnitHealth = function(unit) return healthNow end
    _G.UnitHealthMax = function(unit) return maxNow end
    _G.UnitAffectingCombat = function(unit) return combatNow end
    _G.GetZoneText = function() return "The Deadmines" end
    _G.UnitLevel = function(unit) return 24 end
    NS.Say = function(text) sayLog[#sayLog + 1] = tostring(text) end
    local function guardPrints()
        local count = 0
        for _, line in ipairs(sayLog) do
            if string.find(line, "event problem", 1, true) ~= nil then
                count = count + 1
            end
        end
        return count
    end
    local function dispatch(event, arg)
        return pcall(NS.HandleHardcoreEvent, event, arg)
    end
    -- Edge inputs the client can deliver: none may throw outward.
    say(dispatch("UNIT_HEALTH", "player") == true, "in-combat dip dispatches clean")
    healthNow = 200
    say(dispatch("UNIT_HEALTH", "player") == true, "sub-10 percent dip dispatches clean")
    healthNow = 0
    say(dispatch("UNIT_HEALTH", "player") == true, "zero health dispatches clean")
    maxNow = 0
    say(dispatch("UNIT_HEALTH", "player") == true, "zero max health returns early")
    healthNow, maxNow = 3200, 4000
    say(dispatch("UNIT_HEALTH", "party1") == true, "non-player token returns quietly")
    combatNow = false
    say(dispatch("UNIT_HEALTH", "player") == true, "leaving combat seals without error")
    say(guardPrints() == 0, "edge dispatches print no guard line")
    -- Forced error on the health path: the note call is the lone
    -- unguarded addon-state call there.
    NS.CloseCallNote = function(...) error("forced note failure") end
    local before = (type(NS.EventErrorCount) == "function") and NS.EventErrorCount("UNIT_MAXHEALTH") or -1
    for _ = 1, 4 do
        dispatch("UNIT_MAXHEALTH", "player")
    end
    -- 2.3.8 (P1): silenced — forced errors count, nothing prints.
    say(guardPrints() == 0, "forced health errors print no event-problem line")
    if type(NS.EventErrorCount) == "function" then
        say(NS.EventErrorCount("UNIT_MAXHEALTH") - before == 4,
            "forced health errors count every failure silently")
    else
        say(false, "silent count keeps every health failure")
    end
    NS.CloseCallNote = savedNote
    -- Sibling path with the same pattern: GuardianWanted used to
    -- call straight through on the bag path.
    NS.GuardianWanted = function() error("forced guardian failure") end
    local beforeBags = (type(NS.EventErrorCount) == "function") and NS.EventErrorCount("BAG_UPDATE") or -1
    for _ = 1, 3 do
        dispatch("BAG_UPDATE")
    end
    say(guardPrints() == 0, "forced guardian errors print no event-problem line")
    if type(NS.EventErrorCount) == "function" then
        say(NS.EventErrorCount("BAG_UPDATE") - beforeBags == 3,
            "forced guardian errors count every failure silently")
    else
        say(false, "silent count keeps every guardian failure")
    end
    NS.GuardianWanted = savedWanted
    -- A nil event never reaches the handler table.
    say(dispatch(nil) == true, "nil event returns quietly")
    _G.UnitHealth, _G.UnitHealthMax = savedUnitHealth, savedUnitHealthMax
    _G.UnitAffectingCombat = savedAffecting
    _G.GetZoneText, _G.UnitLevel = savedZoneFn, savedLevelFn
    NS.Say = savedSay
end

-- 20 (2.2): the API-2 registration. The spec follows the platform
-- contract exactly (lowercase snake-case ids, titles, buildPage per
-- entry), CHECK holds Survival Check, SURVIVAL holds Records and
-- Prompt Builder at 2.3 (the Guide withdrew from the rail; 23b pins
-- the per-section stock icons), and the bare tab builds Survival
-- Check by default.
do
    local api2Calls = 0
    local api2Spec = nil
    local savedDossier = _G.Dossier
    _G.Dossier = {
        PLATFORM_API = 2,
        GetVariantSections = function(self, id)
            return nil
        end,
        RegisterVariant = function(self, spec)
            api2Calls = api2Calls + 1
            if api2Calls > 1 then
                return false
            end
            api2Spec = spec
            return true
        end,
        GetModule = fakeDossier.GetModule,
        UI = fakeDossier.UI,
    }

    say(NS:TryRegisterVariant() == true, "API-2 Core accepts the registration")
    say(NS.registeredSections == true, "sections register on API 2")

    local groups = api2Spec ~= nil and api2Spec.sections or nil
    say(type(groups) == "table" and #groups == 2,
        "two rail groups registered: CHECK, Survival")

    local seq = {}
    local shapeOk = type(groups) == "table"
    if shapeOk then
        for _, group in ipairs(groups) do
            if type(group) ~= "table" or type(group.title) ~= "string"
                or group.title == "" or type(group.entries) ~= "table"
            then
                shapeOk = false
            else
                for _, entry in ipairs(group.entries) do
                    if type(entry) ~= "table" or type(entry.id) ~= "string"
                        or entry.id == "" or type(entry.title) ~= "string"
                        or entry.title == "" or type(entry.buildPage) ~= "function"
                        or string.match(entry.id, "^[a-z][a-z0-9_]*$") == nil
                    then
                        shapeOk = false
                    else
                        seq[#seq + 1] = group.title .. ":" .. entry.id
                    end
                end
            end
        end
    end
    say(shapeOk, "every group/entry carries id, title, buildPage")
    say(table.concat(seq, ",") == "Check:check,Survival:records,Survival:builder",
        "sections unfold CHECK then SURVIVAL in order: " .. table.concat(seq, ","))

    -- The bare tab still builds Survival Check, so opening the tab
    -- lands on Check by default.
    local checkPage = stubWidget()
    checkPage:SetSize(748, 512)
    local okCheck = pcall(api2Spec.buildPage, checkPage)
    local checkUi = okCheck and checkPage.HardcoreUI or nil
    say(okCheck and type(checkUi) == "table"
        and checkUi.question ~= nil and checkUi.verdict ~= nil
        and type(checkUi.rows) == "table" and checkUi.rows.gear ~= nil,
        "bare tab builds Survival Check by default")

    _G.Dossier = savedDossier
    NS:TryRegisterVariant()
end

-- 21 (2.2): the API-1 fallback. No GetVariantSections surface means no
-- sections in the spec; the tab builds the legacy single page with
-- the in-page section list, exactly as 2.1.2 ships it.
do
    local fbCalls = 0
    local fbSpec = nil
    local savedDossier = _G.Dossier
    _G.Dossier = {
        PLATFORM_API = 1,
        RegisterVariant = function(self, spec)
            fbCalls = fbCalls + 1
            if fbCalls > 1 then
                return false
            end
            fbSpec = spec
            return true
        end,
        GetModule = fakeDossier.GetModule,
        UI = fakeDossier.UI,
    }

    say(NS:TryRegisterVariant() == true, "API-1 Core still registers the tab")
    say(NS.registeredSections ~= true, "no sections register below API 2")
    say(fbSpec ~= nil and fbSpec.sections == nil, "API-1 spec carries no sections")

    local legacyPage = stubWidget()
    legacyPage:SetSize(748, 512)
    local okLegacy = pcall(fbSpec.buildPage, legacyPage)
    local legacyUi = okLegacy and legacyPage.HardcoreUI or nil
    local panelCount = 0
    if type(legacyUi) == "table" and type(legacyUi.sectionPanels) == "table" then
        for _ in pairs(legacyUi.sectionPanels) do
            panelCount = panelCount + 1
        end
    end
    say(okLegacy and panelCount == 4,
        "fallback builds the legacy four-panel page (" .. tostring(panelCount) .. ")")

    _G.Dossier = savedDossier
    NS:TryRegisterVariant()
end

-- 22 (2.2, Step 0 pinned): switching sections resets the page scroll.
-- The legacy page shares one scroll across panels; reproducing the
-- client defeat (scroll tall content, switch to a short section)
-- must land the viewport back at the top instead of blanking.
do
    local legacyPage = stubWidget()
    legacyPage:SetSize(748, 512)
    local okPage = pcall(registeredSpec.buildPage, legacyPage)
    local ui = okPage and legacyPage.HardcoreUI or nil
    say(okPage and type(ui) == "table" and ui.pageScroll ~= nil,
        "legacy page rebuilt for the scroll proof")
    if type(ui) == "table" and ui.pageScroll ~= nil then
        NS:SelectHardcoreSection("builder")
        ui.pageScroll:SetVerticalScroll(600)
        NS:SelectHardcoreSection("records")
        say(ui.pageScroll:GetVerticalScroll() == 0,
            "selecting a section resets the stale scroll (was 600)")
    else
        say(false, "selecting a section resets the stale scroll (was 600)")
    end
end

-- 22b. (2.3.5 H3): render half of the slot scoping. The slotless
-- row hides and the hearth row closes ranks under durability;
-- nothing else moves and no verdict shifts. Fails on the pre-fix
-- tree (positional models misalign; nothing hides).
do
    local slotless = NS.Evaluate(baseInputs({ class = "Rogue",
        rangedSlot = false, hasRanged = false }))
    local hp = stubWidget()
    hp._h = 496
    registeredSpec.buildPage(hp)
    local hui = hp.HardcoreUI
    local savedLast = DossierHardcoreDBChar.lastResult
    DossierHardcoreDBChar.lastResult = slotless
    local okRender = pcall(NS.RenderTabPage, NS, hp)
    say(okRender and type(hui) == "table", "slotless page renders")
    if okRender and type(hui) == "table" then
        local rangedWidget = hui.rows ~= nil and hui.rows.ranged or nil
        say(type(rangedWidget) == "table" and rangedWidget._hidden == true,
            "slotless ranged row hides")
        local hearthWidget = hui.rows ~= nil and hui.rows.hearth or nil
        local duraWidget = hui.rows ~= nil and hui.rows.durability or nil
        local hearthText = type(hearthWidget) == "table" and hearthWidget._text or nil
        say(type(hearthWidget) == "table" and hearthWidget._hidden ~= true
            and type(hearthText) == "string" and hearthText ~= "",
            "hearth row still shows after the scoped row")
        local bagsWidget = hui.rows ~= nil and hui.rows.bags or nil
        local relOk = false
        if type(hearthWidget) == "table" and type(bagsWidget) == "table"
            and type(hearthWidget.GetPoint) == "function" then
            local _, rel = hearthWidget:GetPoint(1)
            relOk = rel == bagsWidget
        end
        say(relOk, "hearth row keeps its anchor under bags (no gap)")
        local runPinned = false
        local runButton = hui.runButton
        if type(runButton) == "table" and type(hearthWidget) == "table"
            and type(runButton.GetPoint) == "function" then
            local _, rel = runButton:GetPoint(1)
            runPinned = rel == hearthWidget
        end
        say(runPinned, "run row follows the last visible row")
        say(hui.sectionBottom ~= nil and hui.sectionBottom.check == runButton,
            "sizing follows the re-pinned run row")
        local shownCount, hiddenCount = 0, 0
        for _, id in ipairs({ "gear", "zone", "consumables", "talents",
            "durability", "bags", "hearth" }) do
            local w = hui.rows ~= nil and hui.rows[id] or nil
            if type(w) == "table" and w._hidden ~= true then
                shownCount = shownCount + 1
            end
        end
        if type(rangedWidget) == "table" and rangedWidget._hidden == true then
            hiddenCount = 1
        end
        say(shownCount == 7 and hiddenCount == 1,
            "seven rows show, exactly the scoped one hides")
    else
        say(false, "slotless ranged row hides")
        say(false, "hearth row still shows after the scoped row")
        say(false, "hearth row re-anchors under durability (no gap)")
        say(false, "seven rows show, exactly the scoped one hides")
    end
    DossierHardcoreDBChar.lastResult = savedLast
end

-- 23 (2.2): independent per-page geometry oracle (own helpers,
-- never the removed client's). Every section page's band anchors resolve inside the
-- 748x512 page through real anchor chains and ancestor visibility,
-- the check the old harness could not express.
do
    local function hTop(w, root, seen)
        if w == nil then
            return nil
        end
        if w == root then
            return 0
        end
        if type(w.GetPoint) ~= "function" then
            return nil
        end
        local ok, point, rel, relPoint, x, y = pcall(w.GetPoint, w, 1)
        if not ok or point ~= "TOPLEFT" then
            return nil
        end
        if type(rel) ~= "table" then
            if type(w.GetParent) ~= "function" then
                return nil
            end
            local okP, p = pcall(w.GetParent, w)
            if not okP or type(p) ~= "table" then
                return nil
            end
            rel, relPoint = p, point
        end
        seen = seen or {}
        if seen[w] then
            return nil
        end
        seen[w] = true
        local base = hTop(rel, root, seen)
        if base == nil then
            return nil
        end
        if relPoint == "BOTTOMLEFT" or relPoint == "BOTTOMRIGHT" then
            local h = nil
            if type(rel.GetHeight) == "function" then
                local okH, hv = pcall(rel.GetHeight, rel)
                if okH and tonumber(hv) ~= nil then
                    h = tonumber(hv)
                end
            end
            if h == nil then
                return nil
            end
            base = base + h
        elseif relPoint ~= "TOPLEFT" and relPoint ~= "TOPRIGHT" then
            return nil
        end
        return base - (tonumber(y) or 0)
    end

    local function hLeft(w, root, seen)
        if w == nil then
            return nil
        end
        if w == root then
            return 0
        end
        if type(w.GetPoint) ~= "function" then
            return nil
        end
        local ok, point, rel, relPoint, x = pcall(w.GetPoint, w, 1)
        if not ok or (point ~= "TOPLEFT" and point ~= "BOTTOMLEFT") then
            return nil
        end
        if type(rel) ~= "table" then
            if type(w.GetParent) ~= "function" then
                return nil
            end
            local okP, p = pcall(w.GetParent, w)
            if not okP or type(p) ~= "table" then
                return nil
            end
            rel, relPoint = p, point
        end
        seen = seen or {}
        if seen[w] then
            return nil
        end
        seen[w] = true
        local base = hLeft(rel, root, seen)
        if base == nil then
            return nil
        end
        if relPoint == "TOPRIGHT" or relPoint == "BOTTOMRIGHT" then
            local width = nil
            if type(rel.GetWidth) == "function" then
                local okW, wv = pcall(rel.GetWidth, rel)
                if okW and tonumber(wv) ~= nil then
                    width = tonumber(wv)
                end
            end
            if width == nil then
                return nil
            end
            base = base + width
        elseif relPoint ~= "TOPLEFT" and relPoint ~= "BOTTOMLEFT"
            and relPoint ~= "LEFT" and relPoint ~= "RIGHT"
        then
            return nil
        end
        return base + (tonumber(x) or 0)
    end

    local function hShown(w)
        local node = w
        while type(node) == "table" do
            if node._hidden == true then
                return false
            end
            if type(node.GetParent) ~= "function" then
                break
            end
            local ok, parent = pcall(node.GetParent, node)
            if not ok or type(parent) ~= "table" then
                break
            end
            node = parent
        end
        return true
    end

    local function hText(w)
        if type(w) ~= "table" or type(w.GetText) ~= "function" then
            return nil
        end
        local ok, text = pcall(w.GetText, w)
        if ok and type(text) == "string" and text ~= "" then
            return text
        end
        return nil
    end

    local function hBand(page, tag, widget, names)
        if type(widget) ~= "table" then
            say(false, tag .. " exists")
            return
        end
        say(true, tag .. " exists")
        local text = hText(widget)
        if text == nil then
            say(false, tag .. " carries text")
            return
        end
        if type(names) == "table" then
            local named = false
            for _, name in ipairs(names) do
                if text:find(name, 1, true) ~= nil then
                    named = true
                    break
                end
            end
            say(named, tag .. " names its band (" .. tostring(text:sub(1, 36)) .. ")")
        else
            say(true, tag .. " carries text (" .. tostring(text:sub(1, 36)) .. ")")
        end
        say(hShown(widget) == true, tag .. " is shown")
        local top = hTop(widget, page, {})
        local left = hLeft(widget, page, {})
        local pw = type(page) == "table" and tonumber(page._w) or 748
        local ph = type(page) == "table" and tonumber(page._h) or 512
        local inside = top ~= nil and left ~= nil
            and left >= 0 and left <= pw and top >= 0 and top <= ph
        say(inside == true, tag .. " anchors inside the pane"
            .. ((top ~= nil and left ~= nil)
                and (" at " .. tostring(math.floor(left)) .. "," .. tostring(math.floor(top))) or ""))
    end

    -- Re-register the API-2 spec to capture fresh entry builders.
    local api2Spec = nil
    do
        local savedDossier = _G.Dossier
        _G.Dossier = {
            PLATFORM_API = 2,
            GetVariantSections = function(self, id)
                return nil
            end,
            RegisterVariant = function(self, spec)
                api2Spec = spec
                return true
            end,
            GetModule = fakeDossier.GetModule,
            UI = fakeDossier.UI,
        }
        NS:TryRegisterVariant()
        _G.Dossier = savedDossier
        NS:TryRegisterVariant()
    end

    local entries = {}
    if type(api2Spec) == "table" and type(api2Spec.sections) == "table" then
        for _, group in ipairs(api2Spec.sections) do
            for _, entry in ipairs(group.entries or {}) do
                entries[#entries + 1] = entry
            end
        end
    end
    say(#entries == 3, "three section pages to prove (" .. tostring(#entries) .. ")")

    -- 23b. (2.3) Real rail icons: one client stock icon per section,
    -- distinct, never the addon's own emblem; the tab keeps its emblem.
    do
        local seen, iconsOk = {}, true
        for _, entry in ipairs(entries) do
            local icon = entry.icon
            if type(icon) ~= "string"
                or string.find(icon, "Interface\\Icons", 1, true) == nil
                or icon == "Interface\\AddOns\\DossierHardcore\\Textures\\emblem-hardcore.tga"
                or seen[icon] ~= nil
            then
                iconsOk = false
            elseif seen[icon] == nil then
                seen[icon] = true
            end
        end
        say(iconsOk, "sections carry three distinct stock icons")
        -- H4: the check entry carries the sword, never Help's
        -- question mark. Fails on the pre-swap tree.
        local checkIcon = nil
        for _, entry in ipairs(entries) do
            if entry.id == "check" then
                checkIcon = entry.icon
            end
        end
        say(checkIcon == "Interface\\Icons\\INV_Sword_01",
            "survival check carries the sword, not Help's mark ("
            .. tostring(checkIcon) .. ")")
        say(type(NS.ART_EMBLEM) == "string"
            and string.find(NS.ART_EMBLEM, "emblem", 1, true) ~= nil,
            "tab keeps its emblem")
    end

    for _, entry in ipairs(entries) do
        local probe = stubWidget()
        if entry.id == "records" then
            probe:SetSize(748, 1024)
        else
            probe:SetSize(748, 512)
        end
        local okBuild = pcall(entry.buildPage, probe)
        local ui = okBuild and probe.HardcoreUI or nil
        local tag = "page " .. tostring(entry.id)
        if not okBuild or type(ui) ~= "table" then
            say(false, tag .. " builds")
        elseif entry.id == "check" then
            hBand(probe, tag .. " verdict", ui.verdict, { "Verdict", "No check has run" })
            for _, rowId in ipairs({ "gear", "zone", "consumables", "talents", "durability",
                "bags", "hearth", "ranged" }) do
                local widget = type(ui.rows) == "table" and ui.rows[rowId] or nil
                hBand(probe, tag .. " row " .. rowId, widget, nil)
            end
            -- H3: the verdict banner and one icon texture per row.
            say(type(ui.verdictBanner) == "table", tag .. " verdict banner exists")
            local iconsOk = type(ui.rowIcons) == "table"
            for _, rowId in ipairs({ "gear", "zone", "consumables", "talents", "durability",
                "bags", "hearth", "ranged" }) do
                local icon = type(ui.rowIcons) == "table" and ui.rowIcons[rowId] or nil
                if type(icon) ~= "table" or type(icon._path) ~= "string"
                    or string.find(icon._path, "Interface\\Icons", 1, true) == nil
                then
                    iconsOk = false
                end
            end
            say(iconsOk, tag .. " rows carry stock icon textures")
        elseif entry.id == "records" then
            local titles = type(ui.recordBandTitles) == "table" and ui.recordBandTitles or {}
            hBand(probe, tag .. " fallen", titles.fallen, { "The Fallen" })
            hBand(probe, tag .. " deathlog", titles.deathlog, { "Deathlog" })
            hBand(probe, tag .. " deadliest", titles.deadliest, { "The Deadliest" })
            hBand(probe, tag .. " close calls", titles.calls, { "Close calls" })
            hBand(probe, tag .. " life", titles.life, { "Long Life" })
            -- The fixture banks Danger data, so slot 1 carries a data
            -- line here; the empty-state name is proven by the
            -- empty-state block under its own empty state below.
            local ledgerEmpty = true
            if type(NS.DangerTop) == "function" then
                local okD, top = pcall(NS.DangerTop, 3)
                if okD and type(top) == "table" and #top > 0 then
                    ledgerEmpty = false
                end
            end
            local first = type(ui.recordLedger) == "table" and ui.recordLedger[1] or nil
            if ledgerEmpty then
                hBand(probe, tag .. " ledger", first, { "Danger Ledger" })
            else
                hBand(probe, tag .. " ledger", first, nil)
            end
        elseif entry.id == "builder" then
            local types = 0
            if type(ui.typeButtons) == "table" then
                for _ in pairs(ui.typeButtons) do
                    types = types + 1
                end
            end
            say(types == 5, tag .. " offers all five types (" .. tostring(types) .. ")")
            say(type(ui.builderOutput) == "table", tag .. " output box exists")
        end
    end

    -- Empty-state proof by name: with no Danger data banked, the
    -- records page must show the honest empty lines, not blanks.
    -- Saved state is restored afterwards.
    do
        local charDb = _G.DossierHardcoreDBChar
        local saved = {}
        if type(charDb) == "table" then
            for _, key in ipairs({ "danger", "fallen", "closeCalls", "longLife" }) do
                saved[key] = charDb[key]
                charDb[key] = nil
            end
        end
        local emptyProbe = stubWidget()
        emptyProbe:SetSize(748, 1024)
        local emptyEntry = nil
        for _, entry in ipairs(entries) do
            if entry.id == "records" then
                emptyEntry = entry
            end
        end
        if emptyEntry == nil then
            say(false, "empty records page builds")
        else
            local okEmpty = pcall(emptyEntry.buildPage, emptyProbe)
            local emptyUi = okEmpty and emptyProbe.HardcoreUI or nil
            if not okEmpty or type(emptyUi) ~= "table" then
                say(false, "empty records page builds")
            else
                local er1 = type(emptyUi.recordFallen) == "table" and emptyUi.recordFallen[1] or nil
                local er2 = type(emptyUi.recordCalls) == "table" and emptyUi.recordCalls[1] or nil
                hBand(emptyProbe, "empty records fallen", er1, { "The Fallen: none recorded yet." })
                local eDl = type(emptyUi.recordDeathlog) == "table" and emptyUi.recordDeathlog[1] or nil
                hBand(emptyProbe, "empty records deathlog", eDl, { "Deathlog: no deaths recorded yet" })
                local eDt = type(emptyUi.recordDeadliest) == "table" and emptyUi.recordDeadliest[1] or nil
                hBand(emptyProbe, "empty records deadliest", eDt, { "Historical (Deathlog db_vanilla, snapshot 2026-03-22)" })
                local eLocal = type(emptyUi.recordDeadliest) == "table" and emptyUi.recordDeadliest[7] or nil
                hBand(emptyProbe, "empty records deadliest local", eLocal, { "Local deaths: none recorded yet." })
                hBand(emptyProbe, "empty records close calls", er2, { "Close calls: none recorded yet." })
                local eLife = type(emptyUi.recordLife) == "table" and emptyUi.recordLife[1] or nil
                hBand(emptyProbe, "empty records life", eLife, { "Long Life:" })
                local eLed = type(emptyUi.recordLedger) == "table" and emptyUi.recordLedger[1] or nil
                hBand(emptyProbe, "empty records ledger", eLed, { "Danger Ledger:" })
            end
        end
        if type(charDb) == "table" then
            for key, value in pairs(saved) do
                charDb[key] = value
            end
        end
    end

    -- 23e. (2.3.5 H1, Step-0 pinned): the shown-state family. Cody's
    -- failing run measured section pages selected while the main frame
    -- stayed closed: every "[live] is shown" line failed with exists
    -- and anchors green. Both ancestor states run through the real
    -- section builders here: under a hidden ancestor nothing reports
    -- shown (the repro - green before and after, it documents the
    -- mechanism, not the fix); under a shown page everything does. The
    -- fix proof is the third state: a line hidden after creation
    -- returns on re-render (fails on the pre-fix tree).
    do
        local shutRoot = stubWidget()
        shutRoot:Hide()
        local shutRecords = stubWidget()
        shutRecords._parent = shutRoot
        local okShut = pcall(NS.BuildRecordsPage, NS, shutRecords)
        local shutUi = okShut and shutRecords.HardcoreUI or nil
        say(okShut and type(shutUi) == "table",
            "records page builds under a closed panel")
        if type(shutUi) == "table" then
            local shutLine = type(shutUi.recordCalls) == "table"
                and shutUi.recordCalls[1] or nil
            say(type(shutLine) == "table", "closed-panel records line exists")
            say(hShown(shutLine) == false,
                "closed-panel records line is NOT shown (Step-0 repro)")
            local shutLedger = type(shutUi.recordLedger) == "table"
                and shutUi.recordLedger[1] or nil
            say(hShown(shutLedger) == false,
                "closed-panel ledger line is NOT shown (Step-0 repro)")
        else
            say(false, "closed-panel records line exists")
            say(false, "closed-panel records line is NOT shown (Step-0 repro)")
            say(false, "closed-panel ledger line is NOT shown (Step-0 repro)")
        end
        local shutBuilder = stubWidget()
        shutBuilder._parent = shutRoot
        local okShutB = pcall(NS.BuildBuilderPage, NS, shutBuilder)
        local shutUiB = okShutB and shutBuilder.HardcoreUI or nil
        if type(shutUiB) == "table" then
            say(hShown(shutUiB.builderOutput) == false,
                "closed-panel builder output is NOT shown (Step-0 repro)")
        else
            say(false, "closed-panel builder output is NOT shown (Step-0 repro)")
        end
        local openRecords = stubWidget()
        openRecords:SetSize(748, 512)
        local okOpen = pcall(NS.BuildRecordsPage, NS, openRecords)
        local openUi = okOpen and openRecords.HardcoreUI or nil
        say(okOpen and type(openUi) == "table",
            "records page builds under an open panel")
        if type(openUi) == "table" then
            local allShown = true
            for _, setName in ipairs({ "recordFallen", "recordCalls",
                "recordLife", "recordLedger" }) do
                local set = openUi[setName]
                if type(set) ~= "table" or #set == 0 then
                    allShown = false
                else
                    for _, widget in ipairs(set) do
                        if not hShown(widget) then
                            allShown = false
                        end
                    end
                end
            end
            for _, group in ipairs({ openUi.recordBandTitles, openUi.recordBandBars }) do
                if type(group) ~= "table" then
                    allShown = false
                else
                    for _, widget in pairs(group) do
                        if not hShown(widget) then
                            allShown = false
                        end
                    end
                end
            end
            say(allShown, "open-panel records bands are all shown")
            local doomed = type(openUi.recordCalls) == "table"
                and openUi.recordCalls[1] or nil
            if type(doomed) == "table" and type(doomed.Hide) == "function" then
                doomed:Hide()
                say(hShown(doomed) == false,
                    "setup: the hidden-after-creation line is not shown")
                local okRender = pcall(NS.RenderTabPage, NS, openRecords)
                say(okRender, "re-render runs after a line was hidden")
                if okRender then
                    say(hShown(doomed) == true,
                        "re-render re-shows the hidden line (H1 fix)")
                else
                    say(false, "re-render re-shows the hidden line (H1 fix)")
                end
            else
                say(false, "setup: the hidden-after-creation line is not shown")
                say(false, "re-render runs after a line was hidden")
                say(false, "re-render re-shows the hidden line (H1 fix)")
            end
        else
            say(false, "open-panel records bands are all shown")
            say(false, "setup: the hidden-after-creation line is not shown")
            say(false, "re-render runs after a line was hidden")
            say(false, "re-render re-shows the hidden line (H1 fix)")
        end
        local openBuilder = stubWidget()
        openBuilder:SetSize(748, 512)
        local okOpenB = pcall(NS.BuildBuilderPage, NS, openBuilder)
        local openUiB = okOpenB and openBuilder.HardcoreUI or nil
        if type(openUiB) == "table" then
            say(hShown(openUiB.builderOutput) == true,
                "open-panel builder output is shown")
            say(hShown(openUiB.builderOutputScroll) == true,
                "open-panel builder scroll is shown")
            say(hShown(openUiB.builderOutputPanel) == true,
                "open-panel builder panel is shown")
            if type(openUiB.builderOutput) == "table"
                and type(openUiB.builderOutput.Hide) == "function" then
                openUiB.builderOutput:Hide()
                pcall(NS.RenderTabPage, NS, openBuilder)
                say(hShown(openUiB.builderOutput) == true,
                    "re-render re-shows a hidden builder output (H1 fix)")
            else
                say(false, "re-render re-shows a hidden builder output (H1 fix)")
            end
        else
            say(false, "open-panel builder output is shown")
            say(false, "open-panel builder scroll is shown")
            say(false, "open-panel builder panel is shown")
            say(false, "re-render re-shows a hidden builder output (H1 fix)")
        end
    end

    -- 2.3.5 (H2): the client selftest is gone; its P1 lines were
    -- quotes of the same builders this block drives directly (verdict
    -- and bands above, sizing in 23d, banner in test 29, icons above,
    -- fixture vetoes in 9b, metrics in 16d). The quoter-only proofs
    -- move to direct asserts in 23f below.

-- 23f. (2.3.5 H2): quoter-only proofs, now direct. The deleted
-- selftest quoted these; each runs the same builder or model here.
do
    -- Guide standalone title, and the guide stays off the rail.
    local legacyPage = stubWidget()
    legacyPage:SetSize(748, 512)
    local okGuide = pcall(registeredSpec.buildPage, legacyPage)
    local legacyUi = okGuide and legacyPage.HardcoreUI or nil
    local guideTitle = type(legacyUi) == "table" and legacyUi.guideTitle or nil
    local titleText = type(guideTitle) == "table" and guideTitle._text or nil
    say(type(titleText) == "string"
        and string.find(titleText, "Survival Guide", 1, true) ~= nil,
        "guide page stands alone with its title")
    local railHasGuide = false
    for _, id in ipairs(NS.HARDCORE_SECTION_ORDER or {}) do
        if id == "guide" then
            railHasGuide = true
        end
    end
    say(railHasGuide == false, "guide stays off the rail")
    -- A warn state sorts between flag and pass on the shared RowModel.
    local warnModels = NS.RowModel({ verdict = "READY", flags = {},
        warnings = { { check = "hearth", severity = 10,
            text = "Hearthstone on cooldown (15 more minutes) - wait." } },
        details = {} })
    local hearthModel = nil
    for _, model in ipairs(type(warnModels) == "table" and warnModels or {}) do
        if type(model) == "table" and model.id == "hearth" then
            hearthModel = model
        end
    end
    say(hearthModel ~= nil and hearthModel.state == "warn",
        "warning rows sort between flags and passes")
    -- Unreadable is its own row state, never a pass; a stocked run
    -- passes everywhere. Crafted results, no fixtures needed.
    do
        local unreadableResult = { verdict = "READY", flags = {},
            warnings = {},
            details = {
                zoneNote = "zone unreadable - no zone verdict.",
                durabilityNote = "gear unreadable - no durability verdict.",
            } }
        local models = NS.RowModel(unreadableResult)
        local byLabel = {}
        for _, model in ipairs(type(models) == "table" and models or {}) do
            if type(model) == "table" then
                byLabel[model.label] = model
            end
        end
        local function unknownOk(label)
            local model = byLabel[label]
            return model ~= nil and model.state == "unknown"
                and type(model.reason) == "string" and model.reason ~= ""
                and model.details == nil
        end
        say(unknownOk("Ranged weapon"), "unreadable ranged models Not checked")
        say(unknownOk("Bag space"), "unreadable bags model Not checked")
        say(unknownOk("Hearthstone"), "unreadable hearth models Not checked")
        say(unknownOk("Zone vs level"), "zone with no verdict models Not checked")
        say(unknownOk("Talent points"), "unreadable talents model Not checked")
        say(unknownOk("Durability"), "durability with no gear list models Not checked")
        local stockedResult = { verdict = "READY", flags = {},
            warnings = {},
            details = {
                gearAverage = 22.0, gearCountedSlots = 16,
                gearWorstSlot = "Head", gearWorstLag = 2,
                zone = "Redridge Mountains", zoneMin = 15, zoneMax = 25,
                zoneNote = "Redridge Mountains expects level 15-25;"
                    .. " level 24 is inside the range.",
                consumables = { potion = 5, bandage = 8,
                    food = 10, water = 6 },
                unspent = 0, talentSource = "derived",
                lowestDurabilitySlot = "Head",
                lowestDurabilityPct = 1.0,
                freeBagSlots = 6,
                hearthstoneNote = "hearthstone carried.",
                hasRanged = true,
            } }
        local stockedModels = NS.RowModel(stockedResult)
        local stockedOk, passSeen = true, false
        for _, model in ipairs(type(stockedModels) == "table" and stockedModels or {}) do
            if type(model) == "table" then
                if model.state == "unknown" then
                    stockedOk = false
                end
                if model.state == "pass" then
                    passSeen = true
                end
            end
        end
        say(stockedOk and passSeen, "readable routes still model passes")
    end
    -- Wheel clamps per section page: 200 kicks down stop at the end,
    -- 200 back return to the top; builder inners clamp the same way.
    -- No range or script here means the client proves it (neutral
    -- note, never a green fill).
    for _, entry in ipairs(entries) do
        local probe = stubWidget()
        probe:SetSize(748, 512)
        local okBuild = pcall(entry.buildPage, probe)
        local ui = okBuild and probe.HardcoreUI or nil
        local tag = "wheel " .. tostring(entry.id)
        if not okBuild or type(ui) ~= "table" then
            say(false, tag .. " builds")
        else
            local scroll = ui.pageScroll
            local script = type(scroll) == "table"
                and type(scroll.GetScript) == "function"
                and scroll:GetScript("OnMouseWheel") or nil
            if type(script) ~= "function" then
                print("note - " .. tag .. " has no wheel script (client proves it)")
            else
                if type(scroll.SetVerticalScroll) == "function" then
                    pcall(scroll.SetVerticalScroll, scroll, 0)
                end
                local range = nil
                if type(scroll.GetVerticalScrollRange) == "function" then
                    local okR, r = pcall(scroll.GetVerticalScrollRange, scroll)
                    if okR and tonumber(r) ~= nil then
                        range = tonumber(r)
                    end
                end
                if range == nil or range <= 0 then
                    print("note - " .. tag .. " has no scroll range (client proves it)")
                else
                    for _ = 1, 200 do
                        pcall(script, scroll, -1)
                    end
                    local offset = nil
                    if type(scroll.GetVerticalScroll) == "function" then
                        local okO, v = pcall(scroll.GetVerticalScroll, scroll)
                        if okO and tonumber(v) ~= nil then
                            offset = tonumber(v)
                        end
                    end
                    say(offset ~= nil and offset >= 0 and offset <= range + 8,
                        "wheel stops at the page end on " .. tostring(entry.id))
                    for _ = 1, 200 do
                        pcall(script, scroll, 1)
                    end
                    local back = nil
                    if type(scroll.GetVerticalScroll) == "function" then
                        local okO, v = pcall(scroll.GetVerticalScroll, scroll)
                        if okO and tonumber(v) ~= nil then
                            back = tonumber(v)
                        end
                    end
                    say(back ~= nil and back >= 0 and back <= 8,
                        "wheel returns to the page top on " .. tostring(entry.id))
                end
            end
            if entry.id == "builder" then
                if type(ui.typeButtons) == "table" then
                    for _, typeId in ipairs(NS.PROMPT_TYPE_ORDER or {}) do
                        local button = ui.typeButtons[typeId]
                        if type(button) == "table"
                            and type(button.Click) == "function" then
                            pcall(button.Click, button)
                            break
                        end
                    end
                end
                for _, key in ipairs({ "builderTypeList", "builderOutputScroll" }) do
                    local inner = ui[key]
                    local innerScript = type(inner) == "table"
                        and type(inner.GetScript) == "function"
                        and inner:GetScript("OnMouseWheel") or nil
                    local innerRange = nil
                    if type(inner) == "table"
                        and type(inner.GetVerticalScrollRange) == "function" then
                        local okR, r = pcall(inner.GetVerticalScrollRange, inner)
                        if okR and tonumber(r) ~= nil then
                            innerRange = tonumber(r)
                        end
                    end
                    if type(innerScript) ~= "function" or innerRange == nil
                        or innerRange <= 0
                    then
                        print("note - inner wheel skipped for " .. tostring(key)
                            .. " (no range - client proves it)")
                    else
                        for _ = 1, 200 do
                            pcall(innerScript, inner, -1)
                        end
                        local atEnd = nil
                        local okO, v = pcall(inner.GetVerticalScroll, inner)
                        if okO and tonumber(v) ~= nil then
                            atEnd = tonumber(v)
                        end
                        say(atEnd ~= nil and atEnd >= 0
                            and atEnd <= innerRange + 8,
                            "wheel stops at the inner end (" .. tostring(key) .. ")")
                    end
                end
            end
        end
    end
end

-- 23c. (2.3) Builder fill is order-proof. Legacy and section builder
-- pages each own a builder output; one type click must fill BOTH.
-- The old first-page-wins iteration fills exactly one, so this fails
-- on any code that still starves the builder page.
do
    local byId = {}
    for _, entry in ipairs(entries) do
        byId[entry.id] = entry
    end
    local legacy = stubWidget()
    legacy:SetSize(748, 512)
    local okLegacy, legacyErr = pcall(function()
        return NS:BuildTabPage(legacy)
    end)
    local legacyUi = okLegacy and legacy.HardcoreUI or nil
    local sectionProbe = stubWidget()
    sectionProbe:SetSize(748, 512)
    local okSection = byId.builder ~= nil and pcall(byId.builder.buildPage, sectionProbe)
    local sectionUi = okSection and sectionProbe.HardcoreUI or nil
    local ready = okLegacy and type(legacyUi) == "table"
        and okSection and type(sectionUi) == "table"
        and type(legacyUi.typeButtons) == "table"
        and legacyUi.typeButtons.keep_going ~= nil
        and legacyUi.builderOutput ~= nil
        and sectionUi.builderOutput ~= nil
    if not ready then
        say(false, "builder fill proof needs both builder pages")
    else
        legacyUi.builderOutput._text = "SENTINEL-LEGACY"
        sectionUi.builderOutput._text = "SENTINEL-SECTION"
        legacyUi.typeButtons.keep_going:Click()
        local legacyFilled = string.find(
            tostring(legacyUi.builderOutput._text), "Verdict:", 1, true) ~= nil
        local sectionFilled = string.find(
            tostring(sectionUi.builderOutput._text), "Verdict:", 1, true) ~= nil
        say(legacyFilled, "type click fills the legacy builder output")
        say(sectionFilled, "type click fills the section builder output")
    end
end

-- 23d. (2.3.1) Scroll content equals the measured chain per page:
-- no fallback, no floor. Short pages size below 400; the taller
-- builder still runs taller than check. The old code floors both at
-- exactly 400, so these fail on the pre-fix tree.
do
    local byId = {}
    for _, entry in ipairs(entries) do
        byId[entry.id] = entry
    end
    local heights = {}
    local heightsOk = type(NS.SizeSectionContent) == "function"
        and type(NS.SelectHardcoreSection) == "function"
    for _, id in ipairs({ "check", "builder" }) do
        local probe = stubWidget()
        probe:SetSize(748, 512)
        local ok = byId[id] ~= nil and pcall(byId[id].buildPage, probe)
        local ui = ok and probe.HardcoreUI or nil
        -- The render path sizes each page to its own section. Without
        -- the sizer (old code) there is nothing to measure.
        if ok and type(ui) == "table" and type(NS.SizeSectionContent) == "function" then
            NS:SizeSectionContent(probe, ui)
        end
        local h = type(ui) == "table" and type(ui.pageContent) == "table"
            and tonumber(ui.pageContent._h) or nil
        if h == nil then
            heightsOk = false
        else
            heights[id] = h
        end
    end
    say(heightsOk and heights.check ~= nil and heights.check == 512,
        "short check page fills the viewport exactly, no floor ("
        .. tostring(heights.check) .. ")")
    say(heightsOk and heights.builder ~= nil and heights.builder >= heights.check,
        "builder scroll runs at least as tall as check (" .. tostring(heights.builder)
        .. " vs " .. tostring(heights.check) .. ")")
    -- Small viewport (380: past the check's ~340 measured chain but
    -- below the old 400 floor): the check page still fills exactly,
    -- while the taller builder keeps its measured height.
    local smallOk = true
    local smallHeights = {}
    for _, id in ipairs({ "check", "builder" }) do
        local probe = stubWidget()
        probe:SetSize(748, 380)
        if byId[id] ~= nil and pcall(byId[id].buildPage, probe) then
            local ui = probe.HardcoreUI
            NS:SizeSectionContent(probe, ui)
            smallHeights[id] = tonumber(ui.pageContent._h)
        else
            smallOk = false
        end
    end
    say(smallOk and smallHeights.check == 380,
        "small window still fills the check page exactly ("
        .. tostring(smallHeights.check) .. ")")
    -- 2.3.6 (H4): the adaptive question box fits a 380 viewport, so
    -- the builder fills it exactly like check does (pre-H4 fixed box
    -- measured 424 here and fails this). The 400-floor collapse and
    -- the missing-bottom collapse both still fail it (400, not 380).
    say(smallOk and smallHeights.builder == 380,
        "small window still fills the adaptive builder exactly ("
        .. tostring(smallHeights.builder) .. ")")
    -- Per-page stability through the real nav path: selecting on
    -- the rail must not move a page off its height. Both pages
    -- fill 380 through their own chains here; the tall-viewport
    -- range checks below prove each page keeps its own measured
    -- chain (range equals content minus viewport, per page).
    if heightsOk and NS:SelectHardcoreSection("check") then
        for _, id in ipairs({ "check", "builder" }) do
            local probe = stubWidget()
            probe:SetSize(748, 380)
            if byId[id] ~= nil and pcall(byId[id].buildPage, probe) then
                local ui = probe.HardcoreUI
                NS:SizeSectionContent(probe, ui)
                heights[id .. "AfterSelect"] = tonumber(ui.pageContent._h)
            else
                heightsOk = false
            end
        end
    else
        heightsOk = false
    end
    say(heightsOk and heights.checkAfterSelect == 380
        and heights.builderAfterSelect == 380,
        "rail selection keeps every page on its own height")
end

-- 23e. (2.3.1) Records renders designed bands in order: a
-- full-width header bar (title plus count) with body entries listed
-- one per line. Bars and titles pin both top corners; every widget
-- derives the pane width through the anchor chain, clamped inside it.
-- 2.4.0 adds the Deathlog and The Deadliest bands beside The Fallen.
do
    local recEntry = nil
    for _, entry in ipairs(entries) do
        if entry.id == "records" then
            recEntry = entry
        end
    end
    local narrow = stubWidget()
    narrow:SetSize(550, 512)
    local okRec = recEntry ~= nil and pcall(recEntry.buildPage, narrow)
    local rui = okRec and narrow.HardcoreUI or nil
    local titles = type(rui) == "table" and rui.recordBandTitles or nil
    local bandNames = { "The Fallen", "Deathlog", "The Deadliest", "Close calls", "Long Life", "Danger Ledger" }
    local seq = {}
    if type(titles) == "table" then
        seq = { titles.fallen, titles.deathlog, titles.deadliest, titles.calls, titles.life, titles.ledger }
    end
    local bandsOk = #seq == 6
    local bodies = type(rui) == "table" and {
        type(rui.recordFallen) == "table" and rui.recordFallen[1] or nil,
        type(rui.recordDeathlog) == "table" and rui.recordDeathlog[1] or nil,
        type(rui.recordDeadliest) == "table" and rui.recordDeadliest[1] or nil,
        type(rui.recordCalls) == "table" and rui.recordCalls[1] or nil,
        type(rui.recordLife) == "table" and rui.recordLife[1] or nil,
        type(rui.recordLedger) == "table" and rui.recordLedger[1] or nil,
    } or {}
    for i, band in ipairs(seq) do
        local text = type(band) == "table" and band._text or nil
        if type(text) ~= "string"
            or string.find(text, bandNames[i], 1, true) ~= 1
        then
            bandsOk = false
        end
    end
    say(bandsOk, "records bands render all six titles in order")
    -- Full width: header bars take both top corners to the pane.
    local bars = type(rui) == "table" and rui.recordBandBars or {}
    local pinnedOk = bandsOk
    local derivedOk = bandsOk
    for _, bandId in ipairs({ "fallen", "deathlog", "deadliest", "calls", "life", "ledger" }) do
        local bar = bars[bandId]
        local pts = type(bar) == "table" and bar._points or {}
        if #pts ~= 2 then
            pinnedOk = false
        end
        local w = type(bar) == "table" and bar.GetWidth ~= nil
            and tonumber(bar:GetWidth()) or nil
        if w == nil or math.abs(w - (550 - 16)) > 2 then
            derivedOk = false
        end
    end
    say(pinnedOk, "band bars pin both top corners (full width)")
    say(derivedOk, "band bars derive the pane width (534/550)")
    -- Order: the section title starts the chain, each bar anchors
    -- below the previous body, each body below the previous line.
    -- Titles ride their bars as side branches (inset text on the bar)
    -- so they never narrow the chain.
    local chain = {}
    if bandsOk and type(rui.recordFallen) == "table"
        and type(rui.recordDeathlog) == "table"
        and type(rui.recordDeadliest) == "table"
        and type(rui.recordCalls) == "table"
        and type(rui.recordLife) == "table"
        and type(rui.recordLedger) == "table"
        and type(rui.recordsTitle) == "table"
    then
        chain = { rui.recordsTitle }
        local bandWidgets = {
            { bar = bars.fallen, lines = rui.recordFallen },
            { bar = bars.deathlog, lines = rui.recordDeathlog },
            { bar = bars.deadliest, lines = rui.recordDeadliest },
            { bar = bars.calls, lines = rui.recordCalls },
            { bar = bars.life, lines = rui.recordLife },
            { bar = bars.ledger, lines = rui.recordLedger },
        }
        for _, band in ipairs(bandWidgets) do
            chain[#chain + 1] = band.bar
            if type(band.lines) == "table" then
                for _, line in ipairs(band.lines) do
                    chain[#chain + 1] = line
                end
            end
        end
    end
    -- Titles still pin to their bars (inset, not chain links).
    local titlesOk = bandsOk
    for i, bandId in ipairs({ "fallen", "deathlog", "deadliest", "calls", "life", "ledger" }) do
        local titleAnchor = type(seq[i]) == "table"
            and type(seq[i]._anchors) == "table"
            and seq[i]._anchors[1] or nil
        if type(titleAnchor) ~= "table" or titleAnchor.relativeTo ~= bars[bandId] then
            titlesOk = false
        end
    end
    say(titlesOk, "band titles ride their bars")
    local chainOk = #chain == 40
    for i = 2, #chain do
        local anchor = type(chain[i]) == "table"
            and type(chain[i]._anchors) == "table"
            and chain[i]._anchors[1] or nil
        if type(anchor) ~= "table" or anchor.relativeTo ~= chain[i - 1] then
            chainOk = false
        end
    end
    say(chainOk, "band n+1 anchors below band n")
    -- Entries flow wide: the first body line derives the full pane
    -- through the title and bar, topping 300px. The 2.3.0 chain
    -- inherits the single-anchor title's text width (~63px) instead.
    local wideOk = false
    local firstBody = bodies[1]
    if type(firstBody) == "table" and firstBody.GetWidth ~= nil then
        local w = tonumber(firstBody:GetWidth())
        wideOk = w ~= nil and w > 300
    end
    say(wideOk, "records entries flow wide off the full chain")
end
end

-- 24. (2.3.2) H1: every Survival Check row shares one left edge,
-- aligned with the verdict banner's left edge. The shared renderer
-- serves both pages, so one fresh page proves it for both.
do
    local hp = stubWidget()
    hp._h = 496
    registeredSpec.buildPage(hp)
    local hui = hp.HardcoreUI
    DossierHardcoreDBChar.lastResult = NS.Evaluate(baseInputs())
    NS:RenderTabPage(hp)
    local order = { "gear", "zone", "consumables", "talents",
        "durability", "bags", "hearth", "ranged" }
    -- Absolute left edge: walk the TOPLEFT chain back to the page.
    local function absLeft(widget, root, seen)
        if widget == nil then
            return nil
        end
        if widget == root then
            return 0
        end
        if type(widget.GetPoint) ~= "function" then
            return nil
        end
        local ok, point, relativeTo, relativePoint, x =
            pcall(widget.GetPoint, widget, 1)
        if not ok or point ~= "TOPLEFT" then
            return nil
        end
        if type(relativeTo) ~= "table" then
            return nil
        end
        local rp = relativePoint
        local extra = 0
        if rp == "TOPRIGHT" or rp == "BOTTOMRIGHT" then
            -- Anchored off the relative's right edge (the question
            -- hangs off the emblem this way): add its width.
            if type(relativeTo.GetWidth) ~= "function" then
                return nil
            end
            local okW, w = pcall(relativeTo.GetWidth, relativeTo)
            if not okW or tonumber(w) == nil then
                return nil
            end
            extra = tonumber(w)
        elseif rp ~= "TOPLEFT" and rp ~= "BOTTOMLEFT" then
            return nil
        end
        seen = seen or {}
        if seen[widget] then
            return nil
        end
        seen[widget] = true
        local base = absLeft(relativeTo, root, seen)
        if base == nil then
            return nil
        end
        return base + extra + (tonumber(x) or 0)
    end
    local edges = {}
    local edgesOk = true
    for _, id in ipairs(order) do
        local widget = type(hui.rows) == "table" and hui.rows[id] or nil
        local edge = type(widget) == "table" and absLeft(widget, hp, {}) or nil
        edges[id] = edge
        if edge == nil then
            edgesOk = false
        end
    end
    say(edgesOk, "every check row resolves a left edge off the page")
    local first = edges["gear"]
    local aligned = edgesOk and first ~= nil
    for _, id in ipairs(order) do
        if aligned and math.abs((edges[id] or -1) - first) > 1 then
            aligned = false
        end
    end
    say(aligned, "every check row shares the first row's left edge (within 1px)")
    -- Construction: the first row indents 16 past the verdict while
    -- the banner reaches 4 left of it, so the 16px icon starts at
    -- the banner's left edge; later rows chain straight down (x 0).
    local rowAnchor = hui.rows ~= nil and hui.rows.gear ~= nil
        and hui.rows.gear._anchors ~= nil and hui.rows.gear._anchors[1] or nil
    local bannerAnchor = hui.verdictBanner ~= nil
        and hui.verdictBanner._anchors ~= nil and hui.verdictBanner._anchors[1] or nil
    say(type(rowAnchor) == "table" and rowAnchor.x == 16
        and type(bannerAnchor) == "table" and bannerAnchor.x == -4,
        "first row sits 16 past the verdict, banner 4 before it")
    local chainOk = true
    for i = 2, #order do
        local widget = hui.rows[order[i]]
        local anchor = type(widget) == "table" and type(widget._anchors) == "table"
            and widget._anchors[1] or nil
        if type(anchor) ~= "table" or anchor.x ~= 0
            or anchor.relativeTo ~= hui.rows[order[i - 1]]
        then
            chainOk = false
        end
    end
    say(chainOk, "later rows chain straight down with no indent")
end

-- 25. (2.3.2) H2: unreadable is never a Pass. A fixture with the
-- ranged route unreadable renders its honest state, keeps the
-- verdict, and a stocked hunter still passes.
do
    local hp = stubWidget()
    hp._h = 496
    registeredSpec.buildPage(hp)
    local hui = hp.HardcoreUI
    DossierHardcoreDBChar.lastResult = NS.Evaluate(baseInputs())
    NS:RenderTabPage(hp)
    local rangedText = tostring(hui.rows.ranged._text)
    say(string.find(rangedText, "Not checked:", 1, true) ~= nil
        and string.find(rangedText, "Ranged slot unreadable.", 1, true) ~= nil,
        "unreadable ranged renders Not checked with its reason")
    say(string.find(rangedText, "Pass:", 1, true) == nil,
        "unreadable ranged carries no Pass text")
    say(DossierHardcoreDBChar.lastResult.verdict == "READY",
        "unreadable rows never move the verdict")
    -- Zone with no verdict and banked-but-unreadable talents agree.
    local zoneless = baseInputs({ zone = "" })
    local zoneResult = NS.Evaluate(zoneless)
    DossierHardcoreDBChar.lastResult = zoneResult
    NS:RenderTabPage(hp)
    local zoneText = tostring(hui.rows.zone._text)
    say(zoneResult.verdict == "READY"
        and string.find(zoneText, "Not checked:", 1, true) ~= nil,
        "zone with no verdict renders Not checked, never a flag")
    local talentless = baseInputs()
    talentless.unspent = nil
    local talentResult = NS.Evaluate(talentless)
    DossierHardcoreDBChar.lastResult = talentResult
    NS:RenderTabPage(hp)
    local talentText = tostring(hui.rows.talents._text)
    say(string.find(talentText, "Not checked:", 1, true) ~= nil
        and string.find(talentText, "Pass:", 1, true) == nil,
        "unreadable talents render Not checked, never Pass")
    local gearless = baseInputs({ gearSlots = {} })
    local gearResult = NS.Evaluate(gearless)
    DossierHardcoreDBChar.lastResult = gearResult
    NS:RenderTabPage(hp)
    say(string.find(tostring(hui.rows.durability._text), "Not checked:", 1, true) ~= nil,
        "durability with no gear list renders Not checked")
    -- The stocked hunter still passes everywhere: the honest state
    -- fires only when a route is unreadable.
    local stocked = baseInputs({ hasRanged = true, freeBagSlots = 6,
        hearthstoneCooldownSec = 0 })
    DossierHardcoreDBChar.lastResult = NS.Evaluate(stocked)
    NS:RenderTabPage(hp)
    local allText = ""
    for _, id in ipairs({ "gear", "zone", "consumables", "talents",
        "durability", "bags", "hearth", "ranged" }) do
        allText = allText .. tostring(hui.rows[id]._text) .. "\n"
    end
    say(string.find(allText, "Not checked:", 1, true) == nil
        and string.find(allText, "Pass:", 1, true) ~= nil,
        "readable routes still pass with no Not checked")
end

-- 26. (2.3.2) H4: the page marks the active builder type selected,
-- which is what re-tints the icon chip readable in the client. The
-- §16c icon-string lines are guards (they pass on both trees); the
-- selection drive below is the proof.
do
    local selectedOk = true
    for _, typeId in ipairs(NS.PROMPT_TYPE_ORDER or {}) do
        local button = ui.typeButtons[typeId]
        if type(button) == "table" and type(button.Click) == "function" then
            button:Click()
        end
        for _, otherId in ipairs(NS.PROMPT_TYPE_ORDER or {}) do
            local other = ui.typeButtons[otherId]
            local marked = type(other) == "table" and other.selected == true
            if (otherId == typeId) ~= marked then
                selectedOk = false
            end
        end
    end
    say(selectedOk, "clicking a type marks it selected and clears the rest")
    say(ui.typeButtons ~= nil and ui.typeButtons.keep_going ~= nil
        and ui.typeButtons.keep_going._icon ~= nil
        and ui.typeButtons.level_route._icon ~= ui.typeButtons.keep_going._icon,
        "type icons stay distinct stock strings (guard: passes on both trees)")
end

-- 28. (2.3.3 H1) Check rows use the larger template, one standard
-- step up, and still fit the measured content with no overlap.
do
    local hp = stubWidget()
    hp._h = 496
    registeredSpec.buildPage(hp)
    local hui = hp.HardcoreUI
    DossierHardcoreDBChar.lastResult = NS.Evaluate(baseInputs())
    NS:RenderTabPage(hp)
    -- Row ids fall back to the frozen order when the addon does
    -- not expose them, so the template asserts below execute on the
    -- old tree too (and fail there) instead of silently vanishing.
    local checkIds = {}
    for _, row in ipairs(NS.CHECK_ROWS or {}) do
        if type(row) == "table" and type(row.id) == "string" then
            checkIds[#checkIds + 1] = row.id
        end
    end
    if #checkIds == 0 then
        checkIds = { "gear", "zone", "consumables", "talents",
            "durability", "bags", "hearth", "ranged" }
    end
    say(NS.CHECK_ROWS ~= nil and #NS.CHECK_ROWS == 8,
        "check row order exposed for the template proof")
    local templateOk = true
    for _, id in ipairs(checkIds) do
        local widget = type(hui.rows) == "table" and hui.rows[id] or nil
        local template = type(widget) == "table" and widget._template or nil
        say(template == "GameFontHighlight",
            "check row uses the larger template (" .. tostring(id) .. ")")
        if template ~= "GameFontHighlight" then
            templateOk = false
        end
    end
    -- No clipped text: every row sits inside the measured content.
    local function absTop(widget, root, seen)
        if widget == nil then
            return nil
        end
        if widget == root then
            return 0
        end
        if type(widget.GetPoint) ~= "function" then
            return nil
        end
        local ok, point, relativeTo, relativePoint, x, y =
            pcall(widget.GetPoint, widget, 1)
        if not ok or (point ~= "TOPLEFT" and point ~= "BOTTOMLEFT") then
            return nil
        end
        if type(relativeTo) ~= "table" then
            return nil
        end
        seen = seen or {}
        if seen[widget] then
            return nil
        end
        seen[widget] = true
        local base = absTop(relativeTo, root, seen)
        if base == nil then
            return nil
        end
        local extra = 0
        if relativePoint == "BOTTOMLEFT" or relativePoint == "BOTTOMRIGHT" then
            if type(relativeTo.GetHeight) ~= "function" then
                return nil
            end
            local okH, h = pcall(relativeTo.GetHeight, relativeTo)
            if not okH or tonumber(h) == nil then
                return nil
            end
            extra = tonumber(h)
        elseif relativePoint == "TOPRIGHT" then
            -- Same height as TOPLEFT vertically: no extra.
        elseif relativePoint ~= "TOPLEFT" then
            return nil
        end
        if point == "BOTTOMLEFT" and type(widget.GetHeight) == "function" then
            local okH, h = pcall(widget.GetHeight, widget)
            if okH and tonumber(h) ~= nil then
                return base + extra + (tonumber(y) or 0) + tonumber(h)
            end
        end
        return base + extra + (tonumber(y) or 0)
    end
    local tops, fitOk, overlapOk = {}, true, true
    local contentH = type(hui.pageContent) == "table"
        and tonumber(hui.pageContent._h) or nil
    for i, id in ipairs(checkIds) do
        local widget = type(hui.rows) == "table" and hui.rows[id] or nil
        local top = type(widget) == "table" and absTop(widget, hp, {}) or nil
        local h = type(widget) == "table"
            and type(widget.GetHeight) == "function" and widget:GetHeight() or nil
        tops[i] = top
        if top == nil or h == nil or contentH == nil or top + h > contentH + 1 then
            fitOk = false
        end
        if i > 1 and (top == nil or tops[i - 1] == nil or top < tops[i - 1]) then
            overlapOk = false
        end
    end
    say(fitOk, "larger check rows still fit the measured content height")
    say(overlapOk, "larger check rows never overlap")
    -- Informational: which short-fixture rows wrap past one line
    -- (client pixels may differ; the no-overlap line above is the
    -- proof either way).
    local wrapped = {}
    for _, id in ipairs(checkIds) do
        local widget = type(hui.rows) == "table" and hui.rows[id] or nil
        if type(widget) == "table" and type(widget.GetHeight) == "function" then
            local h = widget:GetHeight()
            if tonumber(h) ~= nil and tonumber(h) > 15 then
                wrapped[#wrapped + 1] = tostring(id)
            end
        end
    end
    print("note - short-fixture rows wrapping past one line: "
        .. table.concat(wrapped, ","))
end

-- 29. (2.3.3 H2) The verdict banner wears the muted pair: deep
-- desaturated red on a veto, deep desaturated green when READY.
do
    local function bannerColor(result)
        local hp = stubWidget()
        hp._h = 496
        registeredSpec.buildPage(hp)
        local hui = hp.HardcoreUI
        DossierHardcoreDBChar.lastResult = result
        NS:RenderTabPage(hp)
        return type(hui.verdictBanner) == "table"
            and hui.verdictBanner._color or nil
    end
    local function matches(color, r, g, b)
        return type(color) == "table"
            and tonumber(color[1]) == r
            and tonumber(color[2]) == g
            and tonumber(color[3]) == b
    end
    local vetoInputs = baseInputs()
    vetoInputs.unspent = 2
    local vetoResult = NS.Evaluate(vetoInputs)
    local fixColor = bannerColor(vetoResult)
    say(matches(fixColor, 0.45, 0.16, 0.15),
        "veto banner is deep desaturated red, never full-saturation danger")
    say(not matches(fixColor, 0.95, 0.42, 0.36),
        "veto banner leaves the old danger red behind")
    local readyColor = bannerColor(NS.Evaluate(baseInputs()))
    say(matches(readyColor, 0.16, 0.32, 0.18),
        "READY banner is deep desaturated green, never flat card gray")
    say(not matches(readyColor, 0.09, 0.12, 0.14),
        "READY banner leaves the old card gray behind")
end

-- 30. (2.3.3 H3) Trinkets sit out the gear-vs-level check: an
-- iLvl-1 trinket pair passes, the same gap on feet vetoes.
do
    local function trinketGear(trinketIlvl, feetIlvl)
        return gearFixture(22, {
            ["Trinket 1"] = { itemLevel = trinketIlvl, equipLoc = "INVTYPE_TRINKET",
                durabilityCurrent = 100, durabilityMax = 100 },
            ["Trinket 2"] = { itemLevel = trinketIlvl, equipLoc = "INVTYPE_TRINKET",
                durabilityCurrent = 100, durabilityMax = 100 },
            ["Feet"] = { itemLevel = feetIlvl, equipLoc = "INVTYPE_FEET",
                durabilityCurrent = 100, durabilityMax = 100 },
        })
    end
    local trinketResult = NS.Evaluate(baseInputs({ gearSlots = trinketGear(1, 22) }))
    say(trinketResult.verdict == "READY",
        "iLvl-1 trinkets pass the gear check")
    say(trinketResult.details.gearWorstSlot ~= nil
        and not string.find(tostring(trinketResult.details.gearWorstSlot), "Trinket", 1, true),
        "a trinket is never the worst slot")
    say(trinketResult.details.gearCountedSlots == 14
        and trinketResult.details.gearAverage == 22.0,
        "trinkets leave the average and the counted slots")
    local feetResult = NS.Evaluate(baseInputs({ gearSlots = trinketGear(22, 1) }))
    say(feetResult.verdict == "FIX BEFORE CONTINUING"
        and string.find(flagText(feetResult), "Feet", 1, true) ~= nil,
        "the same iLvl-1 gap on feet still vetoes (guard: fails nowhere)")
end

-- 31. (2.3.3 H4) Above the band is a pass with honest words: the
-- zone note says above the band, never inside, and raises no flag.
do
    -- Silverpine tops out at 20, so level 24 rides above it while
    -- every other fixture value stays in its passing band.
    local aboveInputs = baseInputs({ level = 24, zone = "Silverpine Forest" })
    local aboveResult = NS.Evaluate(aboveInputs)
    say(aboveResult.verdict == "READY",
        "above the band stays a pass (guard: fails nowhere)")
    say(aboveResult.details.zoneNote ==
        "Silverpine Forest expects level 10-20; level 24 is above the band.",
        "above-band note names the band (fails on inside-range wording)")
    local hp = stubWidget()
    hp._h = 496
    registeredSpec.buildPage(hp)
    local hui = hp.HardcoreUI
    DossierHardcoreDBChar.lastResult = aboveResult
    NS:RenderTabPage(hp)
    local zoneText = tostring(hui.rows.zone._text)
    say(string.find(zoneText, "above the band", 1, true) ~= nil
        and string.find(zoneText, "inside the range", 1, true) == nil,
        "rendered zone row says above the band, never inside")
    -- Thresholds untouched: thin margin still flags, below still vetoes.
    local thinResult = NS.Evaluate(baseInputs({ level = 16, zone = "Redridge Mountains" }))
    say(thinResult.verdict == "FIX BEFORE CONTINUING"
        and string.find(flagText(thinResult), "thin", 1, true) ~= nil,
        "thin margin above the minimum still flags (guard)")
    local insideResult = NS.Evaluate(baseInputs({ level = 24, zone = "Redridge Mountains" }))
    say(string.find(tostring(insideResult.details.zoneNote), "inside the range", 1, true) ~= nil,
        "inside the range wording is unchanged (guard)")
end

-- 32. (2.3.3 H5) Scroll range equals measured content height, and
-- the wheel can never leave [0, range]. Per page, short then tall.
do
    -- The rail entries dispatch to these same builders (Register
    -- sectionPage closures); calling them directly exercises the
    -- identical page path without the §23-local entry table.
    local sectionBuilders = {
        check = NS.BuildCheckPage,
        records = NS.BuildRecordsPage,
        builder = NS.BuildBuilderPage,
    }
    local function buildSized(id, width, height)
        if type(sectionBuilders[id]) ~= "function" then
            return nil, nil
        end
        local probe = stubWidget()
        probe:SetSize(width, height)
        if not pcall(sectionBuilders[id], NS, probe) then
            return nil, nil
        end
        local ui = probe.HardcoreUI
        NS:SizeSectionContent(probe, ui)
        return probe, ui
    end
    local function wheel(scroll, delta, times)
        local script = type(scroll) == "table"
            and type(scroll.GetScript) == "function"
            and scroll:GetScript("OnMouseWheel") or nil
        if type(script) ~= "function" then
            return false
        end
        for _ = 1, times do
            script(scroll, delta)
        end
        return true
    end
    local function offsetOf(scroll)
        if type(scroll) ~= "table"
            or type(scroll.GetVerticalScroll) ~= "function"
        then
            return nil
        end
        local ok, value = pcall(scroll.GetVerticalScroll, scroll)
        if not ok or tonumber(value) == nil then
            return nil
        end
        return tonumber(value)
    end
    local function rangeOf(scroll)
        if type(scroll) ~= "table"
            or type(scroll.GetVerticalScrollRange) ~= "function"
        then
            return nil
        end
        local ok, value = pcall(scroll.GetVerticalScrollRange, scroll)
        if not ok or tonumber(value) == nil then
            return nil
        end
        return tonumber(value)
    end
    for _, id in ipairs({ "check", "records", "builder" }) do
        -- Short fixture: tall viewport, content fits, range is 0.
        -- Records carries six bands since 2.4.0, so its fitting
        -- viewport is taller; the proof is the same (fits, no range).
        do
            local probe, ui = buildSized(id, 748, id == "records" and 1024 or 512)
            local scroll = type(ui) == "table" and ui.pageScroll or nil
            local range = type(scroll) == "table" and rangeOf(scroll) or nil
            local contentH = type(ui) == "table"
                and type(ui.pageContent) == "table"
                and tonumber(ui.pageContent._h) or nil
            local shortH = id == "records" and 1024 or 512
            say(range == 0,
                id .. " short page carries no scroll range")
            say(contentH ~= nil and contentH == shortH,
                id .. " short content still fills the viewport")
            if type(scroll) == "table" and range == 0 then
                wheel(scroll, -1, 10)
                say(offsetOf(scroll) == 0,
                    id .. " short page ignores the wheel (fails on 2.3.2)")
            else
                say(false, id .. " short page ignores the wheel (fails on 2.3.2)")
            end
        end
        -- Tall fixture: short viewport, content overflows by range.
        do
            local probe, ui = buildSized(id, 748, 200)
            local scroll = type(ui) == "table" and ui.pageScroll or nil
            local range = type(scroll) == "table" and rangeOf(scroll) or nil
            local contentH = type(ui) == "table"
                and type(ui.pageContent) == "table"
                and tonumber(ui.pageContent._h) or nil
            -- The scroll sizes off its page anchors (no _h), so read
            -- it the way the range math does.
            local scrollH = nil
            if type(scroll) == "table"
                and type(scroll.GetHeight) == "function"
            then
                local okH, h = pcall(scroll.GetHeight, scroll)
                if okH and tonumber(h) ~= nil then
                    scrollH = tonumber(h)
                end
            end
            say(range ~= nil and contentH ~= nil and scrollH ~= nil
                and range == contentH - scrollH,
                id .. " tall range equals measured content minus viewport"
                .. " (range=" .. tostring(range) .. " content="
                .. tostring(contentH) .. " scroll=" .. tostring(scrollH) .. ")")
            if type(scroll) == "table" and range ~= nil and range > 0 then
                wheel(scroll, -1, 50)
                say(offsetOf(scroll) == range,
                    id .. " tall page stops exactly at its end (fails on 2.3.2)")
                wheel(scroll, 1, 3)
                say(offsetOf(scroll) == range - 60,
                    id .. " tall page still scrolls back up")
                wheel(scroll, 1, 50)
                say(offsetOf(scroll) == 0,
                    id .. " tall page stops exactly at its top")
            else
                say(false, id .. " tall page stops exactly at its end (fails on 2.3.2)")
                say(false, id .. " tall page still scrolls back up")
                say(false, id .. " tall page stops exactly at its top")
            end
        end
    end
    -- The builder's inner scrollers clamp too: the 4px type list and
    -- the long prompt output.
    do
        local probe, ui = buildSized("builder", 748, 512)
        -- A type click fills the output box (empty until then), the
        -- same real click path the builder tests drive.
        if type(ui) == "table" and type(ui.typeButtons) == "table"
            and type(ui.typeButtons.level_route) == "table"
            and type(ui.typeButtons.level_route.Click) == "function"
        then
            ui.typeButtons.level_route:Click()
        end
        local typeList = type(ui) == "table" and ui.builderTypeList or nil
        local typeRange = type(typeList) == "table" and rangeOf(typeList) or nil
        if type(typeList) == "table" and typeRange ~= nil and typeRange > 0 then
            wheel(typeList, -1, 10)
            say(offsetOf(typeList) == typeRange,
                "type list stops exactly at its end (fails on 2.3.2)")
            wheel(typeList, 1, 10)
            say(offsetOf(typeList) == 0,
                "type list stops exactly at its top")
        else
            say(false, "type list stops exactly at its end (fails on 2.3.2)")
            say(false, "type list stops exactly at its top")
        end
        local output = type(ui) == "table" and ui.builderOutputScroll or nil
        local outRange = type(output) == "table" and rangeOf(output) or nil
        if type(output) == "table" and outRange ~= nil and outRange > 0 then
            wheel(output, -1, 200)
            say(offsetOf(output) == outRange,
                "prompt output stops exactly at its end (fails on 2.3.2)"
                .. " (offset=" .. tostring(offsetOf(output))
                .. " range=" .. tostring(outRange) .. ")")
            wheel(output, 1, 200)
            say(offsetOf(output) == 0,
                "prompt output stops exactly at its top")
        else
            say(false, "prompt output stops exactly at its end (fails on 2.3.2)"
                .. " (range=" .. tostring(outRange) .. ")")
            say(false, "prompt output stops exactly at its top")
        end
    end
end

-- 27. (2.3.2, H2 2.3.5): the client selftest is gone. Every proof
-- above now runs directly: shared left edge in test 24, unreadable
-- and readable models in 23f, the live question box in 16c, no Update
-- row in 16d, type selection in test 26, larger rows in test 28, the
-- banner pair in test 29, trinkets in test 30, above-band in test 31,
-- wheel clamps in 23f.

-- 2.3.4: Forever is an official Blizzard release. The assembled
-- Hardcore prompt carries the new block verbatim and none of the
-- old fragments.
do
    local NEW234 = [[Context: this character is played on WoW Forever, an official Blizzard release — not retail WoW and not Classic Era. The world is vanilla-era Azeroth (level cap 60) with custom features and tuning layered on top, so details can differ from other versions of the game. Trust the character data in this prompt over assumptions from other versions of the game.]]
    local okAsm, asm = pcall(NS.AssembleHardcorePrompt, "keep_going", baseInputs(), "", nil)
    local text = (okAsm and type(asm) == "string") and asm or ""
    say(text:find(NEW234, 1, true) ~= nil, "forever block is official release")
    say(text:find("custom World of Warcraft server", 1, true) == nil
        and text:find("any official version", 1, true) == nil
        and text:find("Blizzard's Classic", 1, true) == nil,
        "forever block has no old wording")
    -- 2.3.5 (H2): the client selftest is gone; the two direct asserts
    -- above carry the same proof, so no quoter remains.
end

-- 28. (2.4.0, F6/F7): Deathlog pull ordering plus Deadliest stats, local
-- and historical (db_vanilla snapshot aggregates shipped in the addon).
-- Synthetic fixtures only: invented names on impossible dates, exercising
-- the logic against Deathlog's real table and field shapes. They prove the
-- ordering guarantee and the full statistics, never real deaths, and never
-- leave this file.
do
    _G.deathlog_data = {
        ["B-Realm"] = {
            [101] = { name = "TestBeta", level = 20, date = 300, guild = "TG",
                class_id = 1, race_id = 2, map_pos = "10,20",
                source_id = 7, map_id = 30, last_words = "oops" },
            [102] = { name = "TestAlpha", level = 10, date = 100,
                source_id = 7, map_id = 31 },
            [103] = { name = "TestDelta", level = 40, date = 50,
                source_id = 9, map_id = 40 },
        },
        ["A-Realm"] = {
            [201] = { name = "TestGamma", level = 30, date = 200,
                source_id = 8, map_id = 20 },
        },
        ["__personal__"] = { "must be ignored by the realm list" },
    }
    _G.deathlog_personal_data = {
        [301] = { name = "TestSolo", level = 5, date = 250,
            source_id = 8, map_id = 20,
            extra_data = { realm = "A-Realm" } },
    }
    local realms = NS.DeathlogRealms()
    say(#realms == 2 and realms[1] == "A-Realm" and realms[2] == "B-Realm",
        "deathlog realms sorted, personal view excluded")
    local all = NS.DeathlogAllDeaths()
    local names = {}
    for _, row in ipairs(all.realmRows) do
        names[#names + 1] = row.name
    end
    say(#names == 4
            and names[1] == "TestGamma"
            and names[2] == "TestBeta"
            and names[3] == "TestAlpha"
            and names[4] == "TestDelta",
        "all deaths realm-first grouped, latest first within")
    local pnames = {}
    for _, row in ipairs(all.personalRows) do
        pnames[#pnames + 1] = row.name
    end
    say(#pnames == 1 and pnames[1] == "TestSolo"
            and all.personalRows[1].personal == true,
        "personal deaths come last")
    local beta = all.realmRows[2]
    say(beta ~= nil and beta.level == 20 and beta.guild == "TG"
            and beta.x == 10 and beta.y == 20
            and beta.lastwords == "oops"
            and beta.realm == "B-Realm",
        "row carries real deathlog fields only")
    local stats = NS.DeathlogDeadliest(all)
    local entries = type(stats) == "table" and stats.entries or {}
    say(#entries == 3, "deadliest ranks every killer")
    local first, second, third = entries[1], entries[2], entries[3]
    say(first ~= nil and first.kills == 2
            and second ~= nil and second.kills == 2
            and third ~= nil and third.kills == 1,
        "deadliest counts group every pulled death")
    say(first ~= nil and first.killer == "Source 8"
            and first.zone == "Map 20",
        "killer tie prefers the smaller zone, top killer first")
    say(second ~= nil and second.killer == "Source 7"
            and second.zone == "Map 30",
        "runner-up pairs its own top zone")
    local zsum = 0
    if first ~= nil and type(first.zones) == "table" then
        for _, z in ipairs(first.zones) do
            zsum = zsum + (tonumber(z.kills) or 0)
        end
    end
    say(zsum == 2 and first.kills == 2, "entries carry full per-zone counts")
    local line = first ~= nil and NS.FormatDeadliestEntry(first) or nil
    say(type(line) == "string"
            and line:find("Killer:", 1, true) ~= nil
            and line:find("Zone:", 1, true) ~= nil
            and line:find("Source 8", 1, true) ~= nil,
        "entries carry killer and zone labels, top killer named")
    local row = beta ~= nil and NS.FormatDeathlogRow(beta) or nil
    say(type(row) == "string"
            and row:find("TestBeta", 1, true) ~= nil
            and row:find("20", 1, true) ~= nil,
        "all deaths rows render name and level")
    _G.DeathNotificationLib = { FormatPlaytime = function(s) return tostring(s) .. "s" end }
    local timed = NS.NormalizeDeathlogEntry({ name = "Timed", level = 1, date = 10, played = 61 }, "R")
    local tline = timed ~= nil and NS.FormatDeathlogRow(timed) or nil
    _G.DeathNotificationLib = nil
    say(tline ~= nil and tline:find("played 61s", 1, true) ~= nil,
        "rows carry stored playtime when present")
    _G.deathlog_data = nil
    _G.deathlog_personal_data = nil
    say(NS.DeathlogAvailable() == false, "no deathlog tables, not available")
    local empty = NS.DeathlogAllDeaths()
    say(#empty.realmRows == 0 and #empty.personalRows == 0,
        "empty tables pull empty, never error")
    local emptyStats = NS.DeathlogDeadliest(empty)
    say(type(emptyStats) == "table" and #emptyStats.entries == 0,
        "empty pull yields no deadliest entries")
    say(NS.FormatDeathlogRow(nil) == nil
            and NS.FormatDeadliestEntry(nil) == nil
            and NS.FormatDeathlogDate(nil) == "?",
        "formatters stay nil-safe")
    say(NS.NormalizeDeathlogEntry({ name = "NoDate" }, "R") == nil
            and NS.NormalizeDeathlogEntry("nope", "R") == nil,
        "dateless and nontable entries never enter the pull")
    local hist = NS.DeathlogHistory
    say(type(hist) == "table"
            and hist.snapshot == "2026-03-22"
            and hist.total == 1237635
            and hist.named + hist.unnamed == hist.total,
        "historical aggregates ship snapshot, totals that add up")
    local hsum = 0
    local hsorted = true
    if type(hist) == "table" and type(hist.bands) == "table" then
        for _, b in ipairs(hist.bands) do
            hsum = hsum + (tonumber(b.deaths) or 0)
        end
    end
    if type(hist) == "table" and type(hist.creatures) == "table" then
        for i = 2, #hist.creatures do
            if (tonumber(hist.creatures[i].kills) or 0) > (tonumber(hist.creatures[i - 1].kills) or 0) then
                hsorted = false
            end
        end
    end
    say(hsum == 1237635 and hsorted,
        "bands cover every death, killers rank most-kills-first")
    local htop = type(hist) == "table" and type(hist.creatures) == "table" and hist.creatures[1] or nil
    say(htop ~= nil and htop.name == "Kobold Miner"
            and htop.kills == 18701 and htop.zone == "Elwynn Forest",
        "top historical killer is named with its zone")
    local hzone = type(hist) == "table" and type(hist.zones) == "table" and hist.zones[1] or nil
    say(hzone ~= nil and hzone.name == "Elwynn Forest" and hzone.deaths == 127823,
        "top historical zone is named with its deaths")
    local credit = NS.HistoryCredit()
    say(type(credit) == "string"
            and credit:find("2026-03-22", 1, true) ~= nil
            and credit:find("1237635", 1, true) ~= nil,
        "credit line carries snapshot date and dataset size")
    local hline = htop ~= nil and NS.FormatHistoryKiller(htop) or nil
    say(type(hline) == "string"
            and hline:find("Killer:", 1, true) ~= nil
            and hline:find("Zone:", 1, true) ~= nil
            and hline:find("Kobold Miner", 1, true) ~= nil,
        "historical rows name killer and zone like local rows")
    say(NS.FormatHistoryKiller(nil) == nil,
        "history formatter stays nil-safe")
end

print("passed: " .. tostring(passed))
