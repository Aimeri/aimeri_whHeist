RegisterNetEvent(WH.prefix..'dispatch',function(index,alert)
    if source~=65535 then return end -- server-originated events only
    local provider=Config.Dispatch.providers[index]
    if not provider or not provider.enabled or provider.side~='client' then return end
    local ok,err=WH.dispatchExport(provider,alert)
    if not ok then WH.log('Dispatch %s failed: %s',provider.resource,err) end
end)
