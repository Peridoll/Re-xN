fx_version "cerulean"
game "gta5"

author "snakewiz & iLLeniumStudios"
description "A flexible player customization script for FiveM servers."
repository "https://github.com/iLLeniumStudios/illenium-appearance"
version "v5.7.0"

lua54 "yes"

dependency 'ptech_pokit_core'
client_script 'client.lua'
server_scripts { '@ox_lib/init.lua', 'server.lua' }

files {
  "web/dist/index.html",
  "web/dist/THIRD_PARTY_NOTICES.txt",
  "web/dist/assets/*.js"
}

ui_page "web/dist/index.html"
