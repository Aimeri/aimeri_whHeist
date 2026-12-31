local states, stashIndex, actions, permits, opened, rate = {},{},{},{},{},{}
local ready = false
local serial = 0
local function nextToken()
    serial = serial+1
    return serial
end
local function fail(message) return {ok=false,message=message} end
local function success(extra) extra=extra or {}; extra.ok=true; return extra end
local function publish(wid)
    local s=states[wid]
    GlobalState[WH.stateKey(wid)] = {
        phase=s.phase, cycle=s.cycle, resetAt=s.resetAt or 0,
        burnUntil=s.burnUntil or 0, retryAt=s.retryAt or 0,
        guards=s.guards or {}
    }
end
local function change(wid,phase)
    states[wid].phase=phase
    publish(wid)
    if Config.Debug then WH.log('%s -> %s',wid,phase) end
end
local function near(src,coords,distance)
    if type(src) ~= 'number' or not GetPlayerName(src) or GetPlayerRoutingBucket(src) ~= Config.Bucket then return false end
    local ped=GetPlayerPed(src)
    if ped==0 or not DoesEntityExist(ped) or GetEntityHealth(ped)<=0 then return false end
    local data=AimeriBridge.GetPlayerData(src)
    if not data or not data.citizenid then return false end
    local meta=data.metadata or {}
    if meta.isdead or meta.inlaststand then return false end
    return #(GetEntityCoords(ped)-coords)<=distance
end
local function ownerMatches(src, action)
    return action and action.identifier==AimeriBridge.GetIdentifier(src)
end
local function active(wid)
    local s=states[wid]
    return ready and s and s.phase=='active' and os.time() < s.resetAt
end
local function permitted(src,index)
    return index and active(index.wid) and
        near(src,index.container.coords,index.container.serverDistance or Config.ServerDistance)
end

-- Native inventory hooks enforce the same access policy even if a client bypasses targeting.
function WH.authorizeOpen(src,id)
    local index=stashIndex[id]
    local p=permits[src]
    if not permitted(src,index) or not p or p.id~=id or p.expires<os.time()
        or p.cycle~=states[index.wid].cycle or not ownerMatches(src,p) then return false end
    opened[src]={id=id,cycle=p.cycle,identifier=p.identifier}
    permits[src]=nil -- single-use authorization
    return true
end

function WH.authorizeSwap(p)
    local from,to=tostring(p.fromInventory),tostring(p.toInventory)
    local fi,ti=stashIndex[from],stashIndex[to]
    local index=fi or ti
    if not index then return false end -- deny stale/unknown stash IDs with our prefix
    local src=p.source
    local session=opened[src]
    local id=fi and from or to
    if not permitted(src,index) or not session or session.id~=id
        or session.cycle~=states[index.wid].cycle or not ownerMatches(src,session) then return false end
    if fi and ti then return from==to end -- rearrange within the same stash only
    if fi then
        -- Only allow withdrawal to the player's own inventory. A 'swap' into
        -- an occupied slot would implicitly deposit a player item.
        return to==tostring(src) and (Config.Loot.allowDeposits or p.action~='swap')
    end
    return Config.Loot.allowDeposits and from==tostring(src)
end

local function clearSessions(wid)
    for _, collection in ipairs({actions,permits,opened}) do
        for src, a in pairs(collection) do
            local index=a.id and stashIndex[a.id]
            if a.wid==wid or index and index.wid==wid then collection[src]=nil end
        end
    end
end
local function reset(wid)
    local s=states[wid]
    if not s or s.phase=='resetting' then return false end
    s.cycle=nextToken()
    s.breach,s.resetAt,s.burnUntil,s.retryAt=nil,nil,nil,nil
    change(wid,'resetting')
    clearSessions(wid)
    WH.Entities.clear(s)
    local ok=WH.Loot.clearWarehouse(wid,Config.Warehouses[wid])
    change(wid,ok and 'available' or 'disabled')
    WH.log('%s reset (%s)',wid,ok and 'ready' or 'cleanup failed; admin reset required')
    return ok
end
local function abortBreach(wid,notify)
    local s=states[wid]
    if not s or s.phase~='breaching' then return end
    local a=s.breach
    s.breach=nil
    if a and actions[a.src]==a then actions[a.src]=nil end
    s.retryAt=os.time()+Config.Hack.failedRetrySeconds
    change(wid,'available')
    if a then
        WH.Dispatch.send(a.src,wid,Config.Warehouses[wid],false)
        if notify and GetPlayerName(a.src) then AimeriBridge.Notify(a.src,notify,'error') end
    end
end
local function countPolice()
    local count=0
    for _, player in ipairs(AimeriBridge.GetOnlinePlayers()) do
        local j=player.job
        if j and Config.Police.jobs[j.name] and j.onduty then count=count+1 end
    end
    return count
end

