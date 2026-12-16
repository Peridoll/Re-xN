local resourceName = GetCurrentResourceName()

local function createTables()
  local sql = assert(LoadResourceFile(resourceName, 'schema.sql'), 'Missing schema.sql')
  local statements = 0
  for statement in sql:gmatch('([^;]+);') do
    local tableName = assert(statement:match('^%s*CREATE TABLE IF NOT EXISTS (pokit_[a-z_]+)%s*%('),
      'Unexpected schema statement')
    local count = MySQL.scalar.await([[
      SELECT COUNT(*) FROM information_schema.tables
      WHERE table_schema = DATABASE() AND table_name = ?
    ]], { tableName })
    if tonumber(count) == 0 then MySQL.query.await(statement) end
    statements = statements + 1
  end
  assert(statements > 0, 'Schema is empty')
end

MySQL.ready(function()
  local ok, errorMessage = pcall(createTables)
  if not ok then
    print(('[%s] Could not prepare database tables: %s'):format(resourceName, errorMessage))
    return
  end
  RobelleClothingSchemaReady = true
  print(('[%s] Database tables are ready.'):format(resourceName))
  TriggerEvent(resourceName .. ':schemaReady')
end)
