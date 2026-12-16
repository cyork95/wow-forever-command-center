local _, ns = ...

local U = ns.utils

-- Reads Kerzo's Gold Tracker ledger. Field names are Spanish: personaje is
-- the character name, variacion is the change amount, monedaID is the
-- currency ID (0 is gold), concepto/categoria are description/category, and
-- fechaCorta plus timestamp say when. The ledger holds opening-balance
-- entries per character and currency, so "latest known gold" is the balance
-- of each character's most recent gold entry. Never prints the raw ledger:
-- callers get per-character balances, an account total, and a summary by
-- category. The SavedVariables file is named KerzoGoldTracker.lua.
local GOLD_CURRENCY_ID = 0

local function LedgerTable()
    local log = _G and _G.KerzoGoldLog

    if type(log) ~= "table" then
        return nil
    end

    if type(log.Transacciones) == "table" then
        return log.Transacciones
    end

    return nil
end

local function EntryCharacter(entry)
    if U.IsNonEmptyString(entry.personaje) then
        return entry.personaje
    end

    if U.IsNonEmptyString(entry.character) then
        return entry.character
    end

    return nil
end

local function EntryCurrency(entry)
    local id = U.ToSafeNumber(entry.monedaID)

    if id == nil then
        id = U.ToSafeNumber(entry.currencyID)
    end

    return id or GOLD_CURRENCY_ID
end

local function EntryBalance(entry)
    return U.ToSafeNumber(entry.saldoCuenta)
        or U.ToSafeNumber(entry.saldoResultante)
end

local function EntryTime(entry)
    return U.ToSafeNumber(entry.timestamp)
end

local function EntryCategory(entry)
    if U.IsNonEmptyString(entry.categoria) then
        return entry.categoria
    end

    if U.IsNonEmptyString(entry.category) then
        return entry.category
    end

    if U.IsNonEmptyString(entry.concepto) then
        return entry.concepto
    end

    return "Uncategorized"
end

local function ReadLedger(H)
    local ledger = LedgerTable()

    if not ledger then
        return nil
    end

    local latest = {}
    local categories = {}
    local categoryOrder = {}
    local net = {}
    local netCount = 0
    local entries = 0
    local firstTime = nil
    local lastTime = nil

    for _, entry in ipairs(ledger) do
        if type(entry) == "table" then
            local name = EntryCharacter(entry)

            if name ~= nil then
                entries = entries + 1

                local currency = EntryCurrency(entry)
                local time = EntryTime(entry)
                local balance = EntryBalance(entry)
                local change = U.ToSafeNumber(entry.variacion) or 0
                local category = EntryCategory(entry)

                local key = name .. "\001" .. tostring(currency)
                local row = latest[key]

                if not row or (time ~= nil and (row.time == nil or time >= row.time)) then
                    latest[key] = {
                        character = name,
                        currency = currency,
                        balance = balance,
                        time = time,
                    }
                end

                if not categories[category] then
                    categories[category] = { total = 0, count = 0 }
                    table.insert(categoryOrder, category)
                end

                categories[category].total = categories[category].total + change
                categories[category].count = categories[category].count + 1

                if currency == GOLD_CURRENCY_ID then
                    if not net[name] then
                        net[name] = { total = 0, count = 0 }
                    end

                    net[name].total = net[name].total + change
                    net[name].count = net[name].count + 1
                    netCount = netCount + 1
                end

                if time ~= nil then
                    if firstTime == nil or time < firstTime then
                        firstTime = time
                    end

                    if lastTime == nil or time > lastTime then
                        lastTime = time
                    end
                end
            end
        end
    end

    if entries == 0 then
        return nil
    end

    local characters = {}
    local accountGold = 0
    local hasGold = false
    local otherBalances = {}

    for _, row in pairs(latest) do
        if row.currency == GOLD_CURRENCY_ID then
            characters[row.character] = {
                balance = row.balance,
                time = row.time,
                net = net[row.character] and net[row.character].total or nil,
            }

            if row.balance ~= nil then
                accountGold = accountGold + row.balance
                hasGold = true
            end
        elseif row.balance ~= nil then
            table.insert(otherBalances, {
                character = row.character,
                currency = row.currency,
                balance = row.balance,
            })
        end
    end

    table.sort(otherBalances, function(a, b)
        if a.character ~= b.character then
            return a.character < b.character
        end

        return a.currency < b.currency
    end)

    table.sort(categoryOrder, function(a, b)
        return math.abs(categories[a].total) > math.abs(categories[b].total)
    end)

    return {
        entries = entries,
        characters = characters,
        accountGold = hasGold and accountGold or nil,
        otherBalances = otherBalances,
        netCount = netCount,
        categories = categories,
        categoryOrder = categoryOrder,
        firstTime = firstTime,
        lastTime = lastTime,
    }
end

ns.Companions:Register({
    id = "kerzogold",
    title = "Kerzo's Gold Tracker",
    addons = { "KerzoGoldTracker" },
    adds = "Latest known gold per character, the account total, and a summary by category, as its own export section.",

    ReadLedger = function(_, H)
        return ReadLedger(H)
    end,

    Collect = function(_, H)
        local data = ReadLedger(H)

        if not data then
            return {}
        end

        return {
            string.format(
                "Gold ledger ready: %s.",
                H.Plural(data.entries, "entry")
            ),
        }
    end,
})
