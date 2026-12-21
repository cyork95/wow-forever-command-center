local _, ns = ...

-- Variant registration against Core's platform (WP1). Runs once at load,
-- after Core, per RequiredDeps. Anything missing or rejected selects the
-- 1.0 interim UX permanently: checks, verdict, /dhc check, chat-print.
-- Never errors, never nags.
function ns:TryRegisterVariant()
    self.registered = false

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

    local ok, accepted = pcall(core.RegisterVariant, core, {
        id = self.HARDCORE_TAB_ID or "hardcore",
        label = "Hardcore",
        order = 2,
        icon = self.ART_EMBLEM,
        buildPage = function(page)
            self:BuildTabPage(page)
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
    })

    self.registered = ok and accepted == true
    return self.registered
end
