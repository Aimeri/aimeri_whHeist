WH = { prefix = 'aimeri_whHeist:', stashPrefix = 'aimeri_whHeist_' }
function WH.stateKey(id) return WH.prefix .. 'state:' .. id end
function WH.stashId(id, container) return WH.stashPrefix .. id .. '__' .. container end
function WH.log(message, ...)
    print(('[aimeri_whHeist] ' .. message):format(...))
end
function WH.findContainer(warehouse, id)
    if not warehouse or type(id) ~= 'string' then return end
    for _, entry in ipairs(warehouse.containers) do
        if entry.id == id then return entry end
    end
end
function WH.dispatchExport(provider, alert)
    if GetResourceState(provider.resource) ~= 'started' then return false, 'resource not started' end
    local ok, result = pcall(function()
        local args = provider.arguments and provider.arguments(alert) or {alert}
        local proxy = exports[provider.resource]
        return proxy[provider.export](proxy, table.unpack(args, 1, args.n or #args))
    end)
    if not ok then return false, tostring(result) end
    if result == false then return false, 'export rejected alert' end
    return true
end
