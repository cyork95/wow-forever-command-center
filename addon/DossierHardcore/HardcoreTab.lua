local _, ns = ...

-- Hardcore tab page, settings section, and variant routes (WP2/WP3).
-- All Core UI factories resolve at call time through Dossier's exposed
-- Theme and MainFrame tables; every call is guarded, so a missing piece
-- degrades to a plainer page, never an error.
ns.HARDCORE_TAB_ID = "hardcore"

local NAV_WIDTH = 156

-- Section navigation (HC2): Hardcore stays a single tab on the host rail
-- and gets its own section list inside the page, styled like Core's rail
-- groups (uppercase toggle headers, indented rows, one section visible
-- at a time). Three sections in two groups; the platform is untouched.
-- Records holds all four bands (Fallen, close calls, Long Life, ledger).
-- The Guide section is withdrawn (2.3): its text lives in the Prompt
-- Builder and the legacy stacked page keeps its guide panel, so the
-- legacy list still names all four panels.
ns.HARDCORE_SECTION_ORDER = { "check", "records", "builder" }
ns.HARDCORE_LEGACY_ORDER = { "check", "records", "guide", "builder" }

ns.HARDCORE_SECTIONS = {
    check = { title = "Survival Check" },
    records = { title = "Records" },
    builder = { title = "Prompt Builder" },
}

ns.HARDCORE_SECTION_GROUPS = {
    { id = "check", title = "Check", sections = { "check" } },
    { id = "survival", title = "Survival", sections = { "records", "builder" } },
}

ns._hardcoreSection = ns._hardcoreSection or "check"
ns._hardcoreGroups = ns._hardcoreGroups or { check = true, survival = true }
ns.ART_EMBLEM = "Interface\\AddOns\\DossierHardcore\\Textures\\emblem-hardcore.tga"
ns.ART_WATERMARK = "Interface\\AddOns\\DossierHardcore\\Textures\\watermark-hardcore.tga"

ns.tabPages = ns.tabPages or {}

local CHECK_ROWS = {
    { id = "gear", label = "Gear vs level" },
    { id = "zone", label = "Zone vs level" },
    { id = "consumables", label = "Consumables" },
    { id = "talents", label = "Talent points" },
    { id = "durability", label = "Durability" },
}

local function CoreTheme()
    local core = _G.Dossier
    if type(core) == "table" and type(core.UI) == "table" then
        return core.UI.Theme
    end
    return nil
end

local function LastRun()
    if type(DossierHardcoreDBChar) == "table" then
        return DossierHardcoreDBChar.lastResult
    end
    return nil
end

local function PassLine(check, details)
    details = details or {}
    if check == "gear" then
        return string.format("Average %.1f across %d slots; worst: %s.",
            tonumber(details.gearAverage) or 0,
            tonumber(details.gearCountedSlots) or 0,
            tostring(details.gearWorstSlot or "none"))
    elseif check == "zone" then
        if details.zoneNote ~= nil then
            return tostring(details.zoneNote)
        end
        return string.format("Zone: %s.", tostring(details.zone or "unknown"))
    elseif check == "consumables" then
        local counts = details.consumables or {}
        return string.format("Potions %d, bandages %d, food %d, water %d.",
            tonumber(counts.potion) or 0, tonumber(counts.bandage) or 0,
            tonumber(counts.food) or 0, tonumber(counts.water) or 0)
    elseif check == "talents" then
        if details.unspent == nil then
            return tostring(details.talentNote or "Unspent points unreadable.")
        end
        return string.format("Unspent points: %d.", details.unspent)
    elseif check == "durability" then
        if details.lowestDurabilitySlot ~= nil then
            return string.format("Lowest: %s at %d%%.",
                tostring(details.lowestDurabilitySlot),
                math.floor((tonumber(details.lowestDurabilityPct) or 0) * 100))
        end
        return "No durability-bearing gear found."
    end
    return ""
end

