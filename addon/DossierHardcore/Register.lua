local _, ns = ...

-- Variant registration against Core's platform (WP1, sections in 2.2).
-- Runs once at load, after Core, per RequiredDeps. Anything missing or
-- rejected selects the 1.0 interim UX permanently: checks, verdict,
-- /dhc check, chat-print. Never errors, never nags.
--
-- API 2 (Core 5.1.0, PLATFORM_API 2) carries rail sections: group
-- CHECK holds Survival Check; group SURVIVAL holds Records, Survival
-- Guide, Prompt Builder. The entries follow the platform spec exactly
-- (id, title, buildPage; no per-section icon exists, so icon stays
-- nil and Core's row default applies). The bare tab still builds the
-- Survival Check page, so opening the tab lands on Check by default.
-- Below API 2 the spec registers no sections and the tab builds the
-- legacy single page with the in-page section list, exactly as 2.1.2
-- ships it. The feature is checked, never assumed.
function ns:TryRegisterVariant()
    self.registered = false
    self.registeredSections = false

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

    local useSections = core.PLATFORM_API >= 2
        and type(core.GetVariantSections) == "function"
        and type(self.BuildCheckPage) == "function"
        and type(self.BuildRecordsPage) == "function"
        and type(self.BuildGuidePage) == "function"
        and type(self.BuildBuilderPage) == "function"

    local function sectionPage(sectionId)
        return function(page)
            if sectionId == "records" then
                self:BuildRecordsPage(page)
            elseif sectionId == "guide" then
                self:BuildGuidePage(page)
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
        spec.sections = {
            { title = "Check", entries = {
                { id = "check", title = "Survival Check",
                    buildPage = sectionPage("check") },
            } },
            { title = "Survival", entries = {
                { id = "records", title = "Records",
                    buildPage = sectionPage("records") },
                { id = "guide", title = "Survival Guide",
                    buildPage = sectionPage("guide") },
                { id = "builder", title = "Prompt Builder",
                    buildPage = sectionPage("builder") },
            } },
        }
    end

    local ok, accepted = pcall(core.RegisterVariant, core, spec)

    self.registered = ok and accepted == true
    self.registeredSections = self.registered and useSections == true
    return self.registered
end
