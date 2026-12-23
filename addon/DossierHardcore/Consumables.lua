local _, ns = ...

-- Curated consumable item-ID lists for the v1 consumables check. These cover
-- the common leveling potions, bandages, food, and drink. Deliberately NOT
-- covered: PvP-earned bandages (Alterac/Warsong Gulch), event foods and
-- drinks, mage-conjured food and water (uncertain IDs), raid feasts, and
-- defensive elixirs (out of scope: health potions only). A category counts
-- what its list covers; anything else is a reported miss, never a fake pass.
ns.CONSUMABLES = {
    potion = {
        118, -- Minor Healing Potion
        858, -- Lesser Healing Potion
        929, -- Healing Potion
        1710, -- Greater Healing Potion
        3928, -- Superior Healing Potion
        13446, -- Major Healing Potion
    },
    bandage = {
        1251, -- Linen Bandage
        2581, -- Heavy Linen Bandage
        3530, -- Wool Bandage
        3531, -- Heavy Wool Bandage
        6450, -- Silk Bandage
        6451, -- Heavy Silk Bandage
        8544, -- Mageweave Bandage
        8545, -- Heavy Mageweave Bandage
        14530, -- Runecloth Bandage
        14529, -- Heavy Runecloth Bandage
    },
    food = {
        4540, -- Tough Hunk of Bread
        4541, -- Freshly Baked Bread
        4542, -- Smoked Bear Meat
        4544, -- Mulgore Spice Bread
        3927, -- Dalaran Sharp
        2687, -- Roasted Boar Meat
        2679, -- Cooked Crab Claw
        2682, -- Dry Pork Ribs
        2684, -- Coyote Steak
        2685, -- Crab Cake
        1210, -- Roast Raptor
        12209, -- Big Bear Steak
        12210, -- Hot Wolf Ribs
        12212, -- Monster Omelet
        17222, -- Lean Wolf Steak
    },
    water = {
        1179, -- Ice Cold Milk
        1645, -- Moonberry Juice
        1708, -- Sweet Nectar
        4536, -- Melon Juice
        5350, -- Morning Glory Dew
        15954, -- Refreshing Spring Water
    },
}

-- Classic mana users: water matters for these classes only.
ns.MANA_CLASSES = {
    Druid = true,
    Hunter = true,
    Mage = true,
    Paladin = true,
    Priest = true,
    Shaman = true,
    Warlock = true,
}

-- Hardcore pet-food table (2.3): hunter-pet diet words from the real
-- Combat pet route (Core's Pet collector reads GetPetFoodTypes)
-- mapped onto the curated food IDs above. Only unambiguous staples
-- are mapped: fish is deliberately unmapped (the one fish in the
-- list is Cooked Crab Claw, and crab-as-fish for pet diets is a
-- guess), and ambiguous fare (Crab Cake, Monster Omelet) stays
-- general food, never pet food. A diet word with no mapping here
-- (Fish, Fruit, Fungus, anything else) reports by name - never a
-- fake pass, never a blind flag.
ns.PET_FOOD_IDS = {
    Meat = { 4542, 2687, 2682, 2684, 1210, 12209, 12210, 17222 },
    Bread = { 4540, 4541, 4544 },
    Cheese = { 3927 },
}

-- Fixed singletons the checks read honestly: Soul Shard and
-- Hearthstone are stable vanilla IDs, counted through Dossier's own
-- bag collection (never a client guess).
ns.SOUL_SHARD_ID = 6265
ns.HEARTHSTONE_ID = 6948