-- Supplementary evidence for the designed report: only what the run
-- actually read. Checks with nothing beyond their reason return nil.
local function DetailLine(check, details)
    details = details or {}
    if check == "consumables" then
        local bits = {}
        for _, key in ipairs({ "petNote", "ammoNote", "shardNote", "hearthstoneNote" }) do
            if type(details[key]) == "string" and details[key] ~= "" then
                bits[#bits + 1] = details[key]
            end
        end
        if #bits > 0 then
            return table.concat(bits, " ")
        end
        return nil
    elseif check == "talents" then
        if details.unspent ~= nil and type(details.talentSource) == "string" then
            if details.talentSource == "client" then
                return "Count from the client API."
            elseif details.talentSource == "derived" then
                return "Count derived from level and spent trees."
            end
        end
        return nil
    end
    return nil
end

local function RowModel(result)
    local rows = {}
    local legacy = false

    for _, flag in ipairs(result.flags or {}) do
        if flag.check == nil then
            legacy = true
            break
        end
    end

    if legacy then
        rows[#rows + 1] = {
            label = "Earlier save",
            state = "rerun",
            reason = "Saved by Hardcore 1.0 - run the check again for per-check rows.",
        }
        for _, flag in ipairs(result.flags or {}) do
            rows[#rows + 1] = { label = "Flag", state = "flag", reason = tostring(flag.text) }
        end
        return rows
    end

    local byCheck = {}
    for _, flag in ipairs(result.flags or {}) do
        if flag.check ~= nil then
            byCheck[flag.check] = byCheck[flag.check] or {}
            byCheck[flag.check][#byCheck[flag.check] + 1] = flag
        end
    end

    for _, row in ipairs(CHECK_ROWS) do
        local flags = byCheck[row.id] or {}
        if #flags > 0 then
            rows[#rows + 1] = {
                label = row.label, state = "flag",
                reason = tostring(flags[1].text),
                details = DetailLine(row.id, result.details),
            }
        else
            rows[#rows + 1] = {
                label = row.label, state = "pass",
                reason = PassLine(row.id, result.details),
                details = DetailLine(row.id, result.details),
            }
        end
    end

    return rows
end

ns.RowModel = RowModel

local function SetText(widget, value)
    if widget ~= nil and type(widget.SetText) == "function" then
        pcall(widget.SetText, widget, value)
    end
end

local function PlaceBelow(widget, anchor, yGap)
    if widget ~= nil and type(widget.SetPoint) == "function" then
        pcall(widget.SetPoint, widget, "TOPLEFT", anchor, "BOTTOMLEFT", 0, yGap or -8)

        -- Buttons keep their CreateButton size: pinning TOPRIGHT as well
        -- would stretch a fixed-size button to the anchor's full width
        -- (Run check) and push the next button off the frame (Export).
        -- Text rows still take both anchors for full-width wrapping.
        local isButton = false

        if type(widget.IsObjectType) == "function" then
            local ok, result = pcall(widget.IsObjectType, widget, "Button")
            isButton = ok and result == true
        end

        if not isButton then
            pcall(widget.SetPoint, widget, "TOPRIGHT", anchor, "BOTTOMRIGHT", 0, yGap or -8)
        end
    end
end

local function MakeText(theme, parent, template, color, sizeFix)
    if theme == nil or type(theme.CreateText) ~= "function" then
        return nil
    end
    local ok, widget = pcall(theme.CreateText, parent, template, color)
    if not ok or widget == nil then
        return nil
    end
    pcall(widget.SetWordWrap, widget, true)
    return widget
end

-- One section-list row: a Theme button when the Theme has buttons, else
-- a text row with a mouse-up script. The click still selects through
-- the same SelectHardcoreSection path, so the fallback is behavior,
-- not just paint.
local function MakeNavRow(theme, parent, label, width, onClick)
    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, parent, label, width, 22, nil, onClick)
        if ok and button ~= nil then
            return button
        end
    end
    local row = nil
    if theme ~= nil and type(theme.CreateText) == "function" then
        local ok, text = pcall(theme.CreateText, parent, "GameFontHighlightSmall", "text")
        if ok then
            row = text
        end
    end
    if row ~= nil then
        if type(row.SetScript) == "function" then
            pcall(row.SetScript, row, "OnMouseUp", function()
                if onClick then
                    onClick()
                end
            end)
        end
        SetText(row, label)
    end
    return row
end

local function NavSectionTitle(sectionId)
    local spec = ns.HARDCORE_SECTIONS and ns.HARDCORE_SECTIONS[sectionId] or nil
    if type(spec) == "table" and type(spec.title) == "string" then
        return spec.title
    end
    return tostring(sectionId)
end

local function PaintNavRow(row, label, selected)
    if row == nil then
        return
    end
    local text = (selected and "> " or "") .. label
    if type(row) == "table" and row.label ~= nil
        and type(row.label.SetText) == "function"
    then
        -- Theme buttons: the visible sink is the label FontString
        -- child (Core paints its own rail headers the same way).
        -- Native Button:SetText has no registered font string to act
        -- on, so it leaves the visible label untouched: borders with
        -- no text, exactly the 2.1 client symptom.
        pcall(row.label.SetText, row.label, text)
    elseif type(row.SetLabel) == "function" then
        pcall(row.SetLabel, row, text)
    elseif type(row.SetText) == "function" then
        pcall(row.SetText, row, text)
    end
    if type(row.SetSelected) == "function" then
        pcall(row.SetSelected, row, selected == true)
    end
end

-- Section content helpers, shared by the legacy stacked page and the
-- 2.2 section pages. Root and cursor are explicit: each returns the
-- widget and the advanced cursor (unchanged when nothing was built).
local function SectionTitle(theme, root, below, text)
    local title = MakeText(theme, root, "GameFontNormal", "text")

    if title ~= nil then
        if below == nil then
            -- First widget of a section anchors to the section
            -- container explicitly: the anchor-walk (and any
            -- harness without parent tracking) can follow it.
            pcall(title.SetPoint, title, "TOPLEFT", root, "TOPLEFT", 8, -18)
        else
            PlaceBelow(title, below, -18)
        end

        SetText(title, text)
        below = title
    end

    return title, below
end

local function BodyLine(theme, root, below)
    local line = MakeText(theme, root, "GameFontHighlightSmall", "muted")

    if line ~= nil then
        PlaceBelow(line, below, -6)
        below = line
    end

    return line, below
end

-- One section page's scroll region, sized like the legacy tab body so
-- every section stays reachable at small window sizes. Each section
-- page owns its scroll, so a stale offset can never blank a section
-- (Step 0): offsets start at 0 and die with the page. Returns the ui
-- table, the content root, and the content widths.
function ns:BuildSectionShell(page)
    local theme = CoreTheme()
    local ui = { rows = {} }

    local pageWidth = 550
    if type(page.GetWidth) == "function" then
        local ok, width = pcall(page.GetWidth, page)
        if ok and tonumber(width) ~= nil and tonumber(width) > 0 then
            pageWidth = tonumber(width)
        end
    end

    ui.pageScroll = nil
    ui.pageContent = nil
    if type(CreateFrame) == "function" then
        local okScroll, scroll = pcall(CreateFrame, "ScrollFrame", nil, page)
        if okScroll and scroll ~= nil then
            pcall(scroll.SetPoint, scroll, "TOPLEFT", 0, 0)
            pcall(scroll.SetPoint, scroll, "BOTTOMRIGHT", 0, 0)
            if type(scroll.EnableMouseWheel) == "function" then
                pcall(scroll.EnableMouseWheel, scroll, true)
                if type(scroll.SetScript) == "function" then
                    pcall(scroll.SetScript, scroll, "OnMouseWheel", function(box, delta)
                        if type(box.GetVerticalScroll) == "function"
                            and type(box.SetVerticalScroll) == "function"
                        then
                            local current = box:GetVerticalScroll() or 0
                            box:SetVerticalScroll(current - (tonumber(delta) or 0) * 20)
                        end
                    end)
                end
            end
            local okContent, content = pcall(CreateFrame, "Frame", nil, scroll)
            if okContent and content ~= nil then
                pcall(content.SetPoint, content, "TOPLEFT", scroll, "TOPLEFT", 0, 0)
                pcall(content.SetWidth, content, pageWidth)
                if type(scroll.SetScrollChild) == "function" then
                    pcall(scroll.SetScrollChild, scroll, content)
                end
                ui.pageScroll = scroll
                ui.pageContent = content
            end
        end
    end

    local root = ui.pageContent or page
    local panelW = math.max(200, pageWidth - NAV_WIDTH - 16)
    local wideW = math.min(520, math.max(200, panelW - 12))

    return ui, root, panelW, wideW
end

-- Survival Check content: emblem, question, verdict, the five check
-- rows, and the Run check / Export the answer buttons. Shared by the
-- legacy stacked page (root = check panel) and the 2.2 Check page
-- (root = page content).
function ns:BuildCheckContent(ui, root)
    local theme = CoreTheme()

    local emblem = nil
    if theme ~= nil and type(theme.TryLoadTexture) == "function" then
        local ok, texture = pcall(theme.TryLoadTexture, root, self.ART_EMBLEM, 48, 48)
        if ok and texture ~= nil then
            emblem = texture
            pcall(texture.SetPoint, texture, "TOPLEFT", root, "TOPLEFT", 8, -8)
        end
    end
    ui.emblem = emblem

    local question = MakeText(theme, root, "GameFontNormal", "text")
    if question ~= nil then
        if emblem ~= nil then
            pcall(question.SetPoint, question, "TOPLEFT", emblem, "TOPRIGHT", 8, 0)
        else
            pcall(question.SetPoint, question, "TOPLEFT", root, "TOPLEFT", 8, -8)
        end
        pcall(question.SetPoint, question, "TOPRIGHT", root, "TOPRIGHT", -8, -8)
        SetText(question, self.QUESTION or "")
    end
    ui.question = question

    local anchor = question or root
    local anchorSide = (question ~= nil) and "BOTTOMLEFT" or "TOPLEFT"
    local verdict = MakeText(theme, root, "GameFontNormal", "text")
    if verdict ~= nil then
        pcall(verdict.SetPoint, verdict, "TOPLEFT", anchor, anchorSide, (question ~= nil) and 0 or 8, -12)
        pcall(verdict.SetPoint, verdict, "TOPRIGHT", root, "TOPRIGHT", -8, -12)
    end
    ui.verdict = verdict
    anchor = verdict or anchor

    for _, row in ipairs(CHECK_ROWS) do
        local line = MakeText(theme, root, "GameFontHighlightSmall", "muted")
        if line ~= nil then
            PlaceBelow(line, anchor, -6)
        end
        ui.rows[row.id] = line
        if line ~= nil then
            anchor = line
        end
    end

    local runButton = nil
    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, root, "Run check", 140, 28, nil, function()
            local result = self:RunCheck()
            if result ~= nil then
                self:RenderActiveTab()
            end
        end)
        if ok and button ~= nil then
            runButton = button
            PlaceBelow(runButton, anchor, -12)
        end
    end

    local exportButton = nil
    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, root, "Export the answer", 160, 28, nil, function()
            local result, inputs = self:RunCheck()
            if result ~= nil and inputs ~= nil then
                if not self:ShowExportFor(result, inputs) then
                    self:Report(result, inputs)
                end
            end
        end)
        if ok and button ~= nil then
            exportButton = button
            if runButton ~= nil then
                pcall(exportButton.SetPoint, exportButton, "TOPLEFT", runButton, "TOPRIGHT", 8, 0)
            else
                PlaceBelow(exportButton, anchor, -12)
            end
        end
    end

    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.check = exportButton or anchor
