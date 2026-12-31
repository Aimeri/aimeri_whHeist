WH.World = {}
local W=WH.World
local visuals,guardCache,doors={},{},{}
local group=joaat('aimeri_whHeist_guards')
local function modelHash(model) return type(model)=='number' and model or joaat(model) end
local function loadModel(model)
    local hash=modelHash(model)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then return end
    RequestModel(hash)
    local stop=GetGameTimer()+3000
    while not HasModelLoaded(hash) and GetGameTimer()<stop do Wait(20) end
    if HasModelLoaded(hash) then return hash end
end
local function object(model,coords,collision)
    local hash=loadModel(model)
    if not hash then return end
    local entity=CreateObjectNoOffset(hash,coords.x,coords.y,coords.z,false,false,false)
    SetModelAsNoLongerNeeded(hash)
    if entity==0 then return end
    SetEntityHeading(entity,coords.w or 0.0)
    FreezeEntityPosition(entity,true)
    SetEntityCollision(entity,collision==true,collision==true)
    return entity
end
local function remove(entity)
    if entity and DoesEntityExist(entity) then DeleteEntity(entity) end
end
local function clearCharge(v)
    if v.particle then StopParticleFxLooped(v.particle,false); v.particle=nil end
    remove(v.charge); v.charge=nil
end
local function clearProps(v)
    for _,ent in pairs(v.props) do remove(ent) end
    v.props={}
end
function W.state(id)
    return GlobalState[WH.stateKey(id)] or {phase='disabled',cycle=0}
end
local function applyDoor(id,w,s,dist)
    if dist>100.0 then return end
    local d=w.door
    local ent=doors[id]
    if not ent or not DoesEntityExist(ent) then
        ent=GetClosestObjectOfType(d.coords.x,d.coords.y,d.coords.z,3.0,modelHash(d.model),false,false,false)
        doors[id]=ent~=0 and ent or nil
    end
    if ent and ent~=0 then
        local locked=s.phase~='active'
        if locked then SetEntityHeading(ent,d.heading) end
        FreezeEntityPosition(ent,locked)
    end
end
local function ensureCharge(v,w)
    local c=w.door.charge
    if not v.charge and (v.nextCharge or 0)<GetGameTimer() then
        v.nextCharge=GetGameTimer()+4000
        v.charge=object('hei_prop_heist_thermite',c,false)
    end
    if not v.particle and (v.nextFx or 0)<GetGameTimer() then
        v.nextFx=GetGameTimer()+4000
        RequestNamedPtfxAsset('scr_ornate_heist')
        local deadline=GetGameTimer()+2000
        while not HasNamedPtfxAssetLoaded('scr_ornate_heist') and GetGameTimer()<deadline do Wait(20) end
        if HasNamedPtfxAssetLoaded('scr_ornate_heist') then
            UseParticleFxAssetNextCall('scr_ornate_heist')
            v.particle=StartParticleFxLoopedAtCoord('scr_heist_ornate_thermal_burn',c.x,c.y,c.z,0.0,0.0,c.w,1.0,false,false,false,false)
            RemoveNamedPtfxAsset('scr_ornate_heist')
        end
    end
end
local function closestPlayer(ped,w)
    local pos=GetEntityCoords(ped)
    local best,distance=nil,Config.Guard.engagementRadius
    for _,player in ipairs(GetActivePlayers()) do
        local candidate=GetPlayerPed(player)
        if candidate~=0 and not IsEntityDead(candidate) then
            local coords=GetEntityCoords(candidate)
            local d=#(coords-pos)
            if d<distance and #(coords-w.center)<Config.Guard.engagementRadius then best,distance=candidate,d end
        end
    end
    return best
