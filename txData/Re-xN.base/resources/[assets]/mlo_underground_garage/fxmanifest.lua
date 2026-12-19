fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Rex Studio'
description 'Underground Mechanic - Cypress Flats garage MLO'
version '1.4.3'

this_is_a_map 'yes'

client_scripts {
    'config.lua',
    'client/main.lua'
}

data_file 'DLC_ITYP_REQUEST' 'stream/rx_ug.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/rx_ug_ext_types.ytyp'

escrow_ignore {
    'config.lua',
    'client/main.lua'
}
dependency '/assetpacks'