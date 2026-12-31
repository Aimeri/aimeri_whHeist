-- Shared gameplay/visual settings. Reward tables and item validation live in server/config.lua.
Config = {}

Config.Debug = false
Config.TargetDistance = 2.5
Config.ServerDistance = 3.5 -- includes target placement/streaming tolerance
Config.Bucket = 0            -- shared world; no private instances
Config.Hack = {
    item = 'thermite',
    placementMs = 6500,
    burnSeconds = 10,
    timeoutSeconds = 75,
    failedRetrySeconds = 30,
    provider = 'bl_ui',
    iterations = 1,
    nodes = 10,
    durationMs = 10000,
}
Config.Loot = {
    searchMs = 7500,
    timeoutSeconds = 30,
    openPermitSeconds = 12,
    -- Expand the loot target envelope beyond the collision surfaces (metres per side).
    -- The stash location, server distance and door target are unaffected.
    targetPadding = vector3(0.45, 0.45, 0.50),
    targetOffset = vector3(0.0, 0.0, -0.30),
    -- Optional per-container targetPadding / targetOffset overrides.
    -- targetSize overrides the final world-axis-aligned target dimensions entirely.
    allowDeposits = false, -- prevent accidental loss at reset; withdraw-only by default
}
Config.Police = {
    minimumOnDuty = 0, -- set higher on production servers if desired
    jobs = { police = true },
}
Config.Dispatch = {
    onSuccess = true,
    onFailure = true,
    -- Enable one or more providers. Each entry calls a configurable export.
    -- 'arguments' returns the positional export arguments as a table.
    -- A server-side export is recommended where supported.
    providers = {
        {
            enabled = true, side = 'client', resource = 'kartik-mdt', export = 'CustomAlert',
            arguments = function(alert)
                return {{
                    title = 'Warehouse Breach',
                    code = '10-68',
                    description = alert.description,
                    type = 'Alert',
                    sound = 'dispatch',
                    coords = alert.coords,
                    blip = { radius = 75.0, sprite = 161, color = 1, scale = 1.2, length = 5 },
                    jobs = { police = true },
                }}
            end
        },
        {
            enabled = false, side = 'client', resource = 'ps-dispatch', export = 'CustomAlert',
            arguments = function(alert)
                return {{
                    message = alert.description, coords = alert.coords,
                    codeName = 'warehouse', code = '10-68', priority = 2,
                    jobs = {'leo'},
                    -- Legacy PS forks use dispatchCode, description and these blip fields:
                    dispatchCode = '10-68', description = 'Warehouse Breach',
                    radius = 75.0, sprite = 161, color = 1, scale = 1.2, length = 5,
                }}
            end
        },
        {
            enabled = false, side = 'server', resource = 'lb-tablet', export = 'AddDispatch',
            arguments = function(alert)
                return {{
                    job = 'police', priority = 'high', code = '10-68',
                    title = 'Warehouse Breach', description = alert.description,
                    location = {label = alert.label, coords = vector2(alert.coords.x, alert.coords.y)},
                    time = 300,
                }}
            end
        },
        -- Example for your own dispatch adapter:
        -- { enabled = true, side = 'server', resource = 'my_dispatch',
        --   export = 'WarehouseAlert', arguments = function(alert) return {alert} end },
        -- Add entries for other dispatch scripts using their documented side/export/argument format.
    }
}
Config.Guard = {
    accuracy = 70, armour = 100, health = 200,
    weapons = {'WEAPON_COMBATPISTOL', 'WEAPON_COMBATPDW', 'WEAPON_COMBATSHOTGUN'},
    engagementRadius = 65.0,
}
-- Each key is an independent heist. IDs must be unique and use lowercase letters, digits, underscores.
-- Map crates/safe #1 were already present in the original warehouse. Only safe #2
-- needs a spawned prop by default. Set 'prop' on any container to create its visual.
Config.Warehouses = {
    docks = {
        label = 'Warehouse',
        cooldownMinutes = 300, -- starts once the entrance opens, keeps loot available throughout
        center = vector3(974.0, -2281.0, 30.5),
        door = {
            model = -780995466,
            coords = vector3(982.63, -2280.49, 30.65),
            heading = 85.113,
            target = vector3(982.63, -2281.10, 30.65),
            size = vector3(1.0, 1.5, 1.5),
            charge = vector4(982.66, -2281.585, 30.51, 85.113),
        },
        containers = {
            { id='box_1', label='Supply Crate 1', coords=vector3(980.85,-2287.63,30.43), size=vector3(2.0,1.5,1.5), rotation=85.113, reward='crate' },
            { id='box_2', label='Supply Crate 2', coords=vector3(979.81,-2293.51,32.71), size=vector3(2.0,1.5,1.5), rotation=85.113, reward='crate', distance=3.2, serverDistance=4.0 },
            { id='box_3', label='Supply Crate 3', coords=vector3(966.18,-2285.0,30.43), size=vector3(2.0,1.5,1.5), rotation=85.113, reward='crate' },
            { id='box_4', label='Supply Crate 4', coords=vector3(966.45,-2286.69,30.43), size=vector3(2.0,1.5,1.5), rotation=85.113, reward='crate' },
            { id='safe_1', label='Security Safe 1', coords=vector3(972.87,-2293.07,30.47), size=vector3(1.0,1.0,1.5), rotation=85.113, reward='safe' },
            { id='safe_2', label='Security Safe 2', coords=vector3(965.77,-2292.34,30.51), size=vector3(1.0,1.0,1.5), rotation=88.9, reward='safe',
              prop={ model='p_v_43_safe_s', coords=vector4(965.79,-2292.31,29.51,73.211) } },
        },
        guards = {

    {coords = vector3(974.94, -2278.86, 30.51), heading = 257.48, model = 's_m_y_blackops_01'},
    {coords = vector3(973.49, -2282.93, 30.51), heading = 284.07, model = 's_m_y_blackops_01'},
    {coords = vector3(982.01, -2265.27, 30.51), heading = 149.5, model = 's_m_y_blackops_01'},
    {coords = vector3(975.15, -2270.61, 30.51), heading = 205.5, model = 's_m_y_blackops_01'},
    {coords = vector3(981.96, -2284.58, 30.51), heading = 69.5, model = 's_m_y_blackops_01'},
    {coords = vector3(970.11, -2282.8, 30.51), heading = 257.5, model = 's_m_y_blackops_01'},
    {coords = vector3(968.91, -2295.13, 30.51), heading = 308.5, model = 's_m_y_blackops_01'},
    {coords = vector3(973.82, -2296.82, 30.51), heading = 335.5, model = 's_m_y_blackops_01'},
    {coords = vector3(976.67, -2284.04, 30.51), heading = 302.54, model = 's_m_y_blackops_01'},
    {coords = vector3(965.96, -2287.77, 30.51), heading = 290.02, model = 's_m_y_blackops_01'},
    {coords = vector3(981.89, -2274.77, 30.51), heading = 110.39, model = 's_m_y_blackops_01'},
        },
    },
}