end
local function guardTick(id,w,s)
    local cache=guardCache[id] or {}; guardCache[id]=cache
    local seen={}
    for _,g in ipairs(s.guards or {}) do
        seen[g.net]=true
        if NetworkDoesEntityExistWithNetworkId(g.net) then
            local ped=NetToPed(g.net)
            if ped~=0 and DoesEntityExist(ped) and not IsEntityDead(ped) and NetworkHasControlOfEntity(ped) then
                local c=cache[g.net]
                if not c or c.ped~=ped or c.cycle~=s.cycle then
                    c={ped=ped,cycle=s.cycle}; cache[g.net]=c
                    SetPedRelationshipGroupHash(ped,group)
                    SetPedAccuracy(ped,Config.Guard.accuracy)
                    SetPedSuffersCriticalHits(ped,false)
                    SetPedCanSwitchWeapon(ped,true)
                    SetPedFleeAttributes(ped,0,false)
                    SetPedCombatAttributes(ped,46,true)
                    SetPedCombatMovement(ped,g.hold and 0 or 2)
                    SetPedCombatAbility(ped,2)
                    SetPedCombatRange(ped,2)
                    SetPedDropsWeaponsWhenDead(ped,false)
                    -- Health and weapon initialization happen once, not on ownership migration.
                    local entityState=Entity(ped).state
                    local tag=id..':'..s.cycle
                    if entityState.aimeriWhGuardInit~=tag then
                        SetEntityMaxHealth(ped,Config.Guard.health)
                        SetEntityHealth(ped,Config.Guard.health)
                        SetPedArmour(ped,Config.Guard.armour)
                        GiveWeaponToPed(ped,joaat(g.weapon),120,false,true)
                        entityState:set('aimeriWhGuardInit',tag,true)
                    end
                end
                local target=closestPlayer(ped,w)
                local home=w.guards[g.index]
                if home and #(GetEntityCoords(ped)-w.center)>Config.Guard.engagementRadius+10.0 then target=nil end
                if target and c.target~=target then
                    TaskCombatPed(ped,target,0,16)
                    c.target=target; c.idle=false; c.returning=false
                elseif not target and not c.idle then
                    if home and #(GetEntityCoords(ped)-home.coords)>12.0 then
                        TaskGoStraightToCoord(ped,home.coords.x,home.coords.y,home.coords.z,1.5,-1,home.heading,1.0)
                        c.returning=true
                    else
                        TaskGuardCurrentPosition(ped,10.0,10.0,true)
                    end
                    c.target=nil; c.idle=true
                elseif not target and c.returning and home and #(GetEntityCoords(ped)-home.coords)<3.0 then
                    TaskGuardCurrentPosition(ped,10.0,10.0,true); c.returning=false
                end
            else cache[g.net]=nil end
        else cache[g.net]=nil end
    end
    for net in pairs(cache) do if not seen[net] then cache[net]=nil end end
end
CreateThread(function()
    AddRelationshipGroup('aimeri_whHeist_guards')
    SetRelationshipBetweenGroups(5,group,joaat('PLAYER'))
    SetRelationshipBetweenGroups(5,joaat('PLAYER'),group)
    while true do
        local pos=GetEntityCoords(PlayerPedId())
        local nearby=false
        for id,w in pairs(Config.Warehouses) do
            local v=visuals[id] or {props={}}; visuals[id]=v
            local s=W.state(id)
            local dist=#(pos-w.center)
            if dist<120.0 then nearby=true end
            applyDoor(id,w,s,dist)
            if dist<100.0 and s.phase=='burning' then ensureCharge(v,w) else clearCharge(v) end
            if dist<120.0 and s.phase=='active' then
                if (v.nextProp or 0)<GetGameTimer() then
                    v.nextProp=GetGameTimer()+4000
                    for _,c in ipairs(w.containers) do
                        if c.prop and not (v.props[c.id] and DoesEntityExist(v.props[c.id])) then
                            v.props[c.id]=object(c.prop.model,c.prop.coords,true)
                        end
                    end
                end
                guardTick(id,w,s)
            else
                clearProps(v); guardCache[id]=nil
            end
        end
        Wait(nearby and 750 or 2500)
    end
end)
function W.cleanup()
    for _,v in pairs(visuals) do clearCharge(v); clearProps(v) end
    for _,ent in pairs(doors) do
        if DoesEntityExist(ent) then FreezeEntityPosition(ent,false) end
    end
    RemoveRelationshipGroup(group)
end
