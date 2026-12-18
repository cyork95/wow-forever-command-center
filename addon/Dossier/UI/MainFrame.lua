local _, ns = ...

local C = ns.constants

local MainFrame = {}

MainFrame.frame = nil
MainFrame.checkboxes = {}
MainFrame.options = nil
MainFrame.tabs = {}
MainFrame.pages = {}
MainFrame.companionRows = {}
MainFrame.companionsWarning = nil
MainFrame.guideBox = nil
MainFrame.readinessText = nil
MainFrame.readinessMarkers = {}
MainFrame.activeTab = "export"

MainFrame.TAB_ORDER = {
    "export", "auction", "biography", "kills", "session",
    "mail", "lockouts",
    "shopping", "tasks", "notes", "screenshots", "options", "help",
}

local FRAME_WIDTH = 740
local FRAME_HEIGHT = 580
local NAV_WIDTH = 158
local CONTENT_PADDING = 16
local TAB_SPACING = 32
local CARD_GAP = 8
local CARD_COLUMNS = 3
local CARD_HEADER = 28
local CARD_ROW = 20
local COMPANION_ROW_HEIGHT = 42
local COMPANION_ROW_GAP = 4
local READINESS_MAX_LINES = 4

local READINESS_SECTIONS = {
    C.SECTIONS.BANK,
    C.SECTIONS.PROFESSION_DETAILS,
}

local TAB_LABELS = {
    export = C.TEXT.TAB_EXPORT,
    auction = C.TEXT.TAB_AUCTION,
    companions = C.TEXT.TAB_COMPANIONS,
    biography = C.TEXT.TAB_BIOGRAPHY,
    kills = C.TEXT.TAB_KILLS,
    session = C.TEXT.TAB_SESSION,
    sessions = C.TEXT.TAB_SESSIONS,
    rares = C.TEXT.TAB_RARES,
    ledger = C.TEXT.TAB_LEDGER,
    currencies = C.TEXT.TAB_CURRENCIES,
    reputation = C.TEXT.TAB_REPUTATION,
    mail = C.TEXT.TAB_MAIL,
    professions = C.TEXT.TAB_PROFESSIONS,
    lockouts = C.TEXT.TAB_LOCKOUTS,
    shopping = C.TEXT.TAB_SHOPPING,
    tasks = C.TEXT.TAB_TASKS,
    notes = "Notes",
    quests = C.TEXT.TAB_QUESTS,
    screenshots = C.TEXT.TAB_SCREENSHOTS,
    options = C.TEXT.TAB_OPTIONS,
    help = C.TEXT.TAB_HELP,
}

local function GetCommands()
    return ns:GetModule("Commands")
end

local function GetCompanions()
    return ns.Companions
end

local function GetSelectionState()
    local selections = {}

    for sectionKey, checkbox in pairs(MainFrame.checkboxes) do
        selections[sectionKey] = checkbox:GetChecked() == true
    end

    return selections
end

local function SaveSelectionState()
    if type(ns.SetSelectedSections) == "function" then
        ns:SetSelectedSections(GetSelectionState())
    end

    MainFrame:RefreshReadiness()
end

local function ResolveInitialSelection(sectionKey)
    local saved = type(ns.GetSelectedSections) == "function"
        and ns:GetSelectedSections()
        or nil

    if type(saved) == "table" and saved[sectionKey] ~= nil then
        return saved[sectionKey] == true
    end

    return C.DEFAULT_SELECTIONS[sectionKey] == true
end

local function ApplySelectionState(value)
    for _, checkbox in pairs(MainFrame.checkboxes) do
        if checkbox:IsEnabled() then
            checkbox:SetChecked(value == true)
        end
    end

    SaveSelectionState()
end

-- A section whose feature is off keeps its saved tick but can't be changed
-- and is left out of the export.
local function RefreshSectionFeatures()
    for sectionKey, checkbox in pairs(MainFrame.checkboxes) do
        local label = C.SECTION_LABELS[sectionKey] or sectionKey

        if ns:IsSectionFeatureOn(sectionKey) then
            checkbox:Enable()
            checkbox.label:SetText(label)
        else
            checkbox:Disable()
            checkbox.label:SetText(label .. C.TEXT.SECTION_OFF_SUFFIX)
        end
    end
end

local function AddTooltip(widget, text)
    if widget == nil
        or type(text) ~= "string"
        or text == ""
    then
        return
    end

    widget:SetScript("OnEnter", function(self)
        if GameTooltip == nil then
            return
        end

        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)

    widget:SetScript("OnLeave", function()
        if GameTooltip ~= nil then
            GameTooltip:Hide()
        end
    end)
end

local function FormatThousands(value)
    local text = tostring(math.floor(value or 0))
    local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (formatted:gsub("^,", ""))
