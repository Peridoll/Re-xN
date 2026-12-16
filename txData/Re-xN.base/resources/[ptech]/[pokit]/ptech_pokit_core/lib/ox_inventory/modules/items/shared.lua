local function useExport(resource, export, external)
	return function(...)
		if external and GetResourceState(resource) ~= 'started' then return false end
		return exports[resource][export](nil, ...)
	end
end

local ItemList = {}
local isServer = IsDuplicityVersion()
local gridDefaults = setmetatable({}, { __mode = 'k' })

local function gridDefinition(item, rules, settings)
  local original = gridDefaults[item] or item
  local definition = table.clone(item)
  definition.stack, definition.storage = original.stack, original.storage
  if rules then
    if not item.ammo and not item.component and not item.tint then rules.apply(definition, item.name, item.weapon == true) end
    if settings then rules.applySettings(definition, settings) end
  end
  return definition
end

-- Existing item and slot weights must stay consistent when the provider is switched.
-- Boot-time overrides are sent with the item bootstrap and stay fixed for this Core session.
function ConfigureInventoryGridItems(rules, settings, bootWeights)
  local staged, weights = {}, {}
  for _, item in pairs(ItemList) do
    if not staged[item] then
      local definition = gridDefinition(item, rules, settings and settings[item.name])
      if bootWeights == true and definition.weight ~= item.weight then weights[item.name] = definition.weight end
      if bootWeights ~= true then definition.weight = type(bootWeights) == 'table' and bootWeights[item.name] or item.weight end
      staged[item] = definition
    end
  end
  for item, definition in pairs(staged) do
    gridDefaults[item] = rules and (gridDefaults[item] or { stack = item.stack, storage = item.storage }) or nil
    item.stack, item.storage, item.weight = definition.stack, definition.storage, definition.weight
  end
  return weights
end

local function setImagePath(path)
    if path then
        return path:match('^[%w]+://') and path or ('%s/%s'):format(client.imagepath, path)
    end
end

---@param data OxItem
local function newItem(data, external)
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
        clientData.originalImage = setImagePath(clientData.originalImage)

        if clientData.propTwo then
            clientData.prop = clientData.prop and { clientData.prop, clientData.propTwo } or clientData.propTwo
            clientData.propTwo = nil
        end
	end

    ::continue::
  if StorageWeaponRules then
    local ok, definition = pcall(gridDefinition, data, StorageWeaponRules)
    if ok then
      gridDefaults[data] = { stack = data.stack, storage = data.storage }
      data.stack, data.storage = definition.stack, definition.storage
    else
      warn(('Could not apply Grid shape to new item "%s": %s'):format(data.name, definition))
    end
  end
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
			v.durability = v.durability or 0.05
			v.weapon = true

			if not isServer and not v.throwable then
				v.buttons = v.buttons or {}
				v.buttons[#v.buttons + 1] = {
					provider = 'ptech_aimrk_custom',
					label = 'カスタムを開く',
					available = function()
						return exports.ptech_aimrk_custom:supportsWeapon(k)
					end,
					action = function(slot)
						if GetResourceState('ptech_aimrk_custom') ~= 'started' then
							return lib.notify({ type = 'error', description = 'Weapon Custom が起動していません。' })
						end
						exports.ptech_aimrk_custom:openFromSlot(slot)
					end,
				}
			end
			if not isServer then
				v.buttons = v.buttons or {}
				v.buttons[#v.buttons + 1] = {
					provider = 'ptech_aimrk_core',
					label = '性能を見る',
					action = function(slot)
						if GetResourceState('ptech_aimrk_core') ~= 'started' then
							return lib.notify({ type = 'error', description = 'Aimrk Core が起動していません。' })
						end
						exports.ptech_aimrk_core:openFromSlot(slot)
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

			if clientData then
                clientData.image = setImagePath(clientData.image)
                clientData.originalImage = setImagePath(clientData.originalImage)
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
