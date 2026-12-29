local _, ns = ...

-- Survival-state checks (WP1-WP5). Pure evaluation over the inputs table
-- built by Collect.lua: no WoW API calls here, so the harness can drive
-- every check with fixtures. Precondition: inputs.level is a number
-- (Collect aborts the run otherwise).
--
-- Thresholds live here, next to the checks, easy to tune.
ns.GEAR_AVG_LAG_MAX = 10
ns.GEAR_SLOT_LAG_MAX = 15
ns.POTION_MIN = 3
ns.BANDAGE_MIN = 5
ns.FOOD_MIN = 5
ns.WATER_MIN = 5
ns.DURABILITY_MIN_PCT = 0.20
-- 2.3.1: the three route-backed additions. Bag space vetoes only on a
-- genuine zero; the hearthstone cooldown is transient so it warns.
ns.FREE_BAG_MIN = 1

-- Flags sort worst-first by severity. Scheme: broken gear 1000, zone
-- below minimum 200 + levels short, low durability 100 + percent short,
-- thin zone margin 50, unspent points 20 + count, consumable shortfall
-- 10 + items short, gear lag the lag amount itself.
local SEV_BROKEN = 1000
local SEV_ZONE_BELOW = 200
local SEV_DURA_LOW = 100
local SEV_ZONE_THIN = 50
local SEV_TALENT = 20
local SEV_CONSUMABLE = 10

-- 2.3.3 (H3): trinkets read armor item levels but are not armor -
-- an iLvl-1 trinket can be the correct choice at 60, so both
-- trinket slots sit out the gear-vs-level check entirely: never
-- the worst slot, never in the average or the counted slots.
local EXCLUDED_SLOTS = {
    Shirt = true,
    Tabard = true,
    ["Trinket 1"] = true,
    ["Trinket 2"] = true,
}

