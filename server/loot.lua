WH.Loot = {}
local L = WH.Loot
local ox = exports.ox_inventory
local known = {}
local registered = {}
local supplyPool, weaponPools = {}, {}
local hookIds = {}
-- Native stash registrations outlive this resource when ox_inventory is still
-- running. Keep them locked while the heist is stopped, even after its hooks
-- are removed. A fresh startup restores the original registered properties.
local stoppedGroups = { ['aimeri_whHeist_stopped_internal'] = 2147483647 }
local stoppedCoords = vector3(0.0, 0.0, -10000.0)

local function register(id, warehouse, container, stopped)
    ox:RegisterStash(id, warehouse.label..' - '..container.label,
        container.slots or ServerConfig.stashSlots,
        container.maxWeight or ServerConfig.stashWeight, false,
        stopped and stoppedGroups or nil,
        stopped and stoppedCoords or container.coords)
end

local function validItem(name)
    if known[name] ~= nil then return known[name] end
    local item = ox:Items(name)
    known[name] = item ~= nil and item ~= false
    if not known[name] then WH.log('Missing ox_inventory item: %s', name) end
    return known[name]
end

local function pool(entries)
    local result = {}
    for _, entry in ipairs(entries) do
        assert(type(entry.item) == 'string' and entry.min >= 1 and entry.max >= entry.min
            and entry.weight >= 1 and entry.weight % 1 == 0, 'Invalid reward entry')
        if validItem(entry.item) then result[#result+1] = entry end
    end
    return result
end
local function pick(entries)
    local total = 0
    for _, e in ipairs(entries) do total = total + e.weight end
    if total == 0 then return end
    local roll = math.random(total)
    for _, e in ipairs(entries) do
        roll = roll - e.weight
        if roll <= 0 then return e end
    end
end
local function add(id, name, count, metadata)
    if not validItem(name) then return end
    local ok, reason = ox:AddItem(id, name, count, metadata)
    if not ok then error(('Failed seeding %s (%s x%d): %s'):format(id,name,count,tostring(reason))) end
end

function L.clear(id, keepLoaded)
    -- Load a registered stash by ID even when ox has evicted it from memory.
    local inventory = ox:GetInventory(id)
    if not inventory then error('Unable to load stash ' .. id) end
    ox:ClearInventory(id)
    local remaining=ox:GetInventoryItems(id)
    assert(type(remaining)=='table' and next(remaining)==nil, 'Stash not empty after clear: '..id)
    -- Remove loaded stash and close any viewers; registration persists.
    if not keepLoaded then ox:RemoveInventory(id) end
end
function L.clearWarehouse(wid, warehouse)
    local success = true
    for _, container in ipairs(warehouse.containers) do
        local id = WH.stashId(wid,container.id)
        if registered[id] then
            local ok, err = pcall(L.clear,id)
            if not ok then WH.log('Stash cleanup failed: %s', tostring(err)); success = false end
        end
    end
    return success
end
function L.seed(wid, warehouse)
    for _, c in ipairs(warehouse.containers) do
        local id = WH.stashId(wid,c.id)
        L.clear(id,true)
        local entry = pick(supplyPool)
        if entry then add(id, entry.item, math.random(entry.min,entry.max)*(c.reward == 'safe' and 2 or 1)) end
        if math.random(100) <= ServerConfig.weaponChance then
            local weapon = pick(weaponPools[c.reward] or {})
            if weapon then add(id, weapon.item, math.random(weapon.min,weapon.max)) end
        end
        if c.reward == 'safe' then
            if ServerConfig.useMarkedBills then
                for _=1,math.random(table.unpack(ServerConfig.markedBillsCount)) do
                    add(id, ServerConfig.markedBillsItem,1,{worth=math.random(table.unpack(ServerConfig.safeCash))})
                end
            else
                add(id, ServerConfig.moneyItem, math.random(table.unpack(ServerConfig.safeCash)))
            end
        end
    end
end

function L.init()
    assert(validItem(Config.Hack.item), 'Required item missing: ' .. Config.Hack.item)
    supplyPool = pool(ServerConfig.supplies)
    for kind, entries in pairs(ServerConfig.weapons) do weaponPools[kind] = pool(entries) end
    validItem(ServerConfig.useMarkedBills and ServerConfig.markedBillsItem or ServerConfig.moneyItem)
    -- Install hooks before creating any stash. Check every open and every move.
    hookIds[1] = ox:registerHook('openInventory', function(p)
        local ok,allowed=pcall(WH.authorizeOpen,p.source,tostring(p.inventoryId))
        return ok and allowed==true
    end,{inventoryFilter={'^'..WH.stashPrefix}})
    hookIds[2] = ox:registerHook('swapItems', function(p)
        local ok,allowed=pcall(WH.authorizeSwap,p)
        return ok and allowed==true
    end,{inventoryFilter={'^'..WH.stashPrefix}})
    assert(hookIds[1] and hookIds[2], 'Failed to install ox_inventory protection hooks')
    for wid, w in pairs(Config.Warehouses) do
        for _, c in ipairs(w.containers) do
            local id = WH.stashId(wid,c.id)
            -- While initialization is running, the installed protection hooks
            -- reject every open/swap because the heist is not ready.
            register(id,w,c,false)
            registered[id] = true
            -- The previous shutdown may have left a loaded stash with the
            -- offline group/coordinates; removal here (not at stop) clears
            -- that old instance and any persisted leftovers safely.
            L.clear(id)
        end
    end
end
-- This helper only examines *already loaded* inventories. In particular, do
-- not look up a stash ID with GetInventory/GetInventoryItems at resource stop:
-- ox_inventory lazily loads unloaded stashes from the DB. RemoveInventory
-- also saves regular stashes (and can await oxmysql) even when clearing them.
-- Both operations may outlive this resource's Cfx function references.
local function getLoadedStashes()
    local loaded, viewers = {}, {}
    -- Recent ox_inventory builds expose the loaded inventory list. Older
    -- builds may not; then only touch stashes which have a confirmed viewer.
    local ok, list = pcall(function() return ox:GetInventories('stash') end)
    if ok and type(list)=='table' then
        for key,value in pairs(list) do
            local id = type(value)=='table' and value.id or value
            if type(id)~='string' and type(key)=='string' and value==true then id=key end
            if type(id)=='string' and registered[id] then loaded[id]=true end
        end
    end

    -- A numeric ID lookup for a connected player's inventory is not a stash
    -- lookup and cannot lazily query a registered stash from the database.
    -- A secondary inventory which is currently open is in ox_inventory's
    -- runtime memory; include it even on versions lacking GetInventories.
    for _, player in ipairs(GetPlayers()) do
        local src=tonumber(player)
        if src then
            local found, inv=pcall(function() return ox:GetInventory(src) end)
            if found and type(inv)=='table' and type(inv.open)=='string' and registered[inv.open] then
                loaded[inv.open]=true
                viewers[src]=true
            end
        end
    end
    return loaded, viewers
end

function L.shutdown()
    if GetResourceState('ox_inventory')~='started' then return end

    -- First lock native registrations. The heist's open/swap hooks are still
    -- installed and ready=false, so access is denied whilst we do this.
    -- RegisterStash only updates runtime registration data; no SQL is issued.
    for wid,w in pairs(Config.Warehouses) do
        for _,c in ipairs(w.containers) do
            local id=WH.stashId(wid,c.id)
            if registered[id] then
                local ok,err=pcall(register,id,w,c,true)
                if not ok then WH.log('Unable to lock %s during stop: %s',id,tostring(err)) end
            end
        end
    end

    local loaded,viewers=getLoadedStashes()
    -- Clear only confirmed runtime stashes. On a regular non-player stash,
    -- ClearInventory changes in-memory slots and marks them dirty. Let ox
    -- handle its own database persistence. Never RemoveInventory here.
    for id in pairs(loaded) do
        local ok,err=pcall(function() ox:ClearInventory(id) end)
        if not ok then WH.log('Unable to clear loaded %s during stop: %s',id,tostring(err)) end
    end
    -- Close players' visible stash UIs as well, including older ox builds.
    for src in pairs(viewers) do TriggerClientEvent('ox_inventory:closeInventory',src) end
    for _,id in ipairs(hookIds) do pcall(function() ox:removeHooks(id) end) end
    -- Any un-loaded stash leftovers remain inaccessible while stopped and
    -- are cleared under the normal startup thread before ready=true.
end
