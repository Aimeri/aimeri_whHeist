-- Standalone geometry / registration mock; run with texlua tests/target_spec.lua.
-- Does not simulate GTA collision mesh raycasts.
local V={}
V.__index=V
function V.__sub(a,b) return vector3(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__len(a) return math.sqrt(a.x*a.x+a.y*a.y+a.z*a.z) end
function vector3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
function vector4(x,y,z,w) return setmetatable({x=x,y=y,z=z,w=w},V) end
local function load(provider,legacy)
    dofile('config.lua')
    dofile('shared.lua')
    if legacy then Config.Loot.targetPadding=nil; Config.Loot.targetOffset=nil end
    local zones,removed={},{}
    local phase='active'
    local ped=Config.Warehouses.docks.containers[1].coords
    local loggedIn=true
    local stop
    WH.World={state=function() return {phase=phase} end,cleanup=function() end}
    AimeriBridge={
        GetStatus=function() return {ready=true,inventory='ox_inventory',target=provider} end,
        IsLoggedIn=function() return loggedIn end,
        AddBoxZone=function(name,coords,size,options,settings)
            zones[name]={coords=coords,size=size,option=options[1],settings=settings}
            return provider=='ox_target' and name or nil
        end,
        RemoveZone=function(name) removed[name]=true end,
    }
    function PlayerPedId() return 1 end
    function GetEntityCoords() return ped end
    function GetCurrentResourceName() return 'aimeri_whHeist' end
    function CreateThread(fn) fn() end
    function AddEventHandler(name,fn) if name=='onResourceStop' then stop=fn end end
    dofile('client/main.lua')
    return {
        zones=zones,
        setPhase=function(value) phase=value end,
        setPed=function(value) ped=value end,
        setLoggedIn=function(value) loggedIn=value end,
        stop=function() stop('aimeri_whHeist'); return removed end
    }
end
local function envelopeContains(z,p)
    return math.abs(z.coords.x-p.x)<=z.size.x/2
        and math.abs(z.coords.y-p.y)<=z.size.y/2
        and math.abs(z.coords.z-p.z)<=z.size.z/2
end
local function verify(provider,legacy)
    local h=load(provider,legacy)
    local w=Config.Warehouses.docks
    local zones=h.zones
    local door=zones[WH.prefix..'docks:door']
    assert(door.coords==w.door.target and door.size==w.door.size)
    assert(door.settings.rotation==w.door.heading)
    for _,c in ipairs(w.containers) do
        local z=assert(zones[WH.prefix..'docks:'..c.id])
        local angle=math.rad(c.rotation)
        local oldX=math.abs(math.cos(angle))*c.size.x+math.abs(math.sin(angle))*c.size.y
        local oldY=math.abs(math.sin(angle))*c.size.x+math.abs(math.cos(angle))*c.size.y
        -- Side hit points slightly beyond every original zone face must now
        -- lie in the enlarged zone, including lower side surfaces.
        local pts={
            vector3(c.coords.x+oldX/2+0.25,c.coords.y,c.coords.z),
            vector3(c.coords.x-oldX/2-0.25,c.coords.y,c.coords.z),
            vector3(c.coords.x,c.coords.y+oldY/2+0.25,c.coords.z),
            vector3(c.coords.x,c.coords.y-oldY/2-0.25,c.coords.z),
            vector3(c.coords.x,c.coords.y,c.coords.z-c.size.z/2-0.35),
            vector3(c.coords.x,c.coords.y,c.coords.z+c.size.z/2+0.1),
        }
        for i,p in ipairs(pts) do
            assert(envelopeContains(z,p),('Outside expanded target %s face %s'):format(c.id,i))
        end
        h.setPed(c.coords)
        assert(z.option.canInteract(0,1,c.coords))
        h.setPed(vector3(0,0,0))
        assert(not z.option.canInteract(0,1,c.coords))
        h.setPed(c.coords)
        h.setPhase('available')
        assert(not z.option.canInteract(0,1,c.coords))
        h.setPhase('active')
        h.setLoggedIn(false)
        assert(not z.option.canInteract(0,1,c.coords))
        h.setLoggedIn(true)
    end
    local a,b=w.containers[3],w.containers[4]
    local za,zb=zones[WH.prefix..'docks:'..a.id],zones[WH.prefix..'docks:'..b.id]
    local p=vector3((a.coords.x+b.coords.x)/2,(a.coords.y+b.coords.y)/2,a.coords.z)
    assert(envelopeContains(za,p) and envelopeContains(zb,p))
    h.setPed(p)
    if provider=='ox_target' then
        local towardA=vector3(p.x+(a.coords.x-p.x)*0.2,p.y+(a.coords.y-p.y)*0.2,p.z)
        local towardB=vector3(p.x+(b.coords.x-p.x)*0.2,p.y+(b.coords.y-p.y)*0.2,p.z)
        assert(za.option.canInteract(0,1,towardA) and not zb.option.canInteract(0,1,towardA))
        assert(zb.option.canInteract(0,1,towardB) and not za.option.canInteract(0,1,towardB))
        local count=(za.option.canInteract(0,1,p) and 1 or 0)+(zb.option.canInteract(0,1,p) and 1 or 0)
        assert(count==1,'overlap should expose exactly one target')
    else
        assert(za.option.canInteract(0,1,{label='qb-target data'}))
    end
    local removed=h.stop()
    for name in pairs(zones) do assert(removed[name], 'missing zone cleanup') end
end
verify('ox_target',false)
verify('ox_target',true)
verify('qb-target',false)
print('PASS: all six side/top envelopes, adjacent crate arbitration, original door and server-distance gating, legacy config, both target providers and cleanup')