end

-- Records content: the Fallen, close calls, Long Life, and the Danger
-- Ledger, each on its own full-width titled band, with honest empty
-- states. Text refreshes in RenderTabPage. Every band pins TOPLEFT and
-- TOPRIGHT through PlaceBelow, so a long compact line wraps inside the
-- pane instead of collapsing a shared column; band n+1 stacks below
-- band n by construction.
function ns:BuildRecordsContent(ui, root)
    local theme = CoreTheme()
    local below = nil
    local title
    title, below = SectionTitle(theme, root, below, "Records")
    ui.recordsTitle = title
    ui.recordBandTitles = {}
    local function band(bandTitle)
        local head = MakeText(theme, root, "GameFontNormal", "text")
        if head ~= nil then
            if below == nil then
                pcall(head.SetPoint, head, "TOPLEFT", root, "TOPLEFT", 8, -18)
            else
                PlaceBelow(head, below, -10)
            end
            SetText(head, bandTitle)
            below = head
        end
        return head
    end
    ui.recordBandTitles.fallen = band("The Fallen")
    local recordA, recordB
    recordA, below = BodyLine(theme, root, below)
    ui.recordBandTitles.calls = band("Close calls")
    recordB, below = BodyLine(theme, root, below)
    ui.recordWidgets = { recordA, recordB }
    ui.recordBandTitles.life = band("Long Life")
    ui.lifeWidget, below = BodyLine(theme, root, below)
    ui.recordBandTitles.ledger = band("Danger Ledger")
    local ledgerA, ledgerB, ledgerC
    ledgerA, below = BodyLine(theme, root, below)
    ledgerB, below = BodyLine(theme, root, below)
    ledgerC, below = BodyLine(theme, root, below)
    ui.ledgerWidgets = { ledgerA, ledgerB, ledgerC }
    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.records = below
end

