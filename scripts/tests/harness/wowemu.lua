-- WoW emulation prelude for the Dossier overflow harness.
-- Loads BEFORE any addon file. Provides the smallest WoW API surface the
-- addon touches at load time, plus a faithful emulation of the one WoW
-- behaviour that matters here: string.format with an integer verb (%d/%i)
-- raises "integer overflow attempting to store <value>" when the value does
-- not fit a signed 32-bit integer. Stock Lua (5.1/LuaJIT) formats 64-bit
-- integers fine, so without this wrapper the in-game failure cannot happen.
--
-- Facts modelled: Orinis Starhollow, Skyborne Hunter, level 24, realm 91.

-- ---------------------------------------------------------------- strict %d
do
    local original_format = string.format
    local INT_MAX = 2147483647
    local INT_MIN = -2147483648

    string.format = function(fmt, ...)
        local args = { ... }
        local argIndex = 1
        local pos = 1
        while true do
            local pct = string.find(fmt, "%%", pos)
            if not pct then
                break
            end
            -- NOTE: "^" anchors to the start of the searched string, not to
            -- the init position, so re-anchor on the tail explicitly.
            local tail = string.sub(fmt, pct)
            if string.sub(tail, 1, 2) == "%%" then
                pos = pct + 2
            else
                local _, convEnd, conv = string.find(tail, "^%%[#0%-%+ ]*%d*%.?%d*([diuoxX])")
                if convEnd then
                    if conv == "d" or conv == "i" then
                        local value = args[argIndex]
                        if type(value) == "string" then
                            value = tonumber(value)
                        end
                        if type(value) == "number"
                            and (value > INT_MAX or value < INT_MIN)
                        then
                            error(
                                "integer overflow attempting to store "
                                    .. tostring(args[argIndex]),
                                2
                            )
                        end
                    end
                    argIndex = argIndex + 1
                    pos = pct + convEnd
                else
                    -- Some other verb (%s, %f, %q, ...): consumes one arg.
                    local _, otherEnd, verb = string.find(tail, "^%%[#0%-%+ ]*%d*%.?%d*([a-zA-Z%%])")
                    if otherEnd then
                        if verb ~= "%" then
                            argIndex = argIndex + 1
                        end
                        pos = pct + otherEnd
                    else
                        pos = pct + 1
                    end
                end
            end
        end
        return original_format(fmt, ...)
    end
end

-- ------------------------------------------------------------------- clocks
-- Fixed export moment: 2026-12-13 00:00:00 UTC (1765660800).
FIXED_TIME = 1765660800

function time(arg)
    -- No argument: the frozen export clock. A date table: real calendar
    -- math (needed for PriceTracker day numbers; mirrors time({...}) in
    -- game, which converts local time).
    if arg == nil then
        return FIXED_TIME
    end

    return os.time(arg)
end

function GetTime()
    return 12345.678
end

-- date: real calendar math (64-bit); deterministic for fixed fixture input.
-- WoW's date() does not raise the integer-overflow error; only %d does.

-- ------------------------------------------------------------------ identity
function UnitName(unit)
    if unit == "player" then
        return "Orinis Starhollow"
    end
    return nil
end

function UnitGUID(unit)
    if unit == "player" then
        return "Player-91-00003A21"
    end
    return nil
end

function GetRealmName()
    return "Forever"
end

-- -------------------------------------------------------------------- frames
local frameMethods = {
    RegisterEvent = function() end,
    UnregisterEvent = function() end,
    SetScript = function() end,
    GetWidth = function() return 100 end,
    GetHeight = function() return 100 end,
}

function CreateFrame(frameType, name, parent, template)
    return setmetatable({}, {
        __index = function(_, key)
            local known = frameMethods[key]
            if known ~= nil then
                return known
            end
            return function() end
        end,
    })
end

C_Timer = {
    After = function() end,
}

-- ------------------------------------------------------------- addon states
-- The harness driver sets WOW_LOADED["AddonName"] = true per scenario.
WOW_LOADED = WOW_LOADED or {}

C_AddOns = {
    IsAddOnLoaded = function(name)
        return WOW_LOADED[name] == true
    end,
    GetAddOnInfo = function(name)
        if WOW_LOADED[name] == true then
            return name, name, nil, true, nil
        end
        return nil
    end,
    GetNumAddOns = function()
        return 0
    end,
}

IsAddOnLoaded = function(name)
    return WOW_LOADED[name] == true
end

function GetAddOnInfo(name)
    if WOW_LOADED[name] == true then
        return name, name, nil, nil, nil
    end
    return nil
end

SlashCmdList = {}
DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, text) end,
}

-- ------------------------------------------------------------------- bags
-- WOW_BAGS[bag][slot] = { link = "|Hitem...|h", count = n }.
WOW_BAGS = WOW_BAGS or {}

C_Container = {
    GetContainerNumSlots = function(bag)
        local slots = WOW_BAGS[bag]
        return (type(slots) == "table") and #slots or 0
    end,
    GetContainerItemInfo = function(bag, slot)
        local slots = WOW_BAGS[bag]
        local entry = slots and slots[slot]
        if type(entry) == "table" then
            return { hyperlink = entry.link, stackCount = entry.count or 1 }
        end
        return nil
    end,
}

function GetContainerNumSlots(bag)
    return C_Container.GetContainerNumSlots(bag)
end

function GetContainerItemInfo(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info then
        return nil, info.stackCount, nil, nil, nil, nil, nil, info.hyperlink
    end
    return nil
end

NUM_BAG_SLOTS = 4

-- -------------------------------------------------------------------- items
C_Item = {
    GetItemInfoInstant = function(link)
        local id = tonumber(string.match(tostring(link or ""), "item:(%d+)"))
        if id then
            return id, "Consumable", "Consumable", "INVTYPE_TRINKET"
        end
        return nil
    end,
    GetItemInfo = function()
        return nil
    end,
    RequestLoadItemDataByID = function()
        return false
    end,
    GetItemNameByID = function()
        return nil
    end,
    GetCurrentItemLevel = function()
        return nil
    end,
    GetDetailedItemLevelInfo = function()
        return nil
    end,
}

-- ------------------------------------------------------------------ economy
function GetMoney()
    return 50000
end

-- Everything else (C_QuestLog, C_Map, C_Reputation, ...) stays nil, exactly
-- like an API the test scenario does not provide: every collector guards
-- with type() checks and degrades to "nothing recorded".
