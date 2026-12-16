OmniteConfig = {}
local config = OmniteConfig
local startup = OmniteStartup
local active = {}
local sqlReady = false

function config.hasSchema(name)
  return GetResourceMetadata(name, 'omnite_managed_config', 0) ~= nil
end

local function schemaFor(name)
  local path = GetResourceMetadata(name, 'omnite_managed_config', 0)
  if not path then return nil, 'このリソースは設定編集に対応していません。' end
  if not path:match('^[%w_/-]+%.json$') then return nil, '設定スキーマのパスが無効です。' end
  local raw = LoadResourceFile(name, path)
  if not raw or #raw > 32768 then return nil, '設定スキーマを読み込めません。' end
  local ok, schema = pcall(json.decode, raw)
  if not ok or type(schema) ~= 'table' or type(schema.fields) ~= 'table' or #schema.fields == 0
    or #schema.fields > 80 or (schema.apply ~= 'reload' and schema.apply ~= 'server') then
    return nil, '設定スキーマが無効です。'
  end
  return schema
end

local function validateValue(field, value)
  local kind = field.type
  if kind == 'boolean' then return type(value) == 'boolean' end
  if kind == 'string' then return type(value) == 'string' and #value <= 4096 end
  if kind ~= 'number' and kind ~= 'integer' then return false end
  if type(value) ~= 'number' or value ~= value or math.abs(value) > 9007199254740991 then return false end
  if kind == 'integer' and value % 1 ~= 0 then return false end
  return (field.min == nil or (type(field.min) == 'number' and value >= field.min))
    and (field.max == nil or (type(field.max) == 'number' and value <= field.max))
end

local function checkedValues(schema, supplied, useDefaults)
  if type(supplied) ~= 'table' then return nil, '設定値が無効です。' end
  local result = {}
  for _, field in ipairs(schema.fields) do
    if type(field) ~= 'table' or type(field.key) ~= 'string' or not field.key:match('^[%a_][%w_]*$')
      or #field.key > 64 or result[field.key] ~= nil or not validateValue(field, field.default) then
      return nil, '設定スキーマの項目が無効です。'
    end
    local value = supplied[field.key]
    if value == nil and useDefaults then value = field.default end
    if not validateValue(field, value) then
      return nil, ('設定値が無効です (%s)。'):format(field.key)
    end
    result[field.key] = value
  end
  if not useDefaults then
    for key in pairs(supplied) do
      if result[key] == nil then return nil, '未定義の設定項目が含まれています。' end
    end
  end
  return result
end

local function query(sql, params, update)
  if GetResourceState('oxmysql') ~= 'started' then
    return nil, 'oxmysql が起動していません。'
  end
  local ok, result = pcall(function()
    if not sqlReady then
      exports.oxmysql:query_async([[
        CREATE TABLE IF NOT EXISTS omnite_resource_configs (
          resource_name VARCHAR(128) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
          revision INT UNSIGNED NOT NULL,
          values_json MEDIUMTEXT NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
      ]], {})
      sqlReady = true
    end
    if update then return exports.oxmysql:update_async(sql, params) end
    return exports.oxmysql:query_async(sql, params)
  end)
  if not ok or result == nil then
    print(('[ResourceManager] Config DB: %s'):format(tostring(result)))
    return nil, '設定DBを操作できませんでした。'
  end
  return result
end

function config.get(name)
  local schema, err = schemaFor(name)
  if not schema then return nil, err end
  local rows
  rows, err = query('SELECT revision, values_json FROM omnite_resource_configs WHERE resource_name = ?', { name })
  if not rows then return nil, err end
  local row = rows[1]
  local supplied = {}
  if row then
    local ok, decoded = pcall(json.decode, row.values_json)
    if not ok or type(decoded) ~= 'table' then return nil, '保存された設定を読み込めません。' end
    supplied = decoded
  end
  local values
  values, err = checkedValues(schema, supplied, true)
  if not values then return nil, err end
  return {
    schema = schema,
    revision = row and tonumber(row.revision) or 0,
    activeRevision = active[name],
    values = values
  }
end

function config.save(name, revision, supplied)
  if type(revision) ~= 'number' or revision < 0 or revision % 1 ~= 0 or revision >= 4294967295 then
    return nil, '設定の版番号が無効です。'
  end
  local schema, err = schemaFor(name)
  if not schema then return nil, err end
  local values
  values, err = checkedValues(schema, supplied, false)
  if not values then return nil, err end
  local encoded = json.encode(values)
  if #encoded > 65536 then return nil, '設定データが大きすぎます。' end

  local changed
  if revision == 0 then
    changed, err = query([[
      INSERT IGNORE INTO omnite_resource_configs (resource_name, revision, values_json) VALUES (?, 1, ?)
    ]], { name, encoded }, true)
  else
    changed, err = query([[
      UPDATE omnite_resource_configs SET values_json = ?, revision = revision + 1
      WHERE resource_name = ? AND revision = ?
    ]], { encoded, name, revision }, true)
  end
  if not changed then return nil, err end
  if changed ~= 1 then return nil, '他の操作で設定が更新されました。開き直して変更してください。' end
  return { schema = schema, revision = revision + 1, activeRevision = active[name], values = values }
end

function config.reload(name)
  local snapshot, err = config.get(name)
  if not snapshot then return nil, err end
  if snapshot.schema.apply ~= 'reload' then return nil, '反映にはサーバーの再起動が必要です。' end
  if GetResourceState(name) ~= 'started' then return nil, 'リソースが停止しています。' end
  local ok, accepted, reason = pcall(function()
    return exports[name]:ApplyResourceManagerConfig(snapshot.values, snapshot.revision)
  end)
  if not ok then
    print(('[ResourceManager] %s Config reload: %s'):format(name, tostring(accepted)))
    return nil, '設定の再読み込みに失敗しました。'
  end
  if accepted ~= true then return nil, type(reason) == 'string' and reason or 'リソースが設定を適用できませんでした。' end
  active[name] = snapshot.revision
  snapshot.activeRevision = snapshot.revision
  return snapshot
end

exports('GetManagedConfig', function()
  local name = GetInvokingResource()
  if not startup.validName(name) then return nil, '呼び出し元を取得できません。' end
  local snapshot, err = config.get(name)
  if not snapshot then return nil, err end
  return snapshot.values, snapshot.revision
end)

exports('ReportManagedConfigApplied', function(revision)
  local name = GetInvokingResource()
  if not startup.validName(name) or not config.hasSchema(name) or type(revision) ~= 'number'
    or revision < 0 or revision % 1 ~= 0 then return false end
  active[name] = revision
  return true
end)

AddEventHandler('onResourceStop', function(name)
  active[name] = nil
  if name == 'oxmysql' then sqlReady = false end
end)
