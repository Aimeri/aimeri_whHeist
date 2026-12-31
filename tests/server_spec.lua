-- Standalone Lua mock integration tests, NOT a live FXServer/ox_inventory run.
-- Run from resource root with lua tests/server_spec.lua (or texlua).
local V={}
V.__index=V
function V.__sub(a,b) return vector3(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__len(a) return math.sqrt(a.x*a.x+a.y*a.y+a.z*a.z) end
function vector3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
function vector4(x,y,z,w) return setmetatable({x=x,y=y,z=z,w=w},V) end
local ms,base=0,100000
os.time=function() return base+math.floor(ms/1000) end
local thread
function CreateThread(f) thread=coroutine.create(f) end
function Wait() coroutine.yield() end
function GetGameTimer() return ms end
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'aimeri_whHeist' end
function GetPlayers() return {'1','2'} end
function GetPlayerName(src) return (src==1 or src==2) and 'Player' end
function GetPlayerPed(src) return src end
function DoesEntityExist() return true end
function GetEntityHealth() return 200 end
function GetPlayerRoutingBucket() return 0 end
local positions={}
function GetEntityCoords(src) return positions[src] end
function TriggerClientEvent() end
local events,commands={},{}
function AddEventHandler(name,fn) events[name]=fn end
function RegisterCommand(name,fn) commands[name]=fn end
GlobalState={}
local callbacks,items,stashes,hooks={},{[1]=3,[2]=0},{},{}
local ox={}
function ox:Items(name) return {name=name} end
function ox:registerHook(event,fn) hooks[event]=fn; return event end
function ox:removeHooks(id) hooks[id]=nil end
function ox:RegisterStash(id) stashes[id]={} end
function ox:GetInventory(id) return stashes[id] end
function ox:GetInventories() local list={} for id in pairs(stashes) do list[#list+1]=id end return list end
function ox:GetInventoryItems(id) return stashes[id] end
function ox:ClearInventory(id) stashes[id]={} end
function ox:RemoveInventory() end
function ox:AddItem(id,item,count) stashes[id][item]=(stashes[id][item] or 0)+count; return true end
exports={ox_inventory=ox}
AimeriBridge={
    GetStatus=function() return {ready=true,inventory='ox_inventory',framework='qbox'} end,
    RegisterCallback=function(name,fn) callbacks[name]=fn end,
    GetPlayerData=function(src) return GetPlayerName(src) and {citizenid=tostring(src),metadata={}} end,
    GetIdentifier=function(src) return GetPlayerName(src) and tostring(src) end,
    GetOnlinePlayers=function() return {} end,
    HasItem=function(src) return items[src]>0 end,
    RemoveItem=function(src) if items[src]<1 then return false end items[src]=items[src]-1; return true end,
    Notify=function() end,
    IsAdmin=function() return false end,
}
dofile('config.lua'); dofile('shared.lua'); dofile('server/config.lua'); dofile('server/loot.lua')
WH.Entities={spawn=function(s) s.guards={} end,clear=function(s) s.guards={} end}
WH.Dispatch={send=function() end}
dofile('server/main.lua')
local function tick(delta)
    ms=ms+delta
    local ok,err=coroutine.resume(thread)
    assert(ok,err)
end
local function call(name,src,...)
    ms=ms+400
    local result
    callbacks[WH.prefix..name](src,function(res) result=res end,...)
    assert(result,'No callback response: '..name)
    return result
end
local function state() return GlobalState[WH.stateKey('docks')].phase end
local w=Config.Warehouses.docks
local c=w.containers[1]
local id=WH.stashId('docks',c.id)
positions[1]=w.door.target; positions[2]=w.door.target
tick(0)
assert(state()=='available')
assert(not hooks.openInventory({source=1,inventoryId=id}))
assert(not call('startLoot',1,'docks',c.id).ok)
assert(not call('beginBreach',2,'docks').ok)
positions[1]=vector3(0,0,0)
assert(not call('beginBreach',1,'docks').ok)
positions[1]=w.door.target
local r=call('beginBreach',1,'docks'); assert(r.ok and items[1]==2)
assert(not call('beginBreach',1,'docks').ok)
assert(not call('finishBreach',2,'docks',r.token,true).ok)
assert(not call('finishBreach',1,'docks',r.token,true).ok)
assert(state()=='available')
tick(31000)
r=call('beginBreach',1,'docks'); assert(r.ok and items[1]==1)
tick(7000)
assert(call('finishBreach',1,'docks',r.token,true).ok)
assert(not call('finishBreach',1,'docks',r.token,true).ok)
assert(state()=='burning')
tick(11000); assert(state()=='active' and next(stashes[id]))
assert(not call('beginBreach',1,'docks').ok)
positions[1]=c.coords; positions[2]=c.coords
assert(not hooks.openInventory({source=2,inventoryId=id}))
local a=call('startLoot',1,'docks',c.id); assert(a.ok)
local b=call('startLoot',2,'docks',c.id); assert(b.ok)
assert(not call('finishLoot',1,'docks',c.id,a.token,true).ok)
a=call('startLoot',1,'docks',c.id); assert(a.ok)
tick(8000)
assert(call('finishLoot',1,'docks',c.id,a.token,true).stash==id)
assert(call('finishLoot',2,'docks',c.id,b.token,true).stash==id)
assert(hooks.openInventory({source=1,inventoryId=id}))
assert(hooks.openInventory({source=2,inventoryId=id}))
assert(not hooks.openInventory({source=1,inventoryId=id})) -- permit consumed
assert(hooks.swapItems({source=1,fromInventory=id,toInventory=1,action='move'}))
assert(hooks.swapItems({source=2,fromInventory=id,toInventory=2,action='stack'}))
assert(not hooks.swapItems({source=1,fromInventory=id,toInventory=2,action='move'}))
assert(not hooks.swapItems({source=1,fromInventory=id,toInventory=1,action='swap'}))
assert(not hooks.swapItems({source=1,fromInventory=1,toInventory=id,action='move'}))
positions[2]=vector3(0,0,0)
assert(not hooks.swapItems({source=2,fromInventory=id,toInventory=2,action='move'}))
positions[2]=c.coords
-- Simulate empty container. Reopening does not seed new items.
stashes[id]={}
b=call('startLoot',2,'docks',c.id); assert(b.ok)
tick(8000)
assert(call('finishLoot',2,'docks',c.id,b.token,true).ok)
assert(hooks.openInventory({source=2,inventoryId=id}))
assert(next(stashes[id])==nil)
tick(300*60*1000)
assert(state()=='available')
assert(not hooks.swapItems({source=2,fromInventory=id,toInventory=2,action='move'}))
assert(not hooks.openInventory({source=2,inventoryId=id}))
for _,contents in pairs(stashes) do assert(next(contents)==nil) end
assert(not call('startLoot',2,'docks',c.id).ok)
events.onResourceStop('aimeri_whHeist'); assert(state()=='disabled')
print('PASS: breach reservations, proximity, consumables, cooldown, shared permits, withdraw-only, empty reopen and reset')
