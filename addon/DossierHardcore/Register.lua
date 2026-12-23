local _, ns = ...

-- Variant registration against Core's platform (WP1, sections in 2.2).
-- Runs once at load, after Core, per RequiredDeps. Anything missing or
-- rejected selects the 1.0 interim UX permanently: checks, verdict,
-- /dhc check, chat-print. Never errors, never nags.
--
-- API 2 (Core 5.1.0, PLATFORM_API 2) carries rail sections: group
-- CHECK holds Survival Check; group SURVIVAL holds Records and Prompt
-- Builder. Each entry carries one stock client icon (Interface\\Icons)
-- that Core's rail renders; the tab-level icon stays the emblem. The
-- entries follow the platform spec exactly (id, title, buildPage).
-- The bare tab still builds the Survival Check page, so opening the
-- tab lands on Check by default.
-- Below API 2 the spec registers no sections and the tab builds the
-- legacy single page with the in-page section list, exactly as 2.1.2
-- ships it. The feature is checked, never assumed.
function ns:TryRegisterVariant()
    self.registered = false
    self.registeredSections = false
    self.registeredSectionIcons = nil

    local core = _G.Dossier
    if type(core) ~= "table" then
        return false
    end

    if type(core.PLATFORM_API) ~= "number" or core.PLATFORM_API < 1 then
        return false
    end

    if type(core.RegisterVariant) ~= "function" then
        return false
    end

    -- 2.3: the Guide section no longer registers; BuildGuidePage
    -- stays for the legacy stacked page, which keeps its guide panel.
    local useSections = core.PLATFORM_API >= 2
        and type(core.GetVariantSections) == "function"
        and type(self.BuildCheckPage) == "function"
        and type(self.BuildRecordsPage) == "function"
        and type(self.BuildBuilderPage) == "function"

    local function sectionPage(sectionId)
        return function(page)
            if sectionId == "records" then
                self:BuildRecordsPage(page)
            elseif sectionId == "builder" then
                self:BuildBuilderPage(page)
            else
                self:BuildCheckPage(page)
            end
        end
    end

    local spec = {
        id = self.HARDCORE_TAB_ID or "hardcore",
        label = "Hardcore",
        order = 2,
        icon = self.ART_EMBLEM,
        buildPage = function(page)
            if useSections then
                self:BuildCheckPage(page)
            else
                self:BuildTabPage(page)
            end
        end,
        buildSettings = function(card, width, localY)
            return self:BuildTabSettings(card, width, localY)
        end,
        homeCard = {
            label = "Run the Hardcore survival check",
            route = function()
                self:HomeRoute()
            end,
        },
        onSlash = function(args)
            return self:OnVariantSlash(args)
        end,
    }

    if useSections then
        -- 2.3: one real stock icon per section. These are the client's
        -- own textures (the same files Core's rail renders today), not
        -- the addon's Textures folder; Core's rail builder renders
        -- them, so no Hardcore page or widget changes with them.
        spec.sections = {
            { title = "Check", entries = {
                -- 2.3.1 (H4): the sword reads as readiness at small
                -- size; the question mark read as Help's red "?".
                -- From Core's proven-rendered icon pool, like every
                -- other rail icon here. The letter chip survives only
                -- as Core's load-failure fallback (unchanged path).
                { id = "check", title = "Survival Check",
                    icon = "Interface\\Icons\\INV_Sword_01",
                    buildPage = sectionPage("check") },
            } },
            { title = "Survival", entries = {
                { id = "records", title = "Records",
                    icon = "Interface\\Icons\\INV_Misc_Book_09",
                    buildPage = sectionPage("records") },
                { id = "builder", title = "Prompt Builder",
                    icon = "Interface\\Icons\\INV_Misc_Note_01",
                    buildPage = sectionPage("builder") },
            } },
        }

        -- The registered rail icons, kept where the selftest can quote
        -- them: the spec table itself belongs to Core after RegisterVariant.
        local icons = {}
        for _, group in ipairs(spec.sections) do
            for _, entry in ipairs(type(group) == "table" and group.entries or {}) do
                if type(entry) == "table" and type(entry.id) == "string" then
                    icons[entry.id] = entry.icon
                end
            end
        end
        self.registeredSectionIcons = icons
    end

    local ok, accepted = pcall(core.RegisterVariant, core, spec)

    self.registered = ok and accepted == true
    self.registeredSections = self.registered and useSections == true
    return self.registered
end
