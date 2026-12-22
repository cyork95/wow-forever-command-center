-- Dossier Hardcore check fixtures. Drives the pure check logic
-- (NS.Evaluate) and the export builder with canned inputs.
HARNESS_FAILED = 0

local passed = 0

local function say(ok, message)
    if ok then
        passed = passed + 1
        print("ok - " .. message)
    else
        HARNESS_FAILED = HARNESS_FAILED + 1
        print("FAIL - " .. message)
    end
end

local SLOT_LABELS = {
    "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard",
    "Wrist", "Hands", "Waist", "Legs", "Feet", "Finger 1", "Finger 2",
    "Trinket 1", "Trinket 2", "Main Hand", "Off Hand",
}

local function goodItem(ilvl)
    return { itemLevel = ilvl, equipLoc = "INVTYPE_WEAPON", durabilityCurrent = 100, durabilityMax = 100 }
end

local function gearFixture(ilvl, overrides)
    overrides = overrides or {}
    local slots = {}
    for _, label in ipairs(SLOT_LABELS) do
        local slot = { label = label, item = nil }
        if label ~= "Shirt" and label ~= "Tabard" then
            slot.item = goodItem(ilvl)
        end
        if overrides[label] ~= nil then
            if overrides[label] == false then
                slot.item = nil
            else
                slot.item = overrides[label]
            end
        end
        slots[#slots + 1] = slot
    end
    return slots
end

local function bagsFixture(potion, bandage, food, water)
    return { [929] = potion, [1251] = bandage, [4540] = food, [15954] = water }
end

local function baseInputs(overrides)
    local inputs = {
        name = "Hardcorin",
        realm = "Forever",
        level = 24,
        class = "Hunter",
        timestamp = "2026-12-21 12:00",
        gearSlots = gearFixture(22),
        zone = "Redridge Mountains",
        bags = bagsFixture(5, 8, 10, 6),
        unspent = 0,
    }
    if overrides ~= nil then
        for key, value in pairs(overrides) do
            inputs[key] = value
        end
    end
    return inputs
end

local function flagText(result)
    local out = {}
    for _, flag in ipairs(result.flags) do
        out[#out + 1] = flag.text
    end
    return table.concat(out, " | ")
end

-- 1. All good: READY, no flags.
do
    local result = NS.Evaluate(baseInputs())
    say(result.verdict == "READY", "all-good character is READY")
    say(#result.flags == 0, "all-good character raises no flags")
end

-- 2. Undergeared: average lag plus worst slot, worst first.
do
    local slots = gearFixture(15, { Feet = false })
    local result = NS.Evaluate(baseInputs({ level = 30, gearSlots = slots }))
    say(result.verdict == "FIX BEFORE CONTINUING", "undergeared character must fix")
    say(#result.flags >= 2, "undergeared raises average and worst-slot flags")
    say(string.find(result.flags[1].text, "Feet is empty", 1, true) ~= nil,
        "worst flag first: the empty slot leads")
end

-- 3. Too low for the zone.
do
    local slots = gearFixture(19)
    local result = NS.Evaluate(baseInputs({
        level = 20, gearSlots = slots, zone = "Stranglethorn Vale",
    }))
    say(result.verdict == "FIX BEFORE CONTINUING", "too-low character must fix")
    say(string.find(flagText(result), "below the minimum", 1, true) ~= nil,
        "low zone flags below-minimum")
end

-- 4. Empty bags: all four consumable flags for a mana class.
do
    local result = NS.Evaluate(baseInputs({
        class = "Shaman", bags = bagsFixture(0, 2, 3, 0),
    }))
    say(result.verdict == "FIX BEFORE CONTINUING", "empty bags must fix")
    local text = flagText(result)
    say(string.find(text, "Health potions: 0", 1, true) ~= nil, "empty bags flag potions")
    say(string.find(text, "Bandages: 2", 1, true) ~= nil, "empty bags flag bandages")
    say(string.find(text, "Food: 3", 1, true) ~= nil, "empty bags flag food")
    say(string.find(text, "Water/drink: 0", 1, true) ~= nil, "empty bags flag water")
end

-- 5. Unspent talent points flag; unreadable means no verdict, never a flag.
do
    local flagged = NS.Evaluate(baseInputs({ unspent = 3 }))
    say(flagged.verdict == "FIX BEFORE CONTINUING", "banked points must fix")
    say(string.find(flagText(flagged), "Unspent talent points: 3", 1, true) ~= nil,
        "unspent count is named")
    local unknownInputs = baseInputs()
    unknownInputs.unspent = nil
    local unknown = NS.Evaluate(unknownInputs)
    local text = flagText(unknown)
    say(string.find(text, "Unspent", 1, true) == nil, "unreadable points raise no flag")
    say(unknown.details.talentNote ~= nil, "unreadable points record a note")
end

-- 6. Broken item leads in stronger wording; worn gear also flags.
do
    local slots = gearFixture(22, {
        ["Main Hand"] = { itemLevel = 22, equipLoc = "INVTYPE_WEAPON", durabilityCurrent = 0, durabilityMax = 100 },
        Feet = { itemLevel = 22, equipLoc = "INVTYPE_FEET", durabilityCurrent = 15, durabilityMax = 100 },
    })
    local result = NS.Evaluate(baseInputs({ gearSlots = slots }))
    say(result.verdict == "FIX BEFORE CONTINUING", "broken gear must fix")
    say(string.find(result.flags[1].text, "is broken (0 durability)", 1, true) ~= nil,
        "broken item leads in stronger wording")
    say(string.find(flagText(result), "Feet durability is at 15%", 1, true) ~= nil,
        "worn gear flags below 20%")
end

-- 7. Unknown zone: no verdict, never a guess.
do
    local result = NS.Evaluate(baseInputs({ zone = "The Twilight Zone" }))
    say(result.verdict == "READY", "unknown zone raises no zone flag")
    say(result.details.zoneNote ~= nil, "unknown zone records a note")
end

-- 8. Thin margin at the bottom of a range flags.
do
    local result = NS.Evaluate(baseInputs({ level = 16, gearSlots = gearFixture(15) }))
    say(string.find(flagText(result), "thin", 1, true) ~= nil, "thin zone margin flags")
end

-- 9. Water is for mana classes only.
do
    local result = NS.Evaluate(baseInputs({ class = "Warrior", bags = bagsFixture(5, 8, 10, 0) }))
    say(string.find(flagText(result), "Water", 1, true) == nil, "warrior with no water raises no flag")
    say(result.details.waterSkipped ~= nil, "skipped water records why")
end

-- 10. Two-hander means no off hand to fill; shirt and tabard never count.
do
    local slots = gearFixture(22, {
        ["Main Hand"] = { itemLevel = 22, equipLoc = "INVTYPE_2HWEAPON", durabilityCurrent = 100, durabilityMax = 100 },
        ["Off Hand"] = false,
    })
    local result = NS.Evaluate(baseInputs({ gearSlots = slots }))
    say(string.find(flagText(result), "Off Hand", 1, true) == nil,
        "empty off hand with a two-hander raises no flag")
    say(result.details.gearCountedSlots == 15, "shirt, tabard, and 2H off hand stay out of the average")
end

-- 11. Capitals pass.
do
    local result = NS.Evaluate(baseInputs({ level = 5, gearSlots = gearFixture(5), zone = "Stormwind City" }))
    say(string.find(flagText(result), "expects level", 1, true) == nil, "capitals pass without a range check")
end

-- 12. Export carries the question and the verdict verbatim.
do
    local good = NS.Evaluate(baseInputs())
    local goodText = NS.BuildExport(good, baseInputs())
    say(string.find(goodText, NS.QUESTION, 1, true) ~= nil, "export prints the question verbatim")
    say(string.find(goodText, "Verdict: READY", 1, true) ~= nil, "clean export prints Verdict: READY")
    local bad = NS.Evaluate(baseInputs({ unspent = 2 }))
    local badText = NS.BuildExport(bad, baseInputs({ unspent = 2 }))
    say(string.find(badText, "Verdict: FIX BEFORE CONTINUING", 1, true) ~= nil,
        "flagged export prints Verdict: FIX BEFORE CONTINUING")
    say(string.find(badText, "Unspent talent points: 2", 1, true) ~= nil,
        "flagged export carries the flag list")
    say(string.find(badText, "== Gear ==", 1, true) ~= nil
        and string.find(badText, "== Durability ==", 1, true) ~= nil,
        "export carries one evidence section per check")
end

-- 13. Without Dossier loaded the addon disables cleanly.
do
    say(NS:IsEnabled() == false, "hardcore disables cleanly with no Dossier global")
    local inputs, reason = NS.CollectInputs()
    say(inputs == nil and reason ~= nil, "collection refuses without Dossier: " .. tostring(reason))
    say(SlashCmdList["DHARDCORE"] == nil, "no slash registered while disabled")
end

-- 14+. Variant registration through Core's platform (fake Core).
local registeredSpec = nil
local registerCalls = 0
local exportShown = nil
local tabShown = nil
local createdButtons = {}

local function stubWidget(extra)
    local w = extra or {}
    w.SetText = function(self, v)
        self._text = v
    end
    w.GetText = function(self)
        return self._text
    end
    w.SetPoint = function(self, point, relativeTo, relativePoint, x, y)
        self._points = self._points or {}
        self._points[#self._points + 1] = point
    end
    w.SetWordWrap = function()
    end
    w.SetFontObject = function()
    end
    w.SetHeight = function(self, h)
        self._h = h
    end
    w.SetSize = function()
    end
    w.Hide = function(self)
        self._hidden = true
    end
    w.Show = function(self)
        self._hidden = false
    end
    w.HookScript = function(self, ev, fn)
        self._hooks = self._hooks or {}
        self._hooks[ev] = fn
    end
    w.IsVisible = function()
        return true
    end
    return w
end

local fakeTheme = {
    CreateText = function(parent, template, color)
        local w = stubWidget()
        w.IsObjectType = function(self, objectType)
            return objectType == "FontString"
        end
        return w
    end,
    CreateButton = function(parent, label, width, height, style, handler)
        local b = stubWidget({ _label = label, _handler = handler, _width = width })
        b.IsObjectType = function(self, objectType)
            return objectType == "Button"
        end
        b.Click = function(self)
            self._handler()
        end
        createdButtons[#createdButtons + 1] = b
        return b
    end,
    TryLoadTexture = function(parent, path, width, height)
        local t = stubWidget({ _path = path })
        t.SetTexture = function()
        end
        return t
    end,
}

local fakeSlots = {
    { slot = "Head", item = { itemLevel = 22, equipLoc = "INVTYPE_HEAD", durabilityCurrent = 100, durabilityMax = 100 } },
    { slot = "Chest", item = { itemLevel = 22, equipLoc = "INVTYPE_CHEST", durabilityCurrent = 100, durabilityMax = 100 } },
    { slot = "Main Hand", item = { itemLevel = 22, equipLoc = "INVTYPE_WEAPON", durabilityCurrent = 100, durabilityMax = 100 } },
}

local fakeDossier = {
    PLATFORM_API = 1,
    RegisterVariant = function(self, spec)
        registerCalls = registerCalls + 1
        if registerCalls > 1 then
            return false
        end
        registeredSpec = spec
        return true
    end,
    GetModule = function(self, name)
        if name == "Data.Equipment" then
            return { Collect = function()
                return { slots = fakeSlots }
            end }
        end
        if name == "Data.Bags" then
            return { Collect = function()
                return { sections = { { items = {
                    { itemID = 929, count = 5 },
                    { itemID = 1251, count = 8 },
                    { itemID = 4540, count = 10 },
                    { itemID = 15954, count = 6 },
                } } } }
            end }
        end
        if name == "Data.CharacterStats" then
            return { Identity = function()
                return { name = "Hardcorin", realm = "Forever", level = 24, class = "Hunter" }
            end }
        end
        return nil
    end,
    UI = {
        Theme = fakeTheme,
        MainFrame = {
            ShowTab = function(_, tabId)
                tabShown = tabId
            end,
        },
        ExportFrame = {
            ShowText = function(_, text, title)
                exportShown = { text = text, title = title }
                return true
            end,
        },
    },
}

_G.Dossier = fakeDossier
NS:Initialize()

-- 14. Guard present: registration carries the spec.
say(NS.registered == true, "platform present selects the tab path")
say(registeredSpec ~= nil, "registration reached Core")
say(registeredSpec.id == "hardcore", "spec id is hardcore")
say(registeredSpec.label == "Hardcore", "spec label is rail-short")
say(registeredSpec.order == 2, "spec takes the second family slot")
say(string.find(registeredSpec.icon, "emblem-hardcore.tga", 1, true) ~= nil,
    "spec icon is the addon emblem texture")
say(type(registeredSpec.buildPage) == "function", "spec carries the page builder")
say(type(registeredSpec.buildSettings) == "function", "spec carries the settings builder")
say(type(registeredSpec.homeCard) == "table"
    and type(registeredSpec.homeCard.route) == "function", "spec carries the home card")
say(type(registeredSpec.onSlash) == "function", "spec carries the slash handler")

-- 15. Tab page model: question, verdict, five rows from a fixture run.
local fakePage = stubWidget()
registeredSpec.buildPage(fakePage)
local ui = fakePage.HardcoreUI
say(ui ~= nil, "page builder stores its widgets")
say(ui.question ~= nil and ui.question._text == NS.QUESTION, "question prints verbatim")

DossierHardcoreDBChar.lastResult = NS.Evaluate(baseInputs())
NS:RenderTabPage(fakePage)
say(ui.verdict._text == "Verdict: READY", "clean run renders READY")
local rowText = ""
for _, id in ipairs({ "gear", "zone", "consumables", "talents", "durability" }) do
    rowText = rowText .. tostring(ui.rows[id]._text) .. "\n"
end
say(string.find(rowText, "Pass:", 1, true) ~= nil, "clean rows read Pass")
say(string.find(rowText, "FLAGGED:", 1, true) == nil, "clean rows raise no flag")

local badInputs = baseInputs({ unspent = 3 })
DossierHardcoreDBChar.lastResult = NS.Evaluate(badInputs)
NS:RenderTabPage(fakePage)
say(ui.verdict._text == "Verdict: FIX BEFORE CONTINUING", "flagged run renders FIX")
local flagged = tostring(ui.rows.talents._text)
say(string.find(flagged, "FLAGGED:", 1, true) ~= nil
    and string.find(flagged, "Unspent talent points: 3", 1, true) ~= nil,
    "talent row names the flag")

-- Empty state: no fake verdict.
DossierHardcoreDBChar.lastResult = nil
NS:RenderTabPage(fakePage)
say(string.find(tostring(ui.verdict._text), "No check has run yet", 1, true) ~= nil,
    "fresh character sees an honest empty state")

-- 1.0 saves (flags without check tags) render verdict plus a rerun note.
local legacy = NS.Evaluate(baseInputs({ unspent = 1 }))
for _, flag in ipairs(legacy.flags) do
    flag.check = nil
end
DossierHardcoreDBChar.lastResult = legacy
NS:RenderTabPage(fakePage)
say(ui.verdict._text == "Verdict: FIX BEFORE CONTINUING", "legacy save keeps its verdict")
say(string.find(tostring(ui.rows.gear._text), "1.0", 1, true) ~= nil,
    "legacy save asks for a fresh run instead of guessing rows")

-- 16. Run + Export buttons use the real paths.
say(#createdButtons == 2, "tab wires Run check and Export the answer")

-- 16b. The 1.1.1 button fix: fixed-size buttons take TOPLEFT only, so
-- they keep their CreateButton widths (140 / 160) instead of stretching
-- to the anchor's full width. Text rows still take both anchors.
do
    local runButton, exportButton = createdButtons[1], createdButtons[2]
    say(runButton ~= nil and #(runButton._points or {}) == 1
        and runButton._points[1] == "TOPLEFT",
        "Run check pins TOPLEFT only")
    say(exportButton ~= nil and #(exportButton._points or {}) == 1
        and exportButton._points[1] == "TOPLEFT",
        "Export the answer pins TOPLEFT only")
    say(runButton ~= nil and runButton._width == 140,
        "Run check keeps its 140 width")
    say(exportButton ~= nil and exportButton._width == 160,
        "Export the answer keeps its 160 width")
    say(ui.question ~= nil and #(ui.question._points or {}) == 2,
        "text rows still take both anchors")
end
createdButtons[1]:Click()
say(DossierHardcoreDBChar.lastResult ~= nil
    and DossierHardcoreDBChar.lastResult.verdict == "READY",
    "Run check runs the fixture through Core's collectors")
createdButtons[2]:Click()
say(exportShown ~= nil
    and string.find(exportShown.text, "Verdict: READY", 1, true) ~= nil,
    "Export the answer shows the verdict")
say(exportShown ~= nil and string.find(exportShown.title, "1.1.1", 1, true) ~= nil,
    "export window titles the 1.1.1 version")

-- 17. Settings builder renders without error and advances the cursor.
do
    local card = stubWidget()
    local nextY = registeredSpec.buildSettings(card, 600, -30)
    say(type(nextY) == "number" and nextY < -30, "settings builder advances the card cursor")
end

-- 18. onSlash + home route.
exportShown = nil
tabShown = nil
say(registeredSpec.onSlash("check") == true, "slash check is consumed")
say(exportShown ~= nil, "slash check shows the export")
exportShown = nil
tabShown = nil
say(registeredSpec.onSlash("") == true, "bare variant arg is consumed")
say(tabShown == "hardcore", "bare variant arg opens the Hardcore tab")
exportShown = nil
tabShown = nil
registeredSpec.homeCard.route()
say(tabShown == "hardcore", "home card routes to the Hardcore tab")
say(exportShown ~= nil, "home card runs and shows the check")

-- 19. Guard absent: no PLATFORM_API means the 1.0 path, never RegisterVariant.
do
    local callsBefore = registerCalls
    _G.Dossier = {}
    say(NS:TryRegisterVariant() == false, "old Core selects the 1.0 fallback")
    say(NS.registered == false, "failed registration leaves the 1.0 path")
    say(registerCalls == callsBefore, "absent platform never reaches RegisterVariant")
    _G.Dossier = { PLATFORM_API = 1 }
    say(NS:TryRegisterVariant() == false, "missing RegisterVariant falls back cleanly")
    _G.Dossier = fakeDossier
    say(NS:TryRegisterVariant() == false, "duplicate registration falls back to 1.0 UX")
    say(NS.registered == false, "duplicate keeps the interim UX")
end

print("passed: " .. tostring(passed))
