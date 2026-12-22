local _, ns = ...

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

    return lines, failed
end
