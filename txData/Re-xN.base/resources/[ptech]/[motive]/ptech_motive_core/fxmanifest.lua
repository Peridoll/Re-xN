fx_version 'cerulean'
game 'gta5'

description 'Motive vehicle ownership and persistence engine'
version '0.1.0'

server_only 'yes'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

dependencies { 'ox_lib', 'oxmysql', 'qbx_core' }

server_scripts {
  '@ox_lib/init.lua',
  '@qbx_core/modules/lib.lua',
  '@oxmysql/lib/MySQL.lua',
  'vehicles.lua'
}
