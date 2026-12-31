WH.Dispatch = {}
function WH.Dispatch.send(src,wid,warehouse,success)
    if success and not Config.Dispatch.onSuccess or not success and not Config.Dispatch.onFailure then return end
    local alert = {
        warehouse=wid, label=warehouse.label, coords=warehouse.door.coords,
        success=success, source=src,
        description=success and 'Possible warehouse break-in in progress.' or 'Attempted warehouse breach reported.',
    }
    for index, provider in ipairs(Config.Dispatch.providers) do
        if provider.enabled then
            if provider.side == 'server' then
                local ok, err = WH.dispatchExport(provider,alert)
                if not ok then WH.log('Dispatch %s failed: %s',provider.resource,err) end
            elseif provider.side == 'client' then
                if GetPlayerName(src) then TriggerClientEvent(WH.prefix..'dispatch',src,index,alert) end
            else WH.log('Invalid dispatch side for %s',provider.resource) end
        end
    end
end
