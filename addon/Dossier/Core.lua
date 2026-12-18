local addonName, ns = ...

_G.Dossier = ns

ns.name = addonName or "Dossier"
ns.state = ns.state or {}
ns.modules = ns.modules or {}

ns.state.bankOpen = false
ns.state.tradeSkillOpen = false
ns.state.lastTradeSkillUpdate = nil
ns.state.selectedSections = ns.state.selectedSections or {}

local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame

local function GetCurrentTimestamp()
    if type(time) == "function" then
        local success, timestamp = pcall(time)

        if success and type(timestamp) == "number" then
            return timestamp
        end
    end

    return nil
end

local function InitializeDatabase()
    DossierDBChar =
        DossierDBChar or {}

    ns.state.db = DossierDBChar
    ns.db = ns.state.db

    DossierDB =
        DossierDB or {}

    DossierDB.features =
        type(DossierDB.features) == "table" and DossierDB.features or {}

    ns.state.accountDb = DossierDB

    ns.state.db.bankCache =
        ns.state.db.bankCache or {}

    ns.state.db.professionCache =
        ns.state.db.professionCache or {}

    ns.state.db.lockoutsCache =
        ns.state.db.lockoutsCache or {}

    ns.state.db.collectedAppearanceItemNameCache =
        ns.state.db.collectedAppearanceItemNameCache or {}

    ns.state.db.kills =
        ns.state.db.kills or {}

    ns.state.db.screenshotter =
        ns.state.db.screenshotter or {}

    local screenshotter = ns.Data and ns.Data.Screenshotter

    if screenshotter then
        screenshotter.FillDefaults(ns.state.db.screenshotter)
    end

    ns.state.db.session =
        ns.state.db.session or {}

    local session = ns.Data and ns.Data.Session

    if session then
        session.FillDefaults(ns.state.db.session)
    end

    ns.state.db.shopping =
        ns.state.db.shopping or {}

    local shopping = ns.Data and ns.Data.ShoppingList

    if shopping then
        shopping.FillDefaults(ns.state.db.shopping)
    end

    ns.state.bankOpen = false
    ns.state.tradeSkillOpen = false

    ns.state.minimapButtonAngle =
        ns.state.db.minimapButtonAngle

    ns.state.minimapIconVisible =
        ns.state.db.minimapIconVisible

    ns.state.verboseItemTypes =
        ns.state.db.verboseItemTypes == true

    ns.state.selectedSections =
        ns.state.db.selectedSections or {}

    ns:SeedDefaultPresets()
end

local function InitializeCommands()
    local commandsModule = ns:GetModule("Commands")

    if commandsModule
        and type(commandsModule.Initialize) == "function"
    then
        commandsModule:Initialize()
    end
end

local function UpdateBankCache()
    local bankModule = ns:GetModule("Data.Bank")

    if bankModule
        and type(bankModule.UpdateCacheFromLive) == "function"
    then
        bankModule:UpdateCacheFromLive()
    end
end

local function UpdateProfessionCache()
    local professionModule =
        ns:GetModule("Data.ProfessionDetails")

    if professionModule
        and type(professionModule.UpdateCacheFromTradeSkillWindow)
            == "function"
    then
        professionModule:UpdateCacheFromTradeSkillWindow()
    end
end

local function UpdateLockoutsCache()
    local lockoutsModule = ns:GetModule("Data.Lockouts")

    if lockoutsModule
        and type(lockoutsModule.UpdateCacheFromLive) == "function"
    then
        lockoutsModule:UpdateCacheFromLive()
    end
end

-- Both copies would write the same kills, sessions, and screenshots twice.
local function WarnIfOldAddonLoaded()
    local C = ns.constants

    if not C
        or not C_AddOns
        or type(C_AddOns.IsAddOnLoaded) ~= "function"
    then
        return
    end

    local success, loaded = pcall(C_AddOns.IsAddOnLoaded, C.OLD_ADDON_NAME)

    if success
        and loaded == true
        and DEFAULT_CHAT_FRAME
    then
        DEFAULT_CHAT_FRAME:AddMessage(C.TEXT.OLD_ADDON_LOADED)
    end
