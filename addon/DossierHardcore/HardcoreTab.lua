local _, ns = ...

-- Hardcore tab page, settings section, and variant routes (WP2/WP3).
-- All Core UI factories resolve at call time through Dossier's exposed
-- Theme and MainFrame tables; every call is guarded, so a missing piece
-- degrades to a plainer page, never an error.
ns.HARDCORE_TAB_ID = "hardcore"

local NAV_WIDTH = 156

-- Section navigation (HC2): Hardcore stays a single tab on the host rail
-- and gets its own section list inside the page, styled like Core's rail
-- groups (uppercase toggle headers, indented rows, one section visible
-- at a time). Three sections in two groups; the platform is untouched.
-- Records holds all six bands (Fallen, Deathlog, The Deadliest,
-- close calls, Long Life, ledger).
-- The Guide section is withdrawn (2.3): its text lives in the Prompt
-- Builder and the legacy stacked page keeps its guide panel, so the
-- legacy list still names all four panels.
ns.HARDCORE_SECTION_ORDER = { "check", "records", "builder" }
ns.HARDCORE_LEGACY_ORDER = { "check", "records", "guide", "builder" }

ns.HARDCORE_SECTIONS = {
    check = { title = "Survival Check" },
    records = { title = "Records" },
    builder = { title = "Prompt Builder" },
}

ns.HARDCORE_SECTION_GROUPS = {
    { id = "check", title = "Check", sections = { "check" } },
    { id = "survival", title = "Survival", sections = { "records", "builder" } },
}

ns._hardcoreSection = ns._hardcoreSection or "check"
ns._hardcoreGroups = ns._hardcoreGroups or { check = true, survival = true }
ns.ART_EMBLEM = "Interface\\AddOns\\DossierHardcore\\Textures\\emblem-hardcore.tga"
ns.ART_WATERMARK = "Interface\\AddOns\\DossierHardcore\\Textures\\watermark-hardcore.tga"

ns.tabPages = ns.tabPages or {}