-- Survival Guide content: the full Guide.lua text with the player's
-- own band marked. Overflow rides the page scroll. Raw lines are kept
-- so the marker can move on re-render.
function ns:BuildGuideContent(ui, root)
    local theme = CoreTheme()
    local below = nil
    local title
    title, below = SectionTitle(theme, root, below, "Survival Guide")
    ui.guideTitle = title
    ui.guideRaw = {}
    ui.guideWidgets = {}
    ui.guideScroll = nil
    ui.guideInner = nil
    do
        local level = 1
        if type(UnitLevel) == "function" then
            local ok, value = pcall(UnitLevel, "player")
            if ok and tonumber(value) ~= nil then
                level = tonumber(value)
            end
        end
        local guideString = ""
        if type(self.GuideText) == "function" then
            local ok, text = pcall(self.GuideText, level)
            if ok and type(text) == "string" then
                guideString = text
            end
        end
        for line in string.gmatch(guideString .. "\n", "([^\n]*)\n") do
            ui.guideRaw[#ui.guideRaw + 1] = line
            local widget
            widget, below = BodyLine(theme, root, below)
            ui.guideWidgets[#ui.guideWidgets + 1] = widget
            SetText(widget, line)
        end
    end
    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.guide = below
end

-- Prompt Builder content: one button per prompt type, a question box,
-- the assembled prompt, and a Copy button through the export window.
function ns:BuildBuilderContent(ui, root, wideW)
    local theme = CoreTheme()
    local below = nil
    local title
    title, below = SectionTitle(theme, root, below, "Prompt Builder")
    ui.builderTitle = title
    ui.typeButtons = {}
    if theme ~= nil and type(theme.CreateButton) == "function" then
        for _, typeId in ipairs(self.PROMPT_TYPE_ORDER or {}) do
            -- Fresh local per iteration: WoW runs Lua 5.1, where the loop
            -- variable is shared across iterations, so every button
            -- closure would otherwise capture the last type. The local
            -- is new each pass on every client generation.
            local id = typeId
            local label = id
            if type(self.PROMPT_TYPES) == "table"
                and type(self.PROMPT_TYPES[id]) == "table"
                and type(self.PROMPT_TYPES[id].label) == "string"
            then
                label = self.PROMPT_TYPES[id].label
            end
            local ok, button = pcall(theme.CreateButton, root, label, 200, 22, nil, function()
                if ui.builderEntry ~= nil and type(ui.builderEntry.GetText) == "function" then
                    local got, text = pcall(ui.builderEntry.GetText, ui.builderEntry)
                    if got and type(text) == "string" then
                        ns._promptQuestion = text
                    end
                end
                ns._promptType = id
                self:RefreshPromptBuilder()
            end)
            if ok and button ~= nil then
                PlaceBelow(button, below, -6)
                below = button
                ui.typeButtons[id] = button
            end
        end
    end

    ui.builderEntry = nil
    if type(CreateFrame) == "function" then
        local ok, entry = pcall(CreateFrame, "EditBox", nil, root, "InputBoxTemplate")
        if ok and entry ~= nil then
            pcall(entry.SetSize, entry, wideW, 28)
            PlaceBelow(entry, below, -6)
            below = entry
            ui.builderEntry = entry
            if ns._promptQuestion ~= nil and type(entry.SetText) == "function" then
                pcall(entry.SetText, entry, tostring(ns._promptQuestion))
            end
        end
    end

    -- Helper text sits below the question box. The prompt rebuilds from
    -- button clicks only - no EditBox script handlers on this panel.
    do
        local helper = MakeText(theme, root, "GameFontHighlightSmall", "muted")
        if helper ~= nil then
            PlaceBelow(helper, below, -6)
            SetText(helper, "Type your own question above, then press a prompt type or Update prompt.")
            below = helper
        end
    end

    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, root, "Update prompt", 160, 22, nil, function()
            if ui.builderEntry ~= nil and type(ui.builderEntry.GetText) == "function" then
                local got, text = pcall(ui.builderEntry.GetText, ui.builderEntry)
                if got and type(text) == "string" then
                    ns._promptQuestion = text
                end
            end
            self:RefreshPromptBuilder()
        end)
        if ok and button ~= nil then
            PlaceBelow(button, below, -6)
            below = button
        end
    end

    ui.builderOutput = nil
    if type(CreateFrame) == "function" then
        local okScroll, scroll = pcall(CreateFrame, "ScrollFrame", nil, root, "UIPanelScrollFrameTemplate")
        if okScroll and scroll ~= nil then
            pcall(scroll.SetSize, scroll, wideW, 180)
            PlaceBelow(scroll, below, -6)
            below = scroll
            local okEdit, edit = pcall(CreateFrame, "EditBox", nil, scroll)
            if okEdit and edit ~= nil then
                pcall(edit.SetMultiLine, edit, true)
                pcall(edit.EnableMouse, edit, true)
                pcall(edit.EnableKeyboard, edit, false)
                pcall(edit.SetWidth, edit, math.max(180, wideW - 20))
                if type(edit.SetFontObject) == "function" then
                    pcall(edit.SetFontObject, edit, "GameFontHighlightSmall")
                end
                if type(scroll.SetScrollChild) == "function" then
                    pcall(scroll.SetScrollChild, scroll, edit)
                end
                if type(scroll.EnableMouseWheel) == "function" then
                    pcall(scroll.EnableMouseWheel, scroll, true)
                    if type(scroll.SetScript) == "function" then
                        pcall(scroll.SetScript, scroll, "OnMouseWheel", function(box, delta)
                            if type(box.GetVerticalScroll) == "function"
                                and type(box.SetVerticalScroll) == "function"
                            then
                                local current = box:GetVerticalScroll() or 0
                                box:SetVerticalScroll(current - (tonumber(delta) or 0) * 20)
                            end
                        end)
                    end
                end
                ui.builderOutput = edit
            end
        end
    end

    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, root, "Copy prompt", 160, 28, nil, function()
            if type(ns._lastPrompt) == "string" and ns._lastPrompt ~= ""
                and type(self.ShowPromptText) == "function"
            then
                self:ShowPromptText(ns._lastPrompt, "Dossier Hardcore prompt")
            end
        end)
        if ok and button ~= nil then
            PlaceBelow(button, below, -12)
            below = button
        end
    end

    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.builder = below
end

-- Finishes a 2.2 section page: registers it for render/refresh/selftest
-- and paints it once.
function ns:FinishSectionPage(page, ui)
    page.HardcoreUI = ui
    self.tabPages[page] = true

    if type(page.HookScript) == "function" then
        pcall(page.HookScript, page, "OnShow", function()
            self:RenderTabPage(page)
        end)
    end

    self:RenderTabPage(page)
    return ui
end

