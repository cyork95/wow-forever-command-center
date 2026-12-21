local _, ns = ...

-- Builds the check inputs from Dossier's own collectors plus a few guarded
-- live reads. Every route goes through Dossier where Dossier collects the
-- datum (equipment, bags, identity, durability via the equipment meta);
-- zone text and unspent talent points are Hardcore's own reads because
-- Dossier exposes no usable route to them.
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

local function ReadUnspentTalents()
    return CallGuarded(GetUnspentTalentPoints)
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

    local unspent = ReadUnspentTalents()
    if unspent ~= nil then
        unspent = tonumber(unspent)
    end

    return {
        name = identity.name,
        realm = identity.realm,
        level = level,
        class = identity.class,
        timestamp = ReadTimestamp(),
        gearSlots = GearSlots(equipment),
        zone = ReadZone(),
        bags = BagCounts(bags),
        unspent = unspent,
    }
end
