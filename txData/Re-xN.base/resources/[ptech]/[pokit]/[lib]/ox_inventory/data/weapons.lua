local owner = 'ptech_pokit_core'
local path = 'lib/ox_inventory/data/weapons.lua'
local source = assert(LoadResourceFile(owner, path), 'Missing Pokit Core weapon catalogue')
return assert(load(source, ('@@%s/%s'):format(owner, path), 't', _ENV))()
