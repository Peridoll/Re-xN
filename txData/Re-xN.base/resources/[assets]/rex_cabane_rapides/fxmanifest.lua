-- La Cabane des Rapides: bridge cabin MLO over the cs3_05 rapids (exterior + interior)
fx_version 'cerulean'
game 'gta5'
lua54 'yes'
this_is_a_map 'yes'

name 'rex_cabane_rapides'
author 'rex'
description 'La Cabane des Rapides - bridge cabin MLO over the cs3_05 rapids'
version '1.0.7'

-- everything in stream/ (ydr, ybn, ytd, ytyp, ymap, ymf) is streamed automatically
data_file 'DLC_ITYP_REQUEST' 'stream/rex_cabane_rapides.ytyp'
-- texture chain rex_cr_txd_ext -> rex_cr_txd_int -> rex_cr_txd_int2 -> rex_cr_txd_int3 -> rex_cr_txd_int4 (each under 16 MiB)
files { 'gtxd.meta' }
data_file 'GTXD_PARENTING_DATA' 'gtxd.meta'

client_scripts {
    'config.lua',
    'client/main.lua',
}

dependency '/assetpacks'