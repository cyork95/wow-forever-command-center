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

function UnitLevel(unit)
    if unit == "player" then
        return 24
    end
    return nil
end

function GetZoneText()
    return "Redridge Mountains"
end

function UnitClass(unit)
    if unit == "player" then
        return "Hunter", "HUNTER", 3
    end
    return nil
end

-- WoW's global date(): real calendar math for the Auction House tab's
-- "data through <date>" note.
function date(fmt, t)
    if type(os) == "table" and type(os.date) == "function" then
        return os.date(fmt, t)
    end
    return nil
end

-- -------------------------------------------------------------------- frames
-- Honest shown-state (2.3.5 H1): a fresh frame is shown like the
-- client, Show/Hide flip only its own flag, and IsShown/IsVisible
-- walk the parent chain - a frame created under a hidden parent, or
-- hidden after creation, counts as NOT shown. Anything else stays a
-- no-op exactly like before.
local function frameIsShown(self)
    local node = self
    while type(node) == "table" do
        if node._shown == false then
            return false
        end
        node = node._parent
    end
    return true
end

local frameMethods = {}

local function newFrame(parent)
    local frame = {}
    if type(parent) == "table" then
        frame._parent = parent
    end
    frame._shown = true
    return setmetatable(frame, {
        __index = function(_, key)
            local known = frameMethods[key]
            if known ~= nil then
                return known
            end
            return function() end
        end,
    })
end

frameMethods.RegisterEvent = function() end
frameMethods.UnregisterEvent = function() end
frameMethods.SetScript = function() end
frameMethods.GetWidth = function() return 100 end
frameMethods.GetHeight = function() return 100 end
frameMethods.Show = function(self)
    if type(self) == "table" then
        self._shown = true
    end
end
frameMethods.Hide = function(self)
    if type(self) == "table" then
        self._shown = false
    end
end
frameMethods.IsShown = function(self)
    return frameIsShown(self)
end
frameMethods.IsVisible = function(self)
    return frameIsShown(self)
end
frameMethods.GetParent = function(self)
    if type(self) == "table" then
        return self._parent
    end
    return nil
end
frameMethods.SetParent = function(self, parent)
    if type(self) == "table" then
        if type(parent) == "table" then
            self._parent = parent
        else
            self._parent = nil
        end
    end
end
frameMethods.CreateTexture = function(self)
    return newFrame(self)
end
frameMethods.CreateFontString = function(self)
    return newFrame(self)
end

function CreateFrame(frameType, name, parent, template)
    return newFrame(parent)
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

-- ------------------------------------------------------------------ skills
-- Scenario-driven skill panels for the 4.1 skills-completeness tests.
-- DOSSIER_SKILL_SCENARIO = "rogue" (Mining + Lockpicking, no Languages)
-- or "linguist" (Cooking + Comprehension, no weapons). Any other value:
-- no skill APIs at all, like a client that exposes none.
DOSSIER_SKILL_SCENARIO = DOSSIER_SKILL_SCENARIO or nil

local SKILL_PROFESSIONS = {
    rogue = { slots = { 1, 2, nil, nil, nil }, info = {
        [1] = { "Mining", 150, 225 },
        [2] = { "Skinning", 100, 225 },
    } },
    linguist = { slots = { nil, nil, nil, nil, 3 }, info = {
        [3] = { "Cooking", 75, 150 },
    } },
}

-- Classic skill lines: { name, isHeader, isExpanded, rank, temp, modifier,
-- maxRank, isAbandonable }. Only the headers and lines the scenario's
-- character actually has.
local SKILL_CLASSIC_LINES = {
    rogue = {
        { "Professions", true, true },
        { "Mining", false, nil, 150, 0, 0, 225, true },
        { "Skinning", false, nil, 100, 0, 0, 225, true },
        { "Class Skills", true, true },
        { "Lockpicking", false, nil, 150, 0, 0, 150, true },
        { "Weapon Skills", true, true },
        { "Swords", false, nil, 100, 0, 0, 100, false },
    },
    linguist = {
        { "Professions", true, true },
        { "Secondary Skills", true, true },
        { "Cooking", false, nil, 75, 0, 0, 150, true },
        { "Languages", true, true },
        { "Comprehension", false, nil, 5, 0, 0, 5, false },
    },
}

-- Modern C_SkillInfo lines mirroring the same panels (headers carry
-- isHeader; entries carry skillID/parentSkillLineID like the client).
local SKILL_MODERN_LINES = {
    rogue = {
        { name = "Professions", isHeader = true },
        { name = "Mining", rank = 150, maxRank = 225, modifier = 0, tempPoints = 0, skillID = 186, parentSkillLineID = 0 },
        { name = "Class Skills", isHeader = true },
        { name = "Lockpicking", rank = 150, maxRank = 150, modifier = 0, tempPoints = 0, skillID = 633, parentSkillLineID = 0 },
        { name = "Weapon Skills", isHeader = true },
        { name = "Swords", rank = 100, maxRank = 100, modifier = 0, tempPoints = 0, skillID = 43, parentSkillLineID = 0 },
    },
    linguist = {
        { name = "Secondary Skills", isHeader = true },
        { name = "Cooking", rank = 75, maxRank = 150, modifier = 0, tempPoints = 0, skillID = 185, parentSkillLineID = 0 },
        { name = "Languages", isHeader = true },
        { name = "Comprehension", rank = 5, maxRank = 5, modifier = 0, tempPoints = 0, skillID = 769, parentSkillLineID = 0 },
    },
}

local function skillScenario()
    local key = DOSSIER_SKILL_SCENARIO
    if key == "rogue" or key == "linguist" then
        return key
    end
    return nil
end

function GetProfessions()
    local scenario = skillScenario()
    if not scenario then
        return nil
    end
    local slots = SKILL_PROFESSIONS[scenario].slots
    return slots[1], slots[2], slots[3], slots[4], slots[5]
end

function GetProfessionInfo(index)
    local scenario = skillScenario()
    if not scenario then
        return nil
    end
    local entry = SKILL_PROFESSIONS[scenario].info[index]
    if not entry then
        return nil
    end
    return entry[1], nil, entry[2], entry[3], 0, 0, 0, 0, 0, 0, entry[1]
end

function GetNumSkillLines()
    local scenario = skillScenario()
    if not scenario then
        return nil
    end
    return #SKILL_CLASSIC_LINES[scenario]
end

function GetSkillLineInfo(index)
    local scenario = skillScenario()
    if not scenario then
        return nil
    end
    local line = SKILL_CLASSIC_LINES[scenario][index]
    if not line then
        return nil
    end
    return line[1], line[2], line[3], line[4], line[5], line[6], line[7], line[8]
end

function ExpandSkillHeader(index)
    return nil
end

C_SkillInfo = {
    GetNumSkillLines = function()
        local scenario = skillScenario()
        if not scenario then
            return nil
        end
        return #SKILL_MODERN_LINES[scenario]
    end,
    GetSkillLineInfo = function(index)
        local scenario = skillScenario()
        if not scenario then
            return nil
        end
        return SKILL_MODERN_LINES[scenario][index]
    end,
}
