WH.Entities = {}
local E = WH.Entities
function E.spawn(state, warehouse)
    local descriptors = {}
    for i,g in ipairs(warehouse.guards or {}) do
        local model = type(g.model) == 'number' and g.model or joaat(g.model)
        local ped = CreatePed(4,model,g.coords.x,g.coords.y,g.coords.z,g.heading,true,true)
        if ped ~= 0 and DoesEntityExist(ped) then
            state.entities[#state.entities+1] = ped
            SetEntityRoutingBucket(ped,Config.Bucket)
            SetEntityOrphanMode(ped,2)
            local weapon = Config.Guard.weapons[math.random(#Config.Guard.weapons)]
            local net = NetworkGetNetworkIdFromEntity(ped)
            descriptors[#descriptors+1] = {net=net,weapon=weapon,hold=math.random(2)==1,index=i}
        else
            WH.log('Guard %d failed to spawn at %s',i,warehouse.label)
        end
    end
    state.guards = descriptors
end
function E.clear(state)
    for _,ped in ipairs(state.entities or {}) do
        if DoesEntityExist(ped) then DeleteEntity(ped) end
    end
    state.entities,state.guards = {},{}
end
