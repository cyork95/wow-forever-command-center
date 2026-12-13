local _, ns = ...

local C = ns.constants

local RoleplayProfile = {}

-- The exporting character's linked Total RP 3 profile, capped. Gated on
-- the Other-addons feature switch and the per-addon Total RP 3 switch,
-- like the Questie journey: with either off, TRP3 not loaded, or no
-- profile linked for this character, this collects nothing and the
-- section stays out of the export entirely.
function RoleplayProfile:Collect()
    local companions = ns.Companions
    local data = nil

    if companions
        and type(companions.IsEnabled) == "function"
        and companions:IsEnabled("totalrp3")
    then
        data = companions:Read("totalrp3", "ReadProfile")
    end

    local fields = {}
    local truncated = false

    if type(data) == "table" then
        if type(data.fields) == "table" then
            fields = data.fields
        end

        truncated = data.truncated == true
    end

    return {
        key = C.SECTIONS.ROLEPLAY_PROFILE,
        title = C.SECTION_LABELS[C.SECTIONS.ROLEPLAY_PROFILE],
        companionTitle = "Total RP 3",
        companionActive = #fields > 0,
        fields = fields,
        truncated = truncated,
    }
end

ns.Data = ns.Data or {}
ns.Data.RoleplayProfile = RoleplayProfile
ns:RegisterModule("Data.RoleplayProfile", RoleplayProfile)
