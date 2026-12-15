local function useExport(resource, export, external)
	return function(...)
		if external and GetResourceState(resource) ~= 'started' then return false end
		return exports[resource][export](nil, ...)
	end
end

local ItemList = {}
local isServer = IsDuplicityVersion()

local function setImagePath(path)
    if path then
        return path:match('^[%w]+://') and path or ('%s/%s'):format(client.imagepath, path)
    end
end

---@param data OxItem
local function newItem(data, external)
  if StorageWeaponRules then StorageWeaponRules.apply(data, data.name, false) end
	data.weight = data.weight or 0

	if data.close == nil then
		data.close = true
	end

	if data.stack == nil then
		data.stack = true
	end

	local clientData, serverData = data.client, data.server
	---@cast clientData -nil
	---@cast serverData -nil

	if not data.consume and (clientData and (clientData.status or clientData.usetime or clientData.export) or serverData?.export) then
		data.consume = 1
	end

	if isServer then
        ---@cast data OxServerItem
        serverData = data.server
		data.client = nil

		if not data.durability then
			if data.degrade or (data.consume and data.consume ~= 0 and data.consume < 1) then
				data.durability = true
			end
		end

        if not serverData then goto continue end

        if serverData.export then
            local owner, action = string.strsplit('.', serverData.export)
            data.cb = useExport(owner, action, external)
        end
	else
        ---@cast data OxClientItem
        clientData = data.client
		data.server = nil
		data.count = 0

        if not clientData then goto continue end

        if clientData.export then
            local owner, action = string.strsplit('.', clientData.export)
            data.export = useExport(owner, action, external)
        end

        clientData.image = setImagePath(clientData.image)

        if clientData.propTwo then
            clientData.prop = clientData.prop and { clientData.prop, clientData.propTwo } or clientData.propTwo
            clientData.propTwo = nil
        end
	end

    ::continue::
	ItemList[data.name] = data
end

for type, data in pairs(lib.load('data.weapons') or {}) do
	for k, v in pairs(data) do
		v.name = k
		v.close = type == 'Ammo' and true or false
        v.weight = v.weight or 0

		if type == 'Weapons' then
			---@cast v OxWeapon
			v.model = v.model or k -- actually weapon type or such? model for compatibility
			v.hash = joaat(v.model)
			v.stack = v.throwable and true or false
			if StorageWeaponRules then StorageWeaponRules.apply(v, k) end
			v.durability = v.durability or 0.05
			v.weapon = true

			if not isServer and (k == 'WEAPON_APPISTOL' or k == 'WEAPON_CARBINERIFLE') then
				v.buttons = v.buttons or {}
				v.buttons[#v.buttons + 1] = {
					label = 'カスタムを開く',
					action = function(slot)
						if GetResourceState('ptech_pokit_weapon_custom') ~= 'started' then
							return lib.notify({ type = 'error', description = 'Weapon Custom が起動していません。' })
						end
						exports.ptech_pokit_weapon_custom:openFromSlot(slot)
					end,
				}
			end
			if not isServer then
				v.buttons = v.buttons or {}
				v.buttons[#v.buttons + 1] = {
					label = '性能を見る',
					action = function(slot)
						if GetResourceState('ptech_pokit_weapon_status') ~= 'started' then
							return lib.notify({ type = 'error', description = 'Weapon Status が起動していません。' })
						end
						exports.ptech_pokit_weapon_status:openFromSlot(slot)
					end,
				}
			end
		else
			v.stack = not (PockitMagazines and PockitMagazines.isLegacyClip(k))
		end

		v[type == 'Ammo' and 'ammo' or type == 'Components' and 'component' or type == 'Tints' and 'tint' or 'weapon'] = true

		if isServer then v.client = nil else
			v.count = 0
			v.server = nil
			local clientData = v.client

			if clientData?.image then
                clientData.image = setImagePath(clientData.image)
			end
		end

		ItemList[k] = v
	end
end

for k, v in pairs(lib.load('data.items') or {}) do
	v.name = k
	local success, response = pcall(newItem, v)

    if not success then
        warn(('An error occurred while creating item "%s" callback!\n^1SCRIPT ERROR: %s^0'):format(k, response))
    end
end

ItemList.cash = ItemList.money

function AddExternalInventoryItems(definitions)
  local added = {}
  for name, definition in pairs(definitions) do
    if not ItemList[name] then
      local data = table.deepclone(definition)
      data.name = name
      local ok, response = pcall(newItem, data, true)
      if ok then
        added[name] = data
      else
        warn(('Could not create external item "%s": %s'):format(name, response))
      end
    end
  end
  if StorageWeaponRules then TriggerEvent('ptech_pokit_core:applyGridSettings', added) end
  return added
end

AddExternalInventoryItems(ExternalInventoryItems or {})

return ItemList
