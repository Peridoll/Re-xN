fx_version 'cerulean'
game 'gta5'

description 'qbx_medical compatibility for Mediora Core'
repository 'https://github.com/Qbox-project/qbx_medical'
version '1.0.0'

dependency 'ptech_mediora_core'
shared_script '@ptech_mediora_core/medical/forward.lua'

files {
  'shared/main.lua',
  'config/shared.lua'
}
