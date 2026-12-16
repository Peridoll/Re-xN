local path = 'lib/qbx_medical/shared/main.lua'
local code = assert(LoadResourceFile('ptech_mediora_core', path), path)
return assert(load(code, '@@ptech_mediora_core/' .. path, 't', _ENV))()
