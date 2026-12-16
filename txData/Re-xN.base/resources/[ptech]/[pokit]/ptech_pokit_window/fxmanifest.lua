fx_version 'cerulean'
game 'gta5'
version '0.2.0'
description 'Movable Pokit inventory panels and storage tabs'

shared_script '@ox_lib/init.lua'
client_script 'showcase_client.lua'
server_script 'showcase_server.lua'

ui_page 'web/showcase.html'
files { 'web/*.js', 'web/*.css', 'web/showcase.html' }