-- One row per check, in verdict order. Icon is a stock client texture
-- (Core renders the same pool, so every path resolves); chip is the
-- single-letter fallback drawn only when the texture fails to load.
local CHECK_ROWS = {
    { id = "gear", label = "Gear vs level", chip = "G", icon = "Interface\\Icons\\INV_Sword_01" },
    { id = "zone", label = "Zone vs level", chip = "Z", icon = "Interface\\Icons\\INV_Misc_Map_01" },
    { id = "consumables", label = "Consumables", chip = "C", icon = "Interface\\Icons\\INV_Misc_Coin_01" },
    { id = "talents", label = "Talent points", chip = "T", icon = "Interface\\Icons\\INV_Misc_Book_01" },
    { id = "durability", label = "Durability", chip = "D", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
    { id = "bags", label = "Bag space", chip = "B", icon = "Interface\\Icons\\INV_Misc_Bag_08" },
    { id = "hearth", label = "Hearthstone", chip = "H", icon = "Interface\\Icons\\INV_Misc_Rune_01" },
    { id = "ranged", label = "Ranged weapon", chip = "R", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
}

local function CoreTheme()
    local core = _G.Dossier
    if type(core) == "table" and type(core.UI) == "table" then
        return core.UI.Theme
    end
    return nil
end

local function LastRun()
    if type(DossierHardcoreDBChar) == "table" then
        return DossierHardcoreDBChar.lastResult
    end
    return nil
end

local function PassLine(check, details)
    details = details or {}
    if check == "gear" then
        return string.format("Average %.1f across %d slots; worst: %s.",
            tonumber(details.gearAverage) or 0,
            tonumber(details.gearCountedSlots) or 0,
            tostring(details.gearWorstSlot or "none"))
    elseif check == "zone" then
        if details.zoneNote ~= nil then
            return tostring(details.zoneNote)
        end
        return string.format("Zone: %s.", tostring(details.zone or "unknown"))
    elseif check == "consumables" then
        local counts = details.consumables or {}
        return string.format("Potions %d, bandages %d, food %d, water %d.",
            tonumber(counts.potion) or 0, tonumber(counts.bandage) or 0,
            tonumber(counts.food) or 0, tonumber(counts.water) or 0)
    elseif check == "talents" then
        if details.unspent == nil then
            return tostring(details.talentNote or "Unspent points unreadable.")
        end
        return string.format("Unspent points: %d.", details.unspent)
    elseif check == "durability" then
        if details.lowestDurabilitySlot ~= nil then
            return string.format("Lowest: %s at %d%%.",
                tostring(details.lowestDurabilitySlot),
                math.floor((tonumber(details.lowestDurabilityPct) or 0) * 100))
        end
        return "No durability-bearing gear found."
    elseif check == "bags" then
        if details.freeBagSlots ~= nil then
            return string.format("%d free bag slots.", tonumber(details.freeBagSlots) or 0)
        end
        return "Bag space unreadable."
    elseif check == "hearth" then
        if details.hearthstoneCooldownSec ~= nil
            and tonumber(details.hearthstoneCooldownSec) ~= nil
            and tonumber(details.hearthstoneCooldownSec) > 0
        then
            return "Cooldown still running."
        end
        return "Hearthstone ready."
    elseif check == "ranged" then
        if details.hasRanged == true then
            return "Ranged weapon equipped."
        end
        return tostring(details.rangedNote or "Ranged slot unreadable.")
    end
    return ""
end

-- Supplementary evidence for the designed report: only what the run
-- actually read. Checks with nothing beyond their reason return nil.
local function DetailLine(check, details)
    details = details or {}
    if check == "consumables" then
        local bits = {}
        for _, key in ipairs({ "petNote", "ammoNote", "shardNote", "hearthstoneNote" }) do
            if type(details[key]) == "string" and details[key] ~= "" then
                bits[#bits + 1] = details[key]
            end
        end
        if #bits > 0 then
            return table.concat(bits, " ")
        end
        return nil
    elseif check == "talents" then
        if details.unspent ~= nil and type(details.talentSource) == "string" then
            if details.talentSource == "client" then
                return "Count from the client API."
            elseif details.talentSource == "derived" then
                return "Count derived from level and spent trees."
            end
        end
        return nil
    end
    return nil
end

-- 2.3.2 (H2): the honest note for a check whose data route returned
-- unreadable, or nil when the check genuinely passed. Only the routes
-- that can come back unreadable are named: zone (no zone text, or no
-- range for it), talents (no unspent count), durability (no gear list
-- to read), bags (no bag sections), hearth (neither carried state
-- nor cooldown read), ranged (slotless runs scope the row out before
-- this; slotted runs pass with the optional note or report the
-- unreadable route). Gear and consumables always evaluate from
-- counted data, so they never return unreadable.
local function UnreadableReason(check, details)
    details = details or {}
    if check == "zone" then
        -- Both no-verdict notes end with "verdict." ("no zone
        -- verdict.", "no verdict."); genuine notes end with "pass."
        -- or "range.", so the suffix tells them apart exactly.
        local note = details.zoneNote
        if type(note) == "string" and string.sub(note, -8) == "verdict." then
            return note
        end
    elseif check == "talents" then
        if details.unspent == nil then
            return tostring(details.talentNote or "Unspent points unreadable.")
        end
    elseif check == "durability" then
        if type(details.durabilityNote) == "string" then
            return details.durabilityNote
        end
    elseif check == "bags" then
        if details.freeBagSlots == nil then
            return "Bag space unreadable."
        end
    elseif check == "hearth" then
        if details.hearthstoneNote == nil and details.hearthstoneCooldownSec == nil then
            return "Hearthstone unreadable - no hearth verdict."
        end
    elseif check == "ranged" then
        -- 2.3.5 (H3): slotless classes never reach here (RowModel
        -- skips them); a slot with nothing equipped is only unreadable
        -- for hunters and unanswerable clients. Other classes pass
        -- with the optional note.
        if details.rangedSlot == false then
            return nil
        end
        if details.hasRanged == true then
            return nil
        end
        if details.rangedSlot == true and details.rangedNote ~= nil
            and string.find(details.rangedNote, "optional loadout", 1, true) ~= nil
        then
            return nil
        end
        return tostring(details.rangedNote or "Ranged slot unreadable.")
    end
    return nil
end

local function RowModel(result)
    local rows = {}
    local legacy = false

    for _, flag in ipairs(result.flags or {}) do
        if flag.check == nil then
            legacy = true
            break
        end
    end

    if legacy then
        rows[#rows + 1] = {
            label = "Earlier save",
            state = "rerun",
            reason = "Saved by Hardcore 1.0 - run the check again for per-check rows.",
        }
        for _, flag in ipairs(result.flags or {}) do
            rows[#rows + 1] = { label = "Flag", state = "flag", reason = tostring(flag.text) }
        end
        return rows
    end

    local byCheck = {}
    for _, flag in ipairs(result.flags or {}) do
        if flag.check ~= nil then
            byCheck[flag.check] = byCheck[flag.check] or {}
            byCheck[flag.check][#byCheck[flag.check] + 1] = flag
        end
    end
    local byWarn = {}
    for _, warning in ipairs(result.warnings or {}) do
        if warning.check ~= nil then
            byWarn[warning.check] = byWarn[warning.check] or {}
            byWarn[warning.check][#byWarn[warning.check] + 1] = warning
        end
    end

    for _, row in ipairs(CHECK_ROWS) do
        -- 2.3.5 (H3): no ranged slot, no ranged row - absent, not
        -- "Not checked", and the verdict math (flags/warnings only)
        -- ignores it exactly like a pass.
        local scopedOut = row.id == "ranged" and result.details ~= nil
            and result.details.rangedSlot == false
        if not scopedOut then
            local flags = byCheck[row.id] or {}
            local warns = byWarn[row.id] or {}
            if #flags > 0 then
                rows[#rows + 1] = {
                    id = row.id,
                    label = row.label, state = "flag",
                    reason = tostring(flags[1].text),
                    details = DetailLine(row.id, result.details),
                }
            elseif #warns > 0 then
                rows[#rows + 1] = {
                    id = row.id,
                    label = row.label, state = "warn",
                    reason = tostring(warns[1].text),
                    details = DetailLine(row.id, result.details),
                }
            else
                -- 2.3.2 (H2): unreadable is its own state, never a
                -- pass. It carries no flag and no warning, so the
                -- verdict line ignores it exactly like a pass; only
                -- the row is honest.
                local unreadable = UnreadableReason(row.id, result.details)
                if unreadable ~= nil then
                    rows[#rows + 1] = {
                        id = row.id,
                        label = row.label, state = "unknown",
                        reason = unreadable,
                        details = nil,
                    }
                else
                    rows[#rows + 1] = {
                        id = row.id,
                        label = row.label, state = "pass",
                        reason = PassLine(row.id, result.details),
                        details = DetailLine(row.id, result.details),
                    }
                end
            end
        end
    end

    return rows
end

ns.RowModel = RowModel
-- 2.3.3 (H1): the row order for the template/fit proofs.
ns.CHECK_ROWS = CHECK_ROWS

local function SetText(widget, value)
    if widget ~= nil and type(widget.SetText) == "function" then
        pcall(widget.SetText, widget, value)
    end
end

local function PlaceBelow(widget, anchor, yGap)
    if widget ~= nil and type(widget.SetPoint) == "function" then
        pcall(widget.SetPoint, widget, "TOPLEFT", anchor, "BOTTOMLEFT", 0, yGap or -8)

        -- Buttons keep their CreateButton size: pinning TOPRIGHT as well
        -- would stretch a fixed-size button to the anchor's full width
        -- (Run check) and push the next button off the frame (Export).
        -- Text rows still take both anchors for full-width wrapping.
        local isButton = false

        if type(widget.IsObjectType) == "function" then
            local ok, result = pcall(widget.IsObjectType, widget, "Button")
            isButton = ok and result == true
        end

        if not isButton then
            pcall(widget.SetPoint, widget, "TOPRIGHT", anchor, "BOTTOMRIGHT", 0, yGap or -8)
        end
    end
end

local function MakeText(theme, parent, template, color, sizeFix)
    if theme == nil or type(theme.CreateText) ~= "function" then
        return nil
    end
    local ok, widget = pcall(theme.CreateText, parent, template, color)
    if not ok or widget == nil then
        return nil
    end
    pcall(widget.SetWordWrap, widget, true)
    return widget
end

-- One section-list row: a Theme button when the Theme has buttons, else
-- a text row with a mouse-up script. The click still selects through
-- the same SelectHardcoreSection path, so the fallback is behavior,
-- not just paint.
local function MakeNavRow(theme, parent, label, width, onClick)
    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, parent, label, width, 22, nil, onClick)
        if ok and button ~= nil then
            return button
        end
    end
    local row = nil
    if theme ~= nil and type(theme.CreateText) == "function" then
        local ok, text = pcall(theme.CreateText, parent, "GameFontHighlightSmall", "text")
        if ok then
            row = text
        end
    end
    if row ~= nil then
        if type(row.SetScript) == "function" then
            pcall(row.SetScript, row, "OnMouseUp", function()
                if onClick then
                    onClick()
                end
            end)
        end
        SetText(row, label)
    end
    return row
end

local function NavSectionTitle(sectionId)
    local spec = ns.HARDCORE_SECTIONS and ns.HARDCORE_SECTIONS[sectionId] or nil
    if type(spec) == "table" and type(spec.title) == "string" then
        return spec.title
    end
    return tostring(sectionId)
end

local function PaintNavRow(row, label, selected)
    if row == nil then
        return
    end
    local text = (selected and "> " or "") .. label
    if type(row) == "table" and row.label ~= nil
        and type(row.label.SetText) == "function"
    then
        -- Theme buttons: the visible sink is the label FontString
        -- child (Core paints its own rail headers the same way).
        -- Native Button:SetText has no registered font string to act
        -- on, so it leaves the visible label untouched: borders with
        -- no text, exactly the 2.1 client symptom.
        pcall(row.label.SetText, row.label, text)
    elseif type(row.SetLabel) == "function" then
        pcall(row.SetLabel, row, text)
    elseif type(row.SetText) == "function" then
        pcall(row.SetText, row, text)
    end
    if type(row.SetSelected) == "function" then
        pcall(row.SetSelected, row, selected == true)
    end
end

-- Section content helpers, shared by the legacy stacked page and the
-- 2.2 section pages. Root and cursor are explicit: each returns the
-- widget and the advanced cursor (unchanged when nothing was built).
local function SectionTitle(theme, root, below, text)
    local title = MakeText(theme, root, "GameFontNormal", "text")

    if title ~= nil then
        if below == nil then
            -- First widget of a section anchors to the section
            -- container explicitly: the anchor-walk (and any
            -- harness without parent tracking) can follow it.
            -- 2.3.1 (H1): BOTH top corners pin to the container. A
            -- single-corner title sizes to its own text (~60px for
            -- "Records") and every chained row below inherits that
            -- text width - the narrow client column 2.3.0 shipped.
            -- Two corners give the whole chain the pane width.
            pcall(title.SetPoint, title, "TOPLEFT", root, "TOPLEFT", 8, -18)
            pcall(title.SetPoint, title, "TOPRIGHT", root, "TOPRIGHT", -8, -18)
        else
            PlaceBelow(title, below, -18)
        end

        SetText(title, text)
        below = title
    end

    return title, below
end

local function BodyLine(theme, root, below)
    local line = MakeText(theme, root, "GameFontHighlightSmall", "muted")

    if line ~= nil then
        PlaceBelow(line, below, -6)
        below = line
    end

    return line, below
end

-- 2.3.3 (H5): one clamped wheel step shared by every Hardcore
-- scroller - pages and the builder's two inner scrollers alike.
-- Core's CreatePlainScroll reads the real range, ignores the wheel
-- when the range is 0, and clamps the new offset into [0, range];
-- Hardcore's three handlers used to apply current - delta * 20 raw,
-- so any short page scrolled forever past its end. Same 20px step,
-- same clamp contract as Core (Core steps 40px; Hardcore keeps its
-- own quieter 20px step).
local function ClampWheelScroll(box, delta)
    if type(box) ~= "table" then
        return
    end
    local range = 0
    if type(box.GetVerticalScrollRange) == "function" then
        local ok, value = pcall(box.GetVerticalScrollRange, box)
        if ok and tonumber(value) ~= nil then
            range = tonumber(value)
        end
    end
    if range <= 0 then
        return
    end
    local current = 0
    if type(box.GetVerticalScroll) == "function" then
        local ok, value = pcall(box.GetVerticalScroll, box)
        if ok and tonumber(value) ~= nil then
            current = tonumber(value)
        end
    end
    local nextPos = current - (tonumber(delta) or 0) * 20
    if nextPos < 0 then
        nextPos = 0
    end
    if nextPos > range then
        nextPos = range
    end
    if type(box.SetVerticalScroll) == "function" then
        pcall(box.SetVerticalScroll, box, nextPos)
    end
end

-- One section page's scroll region, sized like the legacy tab body so
-- every section stays reachable at small window sizes. Each section
-- page owns its scroll, so a stale offset can never blank a section
-- (Step 0): offsets start at 0 and die with the page. Returns the ui
-- table, the content root, and the content widths.
function ns:BuildSectionShell(page)
    local theme = CoreTheme()
    local ui = { rows = {} }

    local pageWidth = 550
    if type(page.GetWidth) == "function" then
        local ok, width = pcall(page.GetWidth, page)
        if ok and tonumber(width) ~= nil and tonumber(width) > 0 then
            pageWidth = tonumber(width)
        end
    end

    ui.pageScroll = nil
    ui.pageContent = nil
    if type(CreateFrame) == "function" then
        local okScroll, scroll = pcall(CreateFrame, "ScrollFrame", nil, page)
        if okScroll and scroll ~= nil then
            -- Explicit page corners, never parent-implied: the fill
            -- math and every harness stub resolve these directly.
            pcall(scroll.SetPoint, scroll, "TOPLEFT", page, "TOPLEFT", 0, 0)
            pcall(scroll.SetPoint, scroll, "BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
            if type(scroll.EnableMouseWheel) == "function" then
                pcall(scroll.EnableMouseWheel, scroll, true)
                if type(scroll.SetScript) == "function" then
                    -- 2.3.3 (H5): clamped like Core - no range, no
                    -- scroll; offset can never leave [0, range].
                    pcall(scroll.SetScript, scroll, "OnMouseWheel", function(box, delta)
                        ClampWheelScroll(box, delta)
                    end)
                end
            end
            local okContent, content = pcall(CreateFrame, "Frame", nil, scroll)
            if okContent and content ~= nil then
                pcall(content.SetPoint, content, "TOPLEFT", scroll, "TOPLEFT", 0, 0)
                pcall(content.SetWidth, content, pageWidth)
                if type(scroll.SetScrollChild) == "function" then
                    pcall(scroll.SetScrollChild, scroll, content)
                end
                ui.pageScroll = scroll
                ui.pageContent = content
            end
        end
    end

    local root = ui.pageContent or page
    local panelW = math.max(200, pageWidth - NAV_WIDTH - 16)
    local wideW = math.min(520, math.max(200, panelW - 12))

    return ui, root, panelW, wideW
end

-- Survival Check content: emblem, question, verdict, the eight check
-- rows, and the Run check / Export the answer buttons. Shared by the
-- legacy stacked page (root = check panel) and the 2.2 Check page
-- (root = page content).
function ns:BuildCheckContent(ui, root)
    local theme = CoreTheme()

    local emblem = nil
    if theme ~= nil and type(theme.TryLoadTexture) == "function" then
        local ok, texture = pcall(theme.TryLoadTexture, root, self.ART_EMBLEM, 48, 48)
        if ok and texture ~= nil then
            emblem = texture
            pcall(texture.SetPoint, texture, "TOPLEFT", root, "TOPLEFT", 8, -8)
        end
    end
    ui.emblem = emblem

    local question = MakeText(theme, root, "GameFontNormal", "text")
    if question ~= nil then
        if emblem ~= nil then
            pcall(question.SetPoint, question, "TOPLEFT", emblem, "TOPRIGHT", 8, 0)
        else
            pcall(question.SetPoint, question, "TOPLEFT", root, "TOPLEFT", 8, -8)
        end
        pcall(question.SetPoint, question, "TOPRIGHT", root, "TOPRIGHT", -8, -8)
        SetText(question, self.QUESTION or "")
    end
    ui.question = question

    local anchor = question or root
    local anchorSide = (question ~= nil) and "BOTTOMLEFT" or "TOPLEFT"
    local verdict = MakeText(theme, root, "GameFontNormal", "text")
    if verdict ~= nil then
        pcall(verdict.SetPoint, verdict, "TOPLEFT", anchor, anchorSide, (question ~= nil) and 0 or 8, -12)
        pcall(verdict.SetPoint, verdict, "TOPRIGHT", root, "TOPRIGHT", -8, -12)
    end
    ui.verdict = verdict
    -- The verdict banner: one full-width bar behind the verdict text,
    -- crimson on a veto, neutral otherwise. It follows the verdict's
    -- own anchors, so it always spans the pane like the text does.
    ui.verdictBanner = nil
    ui.verdictBannerState = "ready"
    if verdict ~= nil and type(CreateFrame) == "function" then
        local ok, banner = pcall(root.CreateTexture, root, nil, "BACKGROUND")
        if ok and banner ~= nil then
            pcall(banner.SetPoint, banner, "TOPLEFT", verdict, "TOPLEFT", -4, 4)
            pcall(banner.SetPoint, banner, "BOTTOMRIGHT", verdict, "BOTTOMRIGHT", 4, -4)
            ui.verdictBanner = banner
        end
    end
    anchor = verdict or anchor

    -- One icon row per check: a 16px stock-icon texture at the line
    -- start, the evidence text indented past it. When the texture
    -- cannot load, the row keeps its single-letter chip prefix so the
    -- row never shows a missing-texture box.
    ui.rowIcons = {}
    ui.rowIconOk = {}
    -- 2.3.2 (H1): one left edge for every row. The verdict text sits 8px
    -- off the pane and the banner extends 4px left of it, so the first
    -- row indents 16px past the verdict: its 16px icon then starts at
    -- the banner's left edge (8 + 16 - 16 - 4 = 4). Later rows chain
    -- straight down (x 0), so every icon, name, and evidence line
    -- shares that edge instead of staircasing 24px per row.
    for index, row in ipairs(CHECK_ROWS) do
        -- 2.3.3 (H1): one standard font step up (Small -> base) for
        -- the check names and evidence lines. Verdict and question
        -- already sit at GameFontNormal and do not change.
        local line = MakeText(theme, root, "GameFontHighlight", "muted")
        if line ~= nil then
            PlaceBelow(line, anchor, -6)
            local iconOk = false
            if type(CreateFrame) == "function" then
                local okIcon, icon = pcall(root.CreateTexture, root, nil, "ARTWORK")
                if okIcon and icon ~= nil then
                    pcall(icon.SetTexture, icon, row.icon)
                    pcall(icon.SetSize, icon, 16, 16)
                    pcall(icon.SetPoint, icon, "TOPRIGHT", line, "TOPLEFT", -4, 0)
                    iconOk = true
                    ui.rowIcons[row.id] = icon
                end
            end
            ui.rowIconOk[row.id] = iconOk
            if iconOk then
                pcall(line.ClearAllPoints, line)
                pcall(line.SetPoint, line, "TOPLEFT", anchor, "BOTTOMLEFT",
                    (index == 1) and 16 or 0, -6)
                pcall(line.SetPoint, line, "TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
            else
                ui.rowChipPrefix = ui.rowChipPrefix or {}
                ui.rowChipPrefix[row.id] = "[" .. tostring(row.chip or "?") .. "] "
            end
        end
        ui.rows[row.id] = line
        if line ~= nil then
            anchor = line
        end
    end

    local runButton = nil
    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, root, "Run check", 140, 28, nil, function()
            local result = self:RunCheck()
            if result ~= nil then
                self:RenderActiveTab()
            end
        end)
        if ok and button ~= nil then
            runButton = button
            PlaceBelow(runButton, anchor, -12)
        end
    end

    local exportButton = nil
    if theme ~= nil and type(theme.CreateButton) == "function" then
        local ok, button = pcall(theme.CreateButton, root, "Export the answer", 160, 28, nil, function()
            local result, inputs = self:RunCheck()
            if result ~= nil and inputs ~= nil then
                if not self:ShowExportFor(result, inputs) then
                    self:Report(result, inputs)
                end
            end
        end)
        if ok and button ~= nil then
            exportButton = button
            if runButton ~= nil then
                pcall(exportButton.SetPoint, exportButton, "TOPLEFT", runButton, "TOPRIGHT", 8, 0)
            else
                PlaceBelow(exportButton, anchor, -12)
            end
        end
    end

    -- 2.3.5 (H3): the buttons re-pin at render under the last visible
    -- row, so a scoped-out trailing row moves them up with it.
    ui.runButton = runButton
    ui.exportButton = exportButton
    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.check = exportButton or anchor
end

-- One band header bar: a full-width background bar visually distinct
-- from its body, carrying the band title plus its live count. Both top
-- corners pin to the container (the 2.3.1 width fix), so the bar - and
-- every body line chained below it - spans the pane.
local function BuildBandHeader(theme, root, below, titleText, yGap)
    local bar = nil
    if type(CreateFrame) == "function" then
        local ok, texture = pcall(root.CreateTexture, root, nil, "BACKGROUND")
        if ok and texture ~= nil then
            bar = texture
            if below == nil then
                pcall(bar.SetPoint, bar, "TOPLEFT", root, "TOPLEFT", 8, -18)
                pcall(bar.SetPoint, bar, "TOPRIGHT", root, "TOPRIGHT", -8, -18)
            else
                pcall(bar.SetPoint, bar, "TOPLEFT", below, "BOTTOMLEFT", 0, yGap or -10)
                pcall(bar.SetPoint, bar, "TOPRIGHT", below, "BOTTOMRIGHT", 0, yGap or -10)
            end
            pcall(bar.SetHeight, bar, 22)
            if theme ~= nil and type(theme.Color) == "function" then
                local okColor, r, g, b = pcall(theme.Color, "card")
                if okColor and r ~= nil then
                    pcall(bar.SetColorTexture, bar, r, g, b, 1)
                end
            end
        end
    end
    local head = MakeText(theme, root, "GameFontNormal", "text")
    if head ~= nil then
        if bar ~= nil then
            pcall(head.SetPoint, head, "TOPLEFT", bar, "TOPLEFT", 6, -4)
            pcall(head.SetPoint, head, "TOPRIGHT", bar, "TOPRIGHT", -6, -4)
        elseif below == nil then
            pcall(head.SetPoint, head, "TOPLEFT", root, "TOPLEFT", 8, -18)
            pcall(head.SetPoint, head, "TOPRIGHT", root, "TOPRIGHT", -8, -18)
        else
            PlaceBelow(head, below, yGap or -10)
        end
        SetText(head, titleText)
    end
    -- The chain continues from the full-width bar, never the inset
    -- title: bodies chained from the title would inherit its 12px
    -- inset and narrow band by band down the page.
    if bar ~= nil then
        below = bar
    elseif head ~= nil then
        below = head
    end
    return bar, head, below
end

-- Records content: the Fallen, close calls, Long Life, and the Danger
-- Ledger, each on its own full-width band: a header bar (title + count)
-- with body entries listed one per line at readable length. Empty
-- states stay honest and sit inside their band like any other entry.
-- 2.4.0 adds two bands beside The Fallen: Deathlog (All Deaths, every
-- pulled realm and personal death) and The Deadliest (historical top
-- killers from the db_vanilla snapshot, then live local killers).
-- Every chain starts at a two-corner section title (the H1 fix), so no
-- band can inherit a text-sized width again.
function ns:BuildRecordsContent(ui, root)
    local theme = CoreTheme()
    local below = nil
    local title
    title, below = SectionTitle(theme, root, below, "Records")
    ui.recordsTitle = title
    ui.recordBandTitles = {}
    ui.recordBandBars = {}
    local bar, head
    bar, head, below = BuildBandHeader(theme, root, below, "The Fallen")
    ui.recordBandBars.fallen, ui.recordBandTitles.fallen = bar, head
    ui.recordFallen = {}
    for _ = 1, 3 do
        local line
        line, below = BodyLine(theme, root, below)
        ui.recordFallen[#ui.recordFallen + 1] = line
    end
    bar, head, below = BuildBandHeader(theme, root, below, "Deathlog")
    ui.recordBandBars.deathlog, ui.recordBandTitles.deathlog = bar, head
    ui.recordDeathlog = {}
    for _ = 1, 12 do
        local line
        line, below = BodyLine(theme, root, below)
        ui.recordDeathlog[#ui.recordDeathlog + 1] = line
    end
    bar, head, below = BuildBandHeader(theme, root, below, "The Deadliest")
    ui.recordBandBars.deadliest, ui.recordBandTitles.deadliest = bar, head
    ui.recordDeadliest = {}
    for _ = 1, 10 do
        local line
        line, below = BodyLine(theme, root, below)
        ui.recordDeadliest[#ui.recordDeadliest + 1] = line
    end
    bar, head, below = BuildBandHeader(theme, root, below, "Close calls")
    ui.recordBandBars.calls, ui.recordBandTitles.calls = bar, head
    ui.recordCalls = {}
    for _ = 1, 3 do
        local line
        line, below = BodyLine(theme, root, below)
        ui.recordCalls[#ui.recordCalls + 1] = line
    end
    bar, head, below = BuildBandHeader(theme, root, below, "Long Life")
    ui.recordBandBars.life, ui.recordBandTitles.life = bar, head
    ui.recordLife = {}
    for _ = 1, 2 do
        local line
        line, below = BodyLine(theme, root, below)
        ui.recordLife[#ui.recordLife + 1] = line
    end
    bar, head, below = BuildBandHeader(theme, root, below, "Danger Ledger")
    ui.recordBandBars.ledger, ui.recordBandTitles.ledger = bar, head
    ui.recordLedger = {}
    for _ = 1, 3 do
        local line
        line, below = BodyLine(theme, root, below)
        ui.recordLedger[#ui.recordLedger + 1] = line
    end
    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.records = below
end

-- Survival Guide content: the full Guide.lua text with the player's
-- own band marked. Overflow rides the page scroll. Raw lines are kept
-- so the marker can move on re-render.
function ns:BuildGuideContent(ui, root)
    local theme = CoreTheme()
    local below = nil
    local title
    title, below = SectionTitle(theme, root, below, "Survival Guide")
    ui.guideTitle = title
    ui.guideRaw = {}
    ui.guideWidgets = {}
    ui.guideScroll = nil
    ui.guideInner = nil
    do
        local level = 1
        if type(UnitLevel) == "function" then
            local ok, value = pcall(UnitLevel, "player")
            if ok and tonumber(value) ~= nil then
                level = tonumber(value)
            end
        end
        local guideString = ""
        if type(self.GuideText) == "function" then
            local ok, text = pcall(self.GuideText, level)
            if ok and type(text) == "string" then
                guideString = text
            end
        end
        for line in string.gmatch(guideString .. "\n", "([^\n]*)\n") do
            ui.guideRaw[#ui.guideRaw + 1] = line
            local widget
            widget, below = BodyLine(theme, root, below)
            ui.guideWidgets[#ui.guideWidgets + 1] = widget
            SetText(widget, line)
        end
    end
    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.guide = below
end

-- Hardcore builder layout (H5): the same geometry Core's Build a
-- prompt page (5.1.x) lays out - a 230px left column with a search box
-- and a scrollable type list, the question box under it, and the output
-- box filling the right side. Two deliberate deltas: no optional-section
-- checkbox row (Hardcore has no optional sections), and the output
-- scroll is chromeless (bare ScrollFrame plus wheel, the Hardcore page
-- convention - no visible sliders anywhere).
local HC_BUILDER_LIST_WIDTH = 230
local HC_BUILDER_OUTPUT_GAP = 16
-- 2.3.7 (F3): 44, not 32. The section title anchors at -18 and a
-- GameFontNormal line runs ~20px, so the title's true bottom sits near
-- -38; the old 32 parked the search box 6px inside the title zone and
-- the title text drew over the box's top edge (Cody's clipped search
-- bar). 44 = title bottom + the file's standard -6 chaining gap, the
-- same daylight every other section gets via PlaceBelow; Core's search
-- field likewise starts below fully-measured content, never in it.
local HC_BUILDER_TITLE_DEPTH = 44
local HC_BUILDER_SEARCH_HEIGHT = 22
local HC_BUILDER_SEARCH_GAP = 6
local HC_BUILDER_TYPE_ROW_HEIGHT = 28
-- 2.3.6 (H4): the type list shows three rows in a scroll like Core's
-- builder (five types still all present; two scroll). Geometry parity
-- with the fixed Core builder: same column widths, same row heights,
-- same text-area-tall question box, same output proportions.
local HC_BUILDER_TYPE_VISIBLE_ROWS = 3
local HC_BUILDER_COLUMN_GAP = 6
-- 2.3.8 (V1): the question field's own insets inside its panel. The
-- graded references all set explicit text insets around a scroll-child
-- field; 4px keeps 222px of typing width in the 230px column.
local HC_BUILDER_ENTRY_INSET = 4
local HC_BUILDER_INTENT_LABEL_H = 22
local HC_BUILDER_INTENT_HELP_H = 30
local HC_BUILDER_COPY_H = 28
local HC_BUILDER_TOP_STACK_H = HC_BUILDER_TITLE_DEPTH
    + HC_BUILDER_SEARCH_HEIGHT + HC_BUILDER_SEARCH_GAP
    + HC_BUILDER_TYPE_VISIBLE_ROWS * HC_BUILDER_TYPE_ROW_HEIGHT
local HC_BUILDER_INTENT_BOX_Y = HC_BUILDER_INTENT_HELP_H + HC_BUILDER_COLUMN_GAP
    + HC_BUILDER_COPY_H + HC_BUILDER_COLUMN_GAP
    + HC_BUILDER_INTENT_HELP_H + HC_BUILDER_COLUMN_GAP
local HC_BUILDER_INTENT_BOX_MIN_H = 96

-- 2.3.6 (H4): the question box takes what the layout leaves, like
-- Core's AdaptiveIntentBoxH. No checkbox row here (Hardcore has no
-- optional sections), so the top stack is shorter and the box runs
-- taller. Floor of 96px keeps it usable on small windows.
local function AdaptiveHCBuilderIntentBoxH(paneHeight)
    local h = tonumber(paneHeight) or 618

    if h < 200 then
        h = 618
    end

    local boxH = h - HC_BUILDER_TOP_STACK_H
        - HC_BUILDER_INTENT_LABEL_H - HC_BUILDER_COLUMN_GAP
        - HC_BUILDER_INTENT_BOX_Y

    if boxH < HC_BUILDER_INTENT_BOX_MIN_H then
        return HC_BUILDER_INTENT_BOX_MIN_H
    end

    return boxH
end

-- Forward declaration: defined beside BuilderSelectType below, called
-- during the builder build above.
local MarkBuilderSelection

-- Pure geometry of the builder page for a pane of the given size, in
-- Core LayoutMetrics shape: the harness compares these numbers
-- against Core's own LayoutMetrics at the same window size.
-- 2.3.6 (H4): same structure as Core's fixed builder — three
-- visible type rows, adaptive question box, no checkbox row.
function ns.BuilderLayoutMetrics(width, paneHeight)
    width = tonumber(width) or 550
    local paneH = tonumber(paneHeight) or 618
    if paneH < 200 then
        paneH = 618
    end
    local listWidth = HC_BUILDER_LIST_WIDTH
    local typeListH = HC_BUILDER_TYPE_VISIBLE_ROWS * HC_BUILDER_TYPE_ROW_HEIGHT
    local intentBoxH = AdaptiveHCBuilderIntentBoxH(paneH)
    -- 2.3.2 (H3): the Update row is gone, so the intent block no
    -- longer reserves its height.
    local intentBlockH = HC_BUILDER_INTENT_LABEL_H + HC_BUILDER_COLUMN_GAP
        + intentBoxH + HC_BUILDER_COLUMN_GAP
        + HC_BUILDER_INTENT_HELP_H + HC_BUILDER_COLUMN_GAP
        + HC_BUILDER_COPY_H + HC_BUILDER_COLUMN_GAP
        + HC_BUILDER_INTENT_HELP_H
    return {
        paneWidth = width,
        paneHeight = paneH,
        listWidth = listWidth,
        typeVisibleRows = HC_BUILDER_TYPE_VISIBLE_ROWS,
        typeRowHeight = HC_BUILDER_TYPE_ROW_HEIGHT,
        typeListHeight = typeListH,
        outputLeft = listWidth + HC_BUILDER_OUTPUT_GAP,
        outputRight = width,
        outputTopDepth = HC_BUILDER_TITLE_DEPTH,
        copyButtonWidth = 160,
        intentBlockHeight = intentBlockH,
        intentBoxHeight = intentBoxH,
        singleLineHeight = HC_BUILDER_SEARCH_HEIGHT,
        -- Top-chained like the rest of the page: no stack gap, so
        -- the column fits exactly at the default pane like Core's.
        leftColumnFits = HC_BUILDER_TOP_STACK_H
            + intentBlockH <= paneH,
    }
end

-- Prompt Builder content, mirrored on Core's Build a prompt page: a
-- search box over a scrollable type list (bare ScrollFrame, wheel
-- scroll, no slider), the question box below it, and the output box
-- filling the right side from under the title to the page bottom.
-- Typing rebuilds from the question box live; Copy focuses the output
-- and selects it all, exactly like Core's Copy. The five Hardcore
-- types and the Guide reference-block injection do not change.
function ns:BuildBuilderContent(ui, root, wideW)
    local theme = CoreTheme()
    local below = nil
    local title
    title, below = SectionTitle(theme, root, below, "Prompt Builder")
    ui.builderTitle = title
    ui.builderOutputTop = HC_BUILDER_TITLE_DEPTH

    local paneWidth = tonumber(wideW) or 550
    if type(root.GetWidth) == "function" then
        local ok, w = pcall(root.GetWidth, root)
        if ok and tonumber(w) ~= nil and tonumber(w) > 0 then
            paneWidth = tonumber(w)
        end
    end
    local listWidth = HC_BUILDER_LIST_WIDTH
    local outputLeft = listWidth + HC_BUILDER_OUTPUT_GAP

    -- Search box over the type list, rebuilt 2.3.8 (V2) on the graded
    -- pane-top construction (ForeverStats' tab search, proven whole in
    -- this client): a chromeless field with explicit insets and a small
    -- font, bordered by Dossier's own theme — no InputBoxTemplate, whose
    -- top edge rendered clipped here while Core's identical box stayed
    -- whole. Same width, same height, same cleared top as 2.3.7.
    ui.builderSearch = nil
    if type(CreateFrame) == "function" then
        local ok, box = pcall(CreateFrame, "EditBox", nil, root)
        if ok and box ~= nil then
            pcall(box.SetPoint, box, "TOPLEFT", root, "TOPLEFT", 0, -HC_BUILDER_TITLE_DEPTH)
            pcall(box.SetSize, box, listWidth, HC_BUILDER_SEARCH_HEIGHT)
            if type(box.SetAutoFocus) == "function" then
                pcall(box.SetAutoFocus, box, false)
            end
            if type(box.SetFontObject) == "function" then
                pcall(box.SetFontObject, box, "GameFontHighlightSmall")
            end
            if type(box.SetTextInsets) == "function" then
                pcall(box.SetTextInsets, box, 6, 6, 0, 0)
            end
            if theme ~= nil and type(theme.ApplyBackdrop) == "function" then
                pcall(theme.ApplyBackdrop, box, "dark", "border")
            end
            if type(box.SetScript) == "function" then
                pcall(box.SetScript, box, "OnEscapePressed", function(self)
                    if type(self.ClearFocus) == "function" then
                        pcall(self.ClearFocus, self)
                    end
                end)
                pcall(box.SetScript, box, "OnEnterPressed", function(self)
                    if type(self.ClearFocus) == "function" then
                        pcall(self.ClearFocus, self)
                    end
                end)
            end
            ui.builderSearch = box
            below = box
        end
    end
    local searchBottomDepth = HC_BUILDER_TITLE_DEPTH
        + HC_BUILDER_SEARCH_HEIGHT + HC_BUILDER_SEARCH_GAP

    -- Scrollable type list: one full-width tab per type on a bare
    -- ScrollFrame with a wheel script, Core's treatment. The search
    -- box filters by substring; with five types everything fits and
    -- the wheel is a harmless passenger.
    ui.typeButtons = {}
    ui.builderTypeList = nil
    ui.builderTypeContent = nil
    -- 2.3.6 (H4): three visible rows in the scroll like Core's
    -- builder; the content keeps all five types and scrolls.
    local typeScrollH = HC_BUILDER_TYPE_VISIBLE_ROWS * HC_BUILDER_TYPE_ROW_HEIGHT
    if type(CreateFrame) == "function" then
        local okScroll, scroll = pcall(CreateFrame, "ScrollFrame", nil, root)
        if okScroll and scroll ~= nil then
            pcall(scroll.SetPoint, scroll, "TOPLEFT", root, "TOPLEFT", 0, -searchBottomDepth)
            pcall(scroll.SetSize, scroll, listWidth, typeScrollH)
            if type(scroll.EnableMouseWheel) == "function" then
                pcall(scroll.EnableMouseWheel, scroll, true)
                if type(scroll.SetScript) == "function" then
                    -- 2.3.3 (H5): clamped like Core - the type list
                    -- can no longer overshoot its 4px range.
                    pcall(scroll.SetScript, scroll, "OnMouseWheel", function(box, delta)
                        ClampWheelScroll(box, delta)
                    end)
                end
            end
            local okContent, content = pcall(CreateFrame, "Frame", nil, scroll)
            if okContent and content ~= nil then
                pcall(content.SetPoint, content, "TOPLEFT", scroll, "TOPLEFT", 0, 0)
                pcall(content.SetWidth, content, listWidth)
                if type(scroll.SetScrollChild) == "function" then
                    pcall(scroll.SetScrollChild, scroll, content)
                end
                ui.builderTypeContent = content
            end
            ui.builderTypeList = scroll
            if type(scroll.SetVerticalScroll) == "function" then
                pcall(scroll.SetVerticalScroll, scroll, 0)
            end
        end
    end

    local function layoutTypeList(filter)
        local host = ui.builderTypeContent or root
        local cursor = 0
        filter = (type(filter) == "string" and filter ~= "") and filter:lower() or nil
        for _, typeId in ipairs(self.PROMPT_TYPE_ORDER or {}) do
            -- Fresh local per iteration: WoW runs Lua 5.1, where the loop
            -- variable is shared across iterations, so every button
            -- closure would otherwise capture the last type. The local
            -- is new each pass on every client generation.
            local id = typeId
            local label = id
            local spec = (type(self.PROMPT_TYPES) == "table") and self.PROMPT_TYPES[id] or nil
            if type(spec) == "table" and type(spec.label) == "string" then
                label = spec.label
            end
            local match = filter == nil
                or tostring(label or ""):lower():find(filter, 1, true) ~= nil
            local button = ui.typeButtons[id]
            if button == nil and theme ~= nil then
                local glyph = string.sub(tostring(label or "?"), 1, 1)
                local icon = (type(spec) == "table") and spec.icon or nil
                if type(theme.CreateTab) == "function" then
                    local ok, made = pcall(theme.CreateTab, host, label, function()
                        self:BuilderSelectType(ui, id)
                    end, glyph, icon)
                    if ok and made ~= nil then
                        button = made
                        ui.typeButtons[id] = button
                    end
                end
                if button == nil and type(theme.CreateButton) == "function" then
                    local ok, made = pcall(theme.CreateButton, host, label, listWidth,
                        HC_BUILDER_TYPE_ROW_HEIGHT - 2, nil, function()
                            self:BuilderSelectType(ui, id)
                        end)
                    if ok and made ~= nil then
                        button = made
                        ui.typeButtons[id] = button
                    end
                end
            end
            if button ~= nil then
                if match then
                    pcall(button.ClearAllPoints, button)
                    pcall(button.SetPoint, button, "TOPLEFT", host, "TOPLEFT", 0, cursor)
                    pcall(button.SetPoint, button, "TOPRIGHT", host, "TOPRIGHT", 0, cursor)
                    pcall(button.SetHeight, button, HC_BUILDER_TYPE_ROW_HEIGHT - 2)
                    if type(button.Show) == "function" then
                        pcall(button.Show, button)
                    end
                    cursor = cursor - HC_BUILDER_TYPE_ROW_HEIGHT
                elseif type(button.Hide) == "function" then
                    pcall(button.Hide, button)
                end
            end
        end
        if type(host.SetHeight) == "function" then
            pcall(host.SetHeight, host, math.abs(cursor) + 4)
        end
        if ui.builderTypeList ~= nil
            and type(ui.builderTypeList.SetVerticalScroll) == "function"
        then
            pcall(ui.builderTypeList.SetVerticalScroll, ui.builderTypeList, 0)
        end
    end
    ui.layoutBuilderTypes = layoutTypeList
    layoutTypeList(nil)
    MarkBuilderSelection(ui, ns._promptType or "keep_going")

    if ui.builderSearch ~= nil and type(ui.builderSearch.SetScript) == "function" then
        pcall(ui.builderSearch.SetScript, ui.builderSearch, "OnTextChanged", function(box)
            local text = nil
            if type(box.GetText) == "function" then
                local ok, value = pcall(box.GetText, box)
                if ok and type(value) == "string" then
                    text = value
                end
            end
            layoutTypeList(text)
        end)
    end
    -- 2.3.6 (H4): chain below the 3-row scroll like Core, not the
    -- full-height content, so the question block rides the visible
    -- list bottom and the adaptive box math holds.
    below = ui.builderTypeList or ui.builderTypeContent or below

    -- Question block under the list: label, multi-line box, helper,
    -- Copy, copy help - Core's proportions, top-chained so the page
    -- measurement can walk it. 2.3.2 (H3): no Update button (Core has
    -- none); typing re-assembles the prompt live like Core's builder.
    local function questionLine(template, color, text, gapBefore)
        local line = MakeText(theme, root, template or "GameFontHighlightSmall", color or "muted")
        if line ~= nil then
            PlaceBelow(line, below, gapBefore or -HC_BUILDER_COLUMN_GAP)
            SetText(line, text)
            below = line
        end
        return line
    end

    questionLine("GameFontHighlightSmall", "muted", "Add your own question?",
        -HC_BUILDER_COLUMN_GAP)
    -- 2.3.6 (H4): the question box mirrors Core's fixed box — a
    -- bordered panel with a chromeless multi-line field inside,
    -- sized by the same adaptive math, not the old fixed 96px
    -- InputBoxTemplate strip. ui.builderEntry stays the field, so
    -- typing, selectType stashing, and Copy keep working.
    local paneHeight = 618
    local viewport = type(ui) == "table" and ui.pageScroll or nil
    if viewport ~= nil and type(viewport.GetHeight) == "function" then
        local okH, vh = pcall(viewport.GetHeight, viewport)
        if okH and tonumber(vh) ~= nil and tonumber(vh) >= 200 then
            paneHeight = tonumber(vh)
        end
    elseif type(root.GetHeight) == "function" then
        local okH, vh = pcall(root.GetHeight, root)
        if okH and tonumber(vh) ~= nil and tonumber(vh) >= 200 then
            paneHeight = tonumber(vh)
        end
    end
    local intentBoxH = AdaptiveHCBuilderIntentBoxH(paneHeight)
    ui.builderEntry = nil
    if type(CreateFrame) == "function" then
        local panel = nil
        if theme ~= nil and type(theme.CreatePanel) == "function" then
            local okPanel, made = pcall(theme.CreatePanel, root, "dark", "border")
            if okPanel and made ~= nil then
                panel = made
            end
        end
        if panel == nil then
            local okPlain, made = pcall(CreateFrame, "Frame", nil, root)
            if okPlain and made ~= nil then
                panel = made
            end
        end
        if panel ~= nil then
            pcall(panel.SetSize, panel, listWidth, intentBoxH)
            PlaceBelow(panel, below, -HC_BUILDER_COLUMN_GAP)
            below = panel
            -- 2.3.8 (V1): the field rides a bare scroll child with
            -- explicit insets, the construction every graded reference
            -- renders correctly on this client (ForeverStats' TextBox,
            -- BugSack's scroll sack, TRP3's text area shape). A
            -- free-floating multi-line field in a panel lays its text
            -- block at the bottom here; as a scroll child with
            -- content-driven height the text starts at the top. Bare
            -- ScrollFrame, so no slider chrome (standing rule).
            local inset = HC_BUILDER_ENTRY_INSET or 4
            local entryWidth = listWidth - 2 * inset
            local viewH = intentBoxH - 2 * inset
            local scroll = nil
            if type(CreateFrame) == "function" then
                local okScroll, made = pcall(CreateFrame, "ScrollFrame", nil, panel)
                if okScroll and made ~= nil then
                    scroll = made
                    pcall(scroll.SetPoint, scroll, "TOPLEFT", panel, "TOPLEFT", inset, -inset)
                    pcall(scroll.SetPoint, scroll, "BOTTOMRIGHT", panel, "BOTTOMRIGHT", -inset, inset)
                    if type(scroll.EnableMouseWheel) == "function" then
                        pcall(scroll.EnableMouseWheel, scroll, true)
                        if type(scroll.SetScript) == "function" then
                            pcall(scroll.SetScript, scroll, "OnMouseWheel", function(box, delta)
                                ClampWheelScroll(box, delta)
                            end)
                        end
                    end
                end
            end
            local scrollHost = scroll or panel
            local ok, entry = pcall(CreateFrame, "EditBox", nil, scrollHost)
            if ok and entry ~= nil then
                if scroll ~= nil and type(scroll.SetScrollChild) == "function" then
                    pcall(scroll.SetScrollChild, scroll, entry)
                else
                    pcall(entry.SetPoint, entry, "TOPLEFT", panel, "TOPLEFT", inset, -inset)
                    pcall(entry.SetPoint, entry, "BOTTOMRIGHT", panel, "BOTTOMRIGHT", -inset, inset)
                end
                pcall(entry.SetMultiLine, entry, true)
                if type(entry.SetJustifyH) == "function" then
                    pcall(entry.SetJustifyH, entry, "LEFT")
                end
                if type(entry.SetJustifyV) == "function" then
                    pcall(entry.SetJustifyV, entry, "TOP")
                end
                pcall(entry.SetSize, entry, entryWidth, viewH)
                -- Content-driven height off an invisible measure, the
                -- graded pattern: the field grows past the view as text
                -- arrives and never drops below it.
                local measure = nil
                if type(scrollHost.CreateFontString) == "function" then
                    local okMeasure, madeMeasure = pcall(scrollHost.CreateFontString, scrollHost, nil, "OVERLAY", "GameFontHighlightSmall")
                    if okMeasure and madeMeasure ~= nil then
                        measure = madeMeasure
                        pcall(measure.SetPoint, measure, "TOPLEFT", scrollHost, "TOPLEFT", 0, 0)
                        pcall(measure.SetWidth, measure, entryWidth)
                        if type(measure.SetJustifyH) == "function" then
                            pcall(measure.SetJustifyH, measure, "LEFT")
                        end
                        if type(measure.SetWordWrap) == "function" then
                            pcall(measure.SetWordWrap, measure, true)
                        end
                        if type(measure.SetAlpha) == "function" then
                            pcall(measure.SetAlpha, measure, 0)
                        end
                    end
                end
                local function fitEntryHeight()
                    local contentH = nil
                    if measure ~= nil and type(measure.GetStringHeight) == "function" then
                        local okH, h = pcall(measure.GetStringHeight, measure)
                        if okH and tonumber(h) ~= nil then
                            contentH = tonumber(h) + 2 * inset
                        end
                    end
                    local want = viewH
                    if contentH ~= nil and contentH > want then
                        want = contentH
                    end
                    if type(entry.SetHeight) == "function" then
                        pcall(entry.SetHeight, entry, want)
                    end
                    return want
                end
                ui.fitBuilderEntry = fitEntryHeight
                -- Cursor-following scroll, the graded pattern: typing
                -- or pasting past the view edge scrolls the view with
                -- the caret instead of hiding it.
                if type(entry.SetScript) == "function" then
                    pcall(entry.SetScript, entry, "OnCursorChanged", function(_, _, y, _, h)
                        if scroll == nil or type(scroll.GetVerticalScroll) ~= "function" then
                            return
                        end
                        local okTop, top = pcall(scroll.GetVerticalScroll, scroll)
                        if not okTop then
                            return
                        end
                        top = tonumber(top) or 0
                        local view = viewH
                        if type(scroll.GetHeight) == "function" then
                            local okVH, vh = pcall(scroll.GetHeight, scroll)
                            if okVH and tonumber(vh) ~= nil and tonumber(vh) > 0 then
                                view = tonumber(vh)
                            end
                        end
                        local cy = -(tonumber(y) or 0)
                        local ch = tonumber(h) or 0
                        if cy < top then
                            pcall(scroll.SetVerticalScroll, scroll, cy)
                        elseif cy + ch > top + view then
                            pcall(scroll.SetVerticalScroll, scroll, cy + ch - view)
                        end
                    end)
                end
                -- The whole panel focuses the field, the graded
                -- pattern: an empty tall box still takes clicks
                -- anywhere, not just on the first line.
                local function focusEntry()
                    if type(entry.SetFocus) == "function" then
                        pcall(entry.SetFocus, entry)
                    end
                end
                if type(panel.EnableMouse) == "function" then
                    pcall(panel.EnableMouse, panel, true)
                    if type(panel.SetScript) == "function" then
                        pcall(panel.SetScript, panel, "OnMouseDown", focusEntry)
                    end
                end
                if scroll ~= nil then
                    if type(scroll.EnableMouse) == "function" then
                        pcall(scroll.EnableMouse, scroll, true)
                        if type(scroll.SetScript) == "function" then
                            pcall(scroll.SetScript, scroll, "OnMouseDown", focusEntry)
                        end
                    end
                end
                ui.builderEntry = entry
                if ns._promptQuestion ~= nil and type(entry.SetText) == "function" then
                    pcall(entry.SetText, entry, tostring(ns._promptQuestion))
                    if measure ~= nil and type(measure.SetText) == "function" then
                        pcall(measure.SetText, measure, tostring(ns._promptQuestion))
                    end
                    fitEntryHeight()
                end
                -- 2.3.2 (H3): typing re-assembles live, like Core's intent
                -- box. The entry text is stashed first so every builder
                -- instance (legacy and section pages) assembles the same.
                if type(entry.SetScript) == "function" then
                    pcall(entry.SetScript, entry, "OnTextChanged", function(box)
                        local text = nil
                        if type(box.GetText) == "function" then
                            local okGet, value = pcall(box.GetText, box)
                            if okGet and type(value) == "string" then
                                text = value
                            end
                        end
                        -- 2.3.8 (V1): grow the field with the text, the
                        -- graded pattern, then re-assemble as before.
                        if measure ~= nil and type(measure.SetText) == "function" then
                            pcall(measure.SetText, measure, text or "")
                        end
                        fitEntryHeight()
                        ns._promptQuestion = text
                        self:RefreshPromptBuilder()
                    end)
                end
            end
        end
    end
    questionLine(nil, nil, "Type here and it joins the prompt on the right as you type.")

    if theme ~= nil and type(theme.CreateButton) == "function" then
        local okCopy, copy = pcall(theme.CreateButton, root, "Copy prompt", 160,
            HC_BUILDER_COPY_H, "default", function()
                self:BuilderCopyOutput(ui)
            end)
        if okCopy and copy ~= nil then
            PlaceBelow(copy, below, -HC_BUILDER_COLUMN_GAP)
            below = copy
            ui.builderCopyButton = copy
        end
    end
    questionLine(nil, "disabled", "Selects the full prompt. Ctrl+C to copy.")

    -- Output box: fills the right side from under the title to the
    -- page bottom, Core's relative size. Chromeless scroll (no
    -- slider template) with a wheel script, the Hardcore convention.
    ui.builderOutput = nil
    ui.builderOutputScroll = nil
    ui.builderOutputPanel = nil
    if type(CreateFrame) == "function" then
        local panel = nil
        if theme ~= nil and type(theme.CreatePanel) == "function" then
            local okPanel, made = pcall(theme.CreatePanel, root, "dark", "border")
            if okPanel and made ~= nil then
                panel = made
            end
        end
        if panel == nil then
            local okPlain, made = pcall(CreateFrame, "Frame", nil, root)
            if okPlain and made ~= nil then
                panel = made
            end
        end
        if panel ~= nil then
            pcall(panel.SetPoint, panel, "TOPLEFT", root, "TOPLEFT", outputLeft, -HC_BUILDER_TITLE_DEPTH)
            pcall(panel.SetPoint, panel, "BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
            ui.builderOutputPanel = panel
            local okScroll, scroll = pcall(CreateFrame, "ScrollFrame", nil, panel)
            if okScroll and scroll ~= nil then
                pcall(scroll.SetPoint, scroll, "TOPLEFT", panel, "TOPLEFT", 8, -8)
                pcall(scroll.SetPoint, scroll, "BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
                if type(scroll.EnableMouseWheel) == "function" then
                    pcall(scroll.EnableMouseWheel, scroll, true)
                    if type(scroll.SetScript) == "function" then
                        -- 2.3.3 (H5): clamped like Core - the prompt
                        -- can no longer ride up past its own end.
                        pcall(scroll.SetScript, scroll, "OnMouseWheel", function(box, delta)
                            ClampWheelScroll(box, delta)
                        end)
                    end
                end
                local okEdit, edit = pcall(CreateFrame, "EditBox", nil, scroll)
                if okEdit and edit ~= nil then
                    pcall(edit.SetMultiLine, edit, true)
                    pcall(edit.EnableMouse, edit, true)
                    pcall(edit.EnableKeyboard, edit, false)
                    pcall(edit.SetWidth, edit, math.max(180, paneWidth - outputLeft - 24))
                    if type(edit.SetFontObject) == "function" then
                        pcall(edit.SetFontObject, edit, "GameFontHighlightSmall")
                    end
                    if type(scroll.SetScrollChild) == "function" then
                        pcall(scroll.SetScrollChild, scroll, edit)
                    end
                    if type(scroll.SetVerticalScroll) == "function" then
                        pcall(scroll.SetVerticalScroll, scroll, 0)
                    end
                    ui.builderOutputScroll = scroll
                    ui.builderOutput = edit
                end
            end
        end
    end

    ui.sectionBottom = ui.sectionBottom or {}
    ui.sectionBottom.builder = below
end

-- 2.3.2 (H4): drive the type buttons' selected state the way
-- Core's builder does. Core's CreateTab tints the icon chip near-black
-- ("header") until SetSelected re-tints it ("text" when selected,
-- "muted" when not), so a button that is never selected keeps its
-- stock icon unreadably dark. Marking the active type - and clearing
-- the rest - is what makes the icons readable, and it highlights the
-- current type exactly like Core.
MarkBuilderSelection = function(ui, typeId)
    if type(ui) ~= "table" or type(ui.typeButtons) ~= "table" then
        return
    end
    for id, button in pairs(ui.typeButtons) do
        if type(button) == "table" and type(button.SetSelected) == "function" then
            pcall(button.SetSelected, button, id == typeId)
        end
    end
end

-- One type click: stash the question box, select, rebuild. Shared by
-- every builder instance so the legacy and section pages fill alike.
function ns:BuilderSelectType(ui, typeId)
    if type(ui) == "table" and ui.builderEntry ~= nil
        and type(ui.builderEntry.GetText) == "function"
    then
        local got, text = pcall(ui.builderEntry.GetText, ui.builderEntry)
        if got and type(text) == "string" then
            ns._promptQuestion = text
        end
    end
    ns._promptType = typeId
    MarkBuilderSelection(ui, typeId)
    self:RefreshPromptBuilder()
end

-- Copy focuses the output and selects it all, like Core's Copy; the
-- helper line says Ctrl+C. Returns true when anything was selected.
function ns:BuilderCopyOutput(ui)
    local output = type(ui) == "table" and ui.builderOutput or nil
    if output == nil or type(output.SetFocus) ~= "function" then
        return false
    end
    pcall(output.SetFocus, output)
    if type(output.HighlightText) == "function" then
        pcall(output.HighlightText, output)
        return true
    end
    return false
end

-- Finishes a 2.2 section page: registers it for render/refresh
-- and paints it once.
function ns:FinishSectionPage(page, ui)
    page.HardcoreUI = ui
    self.tabPages[page] = true

    if type(page.HookScript) == "function" then
        pcall(page.HookScript, page, "OnShow", function()
            self:RenderTabPage(page)
        end)
    end

    self:RenderTabPage(page)
    return ui
end

function ns:BuildCheckPage(page)
    local ui, root = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "check"
    self:BuildCheckContent(ui, root)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildRecordsPage(page)
    local ui, root = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "records"
    self:BuildRecordsContent(ui, root)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildGuidePage(page)
    local ui, root = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "guide"
    self:BuildGuideContent(ui, root)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildBuilderPage(page)
    local ui, root, _, wideW = self:BuildSectionShell(page)
    if ui == nil or root == nil then
        return nil
    end
    ui.pageSection = "builder"
    self:BuildBuilderContent(ui, root, wideW)
    return self:FinishSectionPage(page, ui)
end

function ns:BuildTabPage(page)
    local theme = CoreTheme()
    local ui = { rows = {} }

    -- 2.0.1: the 256px center watermark is gone from the tab body. It sat
    -- under ~35 lines of guide text marching straight through it, and no
    -- region of this page is text-free. The 48px header emblem stays.
    ui.watermark = nil

    -- 2.0.1: the whole tab lives in a page-level chromeless wheel-scroll
    -- region (bare ScrollFrame, no slider template), so every section is
    -- reachable at any window size instead of pouring past the frame.
    -- The scroll setup is shared with the 2.2 section pages.
    local shellUi, shellRoot, shellPanelW, shellWideW = self:BuildSectionShell(page)
    ui.rows = shellUi.rows or ui.rows
    ui.pageScroll = shellUi.pageScroll
    ui.pageContent = shellUi.pageContent

    local root = shellRoot
    local panelW = shellPanelW
    local wideW = shellWideW

    -- Section panels: one container per section, parented to the scroll
    -- content; the nav shows exactly one. The fixed left nav lives on
    -- the page itself so it never scrolls away.
    ui.sectionPanels = {}
    ui.sectionBottom = {}
    ui.navGroupButtons = {}
    ui.navSectionButtons = {}
    ui.typeButtons = {}
    local navPanel = nil
    if type(CreateFrame) == "function" then
        local okNav, nav = pcall(CreateFrame, "Frame", nil, page)
        if okNav and nav ~= nil then
            pcall(nav.SetPoint, nav, "TOPLEFT", page, "TOPLEFT", 0, 0)
            pcall(nav.SetPoint, nav, "BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
            pcall(nav.SetWidth, nav, NAV_WIDTH)
            navPanel = nav
        end
        -- Legacy panels follow the legacy list, not the rail order:
        -- the guide panel stands alone here even though the Guide
        -- section is withdrawn from the rail.
        for _, sectionId in ipairs(ns.HARDCORE_LEGACY_ORDER or ns.HARDCORE_SECTION_ORDER or {}) do
            local okPanel, panel = pcall(CreateFrame, "Frame", nil, ui.pageContent or page)
            if okPanel and panel ~= nil then
                pcall(panel.SetPoint, panel, "TOPLEFT", ui.pageContent or page, "TOPLEFT", NAV_WIDTH + 8, 0)
                pcall(panel.SetWidth, panel, panelW)
                ui.sectionPanels[sectionId] = panel
            end
        end
    end
    ui.navPanel = navPanel

    -- Section content rides the shared builders (2.2): the same
    -- widgets, text, and refresh path as the section pages. Only the
    -- root differs (one panel per section on the legacy page).
    root = ui.sectionPanels.check or root
    self:BuildCheckContent(ui, root)

    root = ui.sectionPanels.records or root
    self:BuildRecordsContent(ui, root)

    root = ui.sectionPanels.guide or root
    self:BuildGuideContent(ui, root)

    root = ui.sectionPanels.builder or root
    self:BuildBuilderContent(ui, root, wideW)

    -- Section nav, built last so the content buttons keep their order:
    -- one collapsible group header plus one row per section, Core rail
    -- style. Selecting a row shows exactly that section's panel.
    if navPanel ~= nil then
        local navBelow = nil
        local function NavPlace(widget, indent)
            if widget == nil then
                return
            end
            local x = 8 + (tonumber(indent) or 0)
            if navBelow == nil then
                pcall(widget.SetPoint, widget, "TOPLEFT", navPanel, "TOPLEFT", x, -34)
            else
                pcall(widget.SetPoint, widget, "TOPLEFT", navBelow, "BOTTOMLEFT", x - 8, -2)
            end
            navBelow = widget
        end
        if theme ~= nil and type(theme.CreateText) == "function" then
            local ok, head = pcall(theme.CreateText, navPanel, "GameFontNormal", "text")
            if ok and head ~= nil then
                SetText(head, "HARDCORE")
                NavPlace(head, 0)
            end
        end
        for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
            if type(group) == "table" and type(group.id) == "string" then
                local gid = group.id
                local header = MakeNavRow(theme, navPanel, "", NAV_WIDTH - 16, function()
                    self:ToggleHardcoreGroup(gid)
                end)
                if header ~= nil then
                    NavPlace(header, 0)
                    ui.navGroupButtons[gid] = header
                end
                for _, sectionId in ipairs(group.sections or {}) do
                    local sid = sectionId
                    local row = MakeNavRow(theme, navPanel, "", NAV_WIDTH - 32, function()
                        self:SelectHardcoreSection(sid)
                    end)
                    if row ~= nil then
                        NavPlace(row, 8)
                        ui.navSectionButtons[sid] = row
                    end
                end
            end
        end
    end

    -- Paint the list, show the selected panel, size the content.
    self:RefreshHardcoreNavOn(ui, page)

    page.HardcoreUI = ui
    self.tabPages[page] = true

    if type(page.HookScript) == "function" then
        pcall(page.HookScript, page, "OnShow", function()
            self:RenderTabPage(page)
        end)
    end

    self:RenderTabPage(page)
    return ui
end

-- One entry per line: the latest entries first, "" past the data so
-- fixed widget counts never print stale lines. Empty states keep
-- their honest wording and sit inside the band like any entry.
local function FillLines(widgets, lines)
    if type(widgets) ~= "table" then
        return
    end
    for index, widget in ipairs(widgets) do
        SetText(widget, lines[index] or "")
    end
end

function ns:RefreshRecordWidgets(ui)
    if type(ui) ~= "table" then
        return
    end

    local fallen = nil
    if type(self.GetFallen) == "function" then
        local ok, list = pcall(self.GetFallen)
        if ok and type(list) == "table" then
            fallen = list
        end
    end

    local fallenCount = (type(fallen) == "table") and #fallen or 0
    local fallenLines = {}
    if fallenCount == 0 then
        fallenLines[1] = "The Fallen: none recorded yet."
    else
        for i = fallenCount, math.max(1, fallenCount - 2), -1 do
            local entry = fallen[i]
            local text = nil
            if type(self.FormatFallenCompact) == "function" then
                local ok, compact = pcall(self.FormatFallenCompact, entry)
                if ok and type(compact) == "string" and compact ~= "" then
                    text = compact
                end
            end
            fallenLines[#fallenLines + 1] = text or "A fallen hero (details unreadable)."
        end
    end
    if type(ui.recordBandTitles) == "table" then
        SetText(ui.recordBandTitles.fallen, "The Fallen (" .. tostring(fallenCount) .. ")")
    end
    FillLines(ui.recordFallen, fallenLines)

    local allDeaths = nil
    if type(self.DeathlogAllDeaths) == "function" then
        local ok, pull = pcall(self.DeathlogAllDeaths)
        if ok and type(pull) == "table" then
            allDeaths = pull
        end
    end
    local deathLines = {}
    local deathCount = 0
    if allDeaths ~= nil then
        for _, row in ipairs(allDeaths.realmRows or {}) do
            local text = nil
            if type(self.FormatDeathlogRow) == "function" then
                local ok, line = pcall(self.FormatDeathlogRow, row)
                if ok and type(line) == "string" and line ~= "" then
                    text = line
                end
            end
            deathLines[#deathLines + 1] = text or "A death (details unreadable)."
            deathCount = deathCount + 1
        end
        for _, row in ipairs(allDeaths.personalRows or {}) do
            local text = nil
            if type(self.FormatDeathlogRow) == "function" then
                local ok, line = pcall(self.FormatDeathlogRow, row)
                if ok and type(line) == "string" and line ~= "" then
                    text = line
                end
            end
            deathLines[#deathLines + 1] = text or "A death (details unreadable)."
            deathCount = deathCount + 1
        end
    end
    if deathCount == 0 then
        deathLines[1] = "Deathlog: no deaths recorded yet - the log starts empty and stays honest."
    end
    if type(ui.recordBandTitles) == "table" then
        SetText(ui.recordBandTitles.deathlog, "Deathlog - All Deaths (" .. tostring(deathCount) .. ")")
    end
    FillLines(ui.recordDeathlog, deathLines)

    local deadliest = nil
    if type(self.DeathlogDeadliest) == "function" then
        local ok, stats = pcall(self.DeathlogDeadliest, allDeaths)
        if ok and type(stats) == "table" then
            deadliest = stats
        end
    end
    local deadliestLines = {}
    local deadliestCount = (deadliest ~= nil and type(deadliest.entries) == "table") and #deadliest.entries or 0
    if type(self.HistoryCredit) == "function" then
        local ok, credit = pcall(self.HistoryCredit)
        if ok and type(credit) == "string" and credit ~= "" then
            deadliestLines[#deadliestLines + 1] = credit
        end
    end
    local history = self.DeathlogHistory
    if type(history) == "table" and type(history.creatures) == "table" then
        for i = 1, math.min(#history.creatures, 5) do
            local text = nil
            if type(self.FormatHistoryKiller) == "function" then
                local ok, line = pcall(self.FormatHistoryKiller, history.creatures[i])
                if ok and type(line) == "string" and line ~= "" then
                    text = line
                end
            end
            deadliestLines[#deadliestLines + 1] = text or "A killer (details unreadable)."
        end
    end
    if deadliestCount == 0 then
        deadliestLines[#deadliestLines + 1] = "Local deaths: none recorded yet."
    else
        for i = 1, math.min(deadliestCount, 4) do
            local text = nil
            if type(self.FormatDeadliestEntry) == "function" then
                local ok, line = pcall(self.FormatDeadliestEntry, deadliest.entries[i])
                if ok and type(line) == "string" and line ~= "" then
                    text = line
                end
            end
            deadliestLines[#deadliestLines + 1] = text or "A killer (details unreadable)."
        end
    end
    if type(ui.recordBandTitles) == "table" then
        SetText(ui.recordBandTitles.deadliest, "The Deadliest (" .. tostring(deadliestCount) .. ")")
    end
    FillLines(ui.recordDeadliest, deadliestLines)

    local calls = nil
    if type(self.GetCloseCalls) == "function" then
        local ok, list = pcall(self.GetCloseCalls)
        if ok and type(list) == "table" then
            calls = list
        end
    end

    local callsCount = (type(calls) == "table") and #calls or 0
    local callsLines = {}
    if callsCount == 0 then
        callsLines[1] = "Close calls: none recorded yet."
    else
        for i = callsCount, math.max(1, callsCount - 2), -1 do
            local text = nil
            if type(self.FormatCloseCallCompact) == "function" then
                local ok, compact = pcall(self.FormatCloseCallCompact, calls[i])
                if ok and type(compact) == "string" and compact ~= "" then
                    text = compact
                end
            end
            callsLines[#callsLines + 1] = text or "A close call (details unreadable)."
        end
    end
    if type(ui.recordBandTitles) == "table" then
        SetText(ui.recordBandTitles.calls, "Close calls (" .. tostring(callsCount) .. ")")
    end
    FillLines(ui.recordCalls, callsLines)

    local lifeLines = { "Long Life: no time banked yet - the clock runs while you play.", "" }
    local banked = 0
    if type(self.LongLifeTotal) == "function" and type(self.FormatDuration) == "function" then
        local okTotal, total = pcall(self.LongLifeTotal)
        if okTotal and tonumber(total) ~= nil and tonumber(total) > 0 then
            banked = tonumber(total)
            local okDur, duration = pcall(self.FormatDuration, banked)
            if okDur and type(duration) == "string" and duration ~= "" then
                lifeLines[1] = "Time alive banked: " .. duration .. "."
            end
        end
    end
    if banked > 0 and type(self.LongLifeState) == "function" then
        local okState, state = pcall(self.LongLifeState)
        if okState and type(state) == "table" and type(state.milestones) == "table" then
            local best, bestLevel = nil, nil
            for level, seconds in pairs(state.milestones) do
                if tonumber(seconds) ~= nil
                    and (best == nil or tonumber(seconds) > best)
                then
                    best, bestLevel = tonumber(seconds), level
                end
            end
            if best ~= nil and type(self.FormatDuration) == "function" then
                local okDur, duration = pcall(self.FormatDuration, best)
                if okDur and type(duration) == "string" and duration ~= "" then
                    lifeLines[2] = "Latest milestone: level " .. tostring(bestLevel)
                        .. " at " .. duration .. " alive."
                end
            end
        end
    end
    if type(ui.recordBandTitles) == "table" then
        SetText(ui.recordBandTitles.life, "Long Life")
    end
    FillLines(ui.recordLife, lifeLines)

    if type(ui.recordLedger) == "table" then
        local top = nil
        if type(self.DangerTop) == "function" then
            local ok, list = pcall(self.DangerTop, 3)
            if ok and type(list) == "table" then
                top = list
            end
        end

        local ledgerLines = {}
        if top == nil or #top == 0 then
            ledgerLines[1] = "Danger Ledger: no zones recorded yet - deaths and close calls will pin this map."
        else
            for index, row in ipairs(top) do
                if type(row) == "table" then
                    ledgerLines[#ledgerLines + 1] = tostring(index) .. ". "
                        .. tostring(row.zone or "?") .. " (" .. tostring(tonumber(row.count) or 0) .. ")"
                end
            end
        end
        if type(ui.recordBandTitles) == "table" then
            SetText(ui.recordBandTitles.ledger,
                "Danger Ledger (" .. tostring((type(top) == "table") and #top or 0) .. ")")
        end
        FillLines(ui.recordLedger, ledgerLines)
    end

    if type(ui.guideRaw) == "table" and type(ui.guideWidgets) == "table" then
        local level = 1
        if type(UnitLevel) == "function" then
            local ok, value = pcall(UnitLevel, "player")
            if ok and tonumber(value) ~= nil then
                level = tonumber(value)
            end
        end
        local mineLabel = nil
        if type(self.BandForLevel) == "function" and type(self.BandLabel) == "function" then
            local okBand, band = pcall(self.BandForLevel, level)
            if okBand and band ~= nil then
                local okLabel, label = pcall(self.BandLabel, band)
                if okLabel and type(label) == "string" then
                    mineLabel = label
                end
            end
        end
        for index, raw in ipairs(ui.guideRaw) do
            local widget = ui.guideWidgets[index]
            if widget ~= nil then
                local text = tostring(raw or "")
                if mineLabel ~= nil
                    and string.sub(text, 1, 7) == "Levels "
                    and string.find(text, mineLabel, 1, true) ~= nil
                then
                    text = ">> " .. text
                end
                SetText(widget, text)
            end
        end
    end
end

-- Step-0 fix (2.3): fill EVERY page that owns a builder output, not
-- the first HardcoreUI pairs() happens to land on. With one builder
-- page the behavior is identical; with section hosting the builder
-- page can no longer starve when another page wins the iteration.
function ns:RefreshPromptBuilder()
    local targets = {}
    for page in pairs(self.tabPages or {}) do
        if type(page) == "table" and type(page.HardcoreUI) == "table" then
            local ui = page.HardcoreUI
            if type(ui) == "table" and ui.builderOutput ~= nil then
                targets[#targets + 1] = ui
            end
        end
    end
    if #targets == 0 then
        return
    end

    local result, inputs = self:RunCheck()
    if result == nil or inputs == nil then
        return
    end

    local data = nil
    if type(self.BuildPromptData) == "function" then
        local ok, built = pcall(self.BuildPromptData)
        if ok and type(built) == "table" then
            data = built
        end
    end
    if data == nil then
        return
    end

    local checkText = nil
    if type(self.CompactCheckText) == "function" then
        local ok, text = pcall(self.CompactCheckText, result)
        if ok and type(text) == "string" then
            checkText = text
        end
    end

    if type(data) == "table" and data.zone == nil
        and type(inputs.zone) == "string" and inputs.zone ~= ""
    then
        data.zone = inputs.zone
    end

    local typeId = ns._promptType or "keep_going"
    local question = ns._promptQuestion
    -- The leveling type carries the full Survival Guide now that the
    -- Guide section is withdrawn; every other type assembles exactly
    -- as before.
    local includeGuide = typeId == "level_route"
    local text = nil
    if type(self.AssembleHardcorePrompt) == "function" then
        local ok, assembled = pcall(self.AssembleHardcorePrompt, typeId, data, checkText, question, includeGuide)
        if ok and type(assembled) == "string" then
            text = assembled
        end
    end

    if text ~= nil then
        ns._lastPrompt = text
        for _, ui in ipairs(targets) do
            SetText(ui.builderOutput, text)
        end
    end
end

-- Row verdict color: crimson for vetoes, amber for warnings, the
-- theme default for passes. Neutral means uncolored, exactly as
-- before; 2.3.2 not-checked rows keep it too (neutral text, no
-- Pass wording; the per-check identifier texture is unchanged).
local function PaintRowColor(widget, state)
    if widget == nil or type(widget.SetTextColor) ~= "function" then
        return
    end
    if state ~= "flag" and state ~= "warn" then
        return
    end
    local theme = CoreTheme()
    if theme == nil or type(theme.Color) ~= "function" then
        return
    end
    local name = (state == "flag") and "danger" or "amber"
    local ok, r, g, b = pcall(theme.Color, name)
    if ok and r ~= nil then
        pcall(widget.SetTextColor, widget, r, g, b)
    end
end

-- 2.3.3 (H2): the banner's own muted pair, shared by both states
-- so they read as designed together. Deep desaturated red on a veto,
-- deep desaturated green when READY. Core's palette has no such pair
-- and Core files are out of scope, so the values live here with the
-- banner. Before: theme danger (0.95, 0.42, 0.36) on a veto, theme
-- card (0.09, 0.12, 0.14) when ready. Verdict text, wording, icon,
-- and placement do not change.
ns.VERDICT_BAR_FIX = { 0.45, 0.16, 0.15 }
ns.VERDICT_BAR_READY = { 0.16, 0.32, 0.18 }

-- 2.3.5 (H1): the shown-state family re-asserts itself on every
-- render. Cody's failing run measured section pages selected while
-- the main frame stayed closed (creation under a hidden parent), and
-- a line hidden after creation otherwise stays hidden across
-- re-renders. Re-showing an already-shown widget is a no-op, so this
-- only repairs a hidden state; it never fights the section nav (the
-- nav hides panels, never these lines).
local function EnsureShown(widget)
    if type(widget) ~= "table" then
        return
    end
    if type(widget.IsShown) == "function" then
        local ok, shown = pcall(widget.IsShown, widget)
        if ok and shown == true then
            return
        end
    elseif widget._hidden ~= true then
        return
    end
    if type(widget.Show) == "function" then
        pcall(widget.Show, widget)
    end
end

-- Every Records band line (Close Calls, Long Life, The Fallen,
-- Deathlog, The Deadliest, Danger Ledger) with its band header, and the
-- builder's output box with the scroll and panel Hardcore owns around it.
local function EnsureContentShown(ui)
    if type(ui) ~= "table" then
        return
    end
    for _, setName in ipairs({ "recordFallen", "recordDeathlog", "recordDeadliest", "recordCalls", "recordLife", "recordLedger" }) do
        local set = ui[setName]
        if type(set) == "table" then
            for _, widget in ipairs(set) do
                EnsureShown(widget)
            end
        end
    end
    if type(ui.recordBandTitles) == "table" then
        for _, widget in pairs(ui.recordBandTitles) do
            EnsureShown(widget)
        end
    end
    if type(ui.recordBandBars) == "table" then
        for _, widget in pairs(ui.recordBandBars) do
            EnsureShown(widget)
        end
    end
    EnsureShown(ui.builderOutputPanel)
    EnsureShown(ui.builderOutputScroll)
    EnsureShown(ui.builderOutput)
end

-- The verdict banner follows the verdict: muted red while any veto
-- stands, muted green once the page is READY (warnings included).
local function PaintVerdictBanner(ui, hasVeto)
    if type(ui) ~= "table" then
        return
    end
    ui.verdictBannerState = hasVeto and "fix" or "ready"
    if ui.verdictBanner == nil then
        return
    end
    local bar = hasVeto and ns.VERDICT_BAR_FIX or ns.VERDICT_BAR_READY
    if type(bar) == "table" then
        pcall(ui.verdictBanner.SetColorTexture, ui.verdictBanner,
            bar[1], bar[2], bar[3], 1)
    end
end

function ns:RenderTabPage(page)
    local ui = page.HardcoreUI
    if ui == nil then
        return
    end

    -- 2.3.5 (H1): the shown-state family is re-shown on every render,
    -- covering the initial build, OnShow, and active-tab refresh alike.
    EnsureContentShown(ui)

    -- Size on every render, not just on nav clicks: a section page shown
    -- straight from the rail (OnShow) never passes through the legacy
    -- nav, so without this its scroll content keeps the shell default.
    self:SizeSectionContent(page, ui)

    self:RefreshRecordWidgets(ui)

    local result = LastRun()

    if result == nil then
        SetText(ui.verdict, "No check has run yet on this character. Press Run check - or just level up.")
        for _, row in ipairs(CHECK_ROWS) do
            if ui.rows[row.id] ~= nil then
                local waiting = row.label .. ": waiting for the first run."
                if ui.rowChipPrefix ~= nil and ui.rowChipPrefix[row.id] ~= nil then
                    waiting = ui.rowChipPrefix[row.id] .. waiting
                end
                SetText(ui.rows[row.id], waiting)
                PaintRowColor(ui.rows[row.id], "pass")
            end
        end
        PaintVerdictBanner(ui, false)
        -- 2.3.1 (H2): size again after the refresh lands. The pre-fill
        -- measurement above runs on stale text; this one measures what
        -- the client actually draws, so short pages carry no phantom.
        self:SizeSectionContent(page, ui)
        return
    end

    local isReady = result.verdict == "READY"
    SetText(ui.verdict, "Verdict: " .. tostring(result.verdict))

    local models = RowModel(result)
    local legacy = #models > 0 and models[1].state == "rerun"

    if legacy then
        local line = 1
        local widgets = {}
        for _, row in ipairs(CHECK_ROWS) do
            if ui.rows[row.id] ~= nil then
                widgets[#widgets + 1] = ui.rows[row.id]
            end
        end
        for _, model in ipairs(models) do
            if widgets[line] == nil then
                break
            end
            SetText(widgets[line], tostring(model.reason))
            line = line + 1
        end
    else
        -- 2.3.5 (H3): models key by row id - a scoped-out row has no
        -- model, so positional indexing would misalign the rows after
        -- it. Scoped-out rows hide (row and icon) with followers
        -- re-anchored under the last visible row, so absence leaves no
        -- gap; present rows re-show for toon switches both ways.
        local byId = {}
        for _, model in ipairs(models) do
            if type(model) == "table" and model.id ~= nil then
                byId[model.id] = model
            end
        end
        local lastWidget = nil
        for _, row in ipairs(CHECK_ROWS) do
            local widget = ui.rows[row.id]
            local model = byId[row.id]
            if widget == nil then
                -- no widget built for this row: nothing to fill or hide.
            elseif model == nil then
                -- 2.3.5 (H3): the scoped-out row hides (and its icon);
                -- the run row re-pins below under the last visible row.
                if type(widget.Hide) == "function" then
                    pcall(widget.Hide, widget)
                end
                local icon = ui.rowIcons ~= nil and ui.rowIcons[row.id] or nil
                if type(icon) == "table" and type(icon.Hide) == "function" then
                    pcall(icon.Hide, icon)
                end
            else
                lastWidget = widget
                if type(widget.Show) == "function" then
                    pcall(widget.Show, widget)
                end
                local icon = ui.rowIcons ~= nil and ui.rowIcons[row.id] or nil
                if type(icon) == "table" and type(icon.Show) == "function" then
                    pcall(icon.Show, icon)
                end
                local prefix = "Pass: "
                if model.state == "flag" then
                    prefix = "FLAGGED: "
                elseif model.state == "warn" then
                    prefix = "Warning: "
                elseif model.state == "unknown" then
                    prefix = "Not checked: "
                end
                local text = model.label .. " - " .. prefix .. tostring(model.reason)
                if type(model.details) == "string" and model.details ~= "" then
                    text = text .. " " .. model.details
                end
                if ui.rowChipPrefix ~= nil and ui.rowChipPrefix[row.id] ~= nil then
                    text = ui.rowChipPrefix[row.id] .. text
                end
                SetText(widget, text)
                PaintRowColor(widget, model.state)
            end
        end
        -- 2.3.5 (H3): the run row follows the last visible check row
        -- under its build offsets, so a scoped trailing row closes the
        -- gap and a returning row restores it. The sizing below walks
        -- the button's own anchors, so the content height follows.
        local leadButton = ui.runButton or ui.exportButton
        if lastWidget ~= nil and type(leadButton) == "table"
            and type(leadButton.ClearAllPoints) == "function"
            and type(leadButton.SetPoint) == "function"
        then
            pcall(leadButton.ClearAllPoints, leadButton)
            pcall(leadButton.SetPoint, leadButton, "TOPLEFT",
                lastWidget, "BOTTOMLEFT", 0, -12)
            if ui.sectionBottom ~= nil then
                ui.sectionBottom.check = leadButton
            end
        end
    end

    if ui.verdict ~= nil and type(ui.verdict.SetTextColor) == "function" then
        -- Verdict color follows Core's palette names: accent on READY,
        -- crimson on a veto (2.3.1), matching the banner.
        local theme = CoreTheme()
        if theme ~= nil and type(theme.Color) == "function" then
            local ok, r, g, b = pcall(theme.Color, isReady and "accent" or "danger")
            if ok and r ~= nil then
                pcall(ui.verdict.SetTextColor, ui.verdict, r, g, b)
            end
        end
    end
    PaintVerdictBanner(ui, not isReady)

    -- The old single-page render still works with the nav present: it
    -- repaints the list, keeps the selected panel, and sizes to it.
    self:RefreshHardcoreNavOn(ui, page)
    -- 2.3.1 (H2): measure after every refresh, not before. Text set
    -- above changes widget heights; sizing here matches the scroll
    -- range to what is actually drawn.
    self:SizeSectionContent(page, ui)
end

function ns:RenderActiveTab()
    for page in pairs(self.tabPages or {}) do
        if page ~= nil and type(page.IsVisible) ~= "function" then
            self:RenderTabPage(page)
        elseif page ~= nil then
            local ok, visible = pcall(page.IsVisible, page)
            if ok and visible then
                self:RenderTabPage(page)
            end
        end
    end
end

function ns:BuildTabSettings(card, width, localY)
    local theme = CoreTheme()

    if theme ~= nil and type(theme.CreateToggle) == "function" then
        local toggles = {
            {
                label = "This character is Hardcore",
                desc = "Counts this character as Hardcore for the memorial. Pre-launch stand-in until the February 4 launch signal lands.",
                get = function() return type(ns.IsHardcoreMode) == "function" and ns:IsHardcoreMode() == true end,
                set = function(value)
                    if type(ns.SetHardcoreFlag) == "function" then
                        ns:SetHardcoreFlag(value)
                    end
                end,
            },
            {
                label = "Guardian warnings",
                desc = "Warns in chat when a new check flag appears. One warning per flag until it clears.",
                get = function() return type(ns.GuardianWanted) == "function" and ns.GuardianWanted() ~= false end,
                set = function(value)
                    if type(ns.SetGuardianWanted) == "function" then
                        ns.SetGuardianWanted(value)
                    end
                end,
            },
        }

        for _, spec in ipairs(toggles) do
            local ok, toggle = pcall(theme.CreateToggle, card, spec.label, function(button)
                local value = false
                if type(button.GetChecked) == "function" then
                    local got, checked = pcall(button.GetChecked, button)
                    if got then
                        value = checked == true
                    end
                end
                spec.set(value)
            end)
            if ok and toggle ~= nil then
                pcall(toggle.SetPoint, toggle, "TOPLEFT", card, "TOPLEFT", 10, localY)
                if type(toggle.SetChecked) == "function" then
                    local got, value = pcall(spec.get)
                    if got then
                        pcall(toggle.SetChecked, toggle, value == true)
                    end
                end
                local hint = MakeText(theme, card, "GameFontHighlightSmall", "muted")
                if hint ~= nil then
                    pcall(hint.SetPoint, hint, "TOPLEFT", card, "TOPLEFT", 58, localY - 14)
                    pcall(hint.SetPoint, hint, "TOPRIGHT", card, "TOPRIGHT", -10, localY - 14)
                    SetText(hint, spec.desc)
                end
                localY = localY - 52
            end
        end
    end

    local lines = {
        "Hardcore runs a survival scan on every level-up and on demand (/dhc check): gear, zone, consumables, talents, durability, bag space, hearthstone, and ranged weapon - the ranged row only for classes with a ranged slot.",
        string.format("It flags gear lag over %d average or %d on one slot, low zones, low consumables, banked points, and worn gear.",
            tonumber(self.GEAR_AVG_LAG_MAX) or 10, tonumber(self.GEAR_SLOT_LAG_MAX) or 15),
        "Turning Hardcore off here hides its tab and home card. Saved results stay, and /dhc check keeps working while hidden.",
    }

    for _, text in ipairs(lines) do
        local widget = MakeText(theme, card, "GameFontHighlightSmall", "muted")
        if widget == nil then
            break
        end
        pcall(widget.SetPoint, widget, "TOPLEFT", card, "TOPLEFT", 10, localY)
        pcall(widget.SetPoint, widget, "TOPRIGHT", card, "TOPRIGHT", -10, localY)
        SetText(widget, text)
        localY = localY - 30
    end

    return localY
end

function ns:OpenHardcoreTab()
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return false
    end

    local core = _G.Dossier
    local mainFrame = core and core.UI and core.UI.MainFrame
    if type(mainFrame) ~= "table" or type(mainFrame.ShowTab) ~= "function" then
        return false
    end

    local ok = pcall(mainFrame.ShowTab, mainFrame, self.HARDCORE_TAB_ID)
    return ok == true
end

-- Selects a section and shows its panel. Selecting a section opens its
-- group, both ways like Core's rail; unknown ids are refused.
function ns:SelectHardcoreSection(sectionId)
    if type(ns.HARDCORE_SECTIONS) ~= "table" or ns.HARDCORE_SECTIONS[sectionId] == nil then
        return false
    end
    ns._hardcoreSection = sectionId
    ns._hardcoreGroups = ns._hardcoreGroups or {}
    for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
        if type(group) == "table" then
            for _, id in ipairs(group.sections or {}) do
                if id == sectionId then
                    ns._hardcoreGroups[group.id] = true
                end
            end
        end
    end
    self:RefreshHardcoreNav()
    return true
end

-- Toggles a section group open and closed.
function ns:ToggleHardcoreGroup(groupId)
    ns._hardcoreGroups = ns._hardcoreGroups or {}
    ns._hardcoreGroups[groupId] = not ns._hardcoreGroups[groupId]
    self:RefreshHardcoreNav()
end

function ns:RefreshHardcoreNav()
    for page in pairs(self.tabPages or {}) do
        if type(page) == "table" and type(page.HardcoreUI) == "table" then
            self:RefreshHardcoreNavOn(page.HardcoreUI, page)
        end
    end
end

-- Repaints the section list, shows exactly the selected panel, and
-- resizes the scroll content to it. Page is optional: without geometry
-- the paint still lands.
function ns:RefreshHardcoreNavOn(ui, page)
    if type(ui) ~= "table" then
        return
    end
    local selected = ns._hardcoreSection or "check"
    if type(ns.HARDCORE_SECTIONS) ~= "table" or ns.HARDCORE_SECTIONS[selected] == nil then
        selected = "check"
        ns._hardcoreSection = selected
    end
    ns._hardcoreGroups = ns._hardcoreGroups or {}
    if type(ui.navGroupButtons) == "table" then
        for groupId, button in pairs(ui.navGroupButtons) do
            local title = nil
            for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
                if type(group) == "table" and group.id == groupId then
                    title = group.title
                end
            end
            title = type(title) == "string" and title or tostring(groupId)
            local open = ns._hardcoreGroups[groupId] ~= false
            PaintNavRow(button, (open and "- " or "+ ") .. string.upper(title), false)
        end
    end
    if type(ui.navSectionButtons) == "table" then
        for sectionId, button in pairs(ui.navSectionButtons) do
            PaintNavRow(button, NavSectionTitle(sectionId), sectionId == selected)
            if type(button.Show) == "function" and type(button.Hide) == "function" then
                local visible = false
                for _, group in ipairs(ns.HARDCORE_SECTION_GROUPS or {}) do
                    if type(group) == "table" and ns._hardcoreGroups[group.id] ~= false then
                        for _, id in ipairs(group.sections or {}) do
                            if id == sectionId then
                                visible = true
                            end
                        end
                    end
                end
                if visible then
                    pcall(button.Show, button)
                else
                    pcall(button.Hide, button)
                end
            end
        end
    end
    if type(ui.sectionPanels) == "table" then
        for sectionId, panel in pairs(ui.sectionPanels) do
            if type(panel) == "table" then
                if sectionId == selected then
                    if type(panel.Show) == "function" then
                        pcall(panel.Show, panel)
                    end
                else
                    if type(panel.Hide) == "function" then
                        pcall(panel.Hide, panel)
                    end
                end
            end
        end
    end
    -- Step-0 fix (2.2): switching sections resets the page scroll.
    -- Without it a stale offset from taller content (the Guide) leaves
    -- a short panel's content above the viewport: correct marker, blank
    -- pane. Section pages own their scroll each, so the reset only
    -- applies to the legacy stacked page (the only ui with panels).
    if type(ui.sectionPanels) == "table"
        and type(ui.pageScroll) == "table"
        and type(ui.pageScroll.SetVerticalScroll) == "function"
    then
        pcall(ui.pageScroll.SetVerticalScroll, ui.pageScroll, 0)
    end
    if type(page) == "table" then
        self:SizeSectionContent(page, ui)
    end
end

-- Resolves a widget's top edge relative to the scroll content through
-- the TOPLEFT anchor chain PlaceBelow builds. Anchors exist whether the
-- page is shown or not, so this works on hidden section pages where
-- GetTop/GetBottom return nil - the Step-0 root cause of the 1400px
-- fallback persisting into a page of infinite white.
local function ChainTop(widget, root, seen)
    if widget == nil then
        return nil
    end
    if widget == root then
        return 0
    end
    if type(widget.GetPoint) ~= "function" then
        return nil
    end
    seen = seen or {}
    if seen[widget] then
        return nil
    end
    seen[widget] = true
    local ok, point, rel, relPoint, x, y = pcall(widget.GetPoint, widget, 1)
    if not ok or (point ~= "TOPLEFT" and point ~= "BOTTOMLEFT") then
        return nil
    end
    if type(rel) ~= "table" then
        if type(widget.GetParent) ~= "function" then
            return nil
        end
        local okP, p = pcall(widget.GetParent, widget)
        if not okP or type(p) ~= "table" then
            return nil
        end
        rel, relPoint = p, point
    end
    local base
    if rel == root then
        if relPoint == "TOPLEFT" or relPoint == "TOPRIGHT" then
            base = 0
        else
            return nil
        end
    else
        base = ChainTop(rel, root, seen)
        if base == nil then
            return nil
        end
        if relPoint == "BOTTOMLEFT" or relPoint == "BOTTOMRIGHT" then
            local h = nil
            if type(rel.GetHeight) == "function" then
                local okH, hv = pcall(rel.GetHeight, rel)
                if okH and tonumber(hv) ~= nil then
                    h = tonumber(hv)
                end
            end
            if h == nil then
                return nil
            end
            base = base + h
        elseif relPoint ~= "TOPLEFT" and relPoint ~= "TOPRIGHT" then
            return nil
        end
    end
    return base - (tonumber(y) or 0)
end

-- Sizes the scroll content to the selected section's real rendered
-- height, per page, measured from the anchor chain after the refresh
-- lands. No floor: short pages size to their exact content, so the
-- range collapses to nothing instead of idling at 400px. The content
-- still fills the visible scroll (bottom-anchored output rides it),
-- which adds no range: filling to exactly the viewport is a zero
-- range, not a phantom. The 400 survives only for degenerate sections
-- (unmeasurable chain), where a collapsed scroll would be worse.
function ns:SizeSectionContent(page, ui)
    if type(page) ~= "table" or type(ui) ~= "table" then
        return
    end
    -- A single-section page sizes to its own section: the global rail
    -- selection belongs to the legacy stacked page (pageSection nil).
    -- Without this, viewing the builder page while "check" is selected
    -- measures a missing bottom and collapses the scroll.
    local selected = ui.pageSection or ns._hardcoreSection or "check"
    local bottom = ui.sectionBottom and ui.sectionBottom[selected] or nil
    local contentH = nil
    if type(bottom) == "table" and ui.pageContent ~= nil then
        local top = ChainTop(bottom, ui.pageContent, {})
        local h = nil
        if type(bottom.GetHeight) == "function" then
            local okH, hv = pcall(bottom.GetHeight, bottom)
            if okH and tonumber(hv) ~= nil then
                h = tonumber(hv)
            end
        end
        if top ~= nil and h ~= nil then
            contentH = top + h + 24
        end
    end
    -- Fill the viewport when the content is shorter: the output box
    -- mirrors Core by running to the page bottom, and a content that
    -- ends exactly at the viewport carries no range.
    if contentH ~= nil and type(ui.pageScroll) == "table"
        and type(ui.pageScroll.GetHeight) == "function"
    then
        local okS, scrollH = pcall(ui.pageScroll.GetHeight, ui.pageScroll)
        if okS and tonumber(scrollH) ~= nil and tonumber(scrollH) > contentH then
            contentH = tonumber(scrollH)
        end
    end
    if contentH == nil then
        contentH = 400
    end

    if ui.pageContent ~= nil then
        pcall(ui.pageContent.SetHeight, ui.pageContent, contentH)
    end
    -- The legacy stacked page hosts one panel per section; each panel
    -- sizes to its own chain so bottom-anchored content (the builder
    -- output) has a real bottom on every panel, shown or not.
    if type(ui.sectionPanels) == "table" then
        for sectionId, panel in pairs(ui.sectionPanels) do
            local panelBottom = ui.sectionBottom and ui.sectionBottom[sectionId] or nil
            if type(panel) == "table" and type(panelBottom) == "table" then
                local top = ChainTop(panelBottom, panel, {})
                local h = nil
                if type(panelBottom.GetHeight) == "function" then
                    local okH, hv = pcall(panelBottom.GetHeight, panelBottom)
                    if okH and tonumber(hv) ~= nil then
                        h = tonumber(hv)
                    end
                end
                if top ~= nil and h ~= nil then
                    pcall(panel.SetHeight, panel, top + h + 24)
                end
            end
        end
    end
end

function ns:HomeRoute()
    if not self:OpenHardcoreTab() then
        local result, inputs = self:RunCheck()
        if result ~= nil then
            self:Report(result, inputs)
        end
        return
    end

    local result, inputs = self:RunCheck()
    if result ~= nil and inputs ~= nil then
        self:RenderActiveTab()
        if not self:ShowExportFor(result, inputs) then
            self:Report(result, inputs)
        end
    end
end

function ns:OnVariantSlash(args)
    local word = string.lower(string.gsub(tostring(args or ""), "^%s*(.-)%s*$", "%1"))

    if word == "check" then
        local result, inputs = self:RunCheck()
        if result ~= nil and inputs ~= nil then
            if not self:ShowExportFor(result, inputs) then
                self:Report(result, inputs)
            end
        end
        return true
    end

    if self:OpenHardcoreTab() then
        return true
    end

    local result, inputs = self:RunCheck()
    if result ~= nil then
        self:Report(result, inputs)
    end
    return true
end
