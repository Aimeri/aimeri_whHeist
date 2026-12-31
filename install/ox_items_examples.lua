-- OPTIONAL EXAMPLES ONLY. Merge missing entries into ox_inventory/data/items.lua.
-- Do not overwrite existing item definitions. Native ox weapon/ammo entries are
-- provided by ox_inventory/data/weapons.lua (WEAPON_PISTOL, WEAPON_SNSPISTOL, ammo-9).
-- Update server/config.lua to use YOUR existing economy item names instead.
return {
    ['thermite'] = { label = 'Thermite', weight = 650, stack = true, close = true },
    ['black_money'] = { label = 'Dirty Money', weight = 0, stack = true, close = false },
    ['markedbills'] = { label = 'Marked Bills', weight = 100, stack = false, close = false },
    ['newcoke'] = { label = 'Cocaine', weight = 100, stack = true, close = false },
    ['newmeth'] = { label = 'Meth', weight = 100, stack = true, close = false },
    ['newjoint'] = { label = 'Joint', weight = 20, stack = true, close = false },
    ['diamond'] = { label = 'Diamond', weight = 100, stack = true, close = false },
    ['ruby'] = { label = 'Ruby', weight = 100, stack = true, close = false },
    ['gold_bar'] = { label = 'Gold Bar', weight = 1000, stack = true, close = false },
    ['armor'] = { label = 'Armor', weight = 2500, stack = true, close = true },
    ['hackingdevice'] = { label = 'Hacking Device', weight = 500, stack = true, close = true },
}
