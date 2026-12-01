fx_version 'cerulean'
game 'gta5'
lua54 'yes'
name 'vanta-hud'
author 'Vanta Core'
description 'Player HUD for Vanta Core: status rings, compass, money, vehicle speed and fuel, seatbelt, cruise control and stress'
version '1.0.0'
repository 'https://github.com/Vanta-Core-FiveM/vanta-hud'

ui_page 'html/index.html'

shared_script 'config.lua'
client_scripts { 'client/*.lua' }
server_script 'server.lua'

files {
    'html/index.html',
    'html/vanta.css',
    'html/hud.css',
    'html/icons.js',
    'html/app.js',
}

dependency 'vanta-core'
