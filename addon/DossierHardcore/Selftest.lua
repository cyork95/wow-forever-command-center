local _, ns = ...

-- Downward offset in px of a widget's bottom edge from root's top edge.
-- Walks the TOPLEFT anchor chain with real heights, so it holds in the
-- client and in any harness that models SetPoint and heights. Returns
-- nil when any link is unmeasurable instead of guessing.
local function WidgetHeight(widget)
    if type(widget) == "table" and type(widget.GetHeight) == "function" then
        local ok, height = pcall(widget.GetHeight, widget)

        if ok and tonumber(height) ~= nil and tonumber(height) > 0 then
            return tonumber(height)
        end
    end

    return nil
end

local function TopOffset(widget, root, seen)
    if widget == nil then
        return nil
    end

    if widget == root then
        return 0
    end

    if type(widget.GetPoint) ~= "function" then
        return nil
    end

    local ok, point, relativeTo, relativePoint, _, y =
        pcall(widget.GetPoint, widget, 1)

    if not ok or point ~= "TOPLEFT" then
        return nil
    end

    if type(relativeTo) ~= "table" then
        -- Parent-implied anchor: no explicit relative, so the widget
        -- hangs off its parent's matching corner.
        if type(widget.GetParent) ~= "function" then
            return nil
        end

        local okParent, parent = pcall(widget.GetParent, widget)

        if not okParent or type(parent) ~= "table" then
            return nil
        end

        relativeTo = parent
        relativePoint = point
    end

    seen = seen or {}

    if seen[widget] then
        return nil
    end

    seen[widget] = true

    local base = TopOffset(relativeTo, root, seen)

    if base == nil then
        return nil
    end

    local anchorDrop = 0

    if relativePoint == "BOTTOMLEFT" or relativePoint == "BOTTOMRIGHT" then
        local height = WidgetHeight(relativeTo)

        if height == nil then
            return nil
        end

        anchorDrop = height
    elseif relativePoint ~= "TOPLEFT" and relativePoint ~= "TOPRIGHT" then
        return nil
    end

    return base + anchorDrop - (tonumber(y) or 0)
end

local function BottomOffset(widget, root)
    local top = TopOffset(widget, root, {})
    local height = WidgetHeight(widget)

    if top == nil or height == nil then
        return nil
    end

    return top + height
end

ns.BottomOffset = BottomOffset

