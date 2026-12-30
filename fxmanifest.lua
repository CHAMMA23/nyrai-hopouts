fx_version 'cerulean'
game 'gta5'

name 'hopouts'
description 'NYRA-I hopouts'
version '1.0.0'

dependencies {
    'ox_lib',
    'core',
    'devmenu',
    'assets',
}

shared_scripts {
    '@ox_lib/init.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/wars.lua',
}

client_scripts {
    '@core/client/init.lua',
    '@devmenu/client/warmenu.lua',
    'client/main.lua',
    'client/damage.lua',
    'client/combat-report.lua',
    'client/ammo.lua',
    'client/items.lua',
    'client/pings.lua',
    'client/ping-cleanup.lua',
    'client/spectate.lua',
    'client/ui.lua',
    'client/vehicles.lua',
    'client/weapons.lua',
    'client/zones.lua',
    'client/nui.lua',
    'client/reconnect.lua',
    'client/debug.lua',
    'client/states/*.lua',
    'client/compat.lua',
    'client/clips.lua',
    'client/voice.lua',
    'client/connections.lua',
    'client/votes.lua',
    'client/ending.lua',
    'client/wars.lua',
}

files {
    'config/**/*.lua',
    'web/index.html',
}

lua54 'yes'
use_experimental_fxv2_oal 'yes'
