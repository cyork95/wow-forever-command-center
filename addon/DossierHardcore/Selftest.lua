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

        if type(ns.tabPages) == "table" then
            for page in pairs(ns.tabPages) do
                if type(page) == "table" and type(page.HardcoreUI) == "table" then
                    navUi = page.HardcoreUI
                    break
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

        if type(ns.tabPages) == "table" then
            for page in pairs(ns.tabPages) do
                if type(page) == "table"
                    and type(page.HardcoreUI) == "table"
                then
                    layoutUi = page.HardcoreUI
                    break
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

    return lines, failed
end
