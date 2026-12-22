local _, ns = ...

-- Hardcore tab page, settings section, and variant routes (WP2/WP3).
-- All Core UI factories resolve at call time through Dossier's exposed
-- Theme and MainFrame tables; every call is guarded, so a missing piece
-- degrades to a plainer page, never an error.
ns.HARDCORE_TAB_ID = "hardcore"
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
            rows[#rows + 1] = { label = row.label, state = "flag", reason = tostring(flags[1].text) }
        else
            rows[#rows + 1] = {
                label = row.label, state = "pass",
                reason = PassLine(row.id, result.details),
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

    local below = exportButton or anchor

    local function SectionTitle(text)
        local title = MakeText(theme, root, "GameFontNormal", "text")
        if title ~= nil then
            PlaceBelow(title, below, -18)
            SetText(title, text)
            below = title
        end
        return title
    end

    local function BodyLine()
        local line = MakeText(theme, root, "GameFontHighlightSmall", "muted")
        if line ~= nil then
            PlaceBelow(line, below, -6)
            below = line
        end
        return line
    end

    -- Records: the Fallen, close calls, and banked Long Life time, with
    -- honest empty states. Text refreshes in RenderTabPage.
    SectionTitle("Records")
    ui.recordWidgets = { BodyLine(), BodyLine(), BodyLine() }

    -- Survival Guide: the full Guide.lua text in a bounded chromeless
    -- wheel-scroll region (bare ScrollFrame, no slider template), with
    -- the player's own band marked. Fixed height, so the guide can never
    -- pour past the frame; all six bands stay reachable by wheel.
    -- Raw lines are kept so the marker can move on re-render.
    SectionTitle("Survival Guide")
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
        local rawLines = {}
        for line in string.gmatch(guideString .. "\n", "([^\n]*)\n") do
            rawLines[#rawLines + 1] = line
        end
        if type(CreateFrame) == "function" then
            local okScroll, region = pcall(CreateFrame, "ScrollFrame", nil, root)
            if okScroll and region ~= nil then
                pcall(region.SetHeight, region, 110)
                PlaceBelow(region, below, -6)
                below = region
                ui.guideScroll = region
                if type(region.SetPoint) == "function" then
                    pcall(region.SetPoint, region, "TOPRIGHT", root, "TOPRIGHT", -8, 0)
                end
                if type(region.EnableMouseWheel) == "function" then
                    pcall(region.EnableMouseWheel, region, true)
                    if type(region.SetScript) == "function" then
                        pcall(region.SetScript, region, "OnMouseWheel", function(box, delta)
                            if type(box.GetVerticalScroll) == "function"
                                and type(box.SetVerticalScroll) == "function"
                            then
                                local current = box:GetVerticalScroll() or 0
                                box:SetVerticalScroll(current - (tonumber(delta) or 0) * 20)
                            end
                        end)
                    end
                end
                local okInner, inner = pcall(CreateFrame, "Frame", nil, region)
                if okInner and inner ~= nil then
                    pcall(inner.SetPoint, inner, "TOPLEFT", region, "TOPLEFT", 0, 0)
                    pcall(inner.SetWidth, inner, pageWidth - 20)
                    if type(region.SetScrollChild) == "function" then
                        pcall(region.SetScrollChild, region, inner)
                    end
                    ui.guideInner = inner
                    local cursor = nil
                    for _, line in ipairs(rawLines) do
                        ui.guideRaw[#ui.guideRaw + 1] = line
                        local widget = MakeText(theme, inner, "GameFontHighlightSmall", "muted")
                        if widget ~= nil then
                            if cursor == nil then
                                pcall(widget.SetPoint, widget, "TOPLEFT", inner, "TOPLEFT", 0, -4)
                                pcall(widget.SetPoint, widget, "TOPRIGHT", inner, "TOPRIGHT", -8, -4)
                            else
                                PlaceBelow(widget, cursor, -6)
                            end
                            cursor = widget
                        end
                        ui.guideWidgets[#ui.guideWidgets + 1] = widget
                        SetText(widget, line)
                    end
                    local innerH = #rawLines * 14 + 8
                    if cursor ~= nil
                        and type(inner.GetTop) == "function"
                        and type(cursor.GetBottom) == "function"
                    then
                        local okT, top = pcall(inner.GetTop, inner)
                        local okB, bottom = pcall(cursor.GetBottom, cursor)
                        if okT and okB
                            and tonumber(top) ~= nil
                            and tonumber(bottom) ~= nil
                            and tonumber(top) - tonumber(bottom) > 0
                        then
                            innerH = tonumber(top) - tonumber(bottom) + 8
                        end
                    end
                    pcall(inner.SetHeight, inner, innerH)
                end
            end
        end
        if ui.guideScroll == nil then
            for _, line in ipairs(rawLines) do
                ui.guideRaw[#ui.guideRaw + 1] = line
                local widget = BodyLine()
                ui.guideWidgets[#ui.guideWidgets + 1] = widget
                SetText(widget, line)
            end
        end
    end

    -- Prompt builder: one button per prompt type, a question box, the
    -- assembled prompt, and a Copy button through the export window.
    SectionTitle("Prompt builder")
    if theme ~= nil and type(theme.CreateButton) == "function" then
        for _, typeId in ipairs(self.PROMPT_TYPE_ORDER or {}) do
            local label = typeId
            if type(self.PROMPT_TYPES) == "table"
                and type(self.PROMPT_TYPES[typeId]) == "table"
                and type(self.PROMPT_TYPES[typeId].label) == "string"
            then
                label = self.PROMPT_TYPES[typeId].label
            end
            local ok, button = pcall(theme.CreateButton, root, label, 200, 22, nil, function()
                if ui.builderEntry ~= nil and type(ui.builderEntry.GetText) == "function" then
                    local got, text = pcall(ui.builderEntry.GetText, ui.builderEntry)
                    if got and type(text) == "string" then
                        ns._promptQuestion = text
                    end
                end
                ns._promptType = typeId
                self:RefreshPromptBuilder()
            end)
            if ok and button ~= nil then
                PlaceBelow(button, below, -6)
                below = button
            end
        end
    end

    ui.builderEntry = nil
    if type(CreateFrame) == "function" then
        local ok, entry = pcall(CreateFrame, "EditBox", nil, root, "InputBoxTemplate")
        if ok and entry ~= nil then
            pcall(entry.SetSize, entry, 520, 28)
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
            pcall(scroll.SetSize, scroll, 520, 180)
            PlaceBelow(scroll, below, -6)
            below = scroll
            local okEdit, edit = pcall(CreateFrame, "EditBox", nil, scroll)
            if okEdit and edit ~= nil then
                pcall(edit.SetMultiLine, edit, true)
                pcall(edit.EnableMouse, edit, true)
                pcall(edit.EnableKeyboard, edit, false)
                pcall(edit.SetWidth, edit, 500)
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

    -- Danger Ledger: worst zones first, or an honest empty state.
    SectionTitle("Danger Ledger")
    ui.ledgerWidgets = { BodyLine(), BodyLine(), BodyLine() }

    -- Size the scroll content to the last widget, measured live when the
    -- client offers geometry. Falls back to roomy when it does not.
    if ui.pageContent ~= nil then
        local contentH = 1400

        if type(page.GetTop) == "function" and type(below.GetBottom) == "function" then
            local okT, top = pcall(page.GetTop, page)
            local okB, bottom = pcall(below.GetBottom, below)

            if okT and okB and tonumber(top) ~= nil and tonumber(bottom) ~= nil then
                contentH = math.max(tonumber(top) - tonumber(bottom) + 24, 400)
            end
        end

        pcall(ui.pageContent.SetHeight, ui.pageContent, contentH)
    end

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

    local recordLines = { fallenLine, callsLine, lifeLine }
    if type(ui.recordWidgets) == "table" then
        for index, widget in ipairs(ui.recordWidgets) do
            SetText(widget, recordLines[index])
        end
    end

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

function ns:RefreshPromptBuilder()
    local ui = nil
    for page in pairs(self.tabPages or {}) do
        if type(page) == "table" and type(page.HardcoreUI) == "table" then
            ui = page.HardcoreUI
            break
        end
    end
    if type(ui) ~= "table" or ui.builderOutput == nil then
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
    local text = nil
    if type(self.AssembleHardcorePrompt) == "function" then
        local ok, assembled = pcall(self.AssembleHardcorePrompt, typeId, data, checkText, question)
        if ok and type(assembled) == "string" then
            text = assembled
        end
    end

    if text ~= nil then
        ns._lastPrompt = text
        SetText(ui.builderOutput, text)
    end
end

function ns:RenderTabPage(page)
    local ui = page.HardcoreUI
    if ui == nil then
        return
    end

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
                SetText(widget, model.label .. " - " .. prefix .. tostring(model.reason))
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
