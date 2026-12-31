-- Never sent to clients. Item names must match your ox_inventory definitions.
-- Roll one weighted supplies entry and independently roll weapon chance per container.
-- Original 60% actual chance retained; safe quantities doubled as in old resource.
ServerConfig = {
    stashSlots = 32,
    stashWeight = 150000, -- grams
    useMarkedBills = false,
    markedBillsItem = 'markedbills',
    markedBillsCount = {1,3},
    moneyItem = 'black_money',
    safeCash = {22000,27500}, -- now uses the configured range
    weaponChance = 60,
    -- Native ox weapon/ammo names; edit aliases for custom item packs.
    weapons = {
        crate = {{item='WEAPON_PISTOL', min=1, max=1, weight=1}},
        safe = {{item='WEAPON_PISTOL', min=2, max=2, weight=1}, {item='WEAPON_SNSPISTOL', min=2, max=2, weight=1}},
    },
    supplies = {
        {item='ammo-9', min=1, max=3, weight=1},
        {item='newcoke', min=1, max=4, weight=1},
        {item='newmeth', min=1, max=4, weight=1},
        {item='newjoint', min=8, max=16, weight=1},
        {item='armour', min=1, max=3, weight=1},
        {item='black_money', min=1600, max=1900, weight=1},
    },
    -- Missing optional loot items are logged and excluded (never award an invalid item).
    -- If all entries in a category are missing, affected containers still spawn but may be empty.
    -- Missing required thermite disables heists entirely.
    adminCommand = 'whheistreset',
}
