fx_version 'cerulean'
game 'gta5'

description 'Torvia Core - vehicle ownership and persistence'
-- Qbox consumers check the provided resource version by its legacy name.
version '1.4.2'
torvia_version '0.1.1'
provide 'qbx_vehicles'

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