end

-- Per-section token counts on the section cards (WP6). The formatter
-- already computes them for every export; the cards show the last run's
-- numbers and stay blank until the first export.
function MainFrame:RefreshSectionTokens()
    local sizes = {}
    local formatter = ns.Formatters and ns.Formatters.TextFormatter

    if formatter
        and type(formatter.GetLastStats) == "function"
    then
        local ok, stats = pcall(formatter.GetLastStats, formatter)

        if ok and type(stats) == "table" then
            for _, size in ipairs(stats.sections or {}) do
                if type(size.key) == "string" then
                    sizes[size.key] = size.tokens
                end
            end
        end
    end

    for sectionKey, tokenText in pairs(self.sectionTokens or {}) do
        local tokens = sizes[sectionKey]

        if tokens ~= nil then
            tokenText:SetText("~" .. FormatThousands(tokens))
            tokenText:Show()
        else
            tokenText:SetText("")
            tokenText:Hide()
        end
    end
end

local function LayoutExportContent()
    local contentWidth = MainFrame.exportContentWidth or 500
    local cardWidth = math.floor((contentWidth - CARD_GAP) / 2)
    local y = 0

    if MainFrame.firstRunHint and MainFrame.firstRunHint:IsShown() then
        MainFrame.firstRunHint:SetPoint("TOPLEFT", 0, y)
        y = y - 30
    end

    local presetCard = MainFrame.presetCard

    if presetCard then
        presetCard:SetPoint("TOPLEFT", 0, y)
        presetCard:SetPoint("TOPRIGHT", 0, y)
        y = y - (MainFrame.presetCardHeight or 120) - CARD_GAP
    end

    local groups = C.SECTION_GROUPS
    local index = 1

    while index <= #groups do
        local rowHeight = 0

        for column = 0, 1 do
            local group = groups[index + column]

            if group then
                rowHeight = math.max(
                    rowHeight,
                    CARD_HEADER + (#group.sections * CARD_ROW) + 6
                )
            end
        end

        for column = 0, 1 do
            local group = groups[index + column]

            if group then
                local card = MainFrame.groupCards
                    and MainFrame.groupCards[index + column]

                if card then
                    card:SetSize(cardWidth, rowHeight)
                    card:SetPoint("TOPLEFT", MainFrame.exportContent, "TOPLEFT", column * (cardWidth + CARD_GAP), y)
                end
            end
        end

        y = y - rowHeight - CARD_GAP
        index = index + 2
    end

    if MainFrame.readinessText then
        MainFrame.readinessText:SetPoint("TOPLEFT", 0, y - 4)
        y = y - 40
    end

    if MainFrame.exportContent then
        MainFrame.exportContent:SetHeight(math.max(math.abs(y) + 8, 100))
    end
end

function MainFrame:RefreshPresetBar()
    if not self.presetRows then
        return
    end

    for _, row in ipairs(self.presetRows) do
        row:Hide()
    end

    self.presetRows = {}

    local names = type(ns.GetPresetNames) == "function"
        and ns:GetPresetNames()
        or {}

    local y = -56

    for _, presetName in ipairs(names) do
        local row = CreateFrame("Frame", nil, self.presetCard)
        row:SetPoint("TOPLEFT", 10, y)
        row:SetPoint("TOPRIGHT", -10, y)
        row:SetHeight(24)

        local apply = ns.Theme.CreateButton(row, presetName, 120, 20, "default", function()
            if type(ns.ApplyPreset) == "function"
                and ns:ApplyPreset(presetName)
            then
                if self.presetNote then
                    self.presetNote:SetText(string.format(C.TEXT.PRESET_APPLIED, presetName))
                end

                self:Refresh()
            end
        end)
        apply:SetPoint("LEFT", 0, 0)
        AddTooltip(apply, string.format(C.TEXT.PRESET_APPLIED, presetName))

        local delete = ns.Theme.CreateButton(row, C.TEXT.BUTTON_PRESET_DELETE, 70, 20, "default", function()
            if type(ns.DeletePreset) == "function"
                and ns:DeletePreset(presetName)
            then
                if self.presetNote then
                    self.presetNote:SetText(string.format(C.TEXT.PRESET_DELETED, presetName))
                end

                self:RefreshPresetBar()
                LayoutExportContent()
            end
        end)
        delete:SetPoint("LEFT", apply, "RIGHT", 8, 0)
        AddTooltip(delete, string.format(C.TEXT.PRESET_DELETED, presetName))

        table.insert(self.presetRows, row)
        table.insert(self.presetRows, apply)
        table.insert(self.presetRows, delete)
        y = y - 26
    end

    if self.presetEmpty then
        if #names == 0 then
            self.presetEmpty:Show()
        else
            self.presetEmpty:Hide()
        end
    end

    self.presetCardHeight = math.max(150, -y + 30)
    self.presetCard:SetHeight(self.presetCardHeight)

    LayoutExportContent()
end

-- First-run hint + last-export button visibility (WP10).
function MainFrame:RefreshExportPage()
    if self.firstRunHint then
        if type(ns.HasCreatedExport) == "function"
            and ns:HasCreatedExport()
        then
            self.firstRunHint:Hide()
        else
            self.firstRunHint:Show()
        end
    end

    if self.viewLastButton then
        local hasLast = type(ns.GetLastExport) == "function"
            and ns:GetLastExport() ~= nil

        if hasLast then
            self.viewLastButton:Show()
        else
            self.viewLastButton:Hide()
        end
    end

    self:RefreshPresetBar()
    self:RefreshSectionTokens()
    self:RefreshReadiness()
    LayoutExportContent()
end

local function BuildExportPage(page)
    local Theme = ns.Theme
    local contentWidth = FRAME_WIDTH - NAV_WIDTH - (CONTENT_PADDING * 2)
    local scrollWidth = contentWidth - 24
    local cardWidth = math.floor((scrollWidth - CARD_GAP) / 2)
    MainFrame.exportContentWidth = scrollWidth
    MainFrame.sectionTokens = MainFrame.sectionTokens or {}
    MainFrame.groupCards = MainFrame.groupCards or {}

    local description = Theme.CreateText(page, "GameFontHighlightSmall", "muted")
    description:SetPoint("TOPLEFT", 0, 0)
    description:SetWidth(contentWidth)
    description:SetText(C.TEXT.LABEL_MAIN_DESCRIPTION)

    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", 0, 36)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(scrollWidth)
    scroll:SetScrollChild(content)
    MainFrame.exportContent = content

    -- Signature watermark slot (WP11): renders only when the art file
    -- loads; a missing file stays hidden with no error.
    local watermark = Theme.TryLoadTexture(content, C.TEXTURE_WATERMARK, 200, 200)

    if watermark then
        watermark:ClearAllPoints()
        watermark:SetPoint("CENTER", content, "CENTER", 0, -40)
    end

    MainFrame.exportWatermark = watermark

    local hint = Theme.CreateText(content, "GameFontHighlightSmall", "warning")
    hint:SetWidth(scrollWidth)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText(C.TEXT.LABEL_FIRST_RUN)
    MainFrame.firstRunHint = hint

    local presetCard = Theme.CreateCard(content, C.TEXT.LABEL_PRESETS)
    presetCard:SetPoint("TOPLEFT", 0, 0)
    presetCard:SetWidth(scrollWidth)
    MainFrame.presetCard = presetCard

    local nameLabel = Theme.CreateText(presetCard, "GameFontHighlightSmall", "muted")
    nameLabel:SetPoint("TOPLEFT", 10, -30)
    nameLabel:SetText(C.TEXT.PRESET_NAME_LABEL)

    local nameBox = CreateFrame("EditBox", nil, presetCard, "InputBoxTemplate")
    nameBox:SetSize(170, 22)
    nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 8, 0)
    nameBox:SetAutoFocus(false)
    MainFrame.presetEditBox = nameBox

    local savePreset = Theme.CreateButton(presetCard, C.TEXT.BUTTON_PRESET_SAVE, 100, 22, "default", function()
        local name = nameBox:GetText()

        if type(ns.SavePreset) == "function"
            and ns:SavePreset(name, GetSelectionState())
        then
            nameBox:SetText("")

            if MainFrame.presetNote then
                MainFrame.presetNote:SetText(
                    string.format(C.TEXT.PRESET_SAVED, (name:gsub("^%s*(.-)%s*$", "%1")))
                )
            end

            MainFrame:RefreshPresetBar()
        end
    end)
    savePreset:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    AddTooltip(savePreset, C.TEXT.PRESET_EMPTY)

    MainFrame.presetRows = {}

    local empty = Theme.CreateText(presetCard, "GameFontHighlightSmall", "muted")
    empty:SetPoint("TOPLEFT", 10, -82)
    empty:SetWidth(scrollWidth - 20)
    empty:SetJustifyH("LEFT")
    empty:SetWordWrap(true)
    empty:SetText(C.TEXT.PRESET_EMPTY)
    MainFrame.presetEmpty = empty

    local presetNote = Theme.CreateText(presetCard, "GameFontHighlightSmall", "accent")
    presetNote:SetPoint("BOTTOMLEFT", 10, 8)
    presetNote:SetWidth(scrollWidth - 20)
    presetNote:SetJustifyH("LEFT")
    presetNote:SetText("")
    MainFrame.presetNote = presetNote

    local groups = C.SECTION_GROUPS
    local cardIndex = 1

    while cardIndex <= #groups do
        for column = 0, 1 do
            local group = groups[cardIndex + column]

            if group then
                local card = Theme.CreateCard(content, group.title)
                card:SetSize(cardWidth, CARD_HEADER + (#group.sections * CARD_ROW) + 6)

                for row, sectionKey in ipairs(group.sections) do
                    local checkbox = Theme.CreateCheckbox(
                        card,
                        C.SECTION_LABELS[sectionKey] or sectionKey,
                        SaveSelectionState
                    )
                    checkbox:SetPoint("TOPLEFT", 10, -CARD_HEADER - ((row - 1) * CARD_ROW))
                    checkbox:SetChecked(ResolveInitialSelection(sectionKey))
                    MainFrame.checkboxes[sectionKey] = checkbox

                    local tokens = Theme.CreateText(card, "GameFontHighlightSmall", "muted")
                    tokens:SetPoint("TOPRIGHT", -8, -CARD_HEADER - ((row - 1) * CARD_ROW) - 4)
                    tokens:SetJustifyH("RIGHT")
                    tokens:SetText("")
                    tokens:Hide()
                    MainFrame.sectionTokens[sectionKey] = tokens
                end

                MainFrame.groupCards[cardIndex + column] = card
            end
        end

        cardIndex = cardIndex + 2
    end

    local readiness = Theme.CreateText(content, "GameFontHighlightSmall", "muted")
    readiness:SetWidth(scrollWidth)
    readiness:SetJustifyH("LEFT")
    readiness:SetWordWrap(true)
    readiness:SetText(C.TEXT.LABEL_BANK_HINT)
    MainFrame.readinessText = readiness

    for _, sectionKey in ipairs(READINESS_SECTIONS) do
        local checkbox = MainFrame.checkboxes[sectionKey]

        if checkbox and checkbox.label then
            local marker = Theme.CreateText(checkbox, "GameFontNormal", "warning")
            marker:SetPoint("LEFT", checkbox.label, "RIGHT", 4, 0)
            marker:SetText("!")
            marker:Hide()
            MainFrame.readinessMarkers[sectionKey] = marker
        end
    end

    MainFrame.presetCardHeight = 150
    MainFrame.presetCard:SetHeight(MainFrame.presetCardHeight)
    MainFrame:RefreshPresetBar()

    page:SetScript("OnShow", function()
        MainFrame:RefreshExportPage()
    end)

    local selectAll = Theme.CreateButton(page, C.TEXT.BUTTON_SELECT_ALL, 90, 22, "default", function()
        ApplySelectionState(true)
    end)
    selectAll:SetPoint("BOTTOMLEFT", 0, 3)
    AddTooltip(selectAll, C.TEXT.LABEL_MAIN_DESCRIPTION)

    local clearAll = Theme.CreateButton(page, C.TEXT.BUTTON_CLEAR_ALL, 90, 22, "default", function()
        ApplySelectionState(false)
    end)
    clearAll:SetPoint("LEFT", selectAll, "RIGHT", 8, 0)

    local createExport = Theme.CreateButton(page, C.TEXT.BUTTON_EXPORT, 160, 28, "primary", function()
        SaveSelectionState()

        local commands = GetCommands()

        if commands and type(commands.RunExportFromSelection) == "function" then
            commands:RunExportFromSelection(GetSelectionState())
        end
    end)
    createExport:SetPoint("BOTTOMRIGHT", 0, 0)
    AddTooltip(createExport, C.TEXT.LABEL_EXPORT_HINT)

    local viewLast = Theme.CreateButton(page, C.TEXT.BUTTON_VIEW_LAST_EXPORT, 130, 22, "default", function()
        local commands = GetCommands()

        if commands and type(commands.ShowLastExport) == "function" then
            commands:ShowLastExport()
        end
    end)
    viewLast:SetPoint("RIGHT", createExport, "LEFT", -8, 3)
    AddTooltip(viewLast, C.TEXT.BUTTON_VIEW_LAST_EXPORT)
    MainFrame.viewLastButton = viewLast

    local lastExport = Theme.CreateText(page, "GameFontHighlightSmall", "muted")
    lastExport:SetPoint("RIGHT", viewLast, "LEFT", -12, 0)
    lastExport:SetJustifyH("RIGHT")

    MainFrame.createExportButton = createExport
    MainFrame.lastExportText = lastExport
end

function MainFrame:SetLastExportTokens(tokens)
    local count = tonumber(tokens)

    if count then
        self.lastTokens = math.floor(count)
    else
        self.lastTokens = nil
    end

    self:RefreshFooter()
    self:RefreshSectionTokens()

    if not self.lastExportText then
        return
    end

    if not count then
        self.lastExportText:SetText("")
        return
    end

    local text = tostring(math.floor(count)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    self.lastExportText:SetText(string.format(C.TEXT.LABEL_LAST_EXPORT, text))
end

local function GetReadiness()
    return ns.Data and ns.Data.Readiness
end

function MainFrame:GetReadinessResult()
    local readiness = GetReadiness()

    if not readiness then
        return nil
    end

    local selections = next(self.checkboxes) and GetSelectionState() or nil
    local ok, result = pcall(readiness.GetMissingData, readiness, selections)

    return ok and result or nil
end

function MainFrame:RefreshReadiness()
    if not self.readinessText then
        return
    end

    local readiness = GetReadiness()
    local result = self:GetReadinessResult()

    if not readiness or not result then
        self.readinessText:SetText(C.TEXT.LABEL_BANK_HINT)
        self.readinessText:SetTextColor(ns.Theme.Color("muted"))
        return
    end

    for sectionKey, marker in pairs(self.readinessMarkers) do
        marker:SetShown(readiness:IsSectionMissing(result, sectionKey))
    end

    if #result.missing > READINESS_MAX_LINES then
        local lines = {}

        for index = 1, READINESS_MAX_LINES - 1 do
            table.insert(lines, result.missing[index].text)
        end

        local rest = {}

        for index = READINESS_MAX_LINES, #result.missing do
            table.insert(rest, result.missing[index].label)
        end

        table.insert(lines, string.format(C.TEXT.LABEL_MISSING, table.concat(rest, ", ")))
        self.readinessText:SetText(table.concat(lines, "\n"))
        self.readinessText:SetTextColor(ns.Theme.Color("warning"))
        return
    end

    local text, warning = readiness:SummaryText(result)

    self.readinessText:SetText(text)
    self.readinessText:SetTextColor(ns.Theme.Color(warning and "warning" or "muted"))
end

local function StatusColor(status)
    if status == "loaded" then
        return "accent"
    elseif status == "installed" then
        return "warning"
    end

    return "disabled"
end

local function StatusText(status)
    if status == "loaded" then
        return C.TEXT.STATUS_LOADED
    elseif status == "installed" then
        return C.TEXT.STATUS_INSTALLED
    end

    return C.TEXT.STATUS_MISSING
end

local function RefreshCompanionRows()
    local companions = GetCompanions()

    if not companions then
        return
    end

    for _, row in ipairs(MainFrame.companionRows) do
        local status = companions:GetStatus(row.definition)
        local loaded = status == "loaded"

        if companions:IsBuiltIn(row.definition) then
            row.status:SetText(C.TEXT.KILLDEX_BUILT_IN)
            row.status:SetTextColor(ns.Theme.Color("accent"))
        else
            row.status:SetText(StatusText(status))
            row.status:SetTextColor(ns.Theme.Color(StatusColor(status)))
        end
        row.checkbox:SetChecked(companions:IsEnabled(row.definition.id))

        if loaded then
            row.checkbox:Enable()
        else
            row.checkbox:Disable()
        end
    end

    if MainFrame.companionsWarning then
        local sectionOn = ResolveInitialSelection(C.SECTIONS.COMPANIONS)

        if MainFrame.checkboxes[C.SECTIONS.COMPANIONS] then
            sectionOn = MainFrame.checkboxes[C.SECTIONS.COMPANIONS]:GetChecked() == true
        end

        if sectionOn then
            MainFrame.companionsWarning:Hide()
        else
            MainFrame.companionsWarning:Show()
        end
    end
end

local function BuildCompanionsPage(page)
    local Theme = ns.Theme
    local companions = GetCompanions()
    local contentWidth = FRAME_WIDTH - NAV_WIDTH - (CONTENT_PADDING * 2)

    local description = Theme.CreateText(page, "GameFontHighlightSmall", "muted")
    description:SetPoint("TOPLEFT", 0, 0)
    description:SetWidth(contentWidth)
    description:SetText(C.TEXT.LABEL_COMPANIONS_DESCRIPTION)

    local definitions = companions and companions:GetAll() or {}
    local y = -38

    for _, definition in ipairs(definitions) do
        local row = Theme.CreateCard(page)
        row:SetSize(contentWidth, COMPANION_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 0, y)

        local checkbox = Theme.CreateCheckbox(row, definition.title, function(self)
            companions:SetEnabled(definition.id, self:GetChecked() == true)
        end)
        checkbox:SetPoint("TOPLEFT", 10, -8)
        checkbox.label:SetFontObject("GameFontHighlight")

        local status = Theme.CreateText(row, "GameFontHighlightSmall", "muted")
        status:SetPoint("TOPRIGHT", -10, -9)
        status:SetJustifyH("RIGHT")

        local adds = Theme.CreateText(row, "GameFontHighlightSmall", "muted")
        adds:SetPoint("TOPLEFT", 31, -25)
        adds:SetWidth(contentWidth - 42)
        adds:SetText(definition.adds or "")

        table.insert(MainFrame.companionRows, {
            definition = definition,
            checkbox = checkbox,
            status = status,
        })

        y = y - COMPANION_ROW_HEIGHT - COMPANION_ROW_GAP
    end

    local warning = Theme.CreateText(page, "GameFontHighlightSmall", "warning")
    warning:SetPoint("BOTTOMLEFT", 0, 4)
    warning:SetWidth(contentWidth)
    warning:SetText(C.TEXT.LABEL_COMPANIONS_SECTION_OFF)
    warning:Hide()
    MainFrame.companionsWarning = warning
end

local function BuildBiographyPage(page)
    local view = ns.UI and ns.UI.BiographyView

    if view and type(view.Build) == "function" then
        view:Build(page)
    end
end

local function BuildKillsPage(page)
    local view = ns.UI and ns.UI.KillsView

    if view and type(view.Build) == "function" then
        view:Build(page)
    end
end

local function BuildSessionPage(page)
    local view = ns.UI and ns.UI.SessionView

    if view and type(view.Build) == "function" then
        view:Build(page)
    end
end

local function BuildShoppingPage(page)
    local view = ns.UI and ns.UI.ShoppingView

    if view and type(view.Build) == "function" then
        view:Build(page)
    end
end

local function BuildScreenshotsPage(page)
    local view = ns.UI and ns.UI.ScreenshotterView

    if view and type(view.Build) == "function" then
        view:Build(page)
    end
end

local function BuildOptionsPage(page)
    local view = ns.UI and ns.UI.OptionsView

    if view and type(view.New) == "function" then
        MainFrame.options = view.New(page, FRAME_WIDTH - NAV_WIDTH - (CONTENT_PADDING * 2))
    end
end

local function BuildHelpPage(page)
    local Theme = ns.Theme

    local guideBox = Theme.CreateScrollEdit(page, "DossierGuideScrollFrame", "GameFontHighlightSmall")
    guideBox:SetPoint("TOPLEFT", 0, 0)
    guideBox:SetPoint("BOTTOMRIGHT", 0, 30)
    MainFrame.guideBox = guideBox

    local copyGuide = Theme.CreateButton(page, C.TEXT.BUTTON_COPY_GUIDE, 110, 22, "default", function()
        local commands = GetCommands()

        if commands and type(commands.OpenGuide) == "function" then
            commands:OpenGuide()
        end
    end)
    copyGuide:SetPoint("BOTTOMRIGHT", 0, 0)
    MainFrame.copyGuideButton = copyGuide

    page:SetScript("OnShow", function()
        local guide = ns.Guide

        if guide and type(guide.GetDisplayText) == "function" then
            guideBox:SetText(guide:GetDisplayText())
        elseif guide and type(guide.GetText) == "function" then
            guideBox:SetText(guide:GetText())
        end
    end)
end

local function BuildHousePage(viewName)
    return function(page)
        local view = ns.UI and ns.UI[viewName]

        if view and type(view.Build) == "function" then
            view:Build(page)
        end
    end
end

local function BuildAuctionPage(page)
    local view = ns.UI and ns.UI.AuctionView

    if view and type(view.Build) == "function" then
        view:Build(page)
    end
end

local PAGE_BUILDERS = {
    export = BuildExportPage,
    auction = BuildAuctionPage,
    biography = BuildBiographyPage,
    kills = BuildKillsPage,
    rares = BuildHousePage("RaresView"),
    session = BuildSessionPage,
    sessions = BuildHousePage("SessionsView"),
    ledger = BuildHousePage("LedgerView"),
    currencies = BuildHousePage("CurrenciesView"),
    reputation = BuildHousePage("ReputationView"),
    mail = BuildHousePage("MailView"),
    professions = BuildHousePage("ProfessionsView"),
    lockouts = BuildHousePage("LockoutsView"),
    shopping = BuildShoppingPage,
    tasks = BuildHousePage("TasksView"),
    notes = BuildHousePage("NotesView"),
    quests = BuildHousePage("QuestHistoryView"),
    screenshots = BuildScreenshotsPage,
    options = BuildOptionsPage,
    help = BuildHelpPage,
}

-- Stacks the tabs of features that are on, with no gaps for the ones that are off.
function MainFrame:LayoutTabs()
    local index = 0

    for _, tabId in ipairs(self.TAB_ORDER) do
        local tab = self.tabs[tabId]

        if tab then
            if ns:IsTabFeatureOn(tabId) then
                tab:ClearAllPoints()
                tab:SetPoint("TOPLEFT", 8, -8 - (index * TAB_SPACING))
                tab:SetPoint("TOPRIGHT", -8, -8 - (index * TAB_SPACING))
                tab:Show()
                index = index + 1
            else
                tab:Hide()
            end
        end
    end
end

-- Header identity (WP5): the window always says whose dossier it is --
-- portrait medallion, name in the display font, level/class/realm beneath.
function MainFrame:RefreshIdentity()
    if not self.frame then
        return
    end

    local name = nil
    local level = nil
    local class = nil
    local realm = nil

    if type(UnitName) == "function" then
        local ok, value = pcall(UnitName, "player")

        if ok and type(value) == "string" and value ~= "" then
            name = value
        end
    end

    if type(UnitLevel) == "function" then
        local ok, value = pcall(UnitLevel, "player")

        if ok and tonumber(value) ~= nil then
            level = tostring(math.floor(tonumber(value)))
        end
    end

    if type(UnitClass) == "function" then
        local ok, value = pcall(UnitClass, "player")

        if ok and type(value) == "string" and value ~= "" then
            class = value
        end
    end

    if type(GetRealmName) == "function" then
        local ok, value = pcall(GetRealmName)

        if ok and type(value) == "string" and value ~= "" then
            realm = value
        end
    end

    if self.portraitTexture then
        if not ns.Theme.SetPortrait(self.portraitTexture, "player") then
            self.portraitTexture:SetTexture(ns.Theme.LogoPath())
        end
    end

    if self.identityName then
        self.identityName:SetText(name or C.ADDON_TITLE)
    end

    if self.identitySub then
        if name and (level or class or realm) then
            local bits = {}

            if level then
                table.insert(bits, "Level " .. level)
            end

            if class then
                table.insert(bits, class)
            end

            local line = table.concat(bits, " ")

            if realm then
                if line ~= "" then
                    line = line .. " - "
                end

                line = line .. realm
            end

            self.identitySub:SetText(line ~= "" and line or C.TEXT.LABEL_SUBTITLE)
        else
            self.identitySub:SetText(C.TEXT.LABEL_SUBTITLE)
        end
    end

    self:RefreshFooter()
end

function MainFrame:RefreshFooter()
    if not self.footerText then
        return
    end

    local text = "v" .. tostring(C.VERSION or "?")

    if self.lastTokens ~= nil then
        text = text .. " - about " .. tostring(self.lastTokens) .. " tokens"
    end

    self.footerText:SetText(text)
end

local function EnsureFrame()
    if MainFrame.frame then
        return MainFrame.frame
    end

    local Theme = ns.Theme
    local frame = Theme.CreateWindow("DossierMainFrame", FRAME_WIDTH, FRAME_HEIGHT)

    local header = Theme.CreateHeader(frame, C.TEXT.MAIN_WINDOW_TITLE, C.TEXT.LABEL_SUBTITLE)

    if header.logo then
        header.logo:Hide()
    end

    local portrait = header:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(40, 40)
    portrait:SetPoint("LEFT", 10, 0)
    portrait:SetTexture(Theme.LogoPath())
    MainFrame.portraitTexture = portrait

    if header.title then
        header.title:SetFontObject(Theme.FONTS.display)
        MainFrame.identityName = header.title
    end

    if header.subtitle then
        MainFrame.identitySub = header.subtitle
    end

    -- Signature emblem slot (WP11): renders only when the art file loads.
    MainFrame.emblemTexture = Theme.TryLoadTexture(header, C.TEXTURE_EMBLEM, 36, 36)

    if MainFrame.emblemTexture then
        MainFrame.emblemTexture:ClearAllPoints()
        MainFrame.emblemTexture:SetPoint("RIGHT", -38, 0)
    end

    local nav = Theme.CreatePanel(frame, "header", "border")
    nav:SetPoint("TOPLEFT", 0, -(Theme.HEADER_HEIGHT - 1))
    nav:SetPoint("BOTTOMLEFT", 0, 0)
    nav:SetWidth(NAV_WIDTH)

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", NAV_WIDTH + CONTENT_PADDING, -(Theme.HEADER_HEIGHT + 14))
    content:SetPoint("BOTTOMRIGHT", -CONTENT_PADDING, 14)

    for _, tabId in ipairs(MainFrame.TAB_ORDER) do
        local label = TAB_LABELS[tabId]
        local glyph = nil

        if type(label) == "string" and label ~= "" then
            glyph = string.sub(label, 1, 1)
        end

        local iconPath = C.TAB_ICONS and C.TAB_ICONS[tabId] or nil

        local tab = Theme.CreateTab(nav, label, function()
            MainFrame:SelectTab(tabId)
        end, glyph, iconPath)
        tab:SetHeight(28)
        MainFrame.tabs[tabId] = tab

        local page = CreateFrame("Frame", nil, content)
        page:SetAllPoints()
        page:Hide()
        MainFrame.pages[tabId] = page
    end

    local footer = Theme.CreateText(nav, "GameFontHighlightSmall", "disabled")
    footer:SetPoint("BOTTOMLEFT", 16, 14)
    footer:SetPoint("BOTTOMRIGHT", -8, 14)
    footer:SetJustifyH("LEFT")
    footer:SetWordWrap(false)
    footer:SetText("v" .. tostring(C.VERSION or "?"))
    MainFrame.footerText = footer

    MainFrame.frame = frame

    for _, tabId in ipairs(MainFrame.TAB_ORDER) do
        PAGE_BUILDERS[tabId](MainFrame.pages[tabId])
    end

    MainFrame:LayoutTabs()
    RefreshSectionFeatures()

    return frame
end

function MainFrame:SelectTab(tabId)
    EnsureFrame()

    if not self.pages[tabId] then
        tabId = "export"
    end

    if not ns:IsTabFeatureOn(tabId) then
        tabId = "options"
    end

    self.activeTab = tabId

    for id, page in pairs(self.pages) do
        if id == tabId then
            page:Show()
        else
            page:Hide()
        end

        self.tabs[id]:SetSelected(id == tabId)
    end

    if tabId == "auction" then
        local view = ns.UI and ns.UI.AuctionView

        if view and type(view.Refresh) == "function" then
            view:Refresh()
        end
    elseif tabId == "biography" then
        local view = ns.UI and ns.UI.BiographyView

        if view and type(view.ShowNewest) == "function" then
            view:ShowNewest()
        end
    elseif tabId == "kills" then
        local view = ns.UI and ns.UI.KillsView

        if view and type(view.Refresh) == "function" then
            view:Refresh()
        end
    elseif tabId == "session" then
        local view = ns.UI and ns.UI.SessionView

        if view and type(view.Refresh) == "function" then
            view:Refresh()
        end
    elseif tabId == "shopping" then
        local view = ns.UI and ns.UI.ShoppingView

        if view and type(view.Refresh) == "function" then
            view:Refresh()
        end
    elseif tabId == "screenshots" then
        local view = ns.UI and ns.UI.ScreenshotterView

        if view and type(view.Refresh) == "function" then
            view:Refresh()
        end
    end

    local houseViews = {
        rares = "RaresView",
        sessions = "SessionsView",
        ledger = "LedgerView",
        currencies = "CurrenciesView",
        reputation = "ReputationView",
        mail = "MailView",
        professions = "ProfessionsView",
        lockouts = "LockoutsView",
        tasks = "TasksView",
        notes = "NotesView",
        quests = "QuestHistoryView",
    }
    local house = houseViews[tabId] and ns.UI and ns.UI[houseViews[tabId]]

    if house and type(house.Refresh) == "function" then
        house:Refresh()
    end
end

function MainFrame:GetActiveTab()
    return self.activeTab
end

function MainFrame:Show(tabId)
    local frame = EnsureFrame()

    self:Refresh()
    frame:Show()
    self:SelectTab(tabId or self.activeTab or "export")
end

function MainFrame:ShowTab(tabId)
    self:Show(tabId)
end

function MainFrame:Hide()
    if self.frame then
        self.frame:Hide()
    end
end

function MainFrame:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function MainFrame:Toggle()
    local frame = EnsureFrame()

    if frame:IsShown() then
        frame:Hide()
    else
        self:Show()
    end
end

function MainFrame:GetSelections()
    return GetSelectionState()
end

function MainFrame:Refresh()
    if not self.frame then
        return
    end

    for sectionKey, checkbox in pairs(self.checkboxes) do
        checkbox:SetChecked(ResolveInitialSelection(sectionKey))
    end

    self:LayoutTabs()
    RefreshSectionFeatures()

    if self.options then
        self.options:Refresh()
    end

    RefreshCompanionRows()
    self:RefreshIdentity()
    self:RefreshExportPage()
end

ns:OnFeatureChanged(function()
    if not MainFrame.frame then
        return
    end

    MainFrame:LayoutTabs()
    RefreshSectionFeatures()

    if not ns:IsTabFeatureOn(MainFrame.activeTab) then
        MainFrame:SelectTab("options")
    end
end)

if ns.Data and ns.Data.Readiness then
    ns.Data.Readiness:OnChanged(function()
        if MainFrame:IsShown() then
            MainFrame:RefreshReadiness()
        end
    end)
end

ns:RegisterModule("UI.MainFrame", MainFrame)

ns.UI = ns.UI or {}
ns.UI.MainFrame = MainFrame
