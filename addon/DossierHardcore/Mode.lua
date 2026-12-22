local _, ns = ...

-- Hardcore-mode gate (Step 0.1). Core's character data reports name,
-- realm, faction, level, class, and race - no mode flag anywhere - and
-- pre-launch (Hardcore mode launches Feb 4, 2027) nothing
-- client-readable distinguishes a hardcore character. So the gate is
-- explicit per character until the launch signal lands, and every
-- consumer treats "unknown" as closed, never as hardcore.
local function AccountState()
    if type(DossierHardcoreDB) ~= "table" then
        DossierHardcoreDB = {}
    end

    return DossierHardcoreDB
end

local function CharState()
    if type(DossierHardcoreDBChar) ~= "table" then
        DossierHardcoreDBChar = {}
    end

    return DossierHardcoreDBChar
end

-- Reserved: the Feb 4 launch signal. NOTHING is wired here today because
-- nothing is readable today (Step 0.1). Post-launch, add each proven
-- signal (e.g. a buff name or title the server marks hardcore
-- characters with) and return true only from a client-observed source.
-- Never inferred, never guessed.
function ns.DetectHardcoreSignal()
    return nil
end

-- The gate: this character counts as hardcore when the player marked it
-- or a launch signal is observed. Unknown is closed.
function ns:IsHardcoreMode()
    if CharState().hardcore == true then
        return true
    end

    return ns.DetectHardcoreSignal() == true
end

function ns:SetHardcoreFlag(value)
    CharState().hardcore = value == true
    return CharState().hardcore
end

-- Honest one-line mode text for prompts and exports. Never "unknown"
-- for data something else has, and never a guess about launch state.
function ns.HardcoreModeText()
    if ns.DetectHardcoreSignal() == true then
        return "Hardcore (launch signal observed)"
    end

    if CharState().hardcore == true then
        return "Hardcore (marked for this character, pre-launch)"
    end

    return "Unreadable - Hardcore mode launches Feb 4, 2027, and this character is not marked"
end

ns.ModeAccountState = AccountState
ns.ModeCharState = CharState
