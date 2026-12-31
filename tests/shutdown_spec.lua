-- Run from the resource root with texlua tests/shutdown_spec.lua.
-- Mock ox's lazy loading, persistent stashes, registered properties and viewers.
-- Any stash database access during resource stop is considered a test failure.
local function v3(x,y,z) return {x=x,y=y,z=z} end
function vector3(x,y,z) return v3(x,y,z) end
function vector4(x,y,z,w) return {x=x,y=y,z=z,w=w} end
local function copy(source)
    local t={}
    for k,v in pairs(source or {}) do t[k]=v end
    return t
end

local function exercise(hasLoadedList)
    local stored,loaded,registered,players,hookIds,closed={},{},{},{},{},{}
    local stopping=false
    local reads,writes=0,0
    local ox={}
    local function get(id)
        if type(id)=='number' then return players[id] end
        if loaded[id] then return loaded[id] end
        if not registered[id] then return nil end
        reads=reads+1
        assert(not stopping,'shutdown tried to lazy-load a stash from the database')
        local cfg=registered[id]
        local inv={id=id,items=copy(stored[id]),groups=cfg.groups,coords=cfg.coords}
        loaded[id]=inv
        return inv
    end
    function ox:Items(name) return {name=name} end
    function ox:RegisterStash(id,label,slots,weight,owner,groups,coords)
        registered[id]={groups=groups,coords=coords}
        -- Match ox behavior: an existing loaded stash is updated but passing
        -- nil for groups does not erase its existing groups until removal.
        local inv=loaded[id]
        if inv then inv.groups=groups or inv.groups; inv.coords=coords end
    end
    function ox:GetInventory(id) return get(id) end
    function ox:GetInventoryItems(id) local inv=get(id); return inv and inv.items end
    function ox:GetInventories(kind)
        assert(kind=='stash')
        if not hasLoadedList then error('No such export GetInventories') end
        local list={}
        for id in pairs(loaded) do list[#list+1]=id end
        return list
    end
    function ox:ClearInventory(id)
        local inv=assert(get(id))
        inv.items={}
    end
    function ox:RemoveInventory(id)
        writes=writes+1
        assert(not stopping,'shutdown attempted an awaited inventory save')
        local inv=assert(get(id))
        stored[id]=copy(inv.items)
        loaded[id]=nil
    end
    function ox:AddItem(id,item,count)
        local inv=assert(get(id))
        inv.items[item]=(inv.items[item] or 0)+count
        return true
    end
    function ox:registerHook(name,fn) hookIds[name]=fn; return name end
    function ox:removeHooks(name) hookIds[name]=nil end

    function GetResourceState(resource) return resource=='ox_inventory' and 'started' or 'missing' end
    function GetPlayers() return {'1','2','3'} end
    function TriggerClientEvent(event,src)
        assert(event=='ox_inventory:closeInventory')
        closed[src]=true
    end
    exports={ox_inventory=ox}
    dofile('config.lua'); dofile('shared.lua'); dofile('server/config.lua')
    WH.authorizeOpen=function() return false end
    WH.authorizeSwap=function() return false end
    dofile('server/loot.lua')

    local w=Config.Warehouses.docks
    local ids={}
    for _,c in ipairs(w.containers) do
        local id=WH.stashId('docks',c.id)
        ids[#ids+1]=id
        stored[id]={stale=10}
    end
    -- Startup should discard old DB contents and register proper coordinates.
    WH.Loot.init()
    for _,id in ipairs(ids) do assert(next(stored[id])==nil and registered[id].groups==nil) end
    WH.Loot.seed('docks',w)
    for _,id in ipairs(ids) do assert(next(loaded[id].items),'expected seeded loot') end

    -- Simulate ox evicting an unviewed stash after committing it to storage.
    stored[ids[2]]=copy(loaded[ids[2]].items)
    loaded[ids[2]]=nil
    local unloadedBefore=copy(stored[ids[2]])
    -- Also simulate unrelated inventories belonging to other resources.
    local unrelated='some_other_stash'
    registered[unrelated]={coords=v3(10,10,10)}
    loaded[unrelated]={id=unrelated,items={bread=10}}
    players[1]={id=1,open=ids[1]}
    players[2]={id=2,open=unrelated}
    players[3]={id=3,open=false}

    local priorReads,priorWrites=reads,writes
    stopping=true
    WH.Loot.shutdown()
    stopping=false
    assert(reads==priorReads and writes==priorWrites,'no DB reads or writes on stop')
    assert(not next(hookIds),'hooks removed after lockdown')
    assert(closed[1] and not closed[2] and not closed[3],'only the warehouse viewer closed')
    assert(loaded[unrelated].items.bread==10 and registered[unrelated].groups==nil)
    assert(loaded[ids[2]]==nil and next(unloadedBefore) and next(stored[ids[2]]),'unloaded stash should remain untouched at stop')
    assert(next(loaded[ids[1]].items)==nil,'opened crate must be cleared even without list export')
    if hasLoadedList then assert(next(loaded[ids[3]].items)==nil,'idle loaded crate cleared') end
    for _,id in ipairs(ids) do
        assert(registered[id].groups.aimeri_whHeist_stopped_internal==2147483647)
        assert(registered[id].coords.z==-10000,'registration is not accessible while stopped')
    end

    -- Simulate resource restart without restarting ox_inventory.
    dofile('server/loot.lua')
    WH.Loot.init()
    for i,id in ipairs(ids) do
        assert(next(stored[id])==nil,'startup cleared persisted leftovers')
        assert(not loaded[id],'old locked runtime inventory instance removed')
        assert(registered[id].groups==nil and registered[id].coords==w.containers[i].coords)
    end
    WH.Loot.seed('docks',w)
    for _,id in ipairs(ids) do assert(next(loaded[id].items) and loaded[id].groups==nil) end
    assert(loaded[unrelated].items.bread==10)
end

exercise(true)
exercise(false)
print('PASS: no shutdown DB reads/writes; native lockdown; viewer closure; untouched unrelated inventory; unloaded cleanup on next startup; loaded-list and legacy-fork fallback')