local function beginBreach(src,wid)
    local w=Config.Warehouses[wid]
    local s=states[wid]
    if not ready or not w or not s then return fail('Warehouse unavailable.') end
    if s.phase~='available' then return fail('The warehouse is already being breached or is on cooldown.') end
    if (s.retryAt or 0)>os.time() then return fail('Wait before trying the entrance again.') end
    if actions[src] then return fail('Finish your current interaction first.') end
    if not near(src,w.door.target,Config.ServerDistance) then return fail('Move closer to the entrance.') end
    if Config.Police.minimumOnDuty>0 and countPolice()<Config.Police.minimumOnDuty then return fail('Not enough police on duty.') end
    if GetResourceState(Config.Hack.provider)~='started' then return fail('Hacking minigame unavailable.') end
    if not AimeriBridge.HasItem(src,Config.Hack.item,1) then return fail('You need '..Config.Hack.item..'.') end
    local identifier=AimeriBridge.GetIdentifier(src)
    if not identifier then return fail('Character unavailable.') end
    -- Reserve warehouse and player before inventory operation, preventing parallel attempts.
    local a={kind='breach',wid=wid,src=src,identifier=identifier,token=nextToken(),
        started=GetGameTimer(),expires=os.time()+Config.Hack.timeoutSeconds}
    s.breach=a
    actions[src]=a
    change(wid,'breaching')
    local ok,removed=pcall(AimeriBridge.RemoveItem,src,Config.Hack.item,1)
    if not ok or removed~=true then
        if s.breach==a then s.breach=nil; actions[src]=nil; change(wid,'available') end
        return fail('Could not consume the required item.')
    end
    if s.breach~=a or actions[src]~=a then return fail('Breach was interrupted.') end
    a.consumed=true
    return success({token=a.token})
end
local function finishBreach(src,wid,token,passed)
    local w,s=Config.Warehouses[wid],states[wid]
    local a=actions[src]
    if not ready or not w or not s or s.phase~='breaching' or not a or a~=s.breach
        or a.token~=token or not a.consumed or not ownerMatches(src,a) then return fail('Breach session expired.') end
    if passed~=true then abortBreach(wid); return fail('Breach failed. Thermite was consumed.') end
    if os.time()>a.expires or GetGameTimer()-a.started<Config.Hack.placementMs
        or not near(src,w.door.target,Config.ServerDistance) then
        abortBreach(wid); return fail('Breach was interrupted or completed too early.')
    end
    -- Consume session once. The server cannot attest a third-party client minigame result.
    actions[src]=nil
    s.breach=nil
    s.burnUntil=os.time()+Config.Hack.burnSeconds
    change(wid,'burning')
    WH.Dispatch.send(src,wid,w,true)
    return success()
end

local function startLoot(src,wid,cid)
    local w=Config.Warehouses[wid]
    local c=WH.findContainer(w,cid)
    if not c or not active(wid) then return fail('Container unavailable.') end
    if not near(src,c.coords,c.serverDistance or Config.ServerDistance) then return fail('Move closer to the container.') end
    if actions[src] then return fail('Finish your current interaction first.') end
    permits[src],opened[src]=nil,nil
    local a={kind='loot',wid=wid,id=WH.stashId(wid,cid),identifier=AimeriBridge.GetIdentifier(src),
        token=nextToken(),cycle=states[wid].cycle,started=GetGameTimer(),expires=os.time()+Config.Loot.timeoutSeconds}
    if not a.identifier then return fail('Character unavailable.') end
    actions[src]=a
    return success({token=a.token,duration=c.searchMs or Config.Loot.searchMs})
end
local function finishLoot(src,wid,cid,token,completed)
    local a=actions[src]
    local c=WH.findContainer(Config.Warehouses[wid],cid)
    if not c or not a or a.kind~='loot' or a.wid~=wid or a.id~=WH.stashId(wid,cid)
        or a.token~=token or not ownerMatches(src,a) then return fail('Search session expired.') end
    actions[src]=nil
    if completed~=true then return fail('Search cancelled.') end
    if not active(wid) or a.cycle~=states[wid].cycle or os.time()>a.expires
        or GetGameTimer()-a.started<(c.searchMs or Config.Loot.searchMs)
        or not near(src,c.coords,c.serverDistance or Config.ServerDistance) then return fail('Search interrupted.') end
    permits[src]={id=a.id,cycle=a.cycle,identifier=a.identifier,expires=os.time()+Config.Loot.openPermitSeconds}
    return success({stash=a.id})
end

local function bind(name,fn)
    AimeriBridge.RegisterCallback(WH.prefix..name,function(src,cb,...)
        -- One lightweight per-player callback throttle. Never trust a supplied source.
        local key=GetGameTimer()
        rate[src]=rate[src] or {}
        local last=rate[src][name]
        if last and key-last<350 then cb(fail('Please wait a moment.')); return end
        rate[src][name]=key
        local ok,result=pcall(fn,src,...)
        if not ok then WH.log('%s error: %s',name,tostring(result)); cb(fail('Interaction unavailable.')); return end
        cb(result or fail('Interaction unavailable.'))
    end)
