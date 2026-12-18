local _, ns = ...

local C = ns.constants

-- Auction House tab (WP7): the SAME Auction House Advice the export
-- computes -- one engine, two presentations. The tab calls the same
-- Collect() as the export section and renders it through the same
-- TextFormatter:AddAuctionAdvice renderer, so identical inputs give
-- identical buckets, figures, and flags. No duplicated math, no second
-- thresholds. Advisory display only: no posting, no item movement, no
-- Auction House interaction. Refresh happens on tab open and on the
-- Refresh button only -- never on bag-change or other live events.
local AuctionView = {}

local function GetFormatter()
    return ns.Formatters
        and ns.Formatters.TextFormatter
end

local function GetAdvice()
    return ns.Data
        and ns.Data.AuctionAdvice
end

local function GetCompanions()
    return ns.Companions
end

local function ToSafeNumber(value)
    local numberValue = tonumber(value)

    if numberValue == nil then
        return nil
    end

    if numberValue ~= numberValue
        or numberValue == math.huge
        or numberValue == -math.huge
    then
        return nil
    end

    return numberValue
end

local function IsNonEmptyString(value)
    return type(value) == "string"
        and value ~= ""
end

-- PriceTracker counts as present when its addon is loaded, even before
-- it has recorded any prices (that is the nodata state, not absence).
local function TrackerPresent(companions)
    if type(companions.GetAll) ~= "function"
        or type(companions.IsAvailable) ~= "function"
    then
        return false
    end

    local ok, definitions = pcall(companions.GetAll, companions)

    if not ok
        or type(definitions) ~= "table"
    then
        return false
    end

    for _, definition in ipairs(definitions) do
        if type(definition) == "table"
            and definition.id == "pricetracker"
        then
            local availableOk, available = pcall(
                companions.IsAvailable,
                companions,
                definition
            )

            return availableOk
                and available == true
        end
    end

    return false
end

-- The four explicit tab states. Returns the state plus the collected
-- data (nil unless data was collected).
function AuctionView:ResolveState()
    local companions = GetCompanions()
    local advice = GetAdvice()

    if not companions
        or type(companions.IsEnabled) ~= "function"
        or not companions:IsEnabled("auctionadvice")
    then
        return "off", nil
    end

    if not TrackerPresent(companions) then
        return "notracker", nil
    end

    if not advice
        or type(advice.Collect) ~= "function"
    then
        return "nodata", nil
    end

    local ok, data = pcall(advice.Collect, advice)

    if not ok
        or type(data) ~= "table"
        or data.companionActive ~= true
    then
        return "nodata", nil
    end

    return "data", data
end

local function CollectLatestDay(data)
    local latest = nil

    local function Consider(day)
        day = ToSafeNumber(day)

        if day ~= nil
            and (latest == nil or day > latest)
        then
            latest = day
        end
    end

    if type(data) == "table" then
        local buckets = data.buckets or {}

        for _, list in pairs(buckets) do
            if type(list) == "table" then
                for _, entry in ipairs(list) do
                    if type(entry) == "table"
                        and type(entry.summary) == "table"
                    then
                        Consider(entry.summary.latest)
                        Consider(entry.summary.latestAll)
                    end
                end
            end
        end

        for _, entry in ipairs(data.deHeld or {}) do
            if type(entry) == "table"
                and type(entry.summary) == "table"
            then
                Consider(entry.summary.latest)
                Consider(entry.summary.latestAll)
            end
        end

        Consider(data.currentDay)
    end

    return latest
end

-- Inverse of the 4.0 day-epoch conversion (SCAN_DAY_0 = local midnight
-- 2020-01-01): turns a PriceTracker day number back into a calendar date.
local function DayToDate(day)
    if type(time) ~= "function"
        or type(date) ~= "function"
    then
        return nil
    end

    local ok, origin = pcall(time, { year = 2020, month = 1, day = 1 })

    if not ok then
        return nil
    end

    origin = ToSafeNumber(origin)

    if origin == nil then
        return nil
    end

    local okDate, text = pcall(
        date,
        "%Y-%m-%d",
        origin + (ToSafeNumber(day) or 0) * 86400
    )

    if not okDate
        or not IsNonEmptyString(text)
    then
        return nil
    end

    return text
end

-- The golden-match seam: the tab's body lines come from the same renderer
-- the export section uses. Returns the data-through note plus body lines.
function AuctionView:BuildDisplayLines(formatter, data)
    local lines = {}

    if formatter == nil
        or type(formatter.AddAuctionAdvice) ~= "function"
        or type(data) ~= "table"
    then
        return nil, lines
    end

    local ok = pcall(formatter.AddAuctionAdvice, formatter, lines, data)

    if not ok then
        return nil, {}
    end

    local day = CollectLatestDay(data)
    local note = nil

    if day ~= nil then
        local text = DayToDate(day)

        if text ~= nil then
            note = string.format(C.TEXT.AH_THROUGH, text)
        else
            note = string.format(C.TEXT.AH_THROUGH_DAY, tostring(day))
        end
    end

    return note, lines
end

function AuctionView:Build(page)
    local Theme = ns.Theme

    local note = Theme.CreateText(page, "GameFontHighlightSmall", "muted")
    note:SetPoint("TOPLEFT", 0, 0)
    note:SetWidth(500)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)

    local refresh = Theme.CreateButton(page, C.TEXT.AH_REFRESH, 90, 22, "default", function()
        self:Refresh()
    end)
    refresh:SetPoint("TOPRIGHT", 0, 0)

    local box = Theme.CreateScrollText(page, "DossierAuctionScrollFrame", "GameFontHighlightSmall")
    box:SetPoint("TOPLEFT", 0, -48)
    box:SetPoint("BOTTOMRIGHT", 0, 0)

    self.page = page
    self.note = note
    self.box = box
    self.refreshButton = refresh
end

function AuctionView:Refresh()
    if not self.page then
        return
    end

    local state, data = self:ResolveState()

    if state == "off" then
        if self.note then
            self.note:SetText("")
        end

        if self.box then
            self.box:SetText(C.TEXT.AH_OFF)
        end

        return
    end

    if state == "notracker" then
        if self.note then
            self.note:SetText("")
        end

        if self.box then
            self.box:SetText(C.TEXT.AH_NO_TRACKER)
        end

        return
    end

    if state ~= "data" then
        if self.note then
            self.note:SetText("")
        end

        if self.box then
            self.box:SetText(C.TEXT.AH_NO_DATA)
        end

        return
    end

    local noteText, lines = self:BuildDisplayLines(GetFormatter(), data)

    if self.note then
        self.note:SetText(noteText or "")
    end

    if self.box then
        self.box:SetText(table.concat(lines or {}, "\n"))
    end
end

ns:RegisterModule("UI.AuctionView", AuctionView)

ns.UI = ns.UI or {}
ns.UI.AuctionView = AuctionView
