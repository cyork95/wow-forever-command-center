local _, ns = ...

-- The Guardian (WP-B): re-evaluates the check on its triggers and warns
-- only on the transition into a flagged state. One warning per flag
-- until that flag clears; clearing is silent; an unreadable check
-- ("no verdict") never warns. Warnings print to chat with the
-- [Dossier Hardcore] prefix through the caller-supplied warn function,
-- so the engine stays UI-free and the harness drives it with a table.
local function AccountState()
    if type(DossierHardcoreDB) ~= "table" then
        DossierHardcoreDB = {}
    end

    return DossierHardcoreDB
end

-- The Guardian defaults ON: warnings default ON per the work package.
function ns.GuardianWanted()
    return AccountState().guardianOn ~= false
end

function ns.SetGuardianWanted(value)
    AccountState().guardianOn = value ~= false
    return AccountState().guardianOn
end

function ns.GuardianActiveFlags()
    local seen = ns._guardianSeen

    if type(seen) ~= "table" then
        return {}
    end

    local active = {}

    for text in pairs(seen) do
        if type(text) == "string" and text ~= "" then
            active[#active + 1] = text
        end
    end

    table.sort(active)

    return active
end

function ns.GuardianReset()
    ns._guardianSeen = {}
end

-- Runs one evaluation: checkResult is an Evaluate-style { verdict, flags }
-- table (or nil when unreadable), warnFn(text) prints one warning.
-- Returns the list of newly warned flag texts.
function ns.GuardianEvaluate(checkResult, warnFn)
    if type(checkResult) ~= "table"
        or type(checkResult.flags) ~= "table"
    then
        return {}
    end

    if type(ns._guardianSeen) ~= "table" then
        ns._guardianSeen = {}
    end

    local active = {}
    local warned = {}

    for _, flag in ipairs(checkResult.flags) do
        if type(flag) == "table"
            and type(flag.text) == "string"
            and flag.text ~= ""
        then
            active[flag.text] = true

            if ns._guardianSeen[flag.text] ~= true then
                warned[#warned + 1] = flag.text

                if type(warnFn) == "function" then
                    pcall(warnFn, flag.text)
                end
            end
        end
    end

    ns._guardianSeen = active

    return warned
end
