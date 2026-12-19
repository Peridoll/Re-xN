-- rex_ile_alamo: private island in the Alamo Sea (Sandy Shores side) with a mid-century house and a hidden rock cave bar
fx_version 'cerulean'
game 'gta5'
lua54 'yes'
this_is_a_map 'yes'
version '1.1.1'

-- texture parenting: rex_ia_tx_int -> rex_ia_tx_int2 -> rex_ia_tx_ext -> rex_ia_tx_ext2 -> rex_ia_tx_rock
files { 'gtxd.meta' }
data_file 'GTXD_PARENTING_DATA' 'gtxd.meta'

-- archetype definitions (custom drawables + MLO)
data_file 'DLC_ITYP_REQUEST' 'stream/rex_ia_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/rex_ile_alamo.ytyp'
dependency '/assetpacks'