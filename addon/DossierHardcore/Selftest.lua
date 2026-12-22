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

    -- Layout (2.0.1): with the Hardcore tab built, the Guide region's
    -- bottom edge must sit at or above the page's bottom edge. Measured
    -- through the shared anchor-walk (real heights in the client, so the
    -- number is pixels on screen). Reports margin or overflow in px.
    -- Skips honestly where no live geometry exists. Old code has no
    -- guide region: the last guide line stands in, which is exactly the
    -- widget that poured past the frame.
    do
        local target = nil

        if type(ns.tabPages) == "table" then
            for page in pairs(ns.tabPages) do
                if type(page) == "table"
                    and type(page.HardcoreUI) == "table"
                then
                    target = page
                    break
                end
            end
        end

        if target == nil then
            lines[#lines + 1] = "layout check skipped - tab never built (open the Hardcore tab and re-run)"
        else
            local ui = target.HardcoreUI
            local region = ui.guideScroll

            if region == nil
                and type(ui.guideWidgets) == "table"
                and #ui.guideWidgets > 0
            then
                region = ui.guideWidgets[#ui.guideWidgets]
            end

            local pageH = nil

            if type(target.GetHeight) == "function" then
                local ok, height = pcall(target.GetHeight, target)

                if ok and tonumber(height) ~= nil and tonumber(height) > 0 then
                    pageH = tonumber(height)
                end
            end

            local bottom = nil

            if region ~= nil and type(ns.BottomOffset) == "function" then
                local ok, offset = pcall(ns.BottomOffset, region, target)

                if ok and tonumber(offset) ~= nil then
                    bottom = tonumber(offset)
                end
            end

            if bottom ~= nil and pageH ~= nil then
                local margin = math.floor(pageH - bottom)

                if margin >= 0 then
                    say(true, "guide region inside frame (" .. tostring(margin) .. "px margin)")
                else
                    say(false, "guide region past frame edge (" .. tostring(-margin) .. "px overflow)")
                end
            else
                lines[#lines + 1] = "layout check skipped - no live geometry in this environment"
            end
        end
    end

    return lines, failed
end
