local busy=false
local zones={}
local function notify(message,kind)
    AimeriBridge.Notify(message,kind or 'inform',5000,'Warehouse Heist')
end
local function callback(name,...)
    return AimeriBridge.TriggerServerCallback(WH.prefix..name,...)
end
local function check(result)
    if result and result.ok then return true end
    notify(result and result.message or 'Warehouse unavailable.','error')
    return false
end
local function interact(fn)
    if busy then return end
    busy=true
    local ok,err=pcall(fn)
    busy=false
    if not ok then WH.log('Interaction error: %s',tostring(err)); notify('Interaction interrupted.','error') end
end
local function progress(options)
    -- Bridge v1.0.7 forwards native progress options. Supply both anim naming conventions.
    return AimeriBridge.Progress(options)==true
end
local function minigame()
    if Config.Hack.provider=='bl_ui' and GetResourceState('bl_ui')=='started' then
        return exports.bl_ui:Untangle(Config.Hack.iterations, {
            numberOfNodes=Config.Hack.nodes,duration=Config.Hack.durationMs
        })==true
    end
    return false
end
local function breach(wid)
    interact(function()
        local r=callback('beginBreach',wid)
        if not check(r) then return end
        local ok,passed=pcall(function()
            if not progress({
                name='aimeri_whHeist_breach',duration=Config.Hack.placementMs,label='Placing thermite...',
                canCancel=true, disable={move=true,car=true,combat=true,disableMovement=true,disableCarMovement=true,disableCombat=true},
                anim={dict='anim@heists@ornate_bank@thermal_charge',clip='thermal_charge',flag=16,
                      animDict='anim@heists@ornate_bank@thermal_charge',anim='thermal_charge',flags=16},
            }) then return false end
            return minigame()
        end)
        local result=callback('finishBreach',wid,r.token,ok and passed==true)
        if check(result) then notify('Thermite ignited. Stand clear.','success') end
        if not ok then WH.log('Breach animation/minigame error: %s',tostring(passed)) end
    end)
end
local function loot(wid,c)
    interact(function()
        local r=callback('startLoot',wid,c.id)
        if not check(r) then return end
        local ok,completed=pcall(progress,{
            name='aimeri_whHeist_search',duration=r.duration,label='Searching '..c.label..'...',
            canCancel=true,disable={move=true,car=true,combat=true,disableMovement=true,disableCarMovement=true,disableCombat=true},
            anim={dict='amb@prop_human_bum_bin@idle_b',clip='idle_d',flag=16,
                  animDict='amb@prop_human_bum_bin@idle_b',anim='idle_d',flags=16},
        })
        local result=callback('finishLoot',wid,c.id,r.token,ok and completed==true)
        if not check(result) then return end
        exports.ox_inventory:openInventory('stash',result.stash)
    end)
end
local function phase(id) return WH.World.state(id).phase end
local function loggedIn()
    return not busy and AimeriBridge.IsLoggedIn()
