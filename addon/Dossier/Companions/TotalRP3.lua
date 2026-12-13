local _, ns = ...

local U = ns.utils

-- Reads the exporting character's Total RP 3 profile. TRP3_Characters maps a
-- character name to a profile ID, and TRP3_Profiles holds the profiles by
-- ID (both are TRP3 SavedVariables; see its .toc). Character with no
-- linked profile means no section.
--
-- NOTE: 2.3.0 read TRP3_Register.profiles instead, which is TRP3's runtime
-- aggregation rather than the saved store, so a linked profile could be
-- missed entirely (the section silently stayed out of the export). 2.3.2
-- reads the saved TRP3_Profiles table first and only falls back to
-- TRP3_Register.profiles when the saved store is absent. Field extraction
-- stays tolerant: this reader walks candidate fields and only prints plain
-- strings it actually finds, with a length cap. If TRP3 changes shape,
-- the section says it could not be read instead of guessing.
local ABOUT_CHAR_LIMIT = 800
local SECTION_CHAR_LIMIT = 2000

-- Candidate keys only; nothing is printed unless the value is a string.
local NAME_KEYS = { "name", "firstName", "lastName", "fullName", "characterName", "title", "fullTitle", "profileName" }
local GLANCE_KEYS = { "atAGlance", "glance", "ataglance", "peek" }
local ABOUT_KEYS = { "about", "description", "history", "background" }
local CURRENT_KEYS = { "currently", "currentlyOOC", "ooc", "status" }

local function FindString(profile, keys)
    if type(profile) ~= "table" then
        return nil
    end

    for _, key in ipairs(keys) do
        local value = profile[key]

        if U.IsNonEmptyString(value) then
            return value
        end
    end

    for _, value in pairs(profile) do
        if type(value) == "table" then
            local found = FindString(value, keys)

            if found ~= nil then
                return found
            end
        end
    end

    return nil
end

local function Cap(text, limit)
    if not U.IsNonEmptyString(text) then
        return nil
    end

    if #text > limit then
        return string.sub(text, 1, limit) .. "..."
    end

    return text
end

local function ProfilesTable()
    local saved = _G and _G.TRP3_Profiles

    if type(saved) == "table" then
        return saved
    end

    local register = _G and _G.TRP3_Register

    if type(register) == "table" and type(register.profiles) == "table" then
        return register.profiles
    end

    return nil
end

local function LinkedProfileID(H)
    local characters = _G and _G.TRP3_Characters

    if type(characters) ~= "table" then
        return nil
    end

    local key = H.FindCharacterKey(characters)

    if key == nil then
        return nil
    end

    local link = characters[key]

    if U.IsNonEmptyString(link) then
        return link
    end

    if type(link) == "table" then
        if U.IsNonEmptyString(link.profileID) then
            return link.profileID
        end

        if U.IsNonEmptyString(link.profile) then
            return link.profile
        end
    end

    return nil
end

local function ReadProfile(H)
    local profiles = ProfilesTable()

    if not profiles then
        return nil
    end

    local profileID = LinkedProfileID(H)

    if profileID == nil then
        return nil
    end

    local profile = profiles[profileID]

    if type(profile) ~= "table" then
        return nil
    end

    local fields = {}
    local used = 0

    local function Take(label, value, limit)
        if not U.IsNonEmptyString(value) then
            return
        end

        local remaining = SECTION_CHAR_LIMIT - used

        if remaining <= 0 then
            return
        end

        local capped = Cap(value, math.min(limit, remaining))

        if capped ~= nil then
            table.insert(fields, { label = label, text = capped })
            used = used + #capped
        end
    end

    Take("Name", FindString(profile, NAME_KEYS), 200)
    Take("Title", FindString(profile, { "title", "fullTitle" }), 200)
    Take("At a glance", FindString(profile, GLANCE_KEYS), 400)
    Take("About", FindString(profile, ABOUT_KEYS), ABOUT_CHAR_LIMIT)
    Take("Currently", FindString(profile, CURRENT_KEYS), 400)

    if #fields == 0 then
        return nil
    end

    return {
        fields = fields,
        truncated = used >= SECTION_CHAR_LIMIT,
    }
end

ns.Companions:Register({
    id = "totalrp3",
    title = "Total RP 3",
    addons = { "totalRP3", "totalRP3_Data" },
    adds = "This character's linked Total RP 3 profile, capped, as its own export section. No linked profile means no section.",

    ReadProfile = function(_, H)
        return ReadProfile(H)
    end,

    Collect = function(_, H)
        if ReadProfile(H) then
            return { "Roleplay profile linked for this character." }
        end

        return {}
    end,
})
