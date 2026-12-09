fx_version 'cerulean'
game 'gta5'
use_experimental_fxv2_oal 'yes'
version '0.1.0'
description 'PoKit inventory and player appearance engines'

dependencies { '/server:6116', '/onesync', 'oxmysql', 'ox_lib' }

shared_script '@ox_lib/init.lua'
ox_libs { 'locale', 'table', 'math' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'inventory.lua' }
client_script 'inventory.lua'
shared_script 'clothing.lua'

shared_scripts {
  'lib/illenium-appearance/shared/config.lua',
  'lib/illenium-appearance/shared/blacklist.lua',
  'lib/illenium-appearance/shared/peds.lua',
  'lib/illenium-appearance/shared/tattoos.lua',
  'lib/illenium-appearance/shared/theme.lua',
  'lib/illenium-appearance/shared/framework/framework.lua',
  'lib/illenium-appearance/shared/framework/esx/util.lua',
  'lib/illenium-appearance/locales/locales.lua',
  'lib/illenium-appearance/locales/ar.lua',
  'lib/illenium-appearance/locales/bg.lua',
  'lib/illenium-appearance/locales/cs.lua',
  'lib/illenium-appearance/locales/de.lua',
  'lib/illenium-appearance/locales/en.lua',
  'lib/illenium-appearance/locales/es-ES.lua',
  'lib/illenium-appearance/locales/fr.lua',
  'lib/illenium-appearance/locales/hu.lua',
  'lib/illenium-appearance/locales/it.lua',
  'lib/illenium-appearance/locales/nl.lua',
  'lib/illenium-appearance/locales/pt-BR.lua',
  'lib/illenium-appearance/locales/ro-RO.lua',
  'lib/illenium-appearance/locales/id.lua',
}

client_scripts {
  'appearance.lua',
  'lib/illenium-appearance/game/constants.lua',
  'lib/illenium-appearance/game/util.lua',
  'lib/illenium-appearance/game/customization.lua',
  'lib/illenium-appearance/game/nui.lua',
  'lib/illenium-appearance/client/outfits.lua',
  'lib/illenium-appearance/client/common.lua',
  'lib/illenium-appearance/client/zones.lua',
  'lib/illenium-appearance/client/framework/framework.lua',
  'lib/illenium-appearance/client/framework/qb/compatibility.lua',
  'lib/illenium-appearance/client/framework/qb/main.lua',
  'lib/illenium-appearance/client/framework/qb/migrate.lua',
  'lib/illenium-appearance/client/framework/esx/compatibility.lua',
  'lib/illenium-appearance/client/framework/esx/main.lua',
  'lib/illenium-appearance/client/framework/ox/main.lua',
  'lib/illenium-appearance/client/target/target.lua',
  'lib/illenium-appearance/client/target/qb.lua',
  'lib/illenium-appearance/client/target/ox.lua',
  'lib/illenium-appearance/client/management/management.lua',
  'lib/illenium-appearance/client/management/common.lua',
  'lib/illenium-appearance/client/management/qb.lua',
  'lib/illenium-appearance/client/management/qbx.lua',
  'lib/illenium-appearance/client/management/esx.lua',
  'lib/illenium-appearance/client/radial/radial.lua',
  'lib/illenium-appearance/client/radial/qb.lua',
  'lib/illenium-appearance/client/radial/ox.lua',
  'lib/illenium-appearance/client/stats.lua',
  'lib/illenium-appearance/client/defaults.lua',
  'lib/illenium-appearance/client/blips.lua',
  'lib/illenium-appearance/client/props.lua',
  'lib/illenium-appearance/client/client.lua',
}

server_scripts {
  'lib/illenium-appearance/server/database/database.lua',
  'lib/illenium-appearance/server/database/jobgrades.lua',
  'lib/illenium-appearance/server/database/managementoutfits.lua',
  'lib/illenium-appearance/server/database/playeroutfitcodes.lua',
  'lib/illenium-appearance/server/database/playeroutfits.lua',
  'lib/illenium-appearance/server/database/players.lua',
  'lib/illenium-appearance/server/database/playerskins.lua',
  'lib/illenium-appearance/server/database/users.lua',
  'lib/illenium-appearance/server/framework/qb/main.lua',
  'lib/illenium-appearance/server/framework/qb/migrate.lua',
  'lib/illenium-appearance/server/framework/esx/main.lua',
  'lib/illenium-appearance/server/framework/esx/migrate.lua',
  'lib/illenium-appearance/server/framework/esx/callbacks.lua',
  'lib/illenium-appearance/server/framework/esx/management.lua',
  'lib/illenium-appearance/server/framework/ox/main.lua',
  'lib/illenium-appearance/server/util.lua',
  'lib/illenium-appearance/server/server.lua',
  'lib/illenium-appearance/server/permissions.lua',
}

ui_page 'lib/ox_inventory/web/build/index.html'

files {
  'lib/illenium-appearance/LICENSE',
  'lib/ox_inventory/LICENSE',
  'locales/*.json',
  'item_definitions.lua',
  'lib/ox_inventory/init.lua',
  'lib/ox_inventory/client.lua',
  'lib/ox_inventory/data/*.lua',
  'lib/ox_inventory/modules/**/client.lua',
  'lib/ox_inventory/modules/**/shared.lua',
  'lib/ox_inventory/web/build/index.html',
  'lib/ox_inventory/web/build/LICENSE',
  'lib/ox_inventory/web/build/SOURCE.txt',
  'lib/ox_inventory/web/build/assets/*',
  'lib/ox_inventory/web/images/*.png',
  'modules/*/provider.lua',
  'modules/*/client.lua',
}
