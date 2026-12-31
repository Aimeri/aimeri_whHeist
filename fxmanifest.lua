fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'aimeri_whHeist'
author 'Aimeri'
description 'Shared, server-authoritative warehouse heists'
version '2.0.2'

dependencies {
    '/onesync',
    'aimeri_bridge',
    'ox_inventory',
    'ox_lib'
}

shared_scripts {
    '@aimeri_bridge/import.lua',
    'config.lua',
    'shared.lua'
}
server_scripts {
    'server/config.lua',
    'server/loot.lua',
    'server/entities.lua',
    'server/dispatch.lua',
    'server/main.lua'
}
client_scripts {
    'client/world.lua',
    'client/dispatch.lua',
    'client/main.lua'
}