end

local function OnEvent(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then
            return
        end

        InitializeDatabase()
        InitializeCommands()

        if ns.Features then
            ns.Features.ApplySaved()
        end

        return
    end

    if event == "PLAYER_LOGIN" then
        ns.state.bankOpen = false
        ns.state.tradeSkillOpen = false

        InitializeCommands()
        WarnIfOldAddonLoaded()

        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        local commandsModule = ns:GetModule("Commands")

        if commandsModule
            and type(
                commandsModule.RestoreMinimapButtonAngleDeferred
            ) == "function"
        then
            commandsModule:RestoreMinimapButtonAngleDeferred(
                ns.state.minimapButtonAngle
            )
        end

        return
    end

    if event == "BANKFRAME_OPENED" then
        ns.state.bankOpen = true

        UpdateBankCache()

        return
    end

    if event == "BANKFRAME_CLOSED" then
        ns.state.bankOpen = false

        return
    end

    if event == "PLAYERBANKSLOTS_CHANGED"
        or event == "BAG_UPDATE"
        or event == "BAG_UPDATE_DELAYED"
    then
        if ns:IsBankOpen() then
            UpdateBankCache()
        end

        return
    end

    if event == "TRADE_SKILL_SHOW"
        or event == "TRADE_SKILL_LIST_UPDATE"
    then
        ns.state.tradeSkillOpen = true
        ns.state.lastTradeSkillUpdate =
            GetCurrentTimestamp()

        UpdateProfessionCache()

        return
    end

    if event == "TRADE_SKILL_DATA_SOURCE_CHANGED"
        or event == "TRADE_SKILL_DETAILS_UPDATE"
    then
        if ns:IsTradeSkillWindowOpen() then
            ns.state.lastTradeSkillUpdate =
                GetCurrentTimestamp()

            UpdateProfessionCache()
        end

        return
    end

    if event == "TRADE_SKILL_CLOSE" then
        ns.state.tradeSkillOpen = false

        return
    end

    if event == "UPDATE_INSTANCE_INFO" then
        UpdateLockoutsCache()
    end
end

local function RegisterEventIfAvailable(eventName)
    if not eventFrame
        or type(eventFrame.RegisterEvent) ~= "function"
    then
        return false
    end

    local success = pcall(
        eventFrame.RegisterEvent,
        eventFrame,
        eventName
    )

    return success == true
end

RegisterEventIfAvailable("ADDON_LOADED")
RegisterEventIfAvailable("PLAYER_LOGIN")
RegisterEventIfAvailable("PLAYER_ENTERING_WORLD")

RegisterEventIfAvailable("BANKFRAME_OPENED")
RegisterEventIfAvailable("BANKFRAME_CLOSED")
RegisterEventIfAvailable("PLAYERBANKSLOTS_CHANGED")
RegisterEventIfAvailable("BAG_UPDATE")
RegisterEventIfAvailable("BAG_UPDATE_DELAYED")

RegisterEventIfAvailable("TRADE_SKILL_SHOW")
RegisterEventIfAvailable("TRADE_SKILL_LIST_UPDATE")
RegisterEventIfAvailable("TRADE_SKILL_DATA_SOURCE_CHANGED")
RegisterEventIfAvailable("TRADE_SKILL_DETAILS_UPDATE")
RegisterEventIfAvailable("TRADE_SKILL_CLOSE")

RegisterEventIfAvailable("UPDATE_INSTANCE_INFO")

eventFrame:SetScript("OnEvent", OnEvent)

function ns:IsBankOpen()
    return self.state
        and self.state.bankOpen == true
end

function ns:IsTradeSkillWindowOpen()
    if self.state
        and self.state.tradeSkillOpen == true
    then
        return true
    end

    if ProfessionsFrame
        and type(ProfessionsFrame.IsShown) == "function"
        and ProfessionsFrame:IsShown()
    then
        return true
    end

    if TradeSkillFrame
        and type(TradeSkillFrame.IsShown) == "function"
        and TradeSkillFrame:IsShown()
    then
        return true
    end

    return false
end

function ns:RegisterModule(name, module)
    if type(name) ~= "string" or name == "" then
        return
    end

    if type(module) ~= "table" then
        return
    end

    self.modules[name] = module
end

function ns:GetModule(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end

    return self.modules[name]
end

function ns:SetMinimapButtonAngle(angle)
    if angle == nil then
        return
    end

    self.state.minimapButtonAngle = angle

    if self.state.db then
        self.state.db.minimapButtonAngle = angle
    end
end

function ns:GetMinimapButtonAngle()
    return self.state.minimapButtonAngle
end

function ns:SetMinimapIconVisible(isVisible)
    local visible = isVisible ~= false

    self.state.minimapIconVisible = visible

    if self.state.db then
        self.state.db.minimapIconVisible = visible
    end
end

function ns:IsMinimapIconVisible()
    if self.state.minimapIconVisible == nil then
        return true
    end

    return self.state.minimapIconVisible == true
end

function ns:SetVerboseItemTypesEnabled(isEnabled)
    local enabled = isEnabled == true

    self.state.verboseItemTypes = enabled

    if self.state.db then
        self.state.db.verboseItemTypes = enabled
    end
end

function ns:IsVerboseItemTypesEnabled()
    if self.state.verboseItemTypes == nil
        and self.state.db
    then
        self.state.verboseItemTypes =
            self.state.db.verboseItemTypes == true
    end

    return self.state.verboseItemTypes == true
end

function ns:SetDetailedExport(isEnabled)
    local enabled = isEnabled == true

    self.state.detailedExport = enabled

    if self.state.db then
        self.state.db.detailedExport = enabled
    end
end

function ns:IsDetailedExport()
    if self.state.detailedExport == nil
        and self.state.db
    then
        self.state.detailedExport =
            self.state.db.detailedExport == true
    end

    return self.state.detailedExport == true
end

function ns:SetSelectedSections(selectedSections)
    if type(selectedSections) ~= "table" then
        return
    end

    self.state.selectedSections = selectedSections

    if self.state.db then
        self.state.db.selectedSections =
            selectedSections
    end
end

function ns:GetSelectedSections()
    return self.state.selectedSections or {}
end

-- Preset Export groups (WP3). Presets are ACCOUNT-WIDE (DossierDB.presets:
-- name -> selection table); applying one writes the current character's
-- selection (DossierDBChar.selectedSections), which is the per-character
-- last-used memory. A 4.0.0 settings table has no presets key and loads
-- identically: every accessor below is additive and never rewrites
-- existing features{} / selectedSections{} values.
local function PresetStore()
    if type(DossierDB) ~= "table" then
        return nil
    end

    if type(DossierDB.presets) ~= "table" then
        DossierDB.presets = {}
    end

    return DossierDB.presets
end

local function CopySelectionTable(selectedSections)
    local copy = {}

    for key, value in pairs(selectedSections) do
        if type(key) == "string" then
            copy[key] = value == true
        end
    end

    return copy
end

function ns:GetPresets()
    local store = PresetStore()

    if not store then
        return {}
    end

    local result = {}

    for name, selections in pairs(store) do
        if type(selections) == "table" then
            result[name] = CopySelectionTable(selections)
        end
    end

    return result
end

function ns:GetPresetNames()
    local store = PresetStore()

    if not store then
        return {}
    end

    local names = {}

    for name, selections in pairs(store) do
        if type(name) == "string"
            and type(selections) == "table"
        then
            table.insert(names, name)
        end
    end

    table.sort(names)

    return names
end

local function FullSelection(order)
    local selections = {}

    for _, key in ipairs(order) do
        selections[key] = true
    end

    return selections
end

local function NamedSelection(order, wanted)
    local selections = FullSelection(order)

    for key in pairs(selections) do
        selections[key] = false
    end

    for _, key in ipairs(wanted) do
        if selections[key] ~= nil then
            selections[key] = true
        end
    end

    return selections
end

-- Default presets (Fix 1, F3): seeded ONCE, on the very first 4.1 load.
-- When the account-wide presets table is empty and the seeded flag is
-- unset, three presets are stored and the flag is set. A table the user
-- has emptied on purpose (flag set) is never re-seeded; a non-empty
-- table only gains the flag. Seeded presets are ordinary presets after
-- that: apply and delete them like any other.
function ns:SeedDefaultPresets()
    if type(DossierDB) ~= "table" then
        return false
    end

    if DossierDB.presetsSeeded41 == true then
        return false
    end

    local store = PresetStore()

    if not store then
        return false
    end

    local hasAny = false

    for _ in pairs(store) do
        hasAny = true
        break
    end

    DossierDB.presetsSeeded41 = true

    if hasAny then
        return false
    end

    local constants = ns.constants or {}
    local order = constants.SECTION_ORDER or {}

    if #order == 0 then
        return false
    end

    store["Full Report"] = FullSelection(order)

    store["Character"] = NamedSelection(order, {
        "location",
        "character_stats",
        "equipment",
        "pet",
        "reputations",
        "currencies",
        "skills",
        "profession_details",
        "talents",
    })

    store["Inventory"] = NamedSelection(order, {
        "bags",
        "bank",
        "auction_prices",
        "collections",
        "collected_appearances",
        "appearance",
        "shopping_list",
    })

    return true
end

function ns:SavePreset(name, selections)
    local store = PresetStore()

    if not store then
        return false
    end

    if type(name) == "string" then
        name = string.gsub(name, "^%s*(.-)%s*$", "%1")
    end

    if type(name) ~= "string"
        or name == ""
        or type(selections) ~= "table"
    then
        return false
    end

    if string.len(name) > 48 then
        name = string.sub(name, 1, 48)
    end

    store[name] = CopySelectionTable(selections)

    return true
end

function ns:DeletePreset(name)
    local store = PresetStore()

    if not store
        or type(name) ~= "string"
        or store[name] == nil
    then
        return false
    end

    store[name] = nil

    return true
end

function ns:ApplyPreset(name)
    local store = PresetStore()

    if not store
        or type(name) ~= "string"
        or type(store[name]) ~= "table"
    then
        return false
    end

    self:SetSelectedSections(CopySelectionTable(store[name]))

    return true
end

-- Last-export recall (WP10): the most recent export text for the current
-- character. Creating a new export replaces it.
function ns:SetLastExport(text)
    if type(text) ~= "string"
        or text == ""
    then
        return false
    end

    if self.state.db then
        self.state.db.lastExport = text
    end

    self.state.lastExport = text

    return true
end

function ns:GetLastExport()
    if self.state.lastExport ~= nil then
        return self.state.lastExport
    end

    if self.state.db
        and type(self.state.db.lastExport) == "string"
    then
        self.state.lastExport = self.state.db.lastExport

        return self.state.lastExport
    end

    return nil
end

-- First-run hint memory (WP10): per character, set once an export exists.
function ns:HasCreatedExport()
    if self.state.hasCreatedExport ~= nil then
        return self.state.hasCreatedExport == true
    end

    if self.state.db then
        self.state.hasCreatedExport =
            self.state.db.hasCreatedExport == true
    end

    return self.state.hasCreatedExport == true
end

function ns:MarkExportCreated()
    self.state.hasCreatedExport = true

    if self.state.db then
        self.state.db.hasCreatedExport = true
    end
end