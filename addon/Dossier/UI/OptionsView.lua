local _, ns = ...

local C = ns.constants

-- The general options and feature switches. The Options tab and the game's
-- Settings > AddOns page each build their own set, and every set refreshes
-- when any of them changes.
--
-- WP8 groups the switches with plain labelled cards: Display; Core
-- sections (Dossier's own recording features); Other addons (the
-- Companions master switch plus every per-addon integration switch);
-- Auction House (the Auction House Advice switch). Grouping is
-- presentation only: no settings key was renamed, no default changed, and
-- a 4.0.0 settings table loads with every switch in the same state.
local OptionsView = {}

OptionsView.sets = {}

local ROW_GAP = 3
local FEATURE_ROW_HEIGHT = 36
local COMPANION_ROW_HEIGHT = 44

local function GetCommands()
    return ns:GetModule("Commands")
end

local function GetCompanions()
    return ns.Companions
end

local function SetMinimapVisible(visible)
    local commands = GetCommands()

    if commands and type(commands.SetMinimapButtonVisible) == "function" then
        commands:SetMinimapButtonVisible(visible)
    elseif type(ns.SetMinimapIconVisible) == "function" then
        ns:SetMinimapIconVisible(visible)
    end
end

local function IsOn(method, default)
    if type(ns[method]) ~= "function" then
        return default
    end

    return ns[method](ns) == true
end

function OptionsView.RefreshAll()
    for _, set in ipairs(OptionsView.sets) do
        set:Refresh()
    end
end

local function CompanionStatusText(status)
    if status == "loaded" then
        return C.TEXT.STATUS_LOADED
    elseif status == "installed" then
        return C.TEXT.STATUS_INSTALLED
    end

    return C.TEXT.STATUS_MISSING
end

local function CompanionStatusColor(status)
    if status == "loaded" then
        return "accent"
    elseif status == "installed" then
        return "warning"
    end

    return "disabled"
end

local function Refresh(set)
    set.minimapToggle:SetChecked(IsOn("IsMinimapIconVisible", true))
    set.verboseToggle:SetChecked(IsOn("IsVerboseItemTypesEnabled", false))
    set.detailedToggle:SetChecked(IsOn("IsDetailedExport", false))

    for id, row in pairs(set.rows) do
        row.toggle:SetChecked(ns:IsFeatureOn(id))
    end

    local companions = GetCompanions()

    for _, row in ipairs(set.companionRows) do
        if companions then
            local status = companions:GetStatus(row.definition)
            local loaded = status == "loaded"

            row.status:SetText(CompanionStatusText(status))
            row.status:SetTextColor(ns.Theme.Color(CompanionStatusColor(status)))
            row.toggle:SetChecked(companions:IsEnabled(row.definition.id))

            if loaded then
                row.toggle:Enable()
            else
                row.toggle:Disable()
            end
        end
    end
end

local function FeatureRow(container, feature, width, y)
    -- Lua 5.1 reuses the loop variable, so the handler must close over its own id.
    local featureID = feature.id
    local row = ns.Theme.CreateCard(container)
    row:SetSize(width, FEATURE_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, y)

    local toggle = ns.Theme.CreateToggle(row, feature.label, function(self)
        ns:SetFeatureOn(featureID, self:GetChecked() == true)
    end)
    toggle:SetPoint("TOPLEFT", 10, -9)
    toggle.label:SetFontObject("GameFontHighlight")

    local text = ns.Theme.CreateText(row, "GameFontHighlightSmall", "muted")
    text:SetPoint("TOPLEFT", 58, -21)
    text:SetWidth(width - 68)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetText(feature.description)

    return { toggle = toggle, text = text }, y - FEATURE_ROW_HEIGHT - ROW_GAP
end

local function CompanionRow(container, definition, width, y)
    local definitionID = definition.id
    local row = ns.Theme.CreateCard(container)
    row:SetSize(width, COMPANION_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, y)

    local toggle = ns.Theme.CreateToggle(row, definition.title, function(self)
        local companions = GetCompanions()

        if companions
            and type(companions.SetEnabled) == "function"
        then
            companions:SetEnabled(definitionID, self:GetChecked() == true)
        end

        OptionsView.RefreshAll()
    end)
    toggle:SetPoint("TOPLEFT", 10, -8)

    local status = ns.Theme.CreateText(row, "GameFontHighlightSmall", "muted")
    status:SetPoint("TOPLEFT", 58, -22)
    status:SetWidth(width - 68)
    status:SetJustifyH("LEFT")
    status:SetText("")

    local hint = ns.Theme.CreateText(row, "GameFontHighlightSmall", "muted")
    hint:SetPoint("TOPLEFT", 140, -22)
    hint:SetWidth(width - 150)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    hint:SetText(definition.adds or "")

    return {
        toggle = toggle,
        status = status,
        definition = definition,
    }, y - COMPANION_ROW_HEIGHT - ROW_GAP
end

local function GroupCard(container, title, width, y)
    local card = ns.Theme.CreateCard(container, title)
    card:SetPoint("TOPLEFT", 0, y)
    card:SetWidth(width)

    return card, y - 30
end

-- extras.top and extras.left offset the set inside its parent.
function OptionsView.New(parent, width, extras)
    extras = extras or {}

    local Theme = ns.Theme
    local left = extras.left or 0
    local set = { rows = {}, companionRows = {}, Refresh = Refresh }

    if not width or width < 100 then
        width = 548
    end

    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", left, extras.top or 0)
    scroll:SetPoint("BOTTOMRIGHT", -4, 0)

    local container = CreateFrame("Frame", nil, scroll)
    width = math.max(100, width - 28)
    container:SetWidth(width)
    scroll:SetScrollChild(container)

    local y = 0

    -- Display: the minimap icon, item stats, detailed export.
    local displayCard, nextY = GroupCard(container, C.TEXT.LABEL_DISPLAY, width, y)
    y = nextY

    set.minimapToggle = Theme.CreateToggle(displayCard, C.TEXT.LABEL_SHOW_MINIMAP_ICON, function(self)
        SetMinimapVisible(self:GetChecked() == true)
        OptionsView.RefreshAll()
    end)
    set.minimapToggle:SetPoint("TOPLEFT", 10, -30)
    y = y - 26

    set.verboseToggle = Theme.CreateToggle(displayCard, C.TEXT.LABEL_VERBOSE_ITEM_TYPES, function(self)
        if type(ns.SetVerboseItemTypesEnabled) == "function" then
            ns:SetVerboseItemTypesEnabled(self:GetChecked() == true)
        end
    end)
    set.verboseToggle:SetPoint("TOPLEFT", 10, -52)
    y = y - 26

    set.detailedToggle = Theme.CreateToggle(displayCard, C.TEXT.LABEL_DETAILED_EXPORT, function(self)
        if type(ns.SetDetailedExport) == "function" then
            ns:SetDetailedExport(self:GetChecked() == true)
        end
    end)
    set.detailedToggle:SetPoint("TOPLEFT", 10, -74)
    y = y - 24

    set.reloadButton = Theme.CreateButton(displayCard, C.TEXT.BUTTON_RELOAD_UI, 110, 22, "default", function()
        if type(ReloadUI) == "function" then
            ReloadUI()
        end
    end)
    set.reloadButton:SetPoint("TOPRIGHT", -10, -28)

    -- Core sections: Dossier's own recording features.
    displayCard:SetHeight(math.abs(nextY - y) + 12)

    local coreCard, coreY = GroupCard(container, C.TEXT.LABEL_CORE_SECTIONS, width, y - 8)
    y = coreY

    for _, feature in ipairs(C.FEATURES) do
        if feature.id ~= "companions" then
            local row

            row, y = FeatureRow(coreCard, feature, width, y - coreY)
            set.rows[feature.id] = row
        end
    end

    coreCard:SetHeight(math.abs(coreY - y) + 10)
    y = y - 8

    -- Auction House: the Advice switch with its own status line.
    local auctionCard, auctionY = GroupCard(container, C.TEXT.LABEL_AUCTION_HOUSE, width, y)
    y = auctionY

    local companions = GetCompanions()
    local adviceDefinition = nil

    if companions
        and type(companions.GetAll) == "function"
    then
        local ok, definitions = pcall(companions.GetAll, companions)

        if ok and type(definitions) == "table" then
            for _, definition in ipairs(definitions) do
                if type(definition) == "table"
                    and definition.id == "auctionadvice"
                then
                    adviceDefinition = definition
                    break
                end
            end
        end
    end

    if adviceDefinition then
        local row

        row, y = CompanionRow(auctionCard, adviceDefinition, width, y - auctionY)

        table.insert(set.companionRows, row)
    end

    local auctionNote = Theme.CreateText(auctionCard, "GameFontHighlightSmall", "muted")
    auctionNote:SetPoint("TOPLEFT", 10, y - auctionY - 4)
    auctionNote:SetWidth(width - 20)
    auctionNote:SetJustifyH("LEFT")
    auctionNote:SetWordWrap(true)
    auctionNote:SetText(C.TEXT.AH_NO_DATA)
    y = y - 32

    auctionCard:SetHeight(math.abs(auctionY - y) + 10)
    y = y - 8

    -- Other addons: the master switch plus every per-addon integration
    -- switch together.
    local otherCard, otherY = GroupCard(container, C.TEXT.LABEL_OTHER_ADDONS, width, y)
    y = otherY

    for _, feature in ipairs(C.FEATURES) do
        if feature.id == "companions" then
            local row

            row, y = FeatureRow(otherCard, feature, width, y - otherY)
            set.rows[feature.id] = row
        end
    end

    if companions
        and type(companions.GetAll) == "function"
    then
        local ok, definitions = pcall(companions.GetAll, companions)

        if ok and type(definitions) == "table" then
            for _, definition in ipairs(definitions) do
                if type(definition) == "table"
                    and definition.id ~= "auctionadvice"
                then
                    local row

                    row, y = CompanionRow(otherCard, definition, width, y - otherY)

                    table.insert(set.companionRows, row)
                end
            end
        end
    end

    otherCard:SetHeight(math.abs(otherY - y) + 10)
    y = y - 8

    local alwaysOn = Theme.CreateText(container, "GameFontHighlightSmall", "muted")
    alwaysOn:SetPoint("TOPLEFT", 0, y - 4)
    alwaysOn:SetWidth(width)
    alwaysOn:SetJustifyH("LEFT")
    alwaysOn:SetWordWrap(true)
    alwaysOn:SetText(C.TEXT.FEATURES_ALWAYS_ON)
    container:SetHeight(math.abs(y) + 60)

    set.container = container
    set.displayCard = displayCard
    set.coreCard = coreCard
    set.auctionCard = auctionCard
    set.otherCard = otherCard

    container:SetScript("OnShow", function()
        set:Refresh()
    end)

    table.insert(OptionsView.sets, set)
    set:Refresh()

    return set
end

ns:OnFeatureChanged(function()
    OptionsView.RefreshAll()
end)

ns:RegisterModule("UI.OptionsView", OptionsView)

ns.UI = ns.UI or {}
ns.UI.OptionsView = OptionsView
