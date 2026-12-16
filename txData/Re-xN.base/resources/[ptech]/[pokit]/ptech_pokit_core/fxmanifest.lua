fx_version 'cerulean'
game 'gta5'
use_experimental_fxv2_oal 'yes'
version '0.1.0'
description 'PoKit inventory engine'

dependencies { '/server:6116', '/onesync', 'oxmysql', 'ox_lib' }

shared_script '@ox_lib/init.lua'
ox_libs { 'locale', 'table', 'math' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'inventory.lua' }
client_script 'inventory.lua'
client_script 'ptech_theme.lua'
shared_script 'clothing.lua'

ui_page 'lib/ox_inventory/web/build/index.html'

files {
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