function ns:BuildCheckPage(page)
    local ui, root = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "check"
    self:BuildCheckContent(ui, root)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildRecordsPage(page)
    local ui, root = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "records"
    self:BuildRecordsContent(ui, root)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildGuidePage(page)
    local ui, root = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "guide"
    self:BuildGuideContent(ui, root)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildBuilderPage(page)
    local ui, root, _, wideW = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "builder"
    self:BuildBuilderContent(ui, root, wideW)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildTabPage(page)
    local theme = CoreTheme()
    local ui = { rows = {} }

    -- 2.0.1: the 256px center watermark is gone from the tab body. It sat
    -- under ~35 lines of guide text marching straight through it, and no
    -- region of this page is text-free. The 48px header emblem stays.
    ui.watermark = nil

    -- 2.0.1: the whole tab lives in a page-level chromeless wheel-scroll
    -- region (bare ScrollFrame, no slider template), so every section is
    -- reachable at any window size instead of pouring past the frame.
    -- The scroll setup is shared with the 2.2 section pages.
    local shellUi, shellRoot, shellPanelW, shellWideW = self:BuildSectionShell(page)
    ui.rows = shellUi.rows or ui.rows
    ui.pageScroll = shellUi.pageScroll
    ui.pageContent = shellUi.pageContent

    local root = shellRoot
    local panelW = shellPanelW
    local wideW = shellWideW

    -- Section panels: one container per section, parented to the scroll
    -- content; the nav shows exactly one. The fixed left nav lives on
    -- the page itself so it never scrolls away.
    ui.sectionPanels = {}
    ui.sectionBottom = {}
    ui.navGroupButtons = {}
    ui.navSectionButtons = {}
    ui.typeButtons = {}
    local navPanel = nil
    if type(CreateFrame) == "function" then
        local okNav, nav = pcall(CreateFrame, "Frame", nil, page)
        if okNav and nav ~= nil then
            pcall(nav.SetPoint, nav, "TOPLEFT", page, "TOPLEFT", 0, 0)
            pcall(nav.SetPoint, nav, "BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
            pcall(nav.SetWidth, nav, NAV_WIDTH)
            navPanel = nav
        end
        -- Legacy panels follow the legacy list, not the rail order:
        -- the guide panel stands alone here even though the Guide
        -- section is withdrawn from the rail.
        for _, sectionId in ipairs(ns.HARDCORE_LEGACY_ORDER or ns.HARDCORE_SECTION_ORDER or {}) do
            local okPanel, panel = pcall(CreateFrame, "Frame", nil, ui.pageContent or page)
            if okPanel and panel ~= nil then
                pcall(panel.SetPoint, panel, "TOPLEFT", ui.pageContent or page, "TOPLEFT", NAV_WIDTH + 8, 0)
                pcall(panel.SetWidth, panel, panelW)
                ui.sectionPanels[sectionId] = panel
            end
        end
    end
    ui.navPanel = navPanel

    -- Section content rides the shared builders (2.2): the same
    -- widgets, text, and refresh path as the section pages. Only the
    -- root differs (one panel per section on the legacy page).
    root = ui.sectionPanels.check or root
    self:BuildCheckContent(ui, root)

    root = ui.sectionPanels.records or root
    self:BuildRecordsContent(ui, root)

    root = ui.sectionPanels.guide or root
    self:BuildGuideContent(ui, root)

    root = ui.sectionPanels.builder or root
    self:BuildBuilderContent(ui, root, wideW)

    -- Section nav, built last so the content buttons keep their order:
    -- one collapsible group header plus one row per section, Core rail
    -- style. Selecting a row shows exactly that section's panel.
    if navPanel ~= nil then
        local navBelow = nil
        local function NavPlace(widget, indent)
            if widget == nil then
                return
            end
            local x = 8 + (tonumber(indent) or 0)
            if navBelow == nil then
                pcall(widget.SetPoint, widget, "TOPLEFT", navPanel, "TOPLEFT", x, -34)
            else
                pcall(widget.SetPoint, widget, "TOPLEFT", navBelow, "BOTTOMLEFT", x - 8, -2)
            end
            navBelow = widget
        end
        if theme ~= nil and type(theme.CreateText) == "function" then
            local ok, head = pcall(theme.CreateText, navPanel, "GameFontNormal", "text")
            if ok and head ~= nil then
                SetText(head, "HARDCORE")
                NavPlace(head, 0)
            end
        end
        for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
            if type(group) == "table" and type(group.id) == "string" then
                local gid = group.id
                local header = MakeNavRow(theme, navPanel, "", NAV_WIDTH - 16, function()
                    self:ToggleHardcoreGroup(gid)
                end)
                if header ~= nil then
                    NavPlace(header, 0)
                    ui.navGroupButtons[gid] = header
                end
                for _, sectionId in ipairs(group.sections or {}) do
                    local sid = sectionId
                    local row = MakeNavRow(theme, navPanel, "", NAV_WIDTH - 32, function()
                        self:SelectHardcoreSection(sid)
                    end)
                    if row ~= nil then
                        NavPlace(row, 8)
                        ui.navSectionButtons[sid] = row
                    end
                end
            end
        end
    end

    -- Paint the list, show the selected panel, size the content.
    self:RefreshHardcoreNavOn(ui, page)

    page.HardcoreUI = ui
    self.tabPages[page] = true

    if type(page.HookScript) == "function" then
        pcall(page.HookScript, page, "OnShow", function()
            self:RenderTabPage(page)
        end)
    end

    self:RenderTabPage(page)
    return ui
end

function ns:RefreshRecordWidgets(ui)
    if type(ui) ~= "table" then
        return
    end

    local fallen = nil
    if type(self.GetFallen) == "function" then
        local ok, list = pcall(self.GetFallen)
        if ok and type(list) == "table" then
            fallen = list
        end
    end

    local fallenLine = "The Fallen: none recorded yet."
    if fallen ~= nil and #fallen > 0 then
        local latest = fallen[#fallen]
        local detail = ""
        if type(self.FormatFallenCompact) == "function" then
            local ok, text = pcall(self.FormatFallenCompact, latest)
            if ok and type(text) == "string" and text ~= "" then
                detail = " Latest: " .. text
            end
        end
        fallenLine = "The Fallen (" .. tostring(#fallen) .. ")." .. detail
    end

    local calls = nil
    if type(self.GetCloseCalls) == "function" then
        local ok, list = pcall(self.GetCloseCalls)
        if ok and type(list) == "table" then
            calls = list
        end
    end

    local callsLine = "Close calls: none recorded yet."
    if calls ~= nil and #calls > 0 then
        local detail = ""
        if type(self.FormatCloseCallCompact) == "function" then
            local ok, text = pcall(self.FormatCloseCallCompact, calls[#calls])
            if ok and type(text) == "string" and text ~= "" then
                detail = " Latest: " .. text
            end
        end
        callsLine = "Close calls (" .. tostring(#calls) .. ")." .. detail
    end

    local lifeLine = "Long Life: no time banked yet - the clock runs while you play."
    if type(self.LongLifeTotal) == "function" and type(self.FormatDuration) == "function" then
        local okTotal, total = pcall(self.LongLifeTotal)
        if okTotal and tonumber(total) ~= nil and tonumber(total) > 0 then
            local okDur, duration = pcall(self.FormatDuration, total)
            if okDur and type(duration) == "string" and duration ~= "" then
                lifeLine = "Time alive banked: " .. duration .. "."
            end
        end
    end

    local recordLines = { fallenLine, callsLine }
    if type(ui.recordWidgets) == "table" then
        for index, widget in ipairs(ui.recordWidgets) do
            SetText(widget, recordLines[index])
        end
    end
    SetText(ui.lifeWidget, lifeLine)

    if type(ui.ledgerWidgets) == "table" then
        local top = nil
        if type(self.DangerTop) == "function" then
            local ok, list = pcall(self.DangerTop, 3)
            if ok and type(list) == "table" then
                top = list
            end
        end

        local ledgerLines = {}
        if top == nil or #top == 0 then
            ledgerLines[1] = "Danger Ledger: no zones recorded yet - deaths and close calls will pin this map."
        else
            for index, row in ipairs(top) do
                if type(row) == "table" then
                    ledgerLines[#ledgerLines + 1] = tostring(index) .. ". "
                        .. tostring(row.zone or "?") .. " (" .. tostring(tonumber(row.count) or 0) .. ")"
                end
            end
        end

        for index, widget in ipairs(ui.ledgerWidgets) do
            SetText(widget, ledgerLines[index])
        end
    end

    if type(ui.guideRaw) == "table" and type(ui.guideWidgets) == "table" then
        local level = 1
        if type(UnitLevel) == "function" then
            local ok, value = pcall(UnitLevel, "player")
            if ok and tonumber(value) ~= nil then
                level = tonumber(value)
            end
        end
        local mineLabel = nil
        if type(self.BandForLevel) == "function" and type(self.BandLabel) == "function" then
            local okBand, band = pcall(self.BandForLevel, level)
            if okBand and band ~= nil then
                local okLabel, label = pcall(self.BandLabel, band)
                if okLabel and type(label) == "string" then
                    mineLabel = label
                end
            end
        end
        for index, raw in ipairs(ui.guideRaw) do
            local widget = ui.guideWidgets[index]
            if widget ~= nil then
                local text = tostring(raw or "")
                if mineLabel ~= nil
                    and string.sub(text, 1, 7) == "Levels "
                    and string.find(text, mineLabel, 1, true) ~= nil
                then
                    text = ">> " .. text
                end
                SetText(widget, text)
            end
        end
    end
end

-- Step-0 fix (2.3): fill EVERY page that owns a builder output, not
-- the first HardcoreUI pairs() happens to land on. With one builder
-- page the behavior is identical; with section hosting the builder
-- page can no longer starve when another page wins the iteration.
function ns:RefreshPromptBuilder()
    local targets = {}
    for page in pairs(self.tabPages or {}) do
        if type(page) == "table" and type(page.HardcoreUI) == "table" then
            local ui = page.HardcoreUI
            if type(ui) == "table" and ui.builderOutput ~= nil then
                targets[#targets + 1] = ui
            end
        end
    end
    if #targets == 0 then
        return
    end

    local result, inputs = self:RunCheck()
    if result == nil or inputs == nil then
        return
    end

    local data = nil
    if type(self.BuildPromptData) == "function" then
        local ok, built = pcall(self.BuildPromptData)
        if ok and type(built) == "table" then
            data = built
        end
    end
    if data == nil then
        return
    end

    local checkText = nil
    if type(self.CompactCheckText) == "function" then
        local ok, text = pcall(self.CompactCheckText, result)
        if ok and type(text) == "string" then
            checkText = text
        end
    end

    if type(data) == "table" and data.zone == nil
        and type(inputs.zone) == "string" and inputs.zone ~= ""
    then
        data.zone = inputs.zone
    end

    local typeId = ns._promptType or "keep_going"
    local question = ns._promptQuestion
    -- The leveling type carries the full Survival Guide now that the
    -- Guide section is withdrawn; every other type assembles exactly
    -- as before.
    local includeGuide = typeId == "level_route"
    local text = nil
    if type(self.AssembleHardcorePrompt) == "function" then
        local ok, assembled = pcall(self.AssembleHardcorePrompt, typeId, data, checkText, question, includeGuide)
        if ok and type(assembled) == "string" then
            text = assembled
        end
    end

    if text ~= nil then
        ns._lastPrompt = text
        for _, ui in ipairs(targets) do
            SetText(ui.builderOutput, text)
        end
    end
end

function ns:RenderTabPage(page)
    local ui = page.HardcoreUI
    if ui == nil then
        return
    end

    -- Size on every render, not just on nav clicks: a section page shown
    -- straight from the rail (OnShow) never passes through the legacy
    -- nav, so without this its scroll content keeps the shell default.
    self:SizeSectionContent(page, ui)

    self:RefreshRecordWidgets(ui)

    local result = LastRun()

    if result == nil then
        SetText(ui.verdict, "No check has run yet on this character. Press Run check - or just level up.")
        for _, row in ipairs(CHECK_ROWS) do
            if ui.rows[row.id] ~= nil then
                SetText(ui.rows[row.id], row.label .. ": waiting for the first run.")
            end
        end
        return
    end

    local isReady = result.verdict == "READY"
    SetText(ui.verdict, "Verdict: " .. tostring(result.verdict))

    local models = RowModel(result)
    local legacy = #models > 0 and models[1].state == "rerun"

    if legacy then
        local line = 1
        local widgets = {}
        for _, row in ipairs(CHECK_ROWS) do
            if ui.rows[row.id] ~= nil then
                widgets[#widgets + 1] = ui.rows[row.id]
            end
        end
        for _, model in ipairs(models) do
            if widgets[line] == nil then
                break
            end
            SetText(widgets[line], tostring(model.reason))
            line = line + 1
        end
    else
        for index, row in ipairs(CHECK_ROWS) do
            local widget = ui.rows[row.id]
            local model = models[index]
            if widget ~= nil and model ~= nil then
                local prefix = model.state == "flag" and "FLAGGED: " or "Pass: "
                local text = model.label .. " - " .. prefix .. tostring(model.reason)
                if type(model.details) == "string" and model.details ~= "" then
                    text = text .. " " .. model.details
                end
                SetText(widget, text)
            end
        end
    end

    if isReady and ui.verdict ~= nil and type(ui.verdict.SetTextColor) == "function" then
        -- Verdict color follows Core's palette names; failure leaves it plain.
        local theme = CoreTheme()
        if theme ~= nil and type(theme.Color) == "function" then
            local ok, r, g, b = pcall(theme.Color, "accent")
            if ok and r ~= nil then
                pcall(ui.verdict.SetTextColor, ui.verdict, r, g, b)
            end
        end
    end

    -- The old single-page render still works with the nav present: it
    -- repaints the list, keeps the selected panel, and sizes to it.
    self:RefreshHardcoreNavOn(ui, page)
end

function ns:RenderActiveTab()
    for page in pairs(self.tabPages or {}) do
        if page ~= nil and type(page.IsVisible) ~= "function" then
            self:RenderTabPage(page)
        elseif page ~= nil then
            local ok, visible = pcall(page.IsVisible, page)
            if ok and visible then
                self:RenderTabPage(page)
            end
        end
    end
end

function ns:BuildTabSettings(card, width, localY)
    local theme = CoreTheme()

    if theme ~= nil and type(theme.CreateToggle) == "function" then
        local toggles = {
            {
                label = "This character is Hardcore",
                desc = "Counts this character as Hardcore for the memorial. Pre-launch stand-in until the February 4 launch signal lands.",
                get = function() return type(ns.IsHardcoreMode) == "function" and ns:IsHardcoreMode() == true end,
                set = function(value)
                    if type(ns.SetHardcoreFlag) == "function" then
                        ns:SetHardcoreFlag(value)
                    end
                end,
            },
            {
                label = "Guardian warnings",
                desc = "Warns in chat when a new check flag appears. One warning per flag until it clears.",
                get = function() return type(ns.GuardianWanted) == "function" and ns.GuardianWanted() ~= false end,
                set = function(value)
                    if type(ns.SetGuardianWanted) == "function" then
                        ns.SetGuardianWanted(value)
                    end
                end,
            },
        }

        for _, spec in ipairs(toggles) do
            local ok, toggle = pcall(theme.CreateToggle, card, spec.label, function(button)
                local value = false
                if type(button.GetChecked) == "function" then
                    local got, checked = pcall(button.GetChecked, button)
                    if got then
                        value = checked == true
                    end
                end
                spec.set(value)
            end)
            if ok and toggle ~= nil then
                pcall(toggle.SetPoint, toggle, "TOPLEFT", card, "TOPLEFT", 10, localY)
                if type(toggle.SetChecked) == "function" then
                    local got, value = pcall(spec.get)
                    if got then
                        pcall(toggle.SetChecked, toggle, value == true)
                    end
                end
                local hint = MakeText(theme, card, "GameFontHighlightSmall", "muted")
                if hint ~= nil then
                    pcall(hint.SetPoint, hint, "TOPLEFT", card, "TOPLEFT", 58, localY - 14)
                    pcall(hint.SetPoint, hint, "TOPRIGHT", card, "TOPRIGHT", -10, localY - 14)
                    SetText(hint, spec.desc)
                end
                localY = localY - 52
            end
        end
    end

    local lines = {
        "Hardcore runs a five-check survival scan on every level-up and on demand (/dhc check).",
        string.format("It flags gear lag over %d average or %d on one slot, low zones, low consumables, banked points, and worn gear.",
            tonumber(self.GEAR_AVG_LAG_MAX) or 10, tonumber(self.GEAR_SLOT_LAG_MAX) or 15),
        "Turning Hardcore off here hides its tab and home card. Saved results stay, and /dhc check keeps working while hidden.",
    }

    for _, text in ipairs(lines) do
        local widget = MakeText(theme, card, "GameFontHighlightSmall", "muted")
        if widget == nil then
            break
        end
        pcall(widget.SetPoint, widget, "TOPLEFT", card, "TOPLEFT", 10, localY)
        pcall(widget.SetPoint, widget, "TOPRIGHT", card, "TOPRIGHT", -10, localY)
        SetText(widget, text)
        localY = localY - 30
    end

    return localY
end

function ns:OpenHardcoreTab()
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return false
    end

    local core = _G.Dossier
    local mainFrame = core and core.UI and core.UI.MainFrame
    if type(mainFrame) ~= "table" or type(mainFrame.ShowTab) ~= "function" then
        return false
    end

    local ok = pcall(mainFrame.ShowTab, mainFrame, self.HARDCORE_TAB_ID)
    return ok == true
end

-- Selects a section and shows its panel. Selecting a section opens its
-- group, both ways like Core's rail; unknown ids are refused.
function ns:SelectHardcoreSection(sectionId)
    if type(ns.HARDCORE_SECTIONS) ~= "table" or ns.HARDCORE_SECTIONS[sectionId] == nil then
        return false
    end
    ns._hardcoreSection = sectionId
    ns._hardcoreGroups = ns._hardcoreGroups or {}
    for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
        if type(group) == "table" then
            for _, id in ipairs(group.sections or {}) do
                if id == sectionId then
                    ns._hardcoreGroups[group.id] = true
                end
            end
        end
    end
    self:RefreshHardcoreNav()
    return true
end

-- Toggles a section group open and closed.
function ns:ToggleHardcoreGroup(groupId)
    ns._hardcoreGroups = ns._hardcoreGroups or {}
    ns._hardcoreGroups[groupId] = not ns._hardcoreGroups[groupId]
    self:RefreshHardcoreNav()
end

function ns:RefreshHardcoreNav()
    for page in pairs(self.tabPages or {}) do
        if type(page) == "table" and type(page.HardcoreUI) == "table" then
            self:RefreshHardcoreNavOn(page.HardcoreUI, page)
        end
    end
end

-- Repaints the section list, shows exactly the selected panel, and
-- resizes the scroll content to it. Page is optional: without geometry
-- the paint still lands.
function ns:RefreshHardcoreNavOn(ui, page)
    if type(ui) ~= "table" then
        return
    end
    local selected = ns._hardcoreSection or "check"
    if type(ns.HARDCORE_SECTIONS) ~= "table" or ns.HARDCORE_SECTIONS[selected] == nil then
        selected = "check"
        ns._hardcoreSection = selected
    end
    ns._hardcoreGroups = ns._hardcoreGroups or {}
    if type(ui.navGroupButtons) == "table" then
        for groupId, button in pairs(ui.navGroupButtons) do
            local title = nil
            for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
                if type(group) == "table" and group.id == groupId then
                    title = group.title
                end
            end
            title = type(title) == "string" and title or tostring(groupId)
            local open = ns._hardcoreGroups[groupId] ~= false
            PaintNavRow(button, (open and "- " or "+ ") .. string.upper(title), false)
        end
    end
    if type(ui.navSectionButtons) == "table" then
        for sectionId, button in pairs(ui.navSectionButtons) do
            PaintNavRow(button, NavSectionTitle(sectionId), sectionId == selected)
            if type(button.Show) == "function" and type(button.Hide) == "function" then
                local visible = false
                for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
                    if type(group) == "table" and ns._hardcoreGroups[group.id] ~= false then
                        for _, id in ipairs(group.sections or {}) do
                            if id == sectionId then
                                visible = true
                            end
                        end
                    end
                end
                if visible then
                    pcall(button.Show, button)
                else
                    pcall(button.Hide, button)
                end
            end
        end
    end
    if type(ui.sectionPanels) == "table" then
        for sectionId, panel in pairs(ui.sectionPanels) do
            if type(panel) == "table" then
                if sectionId == selected then
                    if type(panel.Show) == "function" then
                        pcall(panel.Show, panel)
                    end
                else
                    if type(panel.Hide) == "function" then
                        pcall(panel.Hide, panel)
                    end
                end
            end
        end
    end
    -- Step-0 fix (2.2): switching sections resets the page scroll.
    -- Without it a stale offset from taller content (the Guide) leaves
    -- a short panel's content above the viewport: correct marker, blank
    -- pane. Section pages own their scroll each, so the reset only
    -- applies to the legacy stacked page (the only ui with panels).
    if type(ui.sectionPanels) == "table"
        and type(ui.pageScroll) == "table"
        and type(ui.pageScroll.SetVerticalScroll) == "function"
    then
        pcall(ui.pageScroll.SetVerticalScroll, ui.pageScroll, 0)
    end
    if type(page) == "table" then
        self:SizeSectionContent(page, ui)
    end
end

-- Resolves a widget's top edge relative to the scroll content through
-- the TOPLEFT anchor chain PlaceBelow builds. Anchors exist whether the
-- page is shown or not, so this works on hidden section pages where
-- GetTop/GetBottom return nil - the Step-0 root cause of the 1400px
-- fallback persisting into a page of infinite white.
local function ChainTop(widget, root, seen)
    if widget == nil then
        return nil
    end
    if widget == root then
        return 0
    end
    if type(widget.GetPoint) ~= "function" then
        return nil
    end
    seen = seen or {}
    if seen[widget] then
        return nil
    end
    seen[widget] = true
    local ok, point, rel, relPoint, x, y = pcall(widget.GetPoint, widget, 1)
    if not ok or (point ~= "TOPLEFT" and point ~= "BOTTOMLEFT") then
        return nil
    end
    if type(rel) ~= "table" then
        if type(widget.GetParent) ~= "function" then
            return nil
        end
        local okP, p = pcall(widget.GetParent, widget)
        if not okP or type(p) ~= "table" then
            return nil
        end
        rel, relPoint = p, point
    end
    local base
    if rel == root then
        if relPoint == "TOPLEFT" or relPoint == "TOPRIGHT" then
            base = 0
        else
            return nil
        end
    else
        base = ChainTop(rel, root, seen)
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
    end
    return base - (tonumber(y) or 0)
end

-- Sizes the scroll content to the selected section's real rendered
-- height, per page, measured from the anchor chain. No shared
-- constant: hidden pages measure the same as shown ones, and the
-- 1400px fallback is gone (400 remains as the floor for degenerate
-- sections, matching the old minimum).
function ns:SizeSectionContent(page, ui)
    if type(page) ~= "table" or type(ui) ~= "table" then
        return
    end
    -- A single-section page sizes to its own section: the global rail
    -- selection belongs to the legacy stacked page (pageSection nil).
    -- Without this, viewing the builder page while "check" is selected
    -- measures a missing bottom and collapses the scroll to the floor.
    local selected = ui.pageSection or ns._hardcoreSection or "check"
    local bottom = ui.sectionBottom and ui.sectionBottom[selected] or nil
    local contentH = 400
    if type(bottom) == "table" and ui.pageContent ~= nil then
        local top = ChainTop(bottom, ui.pageContent, {})
        local h = nil
        if type(bottom.GetHeight) == "function" then
            local okH, hv = pcall(bottom.GetHeight, bottom)
            if okH and tonumber(hv) ~= nil then
                h = tonumber(hv)
            end
        end
        if top ~= nil and h ~= nil then
            contentH = math.max(400, top + h + 24)
        end
    end
    if ui.pageContent ~= nil then
        pcall(ui.pageContent.SetHeight, ui.pageContent, contentH)
    end
end

function ns:HomeRoute()
    if not self:OpenHardcoreTab() then
        local result, inputs = self:RunCheck()
        if result ~= nil then
            self:Report(result, inputs)
        end
        return
    end

    local result, inputs = self:RunCheck()
    if result ~= nil and inputs ~= nil then
        self:RenderActiveTab()
        if not self:ShowExportFor(result, inputs) then
            self:Report(result, inputs)
        end
    end
end

function ns:OnVariantSlash(args)
    local word = string.lower(string.gsub(tostring(args or ""), "^%s*(.-)%s*$", "%1"))

    if word == "check" then
        local result, inputs = self:RunCheck()
        if result ~= nil and inputs ~= nil then
            if not self:ShowExportFor(result, inputs) then
                self:Report(result, inputs)
            end
        end
        return true
    end

    if self:OpenHardcoreTab() then
        return true
    end

    local result, inputs = self:RunCheck()
    if result ~= nil then
        self:Report(result, inputs)
    end
    return true
end