end
local function addBox(name,coords,size,rotation,distance,options,provider)
    local result=AimeriBridge.AddBoxZone(name,coords,size,options,{
        rotation=rotation,distance=distance,debug=Config.Debug
    })
    -- qb-target commonly returns nil for successful zone registration.
    zones[#zones+1]=provider=='qb-target' and name or result or name
end
-- Target providers test the point hit by the camera ray. If the box zone
-- is completely inside a map prop, aiming at an outer face never enters it.
-- Calculate an expanded, world-axis-aligned envelope around the old rotated
-- zone, with a lower centre to cover the sides of crates as well as their lids.
local function lootVolume(c)
    -- Retain working defaults when an administrator keeps a v2.0.0 config.
    local padding=c.targetPadding or Config.Loot.targetPadding or vector3(0.45,0.45,0.50)
    local offset=c.targetOffset or Config.Loot.targetOffset or vector3(0.0,0.0,-0.30)
    local ang=math.rad(c.rotation or 0)
    local ca,sa=math.abs(math.cos(ang)),math.abs(math.sin(ang))
    local size=c.targetSize or vector3(
        c.size.x*ca+c.size.y*sa+padding.x*2,
        c.size.x*sa+c.size.y*ca+padding.y*2,
        c.size.z+padding.z*2
    )
    return {
        id=c.id, coords=vector3(c.coords.x+offset.x,c.coords.y+offset.y,c.coords.z+offset.z),
        size=size, anchor=c.coords
    }
end

local function hitInside(volume,point)
    local p,s=volume.coords,volume.size
    -- Small numerical tolerance at a shared face.
    return math.abs(point.x-p.x)<=s.x/2+0.001
        and math.abs(point.y-p.y)<=s.y/2+0.001
        and math.abs(point.z-p.z)<=s.z/2+0.001
end

local function preferredVolume(volume,volumes,point)
    -- ox_target supplies ray-hit coordinates; qb-target does not reliably do
    -- so. Only arbitrate overlap if valid coordinates are available.
    local kind=type(point)
    if kind~='vector3' and kind~='table' then return true end
    if type(point.x)~='number' or type(point.y)~='number' or type(point.z)~='number' then return true end
    if not hitInside(volume,point) then return false end

    -- Crates 3 and 4 are adjacent. Where their enlarged envelopes overlap,
    -- select the closest container centre to the aimed point instead of
    -- exposing two unrelated stash options at the same surface.
    local function score(v)
        local a=v.anchor
        return (point.x-a.x)^2+(point.y-a.y)^2+(point.z-a.z)^2
    end
    local ours=score(volume)
    for _,other in ipairs(volumes) do
        if other~=volume and hitInside(other,point) then
            local theirs=score(other)
            if theirs<ours or (theirs==ours and other.id<volume.id) then return false end
        end
    end
    return true
end

local function registerTargets(provider)
    for id,w in pairs(Config.Warehouses) do
        local d=w.door
        addBox(WH.prefix..id..':door',d.target,d.size,d.heading,Config.TargetDistance,{
            {
                name=WH.prefix..id..':breach',label='Breach Warehouse',icon='fa-solid fa-fire',
                distance=Config.TargetDistance,
                canInteract=function() return loggedIn() and phase(id)=='available' end,
                onSelect=function() breach(id) end,
            }
        },provider)
        local volumes={}
        for i,c in ipairs(w.containers) do volumes[i]=lootVolume(c) end
        for i,c in ipairs(w.containers) do
            local volume=volumes[i]
            addBox(WH.prefix..id..':'..c.id,volume.coords,volume.size,0,c.distance or Config.TargetDistance,{
                {
                    name=WH.prefix..id..':open:'..c.id,label='Search '..c.label,icon='fa-solid fa-box-open',
                    distance=c.distance or Config.TargetDistance,
                    canInteract=function(_,_,point)
                        if not loggedIn() or phase(id)~='active' then return false end
                        -- Do not increase the authoritative loot range just
                        -- because the visible target envelope is larger.
                        if #(GetEntityCoords(PlayerPedId())-c.coords)>(c.serverDistance or Config.ServerDistance) then return false end
                        return provider~='ox_target' or preferredVolume(volume,volumes,point)
                    end,
                    onSelect=function() loot(id,c) end,
                }
            },provider)
        end
    end
end
CreateThread(function()
    local status
    for _=1,100 do
        status=AimeriBridge.GetStatus()
        if status and status.ready then break end
        Wait(250)
    end
    if not status or not status.ready or status.inventory~='ox_inventory' then WH.log('Bridge / ox_inventory unavailable'); return end
    if status.target~='ox_target' and status.target~='qb-target' then WH.log('No supported targeting provider'); return end
    registerTargets(status.target)
end)
AddEventHandler('onResourceStop',function(resource)
    if resource~=GetCurrentResourceName() then return end
    for _,zone in ipairs(zones) do pcall(AimeriBridge.RemoveZone,zone) end
    WH.World.cleanup()
end)