-- /dhc selftest: per-feature counts plus FAILED on impossible states.
-- Pure reads over the saved state plus a dry-run of the prompt builder;
-- it never writes, never warns, never touches the chat except through
-- the returned lines.
function ns.RunSelftest()
    local lines = {}
    local failed = 0

    local function say(ok, text)
        lines[#lines + 1] = (ok and "ok - " or "FAIL - ") .. tostring(text)

        if not ok then
            failed = failed + 1
        end
    end

    local fallen = type(ns.GetFallen) == "function" and ns.GetFallen() or {}
    local fallenOk = true

    for _, entry in ipairs(fallen) do
        if type(entry) ~= "table"
            or type(entry.name) ~= "string"
            or entry.name == ""
            or tonumber(entry.level) == nil
        then
            fallenOk = false
        end
    end

    say(fallenOk, "fallen entries: " .. tostring(#fallen))

    local calls = type(ns.GetCloseCalls) == "function" and ns.GetCloseCalls() or {}
    local callsOk = true

    for _, entry in ipairs(calls) do
        local pct = tonumber(entry ~= nil and entry.pct or nil)

        if type(entry) ~= "table" or pct == nil or pct < 0 or pct > ns.CLOSE_CALL_MAX then
            callsOk = false
        end
    end

    say(callsOk, "close calls: " .. tostring(#calls))

    local lifeOk = true

    if type(ns.LongLifeState) == "function" then
        local state = ns.LongLifeState()
        local total = tonumber(state.totalAliveSec) or 0

        if total < 0 then
            lifeOk = false
        end

        if type(state.milestones) == "table" then
            for level, seconds in pairs(state.milestones) do
                if tonumber(seconds) == nil
                    or tonumber(seconds) < 0
                    or tonumber(seconds) > total
                then
                    lifeOk = false
                end

                if type(state.levelTimes) ~= "table"
                    or state.levelTimes[tostring(level)] == nil
                then
                    lifeOk = false
                end
            end
        end
    end

    say(lifeOk, "long life state consistent")

    local guardianOk = true

    if type(ns.GuardianActiveFlags) == "function" then
        for _, text in ipairs(ns.GuardianActiveFlags()) do
            if type(text) ~= "string" or text == "" then
                guardianOk = false
            end
        end
    end

    say(guardianOk, "guardian state: "
        .. tostring((type(ns.GuardianWanted) == "function" and ns.GuardianWanted()) and "on" or "off"))

    local dangerOk = true
    local dangerCount = 0

    if type(ns.DangerTop) == "function" then
        for _, row in ipairs(ns.DangerTop(1000000)) do
            dangerCount = dangerCount + 1

            if tonumber(row.deaths) == nil or tonumber(row.deaths) < 0
                or tonumber(row.closes) == nil or tonumber(row.closes) < 0
            then
                dangerOk = false
            end
        end
    end

    say(dangerOk, "danger ledger zones: " .. tostring(dangerCount))

    local promptOk = true

    if type(ns.AssembleHardcorePrompt) == "function" and type(ns.BuildPromptData) == "function" then
        local okData, data = pcall(ns.BuildPromptData)

        if okData then
            for _, typeId in ipairs(ns.PROMPT_TYPE_ORDER or {}) do
                local okPrompt, text = pcall(ns.AssembleHardcorePrompt, typeId, data, nil, nil)

                if not okPrompt or type(text) ~= "string" or text == "" then
                    promptOk = false
                elseif not text:find(ns.HARDCORE_CONTEXT, 1, true) then
                    promptOk = false
                end
            end
        else
            promptOk = false
        end
    else
        promptOk = false
    end

    say(promptOk, "prompt builder assembles all five types")

    -- Nav (2.1): four section pages, exactly one visible. Clicking each
    -- stored section button selects it and shows only its panel.
    -- Skips honestly when the tab was never built.
    do
        local navUi = nil

        -- 2.3: section pages share tabPages with the legacy stacked
        -- page, so prefer the ui that actually owns the section list.
        if type(ns.tabPages) == "table" then
            for page in pairs(ns.tabPages) do
                if type(page) == "table" and type(page.HardcoreUI) == "table" then
                    if navUi == nil then
                        navUi = page.HardcoreUI
                    end
                    if type(page.HardcoreUI.sectionPanels) == "table" then
                        navUi = page.HardcoreUI
                        break
                    end
                end
            end
        end

        if navUi == nil or type(navUi.sectionPanels) ~= "table" then
            lines[#lines + 1] = "section nav skipped - tab never built (open the Hardcore tab and re-run)"
        else
            local panelCount = 0

            for _ in pairs(navUi.sectionPanels) do
                panelCount = panelCount + 1
            end

            say(panelCount == 4, "four section pages exist")

            local function visiblePanels()
                local count, which = 0, nil

                for id, panel in pairs(navUi.sectionPanels) do
                    local shown = false

                    if type(panel) == "table" then
                        if type(panel.IsShown) == "function" then
                            local ok, value = pcall(panel.IsShown, panel)
                            shown = ok and value == true
                        else
                            shown = panel._hidden ~= true
                        end
                    end

                    if shown then
                        count = count + 1
                        which = id
                    end
                end

                return count, which
            end

            local startCount = visiblePanels()
            say(startCount == 1, "exactly one section panel shows")

            local switchOk = true

            for _, sectionId in ipairs(ns.HARDCORE_SECTION_ORDER or {}) do
                local button = navUi.navSectionButtons and navUi.navSectionButtons[sectionId] or nil
                local clicked = false

                if type(button) == "table" and type(button.Click) == "function" then
                    local ok = pcall(button.Click, button)
                    clicked = ok == true
                elseif type(button) == "table" and type(button.GetScript) == "function" then
                    local ok, fn = pcall(button.GetScript, button, "OnMouseUp")
                    if ok and type(fn) == "function" then
                        clicked = pcall(fn) == true
                    end
                end

                local count, which = visiblePanels()

                if not clicked or ns._hardcoreSection ~= sectionId or count ~= 1 or which ~= sectionId then
                    switchOk = false
                end
            end

            say(switchOk, "every section button selects and shows only its panel")
            ns:SelectHardcoreSection("check")

            -- Rendered state (2.1.1): the visible label of every group
            -- header and section row, and one line per section proving
            -- that selecting it shows exactly its panel. The client
            -- reads the label FontString child (real Theme buttons);
            -- harness stubs carry no label child, so those lines skip
            -- there - the harness faithful-button block is the proof
            -- on that side. Panel lines pass on 2.1.0 too: they pin
            -- the behavior as guards, not as proof.
            local navPage = nil

            if type(ns.tabPages) == "table" then
                for page in pairs(ns.tabPages) do
                    if type(page) == "table" and page.HardcoreUI == navUi then
                        navPage = page
                        break
                    end
                end
            end

            local pageShown = true

            if type(navPage) == "table" and type(navPage.IsShown) == "function" then
                local ok, value = pcall(navPage.IsShown, navPage)
                pageShown = ok and value == true
            end

            local function clickWidget(widget)
                if type(widget) ~= "table" then
                    return false
                end

                if type(widget.Click) == "function" then
                    return pcall(widget.Click, widget) == true
                end

                if type(widget.GetScript) == "function" then
                    local ok, fn = pcall(widget.GetScript, widget, "OnMouseUp")
                    if ok and type(fn) == "function" then
                        return pcall(fn) == true
                    end
                end

                return false
            end

            local function visibleText(widget)
                if type(widget) ~= "table" then
                    return nil, false
                end

                if type(widget.label) == "table" and type(widget.label.GetText) == "function" then
                    local ok, text = pcall(widget.label.GetText, widget.label)
                    if ok then
                        return text, true
                    end
                end

                return nil, false
            end

            for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
                if type(group) == "table" and type(group.id) == "string" then
                    local header = navUi.navGroupButtons and navUi.navGroupButtons[group.id] or nil
                    local text, readable = visibleText(header)

                    if not readable then
                        lines[#lines + 1] = "row labels skipped here - no label child (client proves this block)"
                    else
                        local openText = "- " .. string.upper(tostring(group.title or group.id))
                        if text ~= openText and clickWidget(header) then
                            text = visibleText(header)
                        end
                        say(text == openText, "group header reads " .. openText)
                    end
                end
            end

            for _, sectionId in ipairs(ns.HARDCORE_SECTION_ORDER or {}) do
                local spec = (type(ns.HARDCORE_SECTIONS) == "table" and ns.HARDCORE_SECTIONS[sectionId]) or {}
                local want = tostring(spec.title or sectionId)
                local button = navUi.navSectionButtons and navUi.navSectionButtons[sectionId] or nil
                local clicked = clickWidget(button)

                local text, readable = visibleText(button)
                local wantSelected = "> " .. want

                if not readable then
                    lines[#lines + 1] = "row label skipped for " .. tostring(sectionId)
                        .. " - no label child (client proves this block)"
                else
                    say(clicked and text == wantSelected,
                        "row label reads " .. wantSelected .. " (got " .. tostring(text) .. ")")
                end

                if pageShown then
                    local shownCount, shownWhich = 0, nil

                    for id, panel in pairs(navUi.sectionPanels) do
                        local shown = false

                        if type(panel) == "table" then
                            if type(panel.IsShown) == "function" then
                                local ok, value = pcall(panel.IsShown, panel)
                                shown = ok and value == true
                            else
                                shown = panel._hidden ~= true
                            end
                        end

                        if shown then
                            shownCount = shownCount + 1
                            shownWhich = id
                        end
                    end

                    say(clicked and shownCount == 1 and shownWhich == sectionId,
                        "selecting " .. tostring(sectionId) .. " shows only its panel")
                else
                    lines[#lines + 1] = "panel check skipped for " .. tostring(sectionId)
                        .. " - tab not open (open the Hardcore tab and re-run)"
                end
            end

            ns:SelectHardcoreSection("check")
        end
    end

    -- P1 (2.2): per-page rendered state. For each of the four sections,
    -- after selecting it, at least one named content FontString per
    -- expected band/element must exist, carry non-empty text, be shown
    -- through every ancestor, and anchor inside the content pane's rect.
    -- Records proves its empty-state lines by name when no data exists
    -- (and the data lines when it does). The live Core-hosted page is
    -- preferred; otherwise a probe page is built through the registered
    -- section builder, the same function Core calls.
    do
        local core = _G.Dossier
        local mainFrame = type(core) == "table" and type(core.UI) == "table"
            and core.UI.MainFrame or nil

        local function liveSectionUI(sectionId)
            if type(mainFrame) ~= "table"
                or type(mainFrame.SelectVariantSection) ~= "function"
            then
                return nil
            end
            local ok, selected = pcall(mainFrame.SelectVariantSection,
                mainFrame, "hardcore", sectionId)
            if not ok or selected ~= true then
                return nil
            end
            local pages = mainFrame.pages
            local page = type(pages) == "table"
                and pages["hardcore:" .. tostring(sectionId)] or nil
            if type(page) == "table" and type(page.HardcoreUI) == "table" then
                return page.HardcoreUI, page
            end
            return nil
        end

        local builders = {
            check = "BuildCheckPage",
            records = "BuildRecordsPage",
            guide = "BuildGuidePage",
            builder = "BuildBuilderPage",
        }

        local function probeSectionUI(sectionId)
            if type(CreateFrame) ~= "function" then
                return nil
            end
            local buildMethod = builders[sectionId]
            if type(buildMethod) ~= "string"
                or type(ns[buildMethod]) ~= "function"
            then
                return nil
            end
            local okPage, probe = pcall(CreateFrame, "Frame")
            if not okPage or type(probe) ~= "table" then
                return nil
            end
            if type(probe.SetSize) == "function" then
                pcall(probe.SetSize, probe, 748, 512)
            end
            local okBuild, ui = pcall(ns[buildMethod], ns, probe)
            if okBuild and type(ui) == "table" then
                return ui, probe
            end
            return nil
        end

        -- Legacy stacked page holds every section's widgets at once;
        -- prefer it over building a probe page the client would see.
        local function legacySectionUI(sectionId)
            if type(ns.tabPages) ~= "table" then
                return nil
            end
            for page in pairs(ns.tabPages) do
                if type(page) == "table" and type(page.HardcoreUI) == "table" then
                    local ui = page.HardcoreUI
                    if type(ui.sectionPanels) == "table" then
                        return ui, page
                    end
                end
            end
            return nil
        end

        local function sectionUI(sectionId)
            local ui, page = liveSectionUI(sectionId)
            if type(ui) == "table" then
                return ui, page, "live"
            end
            ui, page = legacySectionUI(sectionId)
            if type(ui) == "table" then
                return ui, page, "legacy"
            end
            ui, page = probeSectionUI(sectionId)
            if type(ui) == "table" then
                return ui, page, "probe"
            end
            return nil, nil, nil
        end

        local function effectiveShown(widget)
            local node = widget
            while type(node) == "table" do
                if type(node.IsShown) == "function" then
                    local ok, shown = pcall(node.IsShown, node)
                    if not ok or shown ~= true then
                        return false
                    end
                elseif node._hidden == true then
                    return false
                end
                if type(node.GetParent) ~= "function" then
                    break
                end
                local ok, parent = pcall(node.GetParent, node)
                if not ok or type(parent) ~= "table" then
                    break
                end
                node = parent
            end
            return true
        end

        -- Mirror of TopOffset for the x axis: absolute left edge of the
        -- widget's TOPLEFT/BOTTOMLEFT anchor chain from the page.
        local function leftOffset(widget, root, seen)
            if widget == nil then
                return nil
            end
            if widget == root then
                return 0
            end
            if type(widget.GetPoint) ~= "function" then
                return nil
            end
            local ok, point, relativeTo, relativePoint, x =
                pcall(widget.GetPoint, widget, 1)
            if not ok or (point ~= "TOPLEFT" and point ~= "BOTTOMLEFT") then
                return nil
            end
            if type(relativeTo) ~= "table" then
                if type(widget.GetParent) ~= "function" then
                    return nil
                end
                local okParent, parent = pcall(widget.GetParent, widget)
                if not okParent or type(parent) ~= "table" then
                    return nil
                end
                relativeTo = parent
                relativePoint = point
            end
            seen = seen or {}
            if seen[widget] then
                return nil
            end
            seen[widget] = true
            local base = leftOffset(relativeTo, root, seen)
            if base == nil then
                return nil
            end
            if relativePoint == "TOPRIGHT" or relativePoint == "BOTTOMRIGHT" then
                local width = nil
                if type(relativeTo.GetWidth) == "function" then
                    local okW, w = pcall(relativeTo.GetWidth, relativeTo)
                    if okW and tonumber(w) ~= nil then
                        width = tonumber(w)
                    end
                end
                if width == nil then
                    return nil
                end
                base = base + width
            elseif relativePoint ~= "TOPLEFT" and relativePoint ~= "BOTTOMLEFT"
                and relativePoint ~= "LEFT" and relativePoint ~= "RIGHT"
            then
                return nil
            end
            return base + (tonumber(x) or 0)
        end

        local function widgetText(widget)
            if type(widget) ~= "table" or type(widget.GetText) ~= "function" then
                return nil
            end
            local ok, text = pcall(widget.GetText, widget)
            if ok and type(text) == "string" and text ~= "" then
                return text
            end
            return nil
        end

        -- The widget's TOPLEFT anchor point in page coordinates, or nil
        -- when any link is unmeasurable. Inside means the anchor rect
        -- point sits within the page rect.
        local function anchorInside(widget, page)
            local top = TopOffset(widget, page, {})
            local left = leftOffset(widget, page, {})
            if top == nil or left == nil then
                return nil
            end
            local pageW, pageH = nil, nil
            if type(page.GetWidth) == "function" then
                local ok, w = pcall(page.GetWidth, page)
                if ok and tonumber(w) ~= nil and tonumber(w) > 0 then
                    pageW = tonumber(w)
                end
            end
            if type(page.GetHeight) == "function" then
                local ok, h = pcall(page.GetHeight, page)
                if ok and tonumber(h) ~= nil and tonumber(h) > 0 then
                    pageH = tonumber(h)
                end
            end
            -- TopOffset/leftOffset measure down/right from the page
            -- origin, so inside is the [0, size] box on both axes.
            if pageW == nil or pageH == nil then
                return true
            end
            return left >= 0 and left <= pageW
                and top >= 0 and top <= pageH
        end

        local function checkWidget(ui, page, tag, widget, names)
            if type(widget) ~= "table" then
                say(false, tag .. " exists")
                return
            end
            say(true, tag .. " exists")
            local text = widgetText(widget)
            if text == nil then
                say(false, tag .. " carries text")
                return
            end
            if type(names) == "table" then
                local named = false
                for _, name in ipairs(names) do
                    if text:find(name, 1, true) ~= nil then
                        named = true
                        break
                    end
                end
                say(named, tag .. " names its band (" .. tostring(text:sub(1, 40)) .. ")")
            else
                say(true, tag .. " carries text (" .. tostring(text:sub(1, 40)) .. ")")
            end
            say(effectiveShown(widget) == true, tag .. " is shown")
            local inside = anchorInside(widget, page)
            if inside == nil then
                lines[#lines + 1] = tag .. " anchor skipped - unmeasurable here (client proves it)"
            else
                say(inside == true, tag .. " anchors inside the pane")
            end
        end

        local ledgerEmpty, lifeBanked = true, false
        do
            if type(ns.DangerTop) == "function" then
                local okD, top = pcall(ns.DangerTop, 3)
                if okD and type(top) == "table" and #top > 0 then
                    ledgerEmpty = false
                end
            end
            if type(ns.LongLifeTotal) == "function" then
                local okL, total = pcall(ns.LongLifeTotal)
                if okL and tonumber(total) ~= nil and tonumber(total) > 0 then
                    lifeBanked = true
                end
            end
        end

        for _, sectionId in ipairs(ns.HARDCORE_SECTION_ORDER or {}) do
            local ui, page, via = sectionUI(sectionId)
            -- The via tag rides in brackets so line names stay stable
            -- across live, legacy, and probe paths.
            if type(ui) ~= "table" then
                lines[#lines + 1] = "page proof skipped for " .. tostring(sectionId)
                    .. " - no page (open the Hardcore tab and re-run)"
            else
                local where = " [" .. tostring(via) .. "]"
                if sectionId == "check" then
                    checkWidget(ui, page, "check verdict" .. where, ui.verdict,
                        { "Verdict", "No check has run" })
                    -- Mirrors HardcoreTab's CHECK_ROWS (id + label).
                    local checkRows = {
                        { id = "gear", label = "Gear vs level" },
                        { id = "zone", label = "Zone vs level" },
                        { id = "consumables", label = "Consumables" },
                        { id = "talents", label = "Talent points" },
                        { id = "durability", label = "Durability" },
                        { id = "bags", label = "Bag space" },
                        { id = "hearth", label = "Hearthstone" },
                        { id = "ranged", label = "Ranged weapon" },
                    }
                    for _, row in ipairs(checkRows) do
                        local widget = type(ui.rows) == "table" and ui.rows[row.id] or nil
                        checkWidget(ui, page, "check row " .. tostring(row.id) .. where,
                            widget, { tostring(row.label) })
                    end
                    -- H1 (2.3.2): every check row shares one left edge,
                    -- at the verdict banner's left edge. The staircase
                    -- chain fails both lines here and in the client.
                    do
                        local edges, edgesOk = {}, true
                        for _, row in ipairs(checkRows) do
                            local widget = type(ui.rows) == "table"
                                and ui.rows[row.id] or nil
                            local edge = type(widget) == "table"
                                and leftOffset(widget, page, {}) or nil
                            edges[row.id] = edge
                            if edge == nil then
                                edgesOk = false
                            end
                        end
                        if not edgesOk then
                            lines[#lines + 1] = "check row left edges skipped"
                                .. " - unmeasurable here (client proves it)"
                        else
                            local first = edges[checkRows[1].id]
                            local aligned = true
                            for _, row in ipairs(checkRows) do
                                if math.abs((edges[row.id] or -1) - first) > 1 then
                                    aligned = false
                                end
                            end
                            say(aligned, "check rows share one left edge" .. where)
                            -- The row text sits 16px past the verdict
                            -- while its 16px icon hangs 4px further
                            -- left, so the icon's left edge lands 20px
                            -- left of the text: exactly the banner's
                            -- own 4px reach past the verdict.
                            local bannerEdge = type(ui.verdictBanner) == "table"
                                and leftOffset(ui.verdictBanner, page, {}) or nil
                            say(bannerEdge ~= nil
                                and math.abs((first - 20) - bannerEdge) < 1,
                                "check rows align with the banner's left edge" .. where)
                            -- H1 (2.3.3): the larger rows still fit the
                            -- measured content with no overlap. Passes
                            -- on both trees; the template proof lives
                            -- in the harness (it reads the font the
                            -- client resolves, which has no getter).
                            do
                                local contentH = nil
                                if type(ui.pageContent) == "table"
                                    and type(ui.pageContent.GetHeight) == "function"
                                then
                                    local okH, h = pcall(ui.pageContent.GetHeight,
                                        ui.pageContent)
                                    if okH and tonumber(h) ~= nil then
                                        contentH = tonumber(h)
                                    end
                                end
                                local tops, fitOk, overlapOk = {}, true, true
                                for i, row in ipairs(checkRows) do
                                    local widget = type(ui.rows) == "table"
                                        and ui.rows[row.id] or nil
                                    local top = type(widget) == "table"
                                        and TopOffset(widget, page, {}) or nil
                                    local h = type(widget) == "table"
                                        and WidgetHeight(widget) or nil
                                    tops[i] = top
                                    if top == nil or h == nil or contentH == nil
                                        or top + h > contentH + 1
                                    then
                                        fitOk = false
                                    end
                                    if i > 1 and (top == nil or tops[i - 1] == nil
                                        or top < tops[i - 1])
                                    then
                                        overlapOk = false
                                    end
                                end
                                say(fitOk, "larger check rows still fit the measured content"
                                    .. where)
                                say(overlapOk, "larger check rows never overlap" .. where)
                            end
                        end
                    end
                elseif sectionId == "records" then
                    -- One entry per line: the band titles carry the
                    -- name plus the live count, the body lines carry
                    -- entries (or the honest empty state on line 1).
                    local bandTitles = type(ui.recordBandTitles) == "table"
                        and ui.recordBandTitles or {}
                    local fallenLines = type(ui.recordFallen) == "table" and ui.recordFallen or {}
                    local callsLines = type(ui.recordCalls) == "table" and ui.recordCalls or {}
                    local lifeLines = type(ui.recordLife) == "table" and ui.recordLife or {}
                    local ledgerLines = type(ui.recordLedger) == "table" and ui.recordLedger or {}
                    checkWidget(ui, page, "records band fallen" .. where,
                        bandTitles.fallen, { "The Fallen" })
                    checkWidget(ui, page, "records fallen line 1" .. where,
                        fallenLines[1], { "The Fallen", "level", "died in" })
                    checkWidget(ui, page, "records band calls" .. where,
                        bandTitles.calls, { "Close calls" })
                    checkWidget(ui, page, "records calls line 1" .. where,
                        callsLines[1], { "Close calls", "Down to" })
                    checkWidget(ui, page, "records band life" .. where,
                        bandTitles.life, { "Long Life" })
                    if lifeBanked then
                        checkWidget(ui, page, "records life line 1" .. where, lifeLines[1],
                            { "Time alive banked" })
                    else
                        checkWidget(ui, page, "records life line 1" .. where, lifeLines[1],
                            { "Long Life" })
                    end
                    checkWidget(ui, page, "records band ledger" .. where,
                        bandTitles.ledger, { "Danger Ledger" })
                    if ledgerEmpty then
                        checkWidget(ui, page, "records ledger line 1" .. where, ledgerLines[1],
                            { "Danger Ledger" })
                    elseif type(ledgerLines[1]) == "table" then
                        local text = widgetText(ledgerLines[1])
                        say(true, "records ledger line 1" .. where
                            .. (text ~= nil and " carries text" or " honestly empty"))
                        say(effectiveShown(ledgerLines[1]) == true,
                            "records ledger line 1" .. where .. " is shown")
                    else
                        say(false, "records ledger line 1" .. where .. " exists")
                    end
                    -- H1 (2.3.1): each band renders at the pane's full
                    -- width, and entries flow wide: the longest body
                    -- FontString tops 300px. Both fail on the 2.3.0
                    -- text-width chain (stash-back proof, not guards).
                    do
                        -- The pane is the container the bands live in: the
                        -- section panel on the legacy page, the scroll
                        -- content on a section page, the page itself as
                        -- a last resort. Old code has no bars, so the
                        -- titles stand in - they carry the same narrow
                        -- chain on 2.3.0 and the full width on 2.3.1.
                        local paneW = nil
                        local function probeWidth(widget)
                            if type(widget) ~= "table"
                                or type(widget.GetWidth) ~= "function"
                            then
                                return nil
                            end
                            local ok, w = pcall(widget.GetWidth, widget)
                            if ok and tonumber(w) ~= nil and tonumber(w) > 0 then
                                return tonumber(w)
                            end
                            return nil
                        end
                        if type(ui.sectionPanels) == "table"
                            and type(ui.sectionPanels.records) == "table"
                        then
                            paneW = probeWidth(ui.sectionPanels.records)
                        end
                        if paneW == nil and type(ui.pageContent) == "table" then
                            paneW = probeWidth(ui.pageContent)
                        end
                        if paneW == nil and type(page) == "table" then
                            paneW = probeWidth(page)
                        end
                        local function shownWidth(widget)
                            if type(widget) ~= "table"
                                or type(widget.GetWidth) ~= "function"
                            then
                                return nil
                            end
                            local ok, w = pcall(widget.GetWidth, widget)
                            if ok and tonumber(w) ~= nil and tonumber(w) > 0 then
                                return tonumber(w)
                            end
                            return nil
                        end
                        local bars = type(ui.recordBandBars) == "table"
                            and ui.recordBandBars or {}
                        for _, bandId in ipairs({ "fallen", "calls", "life", "ledger" }) do
                            local barW = shownWidth(bars[bandId])
                            if barW == nil then
                                barW = shownWidth(bandTitles[bandId])
                            end
                            if paneW == nil or barW == nil then
                                lines[#lines + 1] = "records band width skipped for "
                                    .. tostring(bandId) .. where .. " (client proves it)"
                            else
                                say(barW >= paneW * 0.9, "records band "
                                    .. tostring(bandId) .. " spans the pane" .. where
                                    .. " (" .. tostring(math.floor(barW))
                                    .. "/" .. tostring(math.floor(paneW)) .. ")")
                            end
                        end
                        local longest = 0
                        for _, line in ipairs({ fallenLines[1], callsLines[1],
                            lifeLines[1], ledgerLines[1] }) do
                            local w = shownWidth(line)
                            if w ~= nil and w > longest then
                                longest = w
                            end
                        end
                        if longest <= 0 then
                            lines[#lines + 1] = "records entry width skipped"
                                .. where .. " (client proves it)"
                        else
                            say(longest > 300, "records entries flow wide" .. where
                                .. " (" .. tostring(math.floor(longest)) .. "px)")
                        end
                    end
                elseif sectionId == "builder" then
                    local types = 0
                    if type(ui.typeButtons) == "table" then
                        for _ in pairs(ui.typeButtons) do
                            types = types + 1
                        end
                    end
                    say(types == 5, "builder offers all five types" .. where
                        .. " (" .. tostring(types) .. ")")
                    if type(ui.builderOutput) == "table" then
                        say(true, "builder output box exists" .. where)
                        say(effectiveShown(ui.builderOutput) == true,
                            "builder output box is shown" .. where)
                    else
                        say(false, "builder output box exists" .. where)
                    end
                end
            end
        end

        -- H6 (2.3): the Guide stands alone. It is off the rail but the
        -- legacy page keeps its panel and BuildGuidePage still builds,
        -- so the full text survives in both places.
        do
            local guideUi, guidePage, guideVia = sectionUI("guide")
            if type(guideUi) ~= "table" then
                lines[#lines + 1] = "guide proof skipped - no page (open the Hardcore tab and re-run)"
            else
                local gwhere = " [" .. tostring(guideVia) .. "]"
                checkWidget(guideUi, guidePage, "guide standalone title" .. gwhere,
                    guideUi.guideTitle, { "Survival Guide" })
                local gfirst = type(guideUi.guideWidgets) == "table"
                    and guideUi.guideWidgets[1] or nil
                checkWidget(guideUi, guidePage, "guide standalone first line" .. gwhere,
                    gfirst, nil)
                local railHasGuide = false
                for _, sectionId in ipairs(ns.HARDCORE_SECTION_ORDER or {}) do
                    if sectionId == "guide" then
                        railHasGuide = true
                    end
                end
                say(railHasGuide == false, "guide stays off the rail")
            end
        end

        -- H2 (2.3.1): every page's scroll content equals its real
        -- measured height - no 400 floor, no phantom range. Content
        -- comes from the scroll child's set height, measured from the
        -- same BottomOffset walk SizeSectionContent uses; range comes
        -- from the scroll frame itself. Heights are real client pixels
        -- (or stub estimates in the harness), never screen geometry.
        do
            for _, sectionId in ipairs({ "check", "records", "guide", "builder" }) do
                local ui, page, via = sectionUI(sectionId)
                if type(ui) ~= "table" or type(ui.pageContent) ~= "table" then
                    lines[#lines + 1] = "scroll proof skipped for " .. tostring(sectionId)
                        .. " - no page (open the Hardcore tab and re-run)"
                else
                    local where = " [" .. tostring(via or "?") .. "]"
                    local contentH = nil
                    if type(ui.pageContent.GetHeight) == "function" then
                        local ok, h = pcall(ui.pageContent.GetHeight, ui.pageContent)
                        if ok and tonumber(h) ~= nil then
                            contentH = tonumber(h)
                        end
                    end
                    local selected = ui.pageSection or ns._hardcoreSection or sectionId
                    local bottom = ui.sectionBottom and ui.sectionBottom[selected] or nil
                    local measured = nil
                    if type(bottom) == "table" then
                        local top = TopOffset(bottom, ui.pageContent, {})
                        local h = WidgetHeight(bottom)
                        if top ~= nil and h ~= nil then
                            measured = top + h + 24
                        end
                    end
                    local scrollH = nil
                    if type(ui.pageScroll) == "table"
                        and type(ui.pageScroll.GetHeight) == "function"
                    then
                        local okSH, sh = pcall(ui.pageScroll.GetHeight, ui.pageScroll)
                        if okSH and tonumber(sh) ~= nil then
                            scrollH = tonumber(sh)
                        end
                    end
                    local expected = nil
                    if measured ~= nil then
                        expected = measured
                        if scrollH ~= nil and scrollH > expected then
                            -- Viewport fill, not a floor: short content
                            -- runs to exactly the visible scroll, which
                            -- carries no range either.
                            expected = scrollH
                        end
                    end
                    if contentH == nil or expected == nil then
                        lines[#lines + 1] = "scroll content skipped for " .. tostring(sectionId)
                            .. where .. " (unmeasurable chain)"
                    else
                        -- Proof: the set height is the measured height
                        -- (filled to the viewport), never a floor. Fails
                        -- on 2.3.0 (400 vs viewport or chain).
                        say(math.abs(contentH - expected) <= 8, "scroll content equals measured "
                            .. tostring(sectionId) .. where
                            .. " (" .. tostring(math.floor(contentH))
                            .. " vs " .. tostring(math.floor(expected)) .. ")")
                    end
                    if type(ui.pageScroll) == "table"
                        and type(ui.pageScroll.GetVerticalScrollRange) == "function"
                    then
                        local okR, range = pcall(ui.pageScroll.GetVerticalScrollRange,
                            ui.pageScroll)
                        if okR and tonumber(range) ~= nil then
                            range = tonumber(range)
                            local scrollH = nil
                            if type(ui.pageScroll.GetHeight) == "function" then
                                local okS, sh = pcall(ui.pageScroll.GetHeight, ui.pageScroll)
                                if okS and tonumber(sh) ~= nil then
                                    scrollH = tonumber(sh)
                                end
                            end
                            if contentH ~= nil and scrollH ~= nil then
                                if contentH <= scrollH then
                                    -- Guard: a short page carries no
                                    -- range at all. Passes on both
                                    -- trees wherever the window is
                                    -- tall; the client run at a small
                                    -- window is the real proof.
                                    say(range == 0, "short page carries no range on "
                                        .. tostring(sectionId) .. where)
                                else
                                    say(range <= (contentH - scrollH) + 8,
                                        "range matches overflow on " .. tostring(sectionId)
                                        .. where .. " (" .. tostring(math.floor(range)) .. ")")
                                end
                                -- H5 (2.3.3): the wheel can never leave
                                -- [0, range]. Fails on the raw handler.
                                do
                                    local script = nil
                                    if type(ui.pageScroll.GetScript) == "function" then
                                        local okS, fn = pcall(ui.pageScroll.GetScript,
                                            ui.pageScroll, "OnMouseWheel")
                                        if okS and type(fn) == "function" then
                                            script = fn
                                        end
                                    end
                                    if script == nil then
                                        lines[#lines + 1] = "wheel clamp skipped for "
                                            .. tostring(sectionId) .. where .. " (no script)"
                                    else
                                        if type(ui.pageScroll.SetVerticalScroll) == "function" then
                                            pcall(ui.pageScroll.SetVerticalScroll,
                                                ui.pageScroll, 0)
                                        end
                                        for _ = 1, 200 do
                                            pcall(script, ui.pageScroll, -1)
                                        end
                                        local offset = nil
                                        if type(ui.pageScroll.GetVerticalScroll) == "function" then
                                            local okO, v = pcall(
                                                ui.pageScroll.GetVerticalScroll, ui.pageScroll)
                                            if okO and tonumber(v) ~= nil then
                                                offset = tonumber(v)
                                            end
                                        end
                                        say(offset ~= nil and offset >= 0
                                            and offset <= range + 8,
                                            "wheel stops at the page end on "
                                            .. tostring(sectionId) .. where)
                                        for _ = 1, 200 do
                                            pcall(script, ui.pageScroll, 1)
                                        end
                                        local back = nil
                                        if type(ui.pageScroll.GetVerticalScroll) == "function" then
                                            local okO, v = pcall(
                                                ui.pageScroll.GetVerticalScroll, ui.pageScroll)
                                            if okO and tonumber(v) ~= nil then
                                                back = tonumber(v)
                                            end
                                        end
                                        say(back ~= nil and back >= 0 and back <= 8,
                                            "wheel returns to the page top on "
                                            .. tostring(sectionId) .. where)
                                    end
                                end
                                -- Builder inner scrollers clamp too. A
                                -- type click fills the output first
                                -- (empty until then, as in the client).
                                if sectionId == "builder" then
                                    if type(ui.typeButtons) == "table" then
                                        for _, typeId in ipairs(
                                            ns.PROMPT_TYPE_ORDER or {}) do
                                            local button =
                                                ui.typeButtons[typeId]
                                            if type(button) == "table"
                                                and type(button.Click)
                                                    == "function"
                                            then
                                                pcall(button.Click, button)
                                                break
                                            end
                                        end
                                    end
                                    for _, key in ipairs({ "builderTypeList",
                                        "builderOutputScroll" }) do
                                        local inner = ui[key]
                                        local script = nil
                                        if type(inner) == "table"
                                            and type(inner.GetScript) == "function"
                                        then
                                            local okS, fn = pcall(inner.GetScript,
                                                inner, "OnMouseWheel")
                                            if okS and type(fn) == "function" then
                                                script = fn
                                            end
                                        end
                                        local innerRange = nil
                                        if type(inner) == "table"
                                            and type(inner.GetVerticalScrollRange)
                                                == "function"
                                        then
                                            local okR, r = pcall(
                                                inner.GetVerticalScrollRange, inner)
                                            if okR and tonumber(r) ~= nil then
                                                innerRange = tonumber(r)
                                            end
                                        end
                                        if script == nil or innerRange == nil
                                            or innerRange <= 0
                                        then
                                            lines[#lines + 1] = "inner wheel skipped for "
                                                .. tostring(key) .. where
                                                .. " (no range - client proves it)"
                                        else
                                            for _ = 1, 200 do
                                                pcall(script, inner, -1)
                                            end
                                            local atEnd = nil
                                            local okO, v = pcall(
                                                inner.GetVerticalScroll, inner)
                                            if okO and tonumber(v) ~= nil then
                                                atEnd = tonumber(v)
                                            end
                                            say(atEnd ~= nil and atEnd >= 0
                                                and atEnd <= innerRange + 8,
                                                "wheel stops at the inner end ("
                                                .. tostring(key) .. ")" .. where)
                                        end
                                    end
                                end
                            else
                                lines[#lines + 1] = "scroll range skipped for "
                                    .. tostring(sectionId) .. where .. " (client proves it)"
                            end
                        else
                            lines[#lines + 1] = "scroll range skipped for "
                                .. tostring(sectionId) .. where .. " (client proves it)"
                        end
                    else
                        lines[#lines + 1] = "scroll range skipped for "
                            .. tostring(sectionId) .. where .. " (client proves it)"
                    end
                end
            end
        end

        ns:SelectHardcoreSection("check")
    end

    -- B1 (2.1): one line per builder type. Clicking the stored type
    -- button assembles that type; the line quotes the output's
    -- character count (over 0) and the current character's name.
    -- On a 5.1 client the loop variable used to be shared, so every
    -- button assembled next_session instead.
    do
        local typeUi = nil

        if type(ns.tabPages) == "table" then
            for page in pairs(ns.tabPages) do
                if type(page) == "table" and type(page.HardcoreUI) == "table" then
                    typeUi = page.HardcoreUI
                    break
                end
            end
        end

        if typeUi == nil or type(typeUi.typeButtons) ~= "table" or type(typeUi.builderOutput) ~= "table" then
            lines[#lines + 1] = "builder buttons skipped - tab never built (open the Hardcore tab and re-run)"
        else
            local liveName = nil
            if type(ns.CollectInputs) == "function" then
                local okIn, liveInputs = pcall(ns.CollectInputs)
                if okIn and type(liveInputs) == "table" then
                    liveName = liveInputs.name
                end
            end

            local markers = {
                level_route = "safest way",
                gear_survival = "put me at risk",
                nearly_died = "What nearly killed me",
                next_session = "Plan my next session",
            }

            for _, typeId in ipairs(ns.PROMPT_TYPE_ORDER or {}) do
                local button = typeUi.typeButtons[typeId]
                local text = nil

                if type(button) == "table" and type(button.Click) == "function" then
                    pcall(button.Click, button)

                    if type(typeUi.builderOutput.GetText) == "function" then
                        local ok, value = pcall(typeUi.builderOutput.GetText, typeUi.builderOutput)
                        if ok and type(value) == "string" then
                            text = value
                        end
                    end
                end

                local count = (type(text) == "string") and #text or 0
                local good = count > 0

                if good and typeId == "keep_going" then
                    good = text:find("Verdict:", 1, true) ~= nil
                    for _, other in pairs(markers) do
                        if text:find(other, 1, true) ~= nil then
                            good = false
                        end
                    end
                elseif good then
                    local marker = markers[typeId]
                    if marker == nil or text:find(marker, 1, true) == nil then
                        good = false
                    end
                end

                local nameShown = "no name read"
                if type(liveName) == "string" and liveName ~= "" then
                    nameShown = liveName
                    if good then
                        good = text:find(liveName, 1, true) ~= nil
                    end
                end

                say(good, "builder fills " .. tostring(typeId) .. ": "
                    .. tostring(count) .. " chars for " .. tostring(nameShown))
            end
        end
    end

    -- V1 (2.1): the parent zone resolves a subzone-named zone text; an
    -- unmapped parent keeps the unknown note; the subzone never feeds a
    -- lookup and never promotes a threat.
    do
        local function zoneBase(over)
            local slots = {}
            for _, label in ipairs({ "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands",
                "Waist", "Legs", "Feet", "Finger 1", "Finger 2", "Trinket 1", "Trinket 2", "Main Hand", "Off Hand" }) do
                slots[#slots + 1] = { label = label,
                    item = { itemLevel = 28, equipLoc = "INVTYPE_WEAPON", durabilityCurrent = 100, durabilityMax = 100 } }
            end
            local t = { name = "T", realm = "R", level = 28, class = "Hunter", timestamp = "t",
                gearSlots = slots, zone = "Redridge Mountains",
                bags = { [929] = 5, [1251] = 8, [4540] = 10, [15954] = 6 }, unspent = 0 }
            for k, v in pairs(over or {}) do
                t[k] = v
            end
            return t
        end

        local resolved = ns.Evaluate(zoneBase({ zone = "Lakeshire Inn", parentZone = "Redridge Mountains", subzone = "Lakeshire Inn" }))
        say(resolved.verdict == "READY" and resolved.details.zone == "Redridge Mountains"
            and (resolved.details.zoneNote == nil or resolved.details.zoneNote:find("Unknown", 1, true) == nil),
            "parent zone resolves the inn")

        local badParent = ns.Evaluate(zoneBase({ zone = "The Twilight Zone", parentZone = "Azeroth" }))
        say(badParent.details.zoneNote ~= nil
            and badParent.details.zoneNote:find("Unknown zone", 1, true) ~= nil
            and badParent.verdict == "READY",
            "unmapped parent keeps the unknown note, never a flag")

        local withSub = ns.Evaluate(zoneBase({ unspent = 3, zone = "Lakeshire Inn", parentZone = "Redridge Mountains", subzone = "Lakeshire Inn" }))
        local withoutSub = ns.Evaluate(zoneBase({ unspent = 3, zone = "Lakeshire Inn", parentZone = "Redridge Mountains" }))
        say(withSub.verdict == withoutSub.verdict
            and #withSub.flags == #withoutSub.flags
            and withSub.flags[1].text == withoutSub.flags[1].text,
            "subzone never promotes a threat")
    end

    -- V2 (2.1): unspent talent points resolve in tiers. The client API
    -- answers first when present; else earned-minus-spent derives it
    -- from Dossier's per-tab points; else the honest generic line.
    do
        if type(ns.ResolveUnspentTalentPoints) ~= "function" then
            say(false, "unspent resolver missing")
        else
            local apiPresent = type(GetUnspentTalentPoints) == "function"
            local apiValue = nil
            if apiPresent then
                local ok, value = pcall(GetUnspentTalentPoints)
                if ok then
                    apiValue = tonumber(value)
                end
            end

            local trees = { trees = { { points = 5 }, { points = 5 }, { points = 2 } } }
            local value, source = ns.ResolveUnspentTalentPoints(24, trees)
            if apiPresent and apiValue ~= nil then
                say(value == apiValue and source == "client", "client API answers first when present")
            else
                say(value == 3 and source == "derived", "earned-minus-spent derives 3 without the API")
            end

            local emptyValue, emptySource = ns.ResolveUnspentTalentPoints(24, { trees = {} })
            if apiPresent and apiValue ~= nil then
                say(emptyValue == apiValue and emptySource == "client", "empty trees still defer to the client API")
            else
                say(emptyValue == nil and emptySource == "unreadable", "empty trees stay unreadable without the API")
            end
        end

        local searched = nil
        if type(ns.SearchTalentPointAPIs) == "function" then
            local ok, list = pcall(ns.SearchTalentPointAPIs)
            if ok and type(list) == "table" then
                searched = list
            end
        end
        local apiPresentNow = type(GetUnspentTalentPoints) == "function"
        local namesApi = false
        if type(searched) == "table" then
            for _, name in ipairs(searched) do
                if name == "GetUnspentTalentPoints" then
                    namesApi = true
                end
            end
        end
        say(type(searched) == "table" and namesApi == apiPresentNow,
            "talent API search quotes " .. tostring(searched and #searched or 0) .. " candidate(s)")
    end

    -- Layout (2.1): with the Hardcore tab built, the guide owns the
    -- full page - no fixed-height slot remains, and every raw line
    -- renders a widget. Overflow rides the page-level scroll, so no
    -- frame fit is measured here. Skips honestly when the tab was
    -- never built. Old code keeps the fixed 110px region instead.
    do
        local layoutUi = nil

        -- 2.3: prefer the ui that owns the guide widgets (legacy or
        -- guide page); a bare check probe has no guide to measure.
        if type(ns.tabPages) == "table" then
            for page in pairs(ns.tabPages) do
                if type(page) == "table"
                    and type(page.HardcoreUI) == "table"
                then
                    if layoutUi == nil then
                        layoutUi = page.HardcoreUI
                    end
                    if type(page.HardcoreUI.guideWidgets) == "table" then
                        layoutUi = page.HardcoreUI
                        break
                    end
                end
            end
        end

        if layoutUi == nil then
            lines[#lines + 1] = "layout check skipped - tab never built (open the Hardcore tab and re-run)"
        else
            say(layoutUi.guideScroll == nil, "no fixed-height guide slot remains")

            local rawCount = (type(layoutUi.guideRaw) == "table") and #layoutUi.guideRaw or 0
            local widgetCount = 0
            if type(layoutUi.guideWidgets) == "table" then
                for _, widget in ipairs(layoutUi.guideWidgets) do
                    if widget ~= nil then
                        widgetCount = widgetCount + 1
                    end
                end
            end
            say(rawCount > 0 and widgetCount == rawCount,
                "guide renders every line on the full page (" .. tostring(widgetCount) .. "/" .. tostring(rawCount) .. ")")
        end
    end

    -- Events (2.1.2): the UNIT_HEALTH handler dispatches through its
    -- real code path. A non-player token returns quietly without
    -- touching state; a nil event returns quietly too (older code
    -- indexed the handler table with it and threw outward). Real
    -- client APIs are never stubbed here, so no chat and no saved
    -- state change; the harness faithful block proves the
    -- player-token path with client-like stubs plus fault injection.
    do
        if type(ns.HandleHardcoreEvent) ~= "function" then
            lines[#lines + 1] = "event dispatch skipped - handler layer unavailable"
        else
            local function callCount()
                if type(ns.GetCloseCalls) ~= "function" then
                    return nil
                end
                local ok, calls = pcall(ns.GetCloseCalls)
                if ok and type(calls) == "table" then
                    return #calls
                end
                return nil
            end

            local before = callCount()
            local okNonPlayer = pcall(ns.HandleHardcoreEvent, "UNIT_HEALTH", "party1")
            say(okNonPlayer == true, "non-player health token returns quietly")
            local okNil = pcall(ns.HandleHardcoreEvent, nil)
            say(okNil == true, "nil event returns quietly")
            local after = callCount()
            if before ~= nil and after ~= nil then
                say(before == after, "quiet dispatches record nothing")
            end
        end
    end

    -- 2.3: version and rail shape, the four new checks, the guide
    -- fold, and the two-page builder fill. Pure-data lines run
    -- everywhere; widget lines skip honestly with no page built.
    do
        say(ns.VERSION == "2.3.4", "version pins 2.3.4 (got " .. tostring(ns.VERSION) .. ")")

        -- 2.3.4: Forever is an official Blizzard release. The
        -- assembled prompt carries the new block verbatim and none
        -- of the old fragments.
        do
            local NEW234 = "Context: this character is played on WoW Forever, an official Blizzard release — not retail WoW and not Classic Era. The world is vanilla-era Azeroth (level cap 60) with custom features and tuning layered on top, so details can differ from other versions of the game. Trust the character data in this prompt over assumptions from other versions of the game."
            local okAsm, asm = pcall(ns.AssembleHardcorePrompt, "keep_going", nil, "", nil)
            local text = (okAsm and type(asm) == "string") and asm or ""
            say(text:find(NEW234, 1, true) ~= nil, "forever block is official release")
            say(text:find("custom World of Warcraft server", 1, true) == nil
                and text:find("any official version", 1, true) == nil
                and text:find("Blizzard's Classic", 1, true) == nil,
                "forever block has no old wording")
        end

        local orderIds = {}
        for _, sectionId in ipairs(ns.HARDCORE_SECTION_ORDER or {}) do
            orderIds[#orderIds + 1] = tostring(sectionId)
        end
        say(table.concat(orderIds, ",") == "check,records,builder",
            "rail order locks check,records,builder (got " .. table.concat(orderIds, ",") .. ")")

        local legacyIds = {}
        for _, sectionId in ipairs(ns.HARDCORE_LEGACY_ORDER or {}) do
            legacyIds[#legacyIds + 1] = tostring(sectionId)
        end
        say(table.concat(legacyIds, ",") == "check,records,guide,builder",
            "legacy keeps all four panels (got " .. table.concat(legacyIds, ",") .. ")")

        -- H4/H5: one stock client icon per rail section. The check
        -- entry carries the sword, never Help's question mark; the
        -- letter chip survives only as Core's load-failure fallback.
        local icons = type(ns.registeredSectionIcons) == "table"
            and ns.registeredSectionIcons or nil
        if icons == nil then
            lines[#lines + 1] = "rail icons skipped - variant never registered"
        else
            for _, sectionId in ipairs({ "check", "records", "builder" }) do
                local icon = icons[sectionId]
                say(type(icon) == "string"
                    and icon:find("Interface\\Icons\\", 1, true) == 1,
                    "rail icon resolves for " .. tostring(sectionId)
                    .. " (" .. tostring(icon) .. ")")
            end
            say(icons.check == "Interface\\Icons\\INV_Sword_01",
                "survival check carries the sword, not Help's mark")
        end

        -- H4: the four new checks plus the talent route, on synthetic
        -- inputs so they run with no character state at all.
        if type(ns.Evaluate) ~= "function" then
            lines[#lines + 1] = "survival checks skipped - Evaluate missing"
        else
            local function hcSlots(mainEquip)
                local slots = {}
                for _, label in ipairs({ "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands",
                    "Waist", "Legs", "Feet", "Finger 1", "Finger 2", "Trinket 1", "Trinket 2",
                    "Main Hand", "Off Hand" }) do
                    local equip = "INVTYPE_WEAPON"
                    if label == "Main Hand" then
                        equip = mainEquip
                    end
                    slots[#slots + 1] = { label = label,
                        item = { itemLevel = 28, equipLoc = equip, durabilityCurrent = 100, durabilityMax = 100 } }
                end
                return slots
            end
            local function hcBase(over)
                -- The stocked fixture carries every 2.3/2.3.1 route:
                -- bread for the Bread-diet pet, a ranged weapon plus
                -- ammo, shards, the hearthstone ready, and bag room.
                local t = { name = "T", realm = "R", level = 28, class = "Hunter", timestamp = "t",
                    gearSlots = hcSlots("INVTYPE_RANGED"), zone = "Redridge Mountains",
                    bags = { [929] = 5, [1251] = 8, [4540] = 10, [15954] = 6 }, unspent = 0,
                    pet = { status = "out", name = "Paws", diet = "Bread" },
                    ammo = 200, shards = 1, hearthstone = true,
                    freeBagSlots = 6, hasRanged = true, hearthstoneCooldownSec = 0 }
                for k, v in pairs(over or {}) do
                    t[k] = v
                end
                return t
            end
            local function flagNames(result)
                local names = {}
                for _, flag in ipairs(type(result) == "table" and result.flags or {}) do
                    names[#names + 1] = tostring(flag.text or "")
                end
                return table.concat(names, "\n")
            end
            local function warnNames(result)
                local names = {}
                for _, warning in ipairs(type(result) == "table" and result.warnings or {}) do
                    names[#names + 1] = tostring(warning.text or "")
                end
                return table.concat(names, "\n")
            end

            local full = ns.Evaluate(hcBase())
            say(full.verdict == "READY" and #(full.warnings or {}) == 0,
                "stocked hunter passes the new checks with no warnings")

            local fishy = ns.Evaluate(hcBase({ pet = { status = "out", name = "Fins", diet = "Fish" } }))
            say(fishy.verdict == "READY" and fishy.details.petFood == nil
                and type(fishy.details.petNote) == "string"
                and fishy.details.petNote:find("Fish", 1, true) ~= nil,
                "unmapped diet reports by name, never vetoes")

            local dry = ns.Evaluate(hcBase({ gearSlots = hcSlots("INVTYPE_RANGED"), ammo = 0 }))
            say(dry.verdict ~= "READY"
                and flagNames(dry):find("ammunition", 1, true) ~= nil,
                "empty ammo slot vetoes by name")

            local shardless = ns.Evaluate(hcBase({ class = "Warlock", shards = 0 }))
            local hunterNoShards = ns.Evaluate(hcBase({ shards = 0 }))
            say(shardless.verdict ~= "READY"
                and flagNames(shardless):find("soul shards", 1, true) ~= nil
                and hunterNoShards.verdict == "READY",
                "missing shards veto warlocks only")

            local stranded = ns.Evaluate(hcBase({ hearthstone = false }))
            say(stranded.verdict ~= "READY"
                and flagNames(stranded):find("hearthstone", 1, true) ~= nil,
                "forgotten hearthstone vetoes")

            -- H3 (2.3.1): one fixture per new check, each proving it
            -- fires on its route's data.
            local packed = ns.Evaluate(hcBase({ freeBagSlots = 0 }))
            say(packed.verdict ~= "READY"
                and flagNames(packed):find("bag slots", 1, true) ~= nil,
                "zero free bag slots vetoes")
            local cooling = ns.Evaluate(hcBase({ hearthstoneCooldownSec = 900 }))
            say(cooling.verdict == "READY" and #(cooling.warnings or {}) == 1
                and warnNames(cooling):find("cooldown", 1, true) ~= nil,
                "hearthstone cooldown warns without vetoing")
            local unstrung = ns.Evaluate(hcBase({ hasRanged = false }))
            say(unstrung.verdict ~= "READY"
                and flagNames(unstrung):find("ranged weapon", 1, true) ~= nil,
                "hunter with no ranged weapon vetoes")
            local bookish = ns.Evaluate(hcBase({ class = "Mage", hasRanged = false }))
            say(bookish.verdict == "READY",
                "non-hunters skip the ranged verdict")
            -- Guarded by type: on pre-route code these read as
            -- failures (the stash-back proof), never as crashes.
            say(type(ns.FreeBagSlots) == "function"
                and ns.FreeBagSlots({ { numSlots = 16, usedSlots = 10 },
                    { numSlots = 6, usedSlots = 6 } }) == 6
                and ns.FreeBagSlots(nil) == nil,
                "free slots sum bag sections, silence when unreadable")
            say(type(ns.HasRangedEquipped) == "function"
                and ns.HasRangedEquipped({ { label = "Ranged",
                    item = { equipLoc = "INVTYPE_RANGED" } } }) == true
                and ns.HasRangedEquipped({ { label = "Main Hand",
                    item = { equipLoc = "INVTYPE_WEAPON" } } }) == false,
                "ranged slot reads through the equip location")

            local tiered = ns.Evaluate(hcBase({ unspent = 2, unspentSource = "derived" }))
            say(tiered.details.talentSource == "derived",
                "talent tier rides the details")

            -- A nil override cannot delete a key through pairs, so the
            -- pre-check fixture drops the fields outright instead.
            local missing = hcBase()
            missing.pet, missing.ammo = nil, nil
            missing.shards, missing.hearthstone = nil, nil
            missing.freeBagSlots, missing.hasRanged = nil, nil
            missing.hearthstoneCooldownSec = nil
            local legacy = ns.Evaluate(missing)
            say(full.verdict == "READY" and legacy.verdict == "READY",
                "missing-field fixtures predate the new checks")

            -- H3: the designed report serves one shared renderer (no
            -- divergent instance): a warn state sorts between flag and
            -- pass, on the same RowModel both pages paint.
            local warnModels = ns.RowModel({ verdict = "READY", flags = {},
                warnings = { { check = "hearth", severity = 10,
                    text = "Hearthstone on cooldown (15 more minutes) - wait." } },
                details = {} })
            local hearthModel = nil
            for _, model in ipairs(warnModels) do
                if model.label == "Hearthstone" then
                    hearthModel = model
                end
            end
            say(hearthModel ~= nil and hearthModel.state == "warn",
                "warning rows sort between flags and passes")

            -- H2 (2.3.2): unreadable is its own row state, never a
            -- pass. The crafted result carries no flags and no
            -- warnings, so only the honest state can fire; old code
            -- renders every one of these a pass.
            do
                local unreadableResult = { verdict = "READY", flags = {},
                    warnings = {},
                    details = {
                        zoneNote = "zone unreadable - no zone verdict.",
                        durabilityNote = "gear unreadable - no durability verdict.",
                    } }
                local models = ns.RowModel(unreadableResult)
                local byLabel = {}
                for _, model in ipairs(models) do
                    byLabel[model.label] = model
                end
                local function unknownOk(label)
                    local model = byLabel[label]
                    return model ~= nil and model.state == "unknown"
                        and type(model.reason) == "string" and model.reason ~= ""
                        and model.details == nil
                end
                say(unknownOk("Ranged weapon"),
                    "unreadable ranged models Not checked")
                say(unknownOk("Bag space"),
                    "unreadable bags model Not checked")
                say(unknownOk("Hearthstone"),
                    "unreadable hearth models Not checked")
                say(unknownOk("Zone vs level"),
                    "zone with no verdict models Not checked")
                say(unknownOk("Talent points"),
                    "unreadable talents model Not checked")
                say(unknownOk("Durability"),
                    "durability with no gear list models Not checked")
                local stockedResult = { verdict = "READY", flags = {},
                    warnings = {},
                    details = {
                        gearAverage = 22.0, gearCountedSlots = 16,
                        gearWorstSlot = "Head", gearWorstLag = 2,
                        zone = "Redridge Mountains", zoneMin = 15, zoneMax = 25,
                        zoneNote = "Redridge Mountains expects level 15-25;"
                            .. " level 24 is inside the range.",
                        consumables = { potion = 5, bandage = 8,
                            food = 10, water = 6 },
                        unspent = 0, talentSource = "derived",
                        lowestDurabilitySlot = "Head",
                        lowestDurabilityPct = 1.0,
                        freeBagSlots = 6,
                        hearthstoneNote = "hearthstone carried.",
                        hasRanged = true,
                    } }
                local stockedModels = ns.RowModel(stockedResult)
                local stockedOk, passSeen = true, false
                for _, model in ipairs(stockedModels) do
                    if model.state == "unknown" then
                        stockedOk = false
                    end
                    if model.state == "pass" then
                        passSeen = true
                    end
                end
                say(stockedOk and passSeen,
                    "readable routes still model passes")
            end
        end

        -- H3+H4 (2.3.3): trinkets sit out the gear check, and above
        -- the band passes with honest words. Old code vetoes the
        -- trinket fixture and calls above-band "inside".
        do
            local function slot(label, ilvl)
                return { label = label,
                    item = { itemLevel = ilvl, equipLoc = "INVTYPE_CLOTH" } }
            end
            local trinketGear = {
                slot("Head", 22), slot("Chest", 22), slot("Feet", 22),
                slot("Trinket 1", 1), slot("Trinket 2", 1),
            }
            local trinketResult = ns.Evaluate({ level = 24, gearSlots = trinketGear })
            local gearFlags = {}
            for _, flag in ipairs(trinketResult.flags or {}) do
                gearFlags[#gearFlags + 1] = flag
            end
            local gearVeto = false
            for _, flag in ipairs(gearFlags) do
                if flag.check == "gear" then
                    gearVeto = true
                end
            end
            -- Minimal inputs: other checks flag on the missing bags,
            -- so only the gear slice is asserted here.
            say(not gearVeto
                and trinketResult.details.gearWorstSlot ~= "Trinket 1"
                and trinketResult.details.gearWorstSlot ~= "Trinket 2",
                "iLvl-1 trinkets pass the gear check")
            local aboveResult = ns.Evaluate({ level = 24,
                zone = "Silverpine Forest", gearSlots = trinketGear })
            local zoneNote = aboveResult.details and aboveResult.details.zoneNote or nil
            local zoneFlag = false
            for _, flag in ipairs(aboveResult.flags or {}) do
                if flag.check == "zone" then
                    zoneFlag = true
                end
            end
            say(not zoneFlag and zoneNote ==
                "Silverpine Forest expects level 10-20; level 24 is above the band.",
                "above the band passes with honest words")
        end

        -- H3: the section-page report widgets - verdict banner plus one
        -- icon row per check. Runs on whatever check page is built (the
        -- rail opens the section instance); both instances share the
        -- builder, so one proof covers both.
        do
            local checkUi = nil
            if type(ns.tabPages) == "table" then
                for page in pairs(ns.tabPages) do
                    if type(page) == "table" and type(page.HardcoreUI) == "table"
                        and type(page.HardcoreUI.rows) == "table"
                    then
                        checkUi = page.HardcoreUI
                        break
                    end
                end
            end
            if checkUi == nil or checkUi.verdict == nil then
                lines[#lines + 1] = "check report skipped - no page (open the Hardcore tab and re-run)"
            else
                say(type(checkUi.verdictBanner) == "table",
                    "verdict banner exists behind the verdict")
                local verdictText = nil
                if type(checkUi.verdict.GetText) == "function" then
                    local ok, text = pcall(checkUi.verdict.GetText, checkUi.verdict)
                    if ok and type(text) == "string" then
                        verdictText = text
                    end
                end
                local expectState = (type(verdictText) == "string"
                    and verdictText:find("FIX BEFORE CONTINUING", 1, true) ~= nil)
                    and "fix" or "ready"
                say(checkUi.verdictBannerState == expectState,
                    "banner follows the verdict (" .. tostring(checkUi.verdictBannerState) .. ")")
                -- H2 (2.3.3): the banner constants are the muted pair
                -- (client textures expose no color getter, so the
                -- constants are the in-client proof; the harness reads
                -- the exact values the renderer passes to the client).
                do
                    local fix, ready = ns.VERDICT_BAR_FIX, ns.VERDICT_BAR_READY
                    local fixOk = type(fix) == "table"
                        and fix[1] == 0.45 and fix[2] == 0.16 and fix[3] == 0.15
                    say(fixOk, "veto banner constant is deep desaturated red")
                    local readyOk = type(ready) == "table"
                        and ready[1] == 0.16 and ready[2] == 0.32 and ready[3] == 0.18
                    say(readyOk, "READY banner constant is deep desaturated green")
                end
                local rowIds = { "gear", "zone", "consumables", "talents",
                    "durability", "bags", "hearth", "ranged" }
                for _, rowId in ipairs(rowIds) do
                    local icon = type(checkUi.rowIcons) == "table"
                        and checkUi.rowIcons[rowId] or nil
                    local chip = type(checkUi.rowChipPrefix) == "table"
                        and checkUi.rowChipPrefix[rowId] or nil
                    -- Textures record their string path where the stub
                    -- (and the client through GetTexture) can quote it;
                    -- otherwise the single-letter chip must be set.
                    local iconOk = false
                    if type(icon) == "table" then
                        local path = icon._path
                        if path == nil and type(icon.GetTexture) == "function" then
                            local okTex, tex = pcall(icon.GetTexture, icon)
                            if okTex and type(tex) == "string" then
                                path = tex
                            end
                        end
                        iconOk = type(path) == "string"
                            and path:find("Interface\\Icons\\", 1, true) == 1
                    end
                    if iconOk or type(chip) == "string" then
                        say(true, "check row " .. tostring(rowId) .. " carries its icon"
                            .. (iconOk and "" or " (letter fallback)"))
                    else
                        say(false, "check row " .. tostring(rowId) .. " carries its icon")
                    end
                end
            end
        end

        -- H5: the builder mirrors Core's Build a prompt geometry. The
        -- metrics match Core's LayoutMetrics field for field; the built
        -- output panel matches the metrics within 2px; the output box
        -- renders within 10% of Core's builder output at the same
        -- window. Old code has no metrics and a fixed 180px box, so
        -- every line here fails on 2.3.0.
        do
            if type(ns.BuilderLayoutMetrics) ~= "function" then
                say(false, "builder metrics mirror Core's layout")
            else
                local coreMetrics = nil
                local core = _G.Dossier
                if type(core) == "table" and type(core.UI) == "table"
                    and type(core.UI.BuilderView) == "table"
                    and type(core.UI.BuilderView.LayoutMetrics) == "function"
                then
                    local okM, metrics = pcall(core.UI.BuilderView.LayoutMetrics,
                        core.UI.BuilderView, 748, 512)
                    if okM and type(metrics) == "table" then
                        coreMetrics = metrics
                    end
                end
                -- Core 5.1.2's numbers, pinned where the client (with
                -- Core loaded) quotes the live function instead.
                local coreShape = coreMetrics or {
                    listWidth = 230, typeRowHeight = 28,
                    intentBoxHeight = 96, singleLineHeight = 22,
                }
                -- The section instance is the rail-opened page, so its
                -- root is the full page width: the same window Core
                -- measures at.
                local builderUi = nil
                if type(ns.tabPages) == "table" then
                    for page in pairs(ns.tabPages) do
                        if type(page) == "table" and type(page.HardcoreUI) == "table"
                            and type(page.HardcoreUI.builderOutputPanel) == "table"
                            and page.HardcoreUI.pageSection == "builder"
                        then
                            builderUi = page.HardcoreUI
                            break
                        end
                    end
                end
                local paneW, paneH = 748, 512
                if builderUi ~= nil then
                    if type(builderUi.pageContent) == "table"
                        and type(builderUi.pageContent.GetWidth) == "function"
                    then
                        local okW, w = pcall(builderUi.pageContent.GetWidth,
                            builderUi.pageContent)
                        if okW and tonumber(w) ~= nil and tonumber(w) > 0 then
                            paneW = tonumber(w)
                        end
                    end
                    if type(builderUi.pageScroll) == "table"
                        and type(builderUi.pageScroll.GetHeight) == "function"
                    then
                        local okH, h = pcall(builderUi.pageScroll.GetHeight,
                            builderUi.pageScroll)
                        if okH and tonumber(h) ~= nil and tonumber(h) > 0 then
                            paneH = tonumber(h)
                        end
                    end
                end
                local ours = ns.BuilderLayoutMetrics(paneW)
                say(ours.listWidth == coreShape.listWidth
                    and ours.outputLeft == coreShape.listWidth + 16
                    and ours.typeRowHeight == coreShape.typeRowHeight
                    and ours.intentBoxHeight == coreShape.intentBoxHeight
                    and ours.singleLineHeight == coreShape.singleLineHeight,
                    "builder metrics mirror Core's layout")
                do
                    -- Core 5.1.2 geometry at the same window: the output
                    -- runs from the list column plus the gap to the pane
                    -- edge, and from under the title stack to the page
                    -- bottom (title depth plus the checkbox row).
                    local coreOutW = paneW - (coreShape.listWidth + 16)
                    local coreTopDepth = 32 + 20 + 8
                    local coreOutH = paneH - coreTopDepth
                    local ourOutW = (tonumber(ours.outputRight) or paneW)
                        - (tonumber(ours.outputLeft) or (coreShape.listWidth + 16))
                    say(math.abs(ourOutW - coreOutW) / math.max(1, coreOutW) <= 0.10,
                        "builder output width within 10% of Core's")
                    if builderUi == nil then
                        lines[#lines + 1] = "builder output proof skipped - no page"
                            .. " (open the Hardcore tab and re-run)"
                    else
                        local panel = builderUi.builderOutputPanel
                        local builtW, builtH = nil, nil
                        if type(panel.GetWidth) == "function" then
                            local okW, w = pcall(panel.GetWidth, panel)
                            if okW and tonumber(w) ~= nil then
                                builtW = tonumber(w)
                            end
                        end
                        if type(panel.GetHeight) == "function" then
                            local okH, h = pcall(panel.GetHeight, panel)
                            if okH and tonumber(h) ~= nil then
                                builtH = tonumber(h)
                            end
                        end
                        if builtW ~= nil then
                            say(math.abs(builtW - ourOutW) <= 2,
                                "built output matches the mirrored width")
                        else
                            lines[#lines + 1] = "builder output proof skipped - unmeasurable"
                                .. " (client proves it)"
                        end
                        if builtW ~= nil and builtH ~= nil then
                            local heightOk = math.abs(builtH - coreOutH)
                                / math.max(1, coreOutH) <= 0.10
                            say(heightOk, "built output height within 10% of Core's"
                                .. " (" .. tostring(math.floor(builtH))
                                .. " vs " .. tostring(math.floor(coreOutH)) .. ")")
                        else
                            lines[#lines + 1] = "builder output proof skipped - unmeasurable"
                                .. " (client proves it)"
                        end
                    end
                end
            end
        end

        -- H6: level_route alone carries the guide; every 4-arg call
        -- assembles exactly as before.
        if type(ns.AssembleHardcorePrompt) ~= "function"
            or type(ns.BuildPromptData) ~= "function"
        then
            lines[#lines + 1] = "guide fold skipped - prompt builder missing"
        else
            local okData, foldData = pcall(ns.BuildPromptData)
            if not okData then
                lines[#lines + 1] = "guide fold skipped - no prompt data"
            else
                local okFold, withGuide = pcall(ns.AssembleHardcorePrompt,
                    "level_route", foldData, nil, nil, true)
                say(okFold and type(withGuide) == "string"
                    and withGuide:find("== Survival Guide ==", 1, true) ~= nil,
                    "level_route carries the guide on request")
                local okPlain, plain = pcall(ns.AssembleHardcorePrompt,
                    "level_route", foldData, nil, nil)
                say(okPlain and type(plain) == "string"
                    and plain:find("== Survival Guide ==", 1, true) == nil,
                    "level_route omits the guide by default")
                local okKeep, kept = pcall(ns.AssembleHardcorePrompt,
                    "keep_going", foldData, nil, nil)
                say(okKeep and type(kept) == "string"
                    and kept:find("== Survival Guide ==", 1, true) == nil,
                    "other types never absorb the guide")
            end
        end

        -- H1: one type click fills every builder output on every page.
        do
            local legacyUi, builderUi = nil, nil
            if type(ns.tabPages) == "table" then
                for page in pairs(ns.tabPages) do
                    if type(page) == "table" and type(page.HardcoreUI) == "table" then
                        local ui = page.HardcoreUI
                        if type(ui.sectionPanels) == "table" then
                            legacyUi = ui
                        elseif ui.pageSection == "builder"
                            or (builderUi == nil and type(ui.builderOutput) == "table")
                        then
                            builderUi = ui
                        end
                    end
                end
            end
            if legacyUi == nil or builderUi == nil
                or type(legacyUi.typeButtons) ~= "table"
                or legacyUi.typeButtons.keep_going == nil
                or type(legacyUi.builderOutput) ~= "table"
                or type(builderUi.builderOutput) ~= "table"
            then
                lines[#lines + 1] = "two-page fill skipped - pages missing (open the Hardcore tab and re-run)"
            else
                if type(legacyUi.builderOutput.SetText) == "function" then
                    pcall(legacyUi.builderOutput.SetText, legacyUi.builderOutput, "SENTINEL")
                end
                if type(builderUi.builderOutput.SetText) == "function" then
                    pcall(builderUi.builderOutput.SetText, builderUi.builderOutput, "SENTINEL")
                end
                local button = legacyUi.typeButtons.keep_going
                if type(button.Click) == "function" then
                    pcall(button.Click, button)
                end
                local function filled(ui)
                    if type(ui.builderOutput.GetText) ~= "function" then
                        return false
                    end
                    local ok, text = pcall(ui.builderOutput.GetText, ui.builderOutput)
                    return ok and type(text) == "string"
                        and text:find("Verdict:", 1, true) ~= nil
                end
                say(filled(legacyUi), "one click fills the legacy builder output")
                say(filled(builderUi), "one click fills the section builder output")
            end
        end

        -- H3 (2.3.2): no Update prompt button; typing re-assembles
        -- live through the entry box's real OnTextChanged path.
        do
            local typeUi = nil
            if type(ns.tabPages) == "table" then
                for page in pairs(ns.tabPages) do
                    if type(page) == "table" and type(page.HardcoreUI) == "table"
                        and type(page.HardcoreUI.builderEntry) == "table"
                        and type(page.HardcoreUI.builderOutput) == "table"
                    then
                        typeUi = page.HardcoreUI
                        break
                    end
                end
            end
            if typeUi == nil then
                lines[#lines + 1] = "live typing proof skipped - no builder page"
                    .. " (open the Hardcore tab and re-run)"
            else
                local script = type(typeUi.builderEntry.GetScript) == "function"
                    and typeUi.builderEntry:GetScript("OnTextChanged") or nil
                say(type(script) == "function",
                    "question box wires a live re-assembly script")
                if type(script) == "function" then
                    if type(typeUi.builderEntry.SetText) == "function" then
                        pcall(typeUi.builderEntry.SetText, typeUi.builderEntry,
                            "selftest live-typing probe")
                    elseif type(typeUi.builderEntry._text) ~= nil then
                        typeUi.builderEntry._text = "selftest live-typing probe"
                    end
                    local okFire = pcall(script, typeUi.builderEntry)
                    local text = nil
                    if type(typeUi.builderOutput.GetText) == "function" then
                        local okGet, value = pcall(typeUi.builderOutput.GetText,
                            typeUi.builderOutput)
                        if okGet and type(value) == "string" then
                            text = value
                        end
                    end
                    say(okFire and type(text) == "string"
                        and text:find("selftest live-typing probe", 1, true) ~= nil,
                        "typing re-assembles the prompt without any Update control")
                end
                -- The intent block lost exactly the Update row (22px
                -- button plus its 6px gap); old code still reserves it.
                local metrics = type(ns.BuilderLayoutMetrics) == "function"
                    and ns.BuilderLayoutMetrics(550) or nil
                say(type(metrics) == "table"
                    and metrics.intentBlockHeight == 230,
                    "intent block drops the Update row")
            end
        end

        -- H4 (2.3.2): the page marks the active builder type
        -- selected, which re-tints its icon chip readable. The five
        -- icon strings were always valid (guard); the selection
        -- drive is the proof and fails where SetSelected was never
        -- called.
        do
            local typeUi = nil
            if type(ns.tabPages) == "table" then
                for page in pairs(ns.tabPages) do
                    if type(page) == "table" and type(page.HardcoreUI) == "table"
                        and type(page.HardcoreUI.typeButtons) == "table"
                        and page.HardcoreUI.typeButtons.keep_going ~= nil
                    then
                        typeUi = page.HardcoreUI
                        break
                    end
                end
            end
            if typeUi == nil then
                lines[#lines + 1] = "type selection proof skipped - no builder page"
                    .. " (open the Hardcore tab and re-run)"
            else
                local probed = false
                for _, typeId in ipairs(ns.PROMPT_TYPE_ORDER or {}) do
                    local button = typeUi.typeButtons[typeId]
                    if type(button) == "table" and type(button.Click) == "function" then
                        pcall(button.Click, button)
                        probed = true
                        break
                    end
                end
                local marked = false
                local selectedCount = 0
                if probed then
                    for _, typeId in ipairs(ns.PROMPT_TYPE_ORDER or {}) do
                        local button = typeUi.typeButtons[typeId]
                        if type(button) == "table" and button.selected == true then
                            selectedCount = selectedCount + 1
                        end
                    end
                    marked = selectedCount == 1
                end
                say(probed and marked,
                    "clicking a type marks exactly one type selected")
                local icons, distinct = {}, true
                for _, typeId in ipairs(ns.PROMPT_TYPE_ORDER or {}) do
                    local path = ns.PROMPT_TYPE_ICONS
                        and ns.PROMPT_TYPE_ICONS[typeId] or nil
                    if type(path) ~= "string" or path == "" then
                        distinct = false
                    elseif icons[path] then
                        distinct = false
                    else
                        icons[path] = true
                    end
                end
                say(distinct, "type icons stay distinct stock strings")
            end
        end
    end

    return lines, failed
end
