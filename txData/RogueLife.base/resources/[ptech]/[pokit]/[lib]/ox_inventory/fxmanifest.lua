fx_version 'cerulean'
use_experimental_fxv2_oal 'yes'
lua54 'yes'
game 'gta5'
name 'ox_inventory'
author 'Overextended'
version '2.48.1'
repository 'https://github.com/overextended/ox_inventory'
description 'PoKit compatibility bridge - ox_inventory API forwarded to ptech_pokit_core'

-- ox_inventory のリソース名は既存連携用。収納本体とNUIは ptech_pokit_core にある。
dependency 'ptech_pokit_core'
shared_script 'forward.lua'

files {
    'web/images/*.png',
    'data/*.lua',
}
