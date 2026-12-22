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

    -- Pressed-in background motif, drawn first so it stays behind the
    -- content. Renders only when the art file loads; a missing file stays
    -- hidden with no error, mirroring Core's watermark slot.
    ui.watermark = nil
    if theme ~= nil and type(theme.TryLoadTexture) == "function" then
        local ok, watermark = pcall(theme.TryLoadTexture, page, self.ART_WATERMARK, 256, 256)
        if ok and watermark ~= nil then
            pcall(watermark.ClearAllPoints, watermark)
            pcall(watermark.SetPoint, watermark, "CENTER", page, "CENTER", 0, -40)
            ui.watermark = watermark
        end
    end

    local emblem = nil
    if theme ~= nil and type(theme.TryLoadTexture) == "function" then
        local ok, texture = pcall(theme.TryLoadTexture, page, self.ART_EMBLEM, 48, 48)
        if ok and texture ~= nil then
            emblem = texture
            pcall(texture.SetPoint, texture, "TOPLEFT", page, "TOPLEFT", 8, -8)
        end
    end
    ui.emblem = emblem

    local question = MakeText(theme, page, "GameFontNormal", "text")
    if question ~= nil then
        if emblem ~= nil then
            pcall(question.SetPoint, question, "TOPLEFT", emblem, "TOPRIGHT", 8, 0)
        else
            pcall(question.SetPoint, question, "TOPLEFT", page, "TOPLEFT", 8, -8)
        end
        pcall(question.SetPoint, question, "TOPRIGHT", page, "TOPRIGHT", -8, -8)
        SetText(question, self.QUESTION or "")
    end
    ui.question = question

    local anchor = question or page
    local anchorSide = (question ~= nil) and "BOTTOMLEFT" or "TOPLEFT"
    local verdict = MakeText(theme, page, "GameFontNormal", "text")
    if verdict ~= nil then
        pcall(verdict.SetPoint, verdict, "TOPLEFT", anchor, anchorSide, (question ~= nil) and 0 or 8, -12)
        pcall(verdict.SetPoint, verdict, "TOPRIGHT", page, "TOPRIGHT", -8, -12)
    end
    ui.verdict = verdict
    anchor = verdict or anchor

    for _, row in ipairs(CHECK_ROWS) do
        local line = MakeText(theme, page, "GameFontHighlightSmall", "muted")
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
        local ok, button = pcall(theme.CreateButton, page, "Run check", 140, 28, nil, function()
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
        local ok, button = pcall(theme.CreateButton, page, "Export the answer", 160, 28, nil, function()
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

function ns:RenderTabPage(page)
    local ui = page.HardcoreUI
    if ui == nil then
        return
    end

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
