-- Harness fixtures: Orinis Starhollow (Skyborne Hunter, level 24, realm 91).
-- Fake data only, modelled on the owner's verified facts:
--   * Auctionator PriceTracker DB holds small values (prices ~1,100-7,500
--     copper, day counters ~2,522, item keys like "gr:15971:28").
--   * KerzoGoldTracker ledger values are small (largest seen ~1.59M copper).
--   * TheFishingLogDB holds spot records plus counter-like fields. The four
--     stats fields below sum to EXACTLY 716641504673 through the 2.3.0
--     SumCounters reader (verified by the harness at load):
--       firstCatch      1764000000  (Unix seconds; key holds "catch")
--       lastCatch       1765658400  (Unix seconds; key holds "catch")
--       totalTimeFishedUs 713111845431 (cumulative fishing time in
--                         microseconds, ~8.25 days; key holds "total"+"fish")
--       totalCaught            842  (real catch count)
--     None of these appears literally as 716641504673 in any SavedVariables
--     table; the overflowing value is COMPUTED by the collector, matching
--     the in-game report.

AUCTIONATOR_PRICETRACKER_DB = {
    ["gr:15971:28"] = { price = 7500, dayCount = 2522 },
    ["gr:12345:12"] = { price = 1100, dayCount = 2522 },
    [15971] = { price = 3200 },
}

AUCTIONATOR_PRICETRACKER_HISTORY_DB = nil

KerzoGoldLog = {
    Transacciones = {
        {
            personaje = "Orinis",
            monedaID = 0,
            variacion = 12500,
            saldoCuenta = 1590000,
            timestamp = 1765658400,
            categoria = "Questing",
            concepto = "Quest reward",
            fechaCorta = "2026-12-12",
        },
        {
            personaje = "Orinis",
            monedaID = 0,
            variacion = -250,
            saldoCuenta = 1575000,
            timestamp = 1765659000,
            categoria = "Vendor",
            concepto = "Repairs",
            fechaCorta = "2026-12-12",
        },
    },
}

TheFishingLogDB = {
    spotWhere = {
        ["Elwynn:44.1:51.2"] = { zone = "Elwynn Forest", map = 1430, x = 44.1, y = 51.2 },
        ["Elwynn:45.6:52.3"] = { zone = "Elwynn Forest", map = 1430, x = 45.6, y = 52.3 },
        ["Westfall:61.0:19.4"] = { zone = "Westfall", map = 1436, x = 61.0, y = 19.4 },
    },
    stats = {
        -- NOTE: the two timestamps carry ".0" only to defeat the harness
        -- engine's 32-bit integer emulation (mid-sum wrapping). In game,
        -- every Lua number is a double, so 1764000000 == 1764000000.0.
        totalCaught = 842,
        firstCatch = 1764000000.0,
        lastCatch = 1765658400.0,
        totalTimeFishedUs = 713111845431,
        heaviestCatch = "3.2 lbs",
        favouriteLure = "Bright Baubles",
    },
}

Questie = {
    db = {
        char = {
            journey = {
                { Event = "Quest", SubType = "Accept", Quest = 1234, Level = 23, Timestamp = 1765570000 },
                { Event = "Quest", SubType = "Complete", Quest = 1234, Level = 23, Timestamp = 1765573600 },
                { Event = "Level", NewLevel = 24, Timestamp = 1765580000 },
            },
        },
    },
}

ATTCharacterData = {
    ["Player-91-00003A21"] = {
        name = "Orinis",
        lvl = 24,
        totalTimePlayed = 716641,
        lastPlayed = 1765658400,
        Deaths = 3,
        Quests = { [111] = 1, [222] = 1 },
        Exploration = { [44] = 1 },
        FlightPaths = { [6] = 1 },
        Achievements = { [55] = 1 },
        Mounts = {},
        BattlePets = {},
        Toys = {},
        Titles = {},
    },
}

ATTAccountWideData = {
    Sources = { [156294] = 1, [159424] = 1 },
}

ForeverDungeonJournalDB = {
    rpgAccount = {
        rpgBosses = {
            Deadmines = { [123] = true, [124] = true },
        },
        rpgMaps = { Deadmines = true },
        scarletDoors = {},
        runLogNames = {},
    },
}

-- Sparse linked profile: only a name and one about line. TRP3_Register is
-- left empty, exactly as observed on the owner's machine: pre-2.3.2 the
-- reader looked only there and the section silently stayed out of the
-- export even though this profile exists.
TRP3_Profiles = {
    ["p1-orinis"] = {
        profileName = "Orinis Starhollow",
        characteristics = {
            FN = "Orinis",
            LN = "Starhollow",
        },
        about = "A young Skyborne hunter learning the forests.",
    },
}

TRP3_Characters = {
    ["Orinis-Forever"] = "p1-orinis",
}

TRP3_Register = {
    profiles = {},
}

KillDexCharDB = {
    mobs = {
        ["Creature-0-1430-0-11-1234-000001"] = {
            name = "Kobold Vermin",
            kills = 12,
            gold = 345,
            creatureType = "Humanoid",
            loot = {},
        },
    },
}

DossierDB = {}
DossierDBChar = {
    kills = { mobs = {} },
    session = {},
    shopping = {},
    ledger = {},
}

-- Bag 0 slot 1 holds 5x item 15971 so the AuctionPrices priced path runs.
WOW_BAGS = {
    [0] = {
        [1] = {
            link = "|cffffffff|Hitem:15971::::::::24:::::::|h[Deviate Fish]|h|r",
            count = 5,
        },
    },
}

-- Companions the harness marks as loaded (mirrors Orinis's client).
WOW_LOADED = {
    Questie = true,
    TheFishingLog = true,
    ForeverDungeonJournal = true,
    Auctionator_PriceTracker = true,
    KerzoGoldTracker = true,
    totalRP3 = true,
    totalRP3_Data = true,
    AllTheThings = true,
    Auctionator = true,
}
