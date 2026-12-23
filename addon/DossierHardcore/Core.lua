local addonName, ns = ...

ns.VERSION = "2.2.0"
ns.QUESTION = "Am I in a good state to keep going with Hardcore, or do I need to fix something?"
ns.disabled = false
ns.registered = false

_G.DossierHardcore = ns

local function ChatPrint(text)
    if DEFAULT_CHAT_FRAME
        and type(DEFAULT_CHAT_FRAME.AddMessage) == "function"
    then
        pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, tostring(text))
    end
end

local function DossierIsReady()
    return type(_G.Dossier) == "table"
        and type(_G.Dossier.GetModule) == "function"
end

local function EnsureState()
    if type(DossierHardcoreDB) ~= "table" then
        DossierHardcoreDB = {}
    end

    if type(DossierHardcoreDBChar) ~= "table" then
        DossierHardcoreDBChar = {}
    end

    return DossierHardcoreDB, DossierHardcoreDBChar
end

function ns:IsEnabled()
    return not self.disabled and DossierIsReady()
end

local function ShowExport(text, title)
    local frame = _G.Dossier
        and _G.Dossier.UI
        and _G.Dossier.UI.ExportFrame

    if frame and type(frame.ShowText) == "function" then
        local ok = pcall(frame.ShowText, frame, text, title)
        if ok then
            return true
        end
    end

    return false
end

function ns:RunCheck(levelOverride)
    if not self:IsEnabled() then
        ChatPrint("Dossier Hardcore is disabled: Dossier is not loaded.")
        return nil
    end

    local inputs, reason = ns.CollectInputs(levelOverride)

    if not inputs then
        ChatPrint("Dossier Hardcore could not run the check: " .. tostring(reason or "unknown reason"))
        return nil
    end

    local result = ns.Evaluate(inputs)
    local _, dbChar = EnsureState()
    dbChar.lastResult = result
    dbChar.lastInputs = inputs
    dbChar.lastRunAt = inputs.timestamp
    return result, inputs
end

function ns:Report(result, inputs)
    if not result then
        return
    end

    if result.verdict == "READY" then
        ChatPrint("Dossier Hardcore: READY — " .. ns.QUESTION)
        return
    end

    ChatPrint("Dossier Hardcore: FIX BEFORE CONTINUING")
    for _, flag in ipairs(result.flags) do
        ChatPrint("- " .. tostring(flag.text))
    end
end

function ns:ShowExportFor(result, inputs)
    if not result or not inputs then
        return false
    end

    local text = ns.BuildExport(result, inputs)
    local title = "Dossier Hardcore " .. tostring(ns.VERSION or "?")
    return ShowExport(text, title)
end

function ns:ShowPromptText(text, title)
    if type(text) ~= "string" or text == "" then
        return false
    end

    return ShowExport(text, title or "Dossier Hardcore prompt")
end

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown()
end

local function OnLevelUp(newLevel)
    local result, inputs = ns:RunCheck(newLevel)

    if not result then
        return
    end

    if result.verdict == "READY" then
        return
    end

    if ns.registered and not InCombat() then
        ns:RenderActiveTab()
        if ns:OpenHardcoreTab() then
            return
        end
    end

    ns:Report(result, inputs)
end

ns.Say = ChatPrint

local function PrintHelp()
    ChatPrint("Dossier Hardcore " .. tostring(ns.VERSION or "?") .. ": " .. ns.QUESTION)
    ChatPrint("/dhc check — run the survival check now and show the answer")
    ChatPrint("/dhc selftest — per-feature counts, FAILED on impossible states")
    ChatPrint("/dhc help — this help")
end

local function HandleSlash(message)
    local argument = string.lower(string.gsub(tostring(message or ""), "^%s*(.-)%s*$", "%1"))

    if argument == "selftest" then
        if type(ns.RunSelftest) == "function" then
            local ok, lines, failed = pcall(ns.RunSelftest)

            if ok and type(lines) == "table" then
                for _, line in ipairs(lines) do
                    ChatPrint(tostring(line))
                end

                if tonumber(failed) ~= 0 then
                    ChatPrint("Dossier Hardcore selftest: " .. tostring(failed) .. " FAILED")
                end

                return
            end
        end

        ChatPrint("Dossier Hardcore selftest is unavailable.")
    elseif argument == "check" or argument == "" then
        local result, inputs = ns:RunCheck()

        if result then
            if not ns:ShowExportFor(result, inputs) then
                ns:Report(result, inputs)
            end
        end
    else
        PrintHelp()
    end
end

function ns:Initialize()
    if not DossierIsReady() then
        self.disabled = true
        ChatPrint("Dossier Hardcore is disabled: it needs Dossier to run.")
        return
    end

    self.disabled = false
    EnsureState()

    if type(self.TryRegisterVariant) == "function" then
        self:TryRegisterVariant()
    end

    if type(SlashCmdList) == "table" then
        SLASH_DHARDCORE1 = "/dhc"
        SLASH_DHARDCORE2 = "/dossierhardcore"
        SlashCmdList["DHARDCORE"] = HandleSlash
    end

    if type(CreateFrame) == "function" then
        local frame = CreateFrame("Frame")
        if frame then
            if type(frame.RegisterEvent) == "function" then
                pcall(frame.RegisterEvent, frame, "PLAYER_LEVEL_UP")
            end
            if type(frame.SetScript) == "function" then
                pcall(frame.SetScript, frame, "OnEvent", function(_, event, arg1)
                    if event == "PLAYER_LEVEL_UP" then
                        OnLevelUp(arg1)
                    end
                end)
            end
        end
    end
end

ns:Initialize()