end
local function release(src)
    local a=actions[src]
    if a and a.kind=='breach' then abortBreach(a.wid) end
    actions[src],permits[src],opened[src],rate[src]=nil,nil,nil,nil
end

CreateThread(function()
    local status
    for _=1,100 do
        status=AimeriBridge.GetStatus()
        if status and status.ready then break end
        Wait(250)
    end
    if not status or not status.ready or status.inventory~='ox_inventory' then
        WH.log('Bridge not ready or inventory is not ox_inventory. Heists disabled.'); return
    end
    local ok,err=pcall(function()
        for wid,w in pairs(Config.Warehouses) do
            assert(type(wid)=='string' and wid:match('^[a-z0-9_]+$'),'Invalid warehouse ID')
            assert(w.cooldownMinutes>0,'Cooldown must be positive')
            states[wid]={phase='disabled',cycle=nextToken(),entities={},guards={}}
            publish(wid)
            for _,c in ipairs(w.containers) do
                assert(type(c.id)=='string' and c.id:match('^[a-z0-9_]+$'),'Invalid container ID')
                assert(c.reward=='safe' or c.reward=='crate','Invalid reward type')
                local id=WH.stashId(wid,c.id)
                assert(#id<=60 and not stashIndex[id],'Duplicate or too-long stash ID: '..id)
                stashIndex[id]={wid=wid,container=c}
            end
        end
        WH.Loot.init()
        bind('beginBreach',beginBreach)
        bind('finishBreach',finishBreach)
        bind('startLoot',startLoot)
        bind('finishLoot',finishLoot)
        ready=true
        for wid in pairs(states) do change(wid,'available') end
    end)
    if not ok then
        ready=false
        WH.log('Initialization failed: %s',tostring(err))
        return
    end
    WH.log('v2.0.2 ready (%s / %s)',status.framework,status.inventory)
    while true do
        Wait(500)
        local now=os.time()
        for wid,s in pairs(states) do
            local w=Config.Warehouses[wid]
            if s.phase=='breaching' and s.breach then
                local a=s.breach
                if now>a.expires or not ownerMatches(a.src,a) or not near(a.src,w.door.target,Config.ServerDistance+1.0) then
                    abortBreach(wid,'Breach interrupted.')
                end
            elseif s.phase=='burning' and now>=s.burnUntil then
                change(wid,'preparing')
                local generation=s.cycle
                local prepared,reason=pcall(function()
                    WH.Loot.seed(wid,w)
                    WH.Entities.spawn(s,w)
                end)
                if s.cycle==generation and s.phase=='preparing' then
                    if prepared then
                        s.burnUntil=nil
                        s.resetAt=os.time()+math.floor(w.cooldownMinutes*60)
                        change(wid,'active')
                        WH.log('%s active until %s',wid,os.date('%c',s.resetAt))
                    else
                        WH.log('Preparation failed: %s',tostring(reason))
                        reset(wid)
                    end
                end
            elseif s.phase=='active' and now>=s.resetAt then
                reset(wid)
            end
        end
        for src,a in pairs(actions) do
            if a.kind=='loot' and (now>a.expires or not permitted(src,stashIndex[a.id])) then actions[src]=nil end
        end
        for src,p in pairs(permits) do if now>p.expires then permits[src]=nil end end
        for src,p in pairs(opened) do if not permitted(src,stashIndex[p.id]) then opened[src]=nil end end
    end
end)
AddEventHandler('ox_inventory:closedInventory',function(src,inventory)
    local session=opened[src]
    if session and session.id==tostring(inventory) then opened[src]=nil end
end)
AddEventHandler('playerDropped',function() release(source) end)
AddEventHandler('aimeri_bridge:server:playerUnloaded',function(src) release(src) end)
RegisterCommand(ServerConfig.adminCommand,function(src,args)
    if src~=0 and not AimeriBridge.IsAdmin(src) then return end
    local wid=args[1]
    if not ready then WH.log('Resource not ready. Fix dependencies and restart.'); return end
    if not states[wid] then WH.log('Usage: %s <warehouse ID>',ServerConfig.adminCommand); return end
    if states[wid].phase=='preparing' or states[wid].phase=='resetting' then
        WH.log('Preparation/reset in progress; try again shortly.'); return
    end
    reset(wid)
end,false)
AddEventHandler('onResourceStop',function(resource)
    if resource~=GetCurrentResourceName() then return end
    ready=false
    for wid,s in pairs(states) do
        s.phase='disabled'
        publish(wid)
        WH.Entities.clear(s)
    end
    WH.Loot.shutdown()
end)
