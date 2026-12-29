local _, ns = ...

-- Builds the check inputs from Dossier's own collectors plus a few guarded
-- live reads. Every route goes through Dossier where Dossier collects the
-- datum (equipment, bags, identity, durability via the equipment meta,
-- the parent zone via the Location collector's map hierarchy); zone text,
-- subzone text, and the client unspent-points API are Hardcore's own
-- guarded reads.
local function DossierModule(name)
    local core = _G.Dossier
    if type(core) ~= "table" or type(core.GetModule) ~= "function" then
        return nil
    end

    local ok, module = pcall(core.GetModule, core, name)
    if ok and type(module) == "table" then
        return module
    end
    return nil
end

local function SafeCollect(module)
    if type(module) ~= "table" or type(module.Collect) ~= "function" then
        return nil
    end

    local ok, result = pcall(module.Collect, module)
    if ok and type(result) == "table" then
        return result
    end
    return nil
end

local function CallGuarded(func, ...)
    if type(func) ~= "function" then
        return nil
    end

    local results = { pcall(func, ...) }
    if results[1] then
        return results[2]
    end
    return nil
end

local function ReadZone()
    if type(GetZoneText) ~= "function" then
        return nil
    end
    local zone = CallGuarded(GetZoneText)
    if type(zone) == "string" and zone ~= "" then
        return zone
    end
    return nil
end

-- The subzone is display flavor only: it never feeds a check. The
-- collectors' "unknown" missing marker is not a place, so it never
-- survives this read.
local function ReadSubZone()
    if type(GetSubZoneText) ~= "function" then
        return nil
    end
    local subzone = CallGuarded(GetSubZoneText)
    if type(subzone) ~= "string" or subzone == "" then
        return nil
    end
    if string.lower(subzone) == "unknown" or subzone == "?" then
        return nil
    end
    return subzone
end

-- The client's real (parent) zone through Dossier's Location collector,
-- which resolves the map hierarchy: zone text can name a subzone
-- (Lakeshire Inn) while the parent map names the real zone (Redridge
-- Mountains). Returns nil when the route is unavailable or unreadable,
-- and the check then falls back to the zone text exactly as before.
local function ReadParentZone()
    local location = DossierModule("Data.Location")
    local collected = SafeCollect(location)
    if collected == nil then
        return nil
    end
    local parent = collected.parentMap
    if type(parent) ~= "string" or parent == "" then
        return nil
    end
    if string.lower(parent) == "unknown" or parent == "?" then
        return nil
    end
    return parent
end

-- Searches the obvious client APIs for an unspent-talent-points read
-- without calling anything unverified: only the known getter is ever
-- invoked; a _G name scan reports what else looks relevant so the
-- the harness can quote the search. Returns the value (or nil) plus
-- the list of candidate names found.
local function SearchTalentPointAPIs()
    local candidates = {}
    local known = { "GetUnspentTalentPoints" }
    for _, name in ipairs(known) do
        if type(_G[name]) == "function" then
            candidates[#candidates + 1] = name
        end
    end
    if type(_G) == "table" then
        for name, value in pairs(_G) do
            if type(value) == "function" and type(name) == "string" then
                local lowered = string.lower(name)
                if string.find(lowered, "talent", 1, true) ~= nil
                    and (string.find(lowered, "unspent", 1, true) ~= nil
                        or string.find(lowered, "point", 1, true) ~= nil)
                    and name ~= "GetUnspentTalentPoints"
                then
                    candidates[#candidates + 1] = name .. " (reported, never called)"
                end
            end
        end
    end
    return candidates
end

-- Exposed so the harness can quote the search.
ns.SearchTalentPointAPIs = SearchTalentPointAPIs

-- Resolves unspent talent points in tiers: the client API first, then
-- the earned-minus-spent identity, else unreadable (nil). Pure:
-- level and talentsData are arguments, so the harness pins every tier.
--
-- Earned is max(0, level - 9) for level 10 and up (one point per level
-- from 10). Spent is the sum of per-tab points from Dossier's Talents
-- collector. The derived tier is reported only when at least one tree
-- carries a numeric point count: an empty tree list cannot distinguish
-- "nothing spent" from "no data", and guessing there would be worse
-- than the honest generic line. Unspent floors at 0.
function ns.ResolveUnspentTalentPoints(level, talentsData)
    local apiNames = SearchTalentPointAPIs()
    for _, name in ipairs(apiNames) do
        if type(_G[name]) == "function" and not string.find(name, " ", 1, true) then
            local value = CallGuarded(_G[name])
            if tonumber(value) ~= nil then
                return math.floor(tonumber(value)), "client"
            end
        end
    end

    local number = tonumber(level)
    if number == nil then
        return nil, "unreadable"
    end
    local earned = 0
    if number >= 10 then
        earned = math.max(0, number - 9)
    end
    local spent = 0
    local contributed = false
    if type(talentsData) == "table" and type(talentsData.trees) == "table" then
        for _, tree in ipairs(talentsData.trees) do
            if type(tree) == "table" and tonumber(tree.points) ~= nil then
                spent = spent + tonumber(tree.points)
                contributed = true
            end
        end
    end
    if not contributed then
        return nil, "unreadable"
    end
    return math.max(0, math.floor(earned - spent)), "derived"
end

local function ReadUnspentTalents(level)
    local talents = DossierModule("Data.Talents")
    local collected = SafeCollect(talents)
    local value, source = ns.ResolveUnspentTalentPoints(level, collected)
    return value, source
end

-- The hunter's pet through Core's own Combat pet route: status plus
-- the diet words the client reports for it. Anything else about the
-- pet stays in Dossier's export, not here.
local function ReadPet()
    local petModule = DossierModule("Data.Pet")
    local collected = SafeCollect(petModule)
    if type(collected) ~= "table" then
        return nil
    end
    local active = collected.active
    return {
        status = collected.status,
        name = (type(active) == "table" and active.name) or nil,
        diet = (type(active) == "table" and active.diet) or nil,
    }
end

-- Ammunition in the ammo slot, by slot - never an item-ID list.
-- GetInventorySlotInfo resolves the slot; the count is what is
-- equipped there. Anything unreadable is nil, never zero.
local function ReadAmmoCount()
    if type(GetInventorySlotInfo) ~= "function" then
        return nil
    end
    local okSlot, slotId = pcall(GetInventorySlotInfo, "AmmoSlot")
    if not okSlot or tonumber(slotId) == nil then
        return nil
    end
    if type(GetInventoryItemCount) ~= "function" then
        return nil
    end
    local okCount, count = pcall(GetInventoryItemCount, "player", slotId)
    if not okCount or tonumber(count) == nil then
        return nil
    end
    return math.floor(tonumber(count))
end

local function ReadTimestamp()
    if type(date) == "function" then
        local stamp = CallGuarded(date, "%Y-%m-%d %H:%M")
        if type(stamp) == "string" and stamp ~= "" then
            return stamp
        end
    end
    return "unknown time"
end

-- Free bag slots across Dossier's own bag collection: each section
-- carries numSlots with usedSlots maintained per item, so free space is
-- their difference, never an item-ID list. Nil when no section carries
-- both numbers (unreadable), never zero for missing data.
function ns.FreeBagSlots(sections)
    local free, seen = 0, false
    for _, section in ipairs(type(sections) == "table" and sections or {}) do
        if type(section) == "table" then
            local num = tonumber(section.numSlots)
            local used = tonumber(section.usedSlots)
            if num ~= nil and used ~= nil then
                free = free + math.max(0, num - used)
                seen = true
            end
        end
    end
    if not seen then
        return nil
    end
    return free
end

-- The ranged slot, by equip location - never an item-ID list. True
-- only with a ranged weapon actually equipped; false and nil both
-- flow through so callers can tell "read, absent" from "unreadable".
-- Thrown weapons ride the same slot (INVTYPE_THROWN); the slot scan
-- below answers first in the client, this stays the route for gear
-- the collector lists with its item (hand-built inputs, older Core
-- collectors that still enumerate the slot).
function ns.HasRangedEquipped(slots)
    for _, slot in ipairs(slots or {}) do
        local item = slot.item
        local equipLoc = (type(item) == "table" and item.equipLoc)
            or slot.equipLoc
        if (equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT"
            or equipLoc == "INVTYPE_THROWN")
            and item ~= nil
        then
            return true
        end
    end
    return false
end

-- 2.3.5 (H3): slot existence from the client, never a class list.
-- GetInventorySlotInfo resolves the ranged slot when this character
-- has one; nil means the client exposes no ranged slot (row scoped
-- out downstream). A missing API means the client cannot answer, so
-- nil preserves the pre-2.3.5 Hunter-gated behavior.
local function ReadRangedSlot()
    if type(GetInventorySlotInfo) ~= "function" then
        return nil
    end
    local ok, slotId = pcall(GetInventorySlotInfo, "RangedSlot")
    if not ok then
        return nil
    end
    if tonumber(slotId) == nil then
        return false
    end
    return true
end

local function ReadRangedSlotId()
    if type(GetInventorySlotInfo) ~= "function" then
        return nil
    end
    local ok, slotId = pcall(GetInventorySlotInfo, "RangedSlot")
    if not ok then
        return nil
    end
    return tonumber(slotId)
end

-- 2.3.5 (H3): what sits in the client's own ranged slot answers
-- first - anything equipped there is equipped, whatever its equip
-- location. The gear scan covers inputs and collectors without the
-- slot route; a pcall failure falls through to it, but a resolved
-- empty slot is authoritative and does not.
local function ReadRangedEquipped(gear)
    local slotId = ReadRangedSlotId()
    if slotId ~= nil and type(GetInventoryItemLink) == "function" then
        local okLink, link = pcall(GetInventoryItemLink, "player", slotId)
        if okLink then
            return (type(link) == "string" and link ~= "") and true or false
        end
    end
    return ns.HasRangedEquipped(gear)
end

-- Hearthstone cooldown remaining in seconds, through GetItemCooldown on
-- the hearthstone ID the bags already count. 0 means ready; nil means
-- the route is unavailable (no API, no clock), never "ready".
local function ReadHearthstoneCooldown()
    if type(GetItemCooldown) ~= "function" then
        return nil
    end
    local hearthId = tonumber(ns.HEARTHSTONE_ID) or 6948
    local ok, start, duration = pcall(GetItemCooldown, hearthId)
    if not ok or tonumber(start) == nil or tonumber(duration) == nil then
        return nil
    end
    start, duration = tonumber(start), tonumber(duration)
    if duration <= 0 then
        return 0
    end
    if type(GetTime) ~= "function" then
        return nil
    end
    local okTime, now = pcall(GetTime)
    if not okTime or tonumber(now) == nil then
        return nil
    end
    return math.max(0, math.floor(start + duration - tonumber(now)))
end

local function GearSlots(equipment)
    local slots = {}
    for _, entry in ipairs((equipment and equipment.slots) or {}) do
        local item = entry.item
        local record = { label = entry.slot, item = nil }
        if type(item) == "table" then
            record.item = {
                itemLevel = tonumber(item.itemLevel),
                equipLoc = item.equipLoc,
                durabilityCurrent = tonumber(item.durabilityCurrent),
                durabilityMax = tonumber(item.durabilityMax),
            }
        end
        slots[#slots + 1] = record
    end
    return slots
end

local function BagCounts(bags)
    local counts = {}
    for _, section in ipairs((bags and bags.sections) or {}) do
        for _, entry in ipairs(section.items or {}) do
            local id = tonumber(entry and entry.itemID)
            local count = tonumber(entry and entry.count) or 0
            if id ~= nil and count > 0 then
                counts[id] = (counts[id] or 0) + count
            end
        end
    end
    return counts
end

function ns.CollectInputs(levelOverride)
    local equipment = SafeCollect(DossierModule("Data.Equipment"))
    if equipment == nil then
        return nil, "Dossier equipment collection unavailable"
    end

    local bags = SafeCollect(DossierModule("Data.Bags"))
    if bags == nil then
        return nil, "Dossier bag collection unavailable"
    end

    local identityModule = DossierModule("Data.CharacterStats")
    local identity = nil
    if identityModule ~= nil and type(identityModule.Identity) == "function" then
        local ok, result = pcall(identityModule.Identity, identityModule)
        if ok and type(result) == "table" then
            identity = result
        end
    end
    if identity == nil then
        return nil, "Dossier identity snapshot unavailable"
    end

    local level = tonumber(levelOverride) or tonumber(identity.level)
    if level == nil then
        return nil, "character level unreadable"
    end

    local unspent, unspentSource = ReadUnspentTalents(level)
    if unspent ~= nil then
        unspent = tonumber(unspent)
    end

    local bagSections = bags.sections
    local bags = BagCounts(bags)
    local hearthId = tonumber(ns.HEARTHSTONE_ID) or 6948
    local shardId = tonumber(ns.SOUL_SHARD_ID) or 6265
    local gear = GearSlots(equipment)

    return {
        name = identity.name,
        realm = identity.realm,
        level = level,
        class = identity.class,
        timestamp = ReadTimestamp(),
        gearSlots = gear,
        zone = ReadZone(),
        parentZone = ReadParentZone(),
        subzone = ReadSubZone(),
        bags = bags,
        unspent = unspent,
        unspentSource = unspentSource,
        pet = ReadPet(),
        ammo = (identity.class == "Hunter") and ReadAmmoCount() or nil,
        shards = (tonumber(bags[shardId]) or 0),
        hearthstone = (tonumber(bags[hearthId]) or 0) > 0,
        -- 2.3.1: the route-backed additions. Each stays nil when its
        -- route is unavailable, so hand-built inputs that predate them
        -- never veto and the frozen export never changes shape.
        freeBagSlots = ns.FreeBagSlots(bagSections),
        -- 2.3.5 (H3): the client slot answers equipped first; the
        -- gear scan covers the rest. rangedSlot carries the client's
        -- slot verdict (true/false) or nil when it cannot answer.
        hasRanged = ReadRangedEquipped(gear),
        rangedSlot = ReadRangedSlot(),
        hearthstoneCooldownSec = ReadHearthstoneCooldown(),
    }
end