-- Each flag also names its check ("gear", "zone", "consumables", "talents",
-- "durability", plus the 2.3.1 "bags", "hearth", "ranged") for the tab
-- page rows. Display metadata only: verdict, ordering, and export text
-- are unchanged from 1.0.
local function AddFlag(flags, order, severity, text, check)
    order[1] = order[1] + 1
    flags[#flags + 1] = { severity = severity, text = text, index = order[1], check = check }
end

-- Warnings ride alongside flags for advisory states that must show
-- (amber) without vetoing: same shape, separate list, verdict ignores
-- them. A warning may only name data it actually read, like a flag.
local function AddWarning(warnings, order, severity, text, check)
    order[1] = order[1] + 1
    warnings[#warnings + 1] = { severity = severity, text = text, index = order[1], check = check }
end

local function CountedSlots(slots, mainHandTwoHanded)
    local counted = {}
    for _, slot in ipairs(slots or {}) do
        if not EXCLUDED_SLOTS[slot.label] then
            if slot.label ~= "Off Hand" or not mainHandTwoHanded then
                counted[#counted + 1] = slot
            end
        end
    end
    return counted
end

local function CheckGear(inputs, flags, order, details)
    local mainHandTwoHanded = false
    for _, slot in ipairs(inputs.gearSlots or {}) do
        if slot.label == "Main Hand"
            and slot.item
            and slot.item.equipLoc == "INVTYPE_2HWEAPON"
        then
            mainHandTwoHanded = true
        end
    end

    local counted = CountedSlots(inputs.gearSlots, mainHandTwoHanded)
    local total, worstLag, worstLabel, worstEmpty = 0, -1, nil, false

    for _, slot in ipairs(counted) do
        local itemLevel = (slot.item and slot.item.itemLevel) or 0
        local lag = inputs.level - itemLevel
        total = total + itemLevel

        if lag > worstLag then
            worstLag = lag
            worstLabel = slot.label
            worstEmpty = slot.item == nil
        end
    end

    local average = 0
    if #counted > 0 then
        average = total / #counted
    end

    local averageLag = inputs.level - average
    details.gearAverage = average
    details.gearCountedSlots = #counted
    details.gearWorstSlot = worstLabel
    details.gearWorstLag = worstLag

    if averageLag > ns.GEAR_AVG_LAG_MAX then
        AddFlag(flags, order, averageLag, string.format(
            "Gear average item level %.1f lags level %d by %.1f (more than %d).",
            average, inputs.level, averageLag, ns.GEAR_AVG_LAG_MAX), "gear")
    end

    if worstLag ~= nil and worstLag > ns.GEAR_SLOT_LAG_MAX and worstLabel ~= nil then
        local what
        if worstEmpty then
            what = string.format("%s is empty - counts as item level 0, %d behind level %d.",
                worstLabel, worstLag, inputs.level)
        else
            what = string.format("%s lags level %d by %d (more than %d).",
                worstLabel, inputs.level, worstLag, ns.GEAR_SLOT_LAG_MAX)
        end
        AddFlag(flags, order, worstLag, what, "gear")
    end
end

local function CheckZone(inputs, flags, order, details)
    local zone = inputs.zone
    -- The lookup uses the parent zone when the client resolves one the
    -- table knows: zone text can name a subzone (Lakeshire Inn) while the
    -- parent map names the real zone (Redridge Mountains). The subzone
    -- rides along for flavor but never feeds this lookup. Thresholds and
    -- wording below are unchanged; only this data route moved.
    local parent = inputs.parentZone
    if type(parent) == "string" and parent ~= "" and ns.ZONES and ns.ZONES[parent] ~= nil then
        zone = parent
    end
    details.zone = zone
    if type(inputs.subzone) == "string" and inputs.subzone ~= "" then
        details.subzone = inputs.subzone
    end

    if type(zone) ~= "string" or zone == "" then
        details.zoneNote = "zone unreadable - no zone verdict."
        return
    end

    local entry = ns.ZONES and ns.ZONES[zone]

    if entry == nil then
        details.zoneNote = string.format("Unknown zone %q - no verdict.", zone)
        return
    end

    if entry.safe then
        details.zoneNote = string.format("%s is a safe capital - pass.", zone)
        return
    end

    details.zoneMin = entry.min
    details.zoneMax = entry.max

    if inputs.level < entry.min then
        AddFlag(flags, order, SEV_ZONE_BELOW + (entry.min - inputs.level), string.format(
            "%s expects level %d-%d; level %d is below the minimum.",
            zone, entry.min, entry.max, inputs.level), "zone")
    elseif inputs.level <= entry.min + 1 then
        AddFlag(flags, order, SEV_ZONE_THIN, string.format(
            "%s expects level %d-%d; level %d has a thin %d-level margin.",
            zone, entry.min, entry.max, inputs.level, inputs.level - entry.min), "zone")
    elseif inputs.level > entry.max then
        -- 2.3.3 (H4): above the band is a pass with honest words.
        -- The logic is unchanged (the danger is being UNDER the
        -- band); only the evidence text stops claiming "inside".
        details.zoneNote = string.format(
            "%s expects level %d-%d; level %d is above the band.",
            zone, entry.min, entry.max, inputs.level)
    else
        details.zoneNote = string.format(
            "%s expects level %d-%d; level %d is inside the range.",
            zone, entry.min, entry.max, inputs.level)
    end
end

local function CountCategory(bags, ids)
    local total = 0
    for _, id in ipairs(ids) do
        total = total + (tonumber(bags and bags[id]) or 0)
    end
    return total
end

local function CheckConsumables(inputs, flags, order, details)
    local lists = ns.CONSUMABLES or {}
    local counts = {
        potion = CountCategory(inputs.bags, lists.potion or {}),
        bandage = CountCategory(inputs.bags, lists.bandage or {}),
        food = CountCategory(inputs.bags, lists.food or {}),
        water = CountCategory(inputs.bags, lists.water or {}),
    }
    details.consumables = counts

    -- WP-G: the fixed v1 targets became the current level band's targets.
    -- The 20-29 band keeps the v1 minimums, so v1 behavior is unchanged
    -- at the levels the v1 harness pins. Outside a known band the v1
    -- constants stand in, never a guess.
    local band = nil

    if type(ns.BandForLevel) == "function" then
        band = ns.BandForLevel(inputs.level)
    end

    if type(ns.BandLabel) == "function" then
        details.consumableBand = ns.BandLabel(band)
    end

    local needs = {
        { key = "potion", label = "Health potions", minimum = (band and band.potion) or ns.POTION_MIN },
        { key = "bandage", label = "Bandages", minimum = (band and band.bandage) or ns.BANDAGE_MIN },
        { key = "food", label = "Food", minimum = (band and band.food) or ns.FOOD_MIN },
    }

    local usesMana = inputs.class ~= nil
        and ns.MANA_CLASSES
        and ns.MANA_CLASSES[inputs.class] == true
    if usesMana then
        needs[#needs + 1] = { key = "water", label = "Water/drink", minimum = (band and band.water) or ns.WATER_MIN }
    elseif inputs.class == nil then
        details.waterSkipped = "class unknown"
    else
        details.waterSkipped = "not a mana class"
    end

    for _, need in ipairs(needs) do
        local have = counts[need.key] or 0
        if have < need.minimum then
            AddFlag(flags, order, SEV_CONSUMABLE + (need.minimum - have), string.format(
                "%s: %d (need %d or more).", need.label, have, need.minimum), "consumables")
        end
    end
end

local function CheckTalents(inputs, flags, order, details)
    details.unspent = inputs.unspent
    -- The resolution tier rides along so the report can quote the
    -- route: client API, derived from level and spent trees, or
    -- unreadable. A missing source means pre-tier inputs and reads
    -- exactly like 2.2.
    details.talentSource = inputs.unspentSource

    if inputs.unspent == nil then
        details.talentNote = "unspent points unreadable - no talent verdict."
        return
    end

    if inputs.unspent > 0 then
        AddFlag(flags, order, SEV_TALENT + inputs.unspent, string.format(
            "Unspent talent points: %d - spend them; banked survival is wasted.",
            inputs.unspent), "talents")
    end
end

-- Splits a diet string ("Meat, Fish") into its words.
local function DietWords(diet)
    local words = {}
    if type(diet) ~= "string" then
        return words
    end
    for word in string.gmatch(diet, "([^,%s]+)") do
        words[#words + 1] = word
    end
    return words
end

-- Hunter pet food through the Combat pet route: the pet's diet words
-- from Core's collector, counted against the Hardcore diet table.
-- Warlock demons eat nothing (shards cover warlocks separately) and
-- every other class has no pet-food verdict at all.
local function CheckPetFood(inputs, flags, order, details)
    if inputs.class ~= "Hunter" then
        return
    end
    local pet = inputs.pet
    if type(pet) ~= "table" or pet.status == nil then
        details.petNote = "pet state unreadable - no pet-food verdict."
        return
    end
    if pet.status ~= "out" and pet.status ~= "dismissed" then
        details.petNote = "no pet out - no pet-food verdict."
        return
    end
    local words = DietWords(pet.diet)
    local lists = ns.PET_FOOD_IDS or {}
    local counted, named, missing = 0, {}, {}
    for _, word in ipairs(words) do
        local ids = lists[word]
        if type(ids) ~= "table" then
            missing[#missing + 1] = word
        else
            named[#named + 1] = word
            for _, id in ipairs(ids) do
                counted = counted + (tonumber(inputs.bags and inputs.bags[id]) or 0)
            end
        end
    end
    -- An uncovered diet leaves no count: there is nothing to count
    -- against, so readers see the note, never a zero that looks
    -- measured. Covered words (even partly) still report the count.
    if #named == 0 then
        details.petNote = "diet " .. tostring(pet.diet or "?")
            .. " not covered - no pet-food verdict."
        return
    end
    details.petFood = counted
    if #missing > 0 then
        details.petNote = "diet " .. table.concat(missing, "/")
            .. " not covered; counting " .. table.concat(named, "/") .. " only."
    end
    if counted <= 0 then
        AddFlag(flags, order, SEV_CONSUMABLE + 1, string.format(
            "No pet food for a %s-eating pet (0 in bags) - feed %s.",
            table.concat(named, "/"), tostring(pet.name or "the pet")), "consumables")
    elseif details.petNote == nil then
        details.petNote = string.format("%d %s food in bags.",
            counted, table.concat(named, "/"))
    end
end

-- Ranged detection lives in Collect.lua (ns.HasRangedEquipped, over the
-- same gear slots Collect builds): one route, shared by collection and
-- evaluation. Resolved at call time so load order never matters.
local function HasRangedEquipped(slots)
    if type(ns.HasRangedEquipped) == "function" then
        return ns.HasRangedEquipped(slots)
    end
    return false
end

-- Hunter ammunition, read from the ammo slot itself - never an
-- item-ID list. Only applies with a ranged weapon equipped.
local function CheckAmmo(inputs, flags, order, details)
    if inputs.class ~= "Hunter" then
        return
    end
    details.hasRanged = HasRangedEquipped(inputs.gearSlots)
    if not details.hasRanged then
        details.ammoNote = "no ranged weapon equipped - no ammo verdict."
        return
    end
    local ammo = tonumber(inputs.ammo)
    if ammo == nil then
        details.ammoNote = "ammo count unreadable - no ammo verdict."
        return
    end
    details.ammo = ammo
    if ammo <= 0 then
        AddFlag(flags, order, SEV_CONSUMABLE + 2,
            "No ammunition in the ammo slot - ranged attacks stop.", "consumables")
    else
        details.ammoNote = string.format("%d shots in the ammo slot.", ammo)
    end
end

-- Warlock soul shards, counted through Dossier's own bags.
local function CheckShards(inputs, flags, order, details)
    if inputs.class ~= "Warlock" then
        return
    end
    local shards = tonumber(inputs.shards)
    if shards == nil then
        details.shardNote = "soul shard count unreadable - no shard verdict."
        return
    end
    details.shards = shards
    if shards <= 0 then
        AddFlag(flags, order, SEV_CONSUMABLE + 1,
            "No soul shards - no summon, no soulstone, no healthstone.", "consumables")
    else
        details.shardNote = string.format("%d soul shards in bags.", shards)
    end
end

-- The hearthstone every class carries. A hand-built input without
-- the field predates the check and is not a veto; a real run always
-- carries the field, and false there means left it behind.
local function CheckHearthstone(inputs, flags, order, details)
    if inputs.hearthstone == nil then
        return
    end
    if inputs.hearthstone == true then
        details.hearthstoneNote = "hearthstone carried."
        return
    end
    AddFlag(flags, order, SEV_CONSUMABLE + 1,
        "No hearthstone carried - the fastest way out is missing.", "consumables")
end

-- 2.3.1: free bag slots, through Dossier's own bag sections
-- (numSlots minus usedSlots, computed in Collect). Nil means the route
-- was unreadable and stays silent; zero vetoes because quest items and
-- loot then have nowhere to go.
local function CheckBagSpace(inputs, flags, order, details)
    local free = tonumber(inputs.freeBagSlots)
    if free == nil then
        return
    end
    details.freeBagSlots = math.floor(free)
    if free < (tonumber(ns.FREE_BAG_MIN) or 1) then
        AddFlag(flags, order, SEV_CONSUMABLE + 3,
            "No free bag slots - quest items and loot have nowhere to go.", "bags")
    end
end

-- 2.3.1: hearthstone cooldown, through GetItemCooldown on the carried
-- hearthstone. Transient, so it warns (amber) instead of vetoing: the
-- stone is there, just busy. Nil (no API, no clock) stays silent, and
-- 0 (ready) leaves no trace - ready is the unremarkable state.
local function CheckHearthstoneCooldown(inputs, warnings, order, details)
    local remaining = tonumber(inputs.hearthstoneCooldownSec)
    if remaining == nil then
        return
    end
    details.hearthstoneCooldownSec = math.floor(remaining)
    if remaining > 0 then
        local minutes = math.floor(remaining / 60)
        local when
        if minutes >= 1 then
            when = tostring(minutes) .. " more minute" .. (minutes == 1 and "" or "s")
        else
            when = tostring(math.floor(remaining)) .. " more seconds"
        end
        AddWarning(warnings, order, SEV_CONSUMABLE,
            "Hearthstone on cooldown (" .. when
            .. ") - the fastest way out is busy, wait it out somewhere safe.", "hearth")
    end
end

-- 2.3.1: the ranged slot, through the client slot route (Collect)
-- with the equip-location scan behind it. A hunter whose gear was
-- read and carries no ranged weapon vetoes: no ranged attack means
-- no safe tag and no finish. Unreadable gear (nil, or an empty slot
-- list that proves nothing was read) stays silent.
-- 2.3.5 (H3): scoped by the client's slot verdict, never a class
-- list. rangedSlot == false means this character has no ranged slot:
-- no row, no flag, the verdict ignores it. A slot with nothing
-- equipped vetoes only hunters; other classes pass with an honest
-- optional note. rangedSlot == nil means the client could not answer
-- and preserves the pre-2.3.5 Hunter-gated behavior exactly.
local function CheckRangedWeapon(inputs, flags, order, details)
    details.rangedSlot = inputs.rangedSlot
    if inputs.rangedSlot == false then
        return
    end
    if inputs.class ~= "Hunter" and inputs.rangedSlot ~= true then
        return
    end
    if inputs.hasRanged == nil then
        return
    end
    if type(ns.HasRangedEquipped) ~= "function" then
        return
    end
    if type(inputs.gearSlots) ~= "table" or #inputs.gearSlots == 0 then
        details.rangedNote = "gear unreadable - no ranged verdict."
        return
    end
    details.hasRanged = inputs.hasRanged
    if inputs.hasRanged == false then
        if inputs.rangedSlot == true and inputs.class ~= "Hunter" then
            details.rangedNote = "No ranged weapon equipped (optional loadout)."
            return
        end
        AddFlag(flags, order, SEV_CONSUMABLE + 2,
            "No ranged weapon equipped - a hunter with no ranged attack cannot tag or finish from safety.",
            "ranged")
    end
end

local function CheckDurability(inputs, flags, order, details)
    local lowestPct, lowestSlot, broken = nil, nil, {}
    -- 2.3.2 (H2): no gear list means nothing was read - the row must
    -- not pass. The note rides the details (the frozen export never
    -- prints it); the renderer turns it into its own honest state.
    if type(inputs.gearSlots) ~= "table" or #inputs.gearSlots == 0 then
        details.durabilityNote = "gear unreadable - no durability verdict."
    end

    for _, slot in ipairs(inputs.gearSlots or {}) do
        local item = slot.item
        if item
            and type(item.durabilityMax) == "number"
            and item.durabilityMax > 0
            and type(item.durabilityCurrent) == "number"
        then
            local pct = item.durabilityCurrent / item.durabilityMax
            if lowestPct == nil or pct < lowestPct then
                lowestPct = pct
                lowestSlot = slot.label
            end
            if item.durabilityCurrent <= 0 then
                broken[#broken + 1] = slot.label
            elseif pct < ns.DURABILITY_MIN_PCT then
                AddFlag(flags, order, SEV_DURA_LOW + (1 - pct) * 100, string.format(
                    "%s durability is at %d%% (below %d%%).",
                    slot.label, math.floor(pct * 100),
                    math.floor(ns.DURABILITY_MIN_PCT * 100)), "durability")
            end
        end
    end

    details.lowestDurabilitySlot = lowestSlot
    details.lowestDurabilityPct = lowestPct

    for _, slotLabel in ipairs(broken) do
        AddFlag(flags, order, SEV_BROKEN, string.format(
            "%s is broken (0 durability) - repair before continuing.", slotLabel), "durability")
    end
end

function ns.Evaluate(inputs)
    local flags, warnings, order, details = {}, {}, { 0 }, {}

    CheckGear(inputs, flags, order, details)
    CheckZone(inputs, flags, order, details)
    CheckConsumables(inputs, flags, order, details)
    CheckPetFood(inputs, flags, order, details)
    CheckAmmo(inputs, flags, order, details)
    CheckShards(inputs, flags, order, details)
    CheckHearthstone(inputs, flags, order, details)
    CheckTalents(inputs, flags, order, details)
    CheckDurability(inputs, flags, order, details)
    -- 2.3.1: the route-backed additions join the same worst-first
    -- ordering. Bag space and the ranged slot veto; the hearthstone
    -- cooldown warns without vetoing.
    CheckBagSpace(inputs, flags, order, details)
    CheckHearthstoneCooldown(inputs, warnings, order, details)
    CheckRangedWeapon(inputs, flags, order, details)

    local function worstFirst(a, b)
        if a.severity ~= b.severity then
            return a.severity > b.severity
        end
        return a.index < b.index
    end
    table.sort(flags, worstFirst)
    table.sort(warnings, worstFirst)

    local verdict = "READY"
    if #flags > 0 then
        verdict = "FIX BEFORE CONTINUING"
    end

    return { verdict = verdict, flags = flags, warnings = warnings, details = details }
end
