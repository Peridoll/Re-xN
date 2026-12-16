local manager = GetCurrentResourceName()
local filename = 'descriptions.json'
local maxLength = 2000
local cached, loaded, loadError = {}

ResourceDescriptions = {}
local descriptions = ResourceDescriptions

local function validText(text)
  if type(text) ~= 'string' or #text > maxLength * 4 or not text:match('%S') then return false end
  local length = utf8.len(text)
  return length ~= nil and length <= maxLength
end

function descriptions.read()
  local raw = LoadResourceFile(manager, filename)
  if raw == loaded and (raw or loadError) then return cached, loadError end
  loaded = raw
  local ok, data = pcall(json.decode, ((raw or ''):gsub('^\239\187\191', '')))
  if ok and type(data) == 'table' then
    for name, text in pairs(data) do
      if not OmniteStartup.validName(name) or not validText(text) then
        ok = false
        break
      end
    end
    if ok then
      cached, loadError = data, nil
      return cached
    end
  end
  loadError = 'descriptions.json を読み込めません。ファイルを確認してから再読込してください。'
  return cached, loadError
end

function descriptions.save(name, value, expected)
  if not OmniteStartup.validName(name) or not validText(value) or type(expected) ~= 'string' then
    return nil, '説明を1〜2000文字で入力してください。'
  end
  local current, err = descriptions.read()
  if err then return nil, err end
  local snapshot = loaded
  local conflict = '説明が別の操作で更新されました。「再読込」で最新の説明を確認してください。'
  if (current[name] or '') ~= expected then return nil, conflict, 'description_changed' end
  local text = value:match('^%s*(.-)%s*$')
  if current[name] == text then return true end

  local updated = {}
  for key, description in pairs(current) do updated[key] = description end
  updated[name] = text
  local entries = {}
  for key, description in pairs(updated) do
    entries[#entries + 1] = '  ' .. json.encode(key) .. ': ' .. json.encode(description)
  end
  table.sort(entries)
  local encoded = '{\n' .. table.concat(entries, ',\n') .. '\n}\n'
  if LoadResourceFile(manager, filename) ~= snapshot then return nil, conflict, 'description_changed' end
  if not SaveResourceFile(manager, 'descriptions.backup.json', snapshot, #snapshot) then
    return nil, '説明のバックアップを保存できませんでした。'
  end
  if LoadResourceFile(manager, filename) ~= snapshot then return nil, conflict, 'description_changed' end
  if not SaveResourceFile(manager, filename, encoded, #encoded) then
    return nil, 'descriptions.json に説明を保存できませんでした。'
  end
  cached, loaded = updated, encoded
  return true
end
