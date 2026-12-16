local resource = GetCurrentResourceName()
local stateKey = 'nexory:featureOwners'
local claimKeys = { 'nexory_core_feature', 'nexory_smallresources_feature' }
local path = 'smallresources/features.lua'
local features = assert(load(LoadResourceFile(resource, path), '@@' .. resource .. '/' .. path, 't'))()
local known, bridges = {}, {}
for _, feature in ipairs(features) do
  local legacy = feature.legacy or 'qbx_smallresources'
  known[feature[1]] = legacy
  bridges[legacy] = true
end

local function forEachClaim(name, apply)
  if known[name] then apply(name) end
  for _, key in ipairs(claimKeys) do
    for index = 0, GetNumResourceMetadata(name, key) - 1 do
      apply(GetResourceMetadata(name, key, index))
    end
  end
end

local owners = GlobalState[stateKey]
if not owners then
  owners = {}
  for feature, legacy in pairs(known) do owners[feature] = legacy end
  local candidates, rejected = {}, {}

  -- Manifests are available at boot even when a provider has not started yet.
  for index = 0, GetNumResources() - 1 do
    local name = GetResourceByFindIndex(index)
    if name and name ~= resource and not bridges[name] then
      forEachClaim(name, function(feature)
        local other = candidates[feature]
        if not known[feature] then
          rejected[name] = true
          print(('[Nexory] Unknown feature %s in %s'):format(feature, name))
        elseif not other then
          candidates[feature] = name
        elseif other ~= name then
          rejected[other] = true
          rejected[name] = true
          print(('[Nexory] Conflicting providers for %s: %s and %s'):format(feature, other, name))
        end
      end)
    end
  end

  for feature, candidate in pairs(candidates) do
    if not rejected[candidate] then owners[feature] = candidate end
  end
  GlobalState[stateKey] = owners
end

-- The bridges can start before the replicated state bag returns the published value.
NexoryFeatureOwners = owners
lib.callback.register('ptech_nexory_core:featureOwners', function()
  return owners
end)

AddEventHandler('onResourceStarting', function(name)
  if name == resource or bridges[name] then return end
  forEachClaim(name, function(feature)
    if owners[feature] == name then return end
    print(('[Nexory] Cannot start %s: %s is not assigned to it for this server session.'):format(name, feature))
    CancelEvent()
  end)
end)
