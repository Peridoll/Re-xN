local C = Config.Incidents
local storageKey = 'mediora_v2:tablet:incidentDisplay'
local state, loadError

local function failure(message) return { ok = false, error = message } end
local function integer(value)
  return type(value) == 'number' and value == value and value % 1 == 0
end
local function validFrequency(value)
  return integer(value) and value >= C.minFrequency and value <= C.maxFrequency
end
local function name(value)
  if type(value) ~= 'string' then return nil end
  value = value:match('^%s*(.-)%s*$')
  local length = utf8.len(value)
  if not length or length < 1 or length > 40 or value:find('[%c]') then return nil end
  return value
end
local function validate(value)
  if type(value) ~= 'table' or not validFrequency(value.first) or not validFrequency(value.last)
      or value.first > value.last or type(value.names) ~= 'table'
      or not integer(value.revision) or value.revision < 0 then return nil end
  local names, count = {}, 0
  for key, label in pairs(value.names) do
    local frequency = tonumber(key)
    if not validFrequency(frequency) or not name(label) then return nil end
    names[tostring(frequency)] = name(label)
    count = count + 1
    if count > C.maxFrequency - C.minFrequency + 1 then return nil end
  end
  return { first = value.first, last = value.last, names = names, revision = value.revision }
end
local function player(source)
  local result = exports.qbx_core:GetPlayer(source)
  return result and result.PlayerData
end
local function canManage(data)
  local job = data and data.job
  local grade = job and job.grade
  local level = type(grade) == 'table' and grade.level or grade
  return job ~= nil and C.jobs[job.name] == true and (tonumber(level) or -1) >= C.minGrade
end
local function snapshot(source)
  local data = player(source)
  if not data then return failure('キャラクターを確認できません。') end
  if not state then return failure(loadError or '無線表示の設定を読み込めません。') end
  local names = {}
  for frequency = C.minFrequency, C.maxFrequency do
    names[tostring(frequency)] = state.names[tostring(frequency)] or C.defaultName
  end
  return {
    ok = true, first = state.first, last = state.last, names = names, revision = state.revision,
    defaultName = C.defaultName, defaultRadioTitle = C.defaultRadioTitle,
    minFrequency = C.minFrequency, maxFrequency = C.maxFrequency, canManage = canManage(data),
  }
end

do
  local raw = GetResourceKvpString(storageKey)
  if raw then
    local ok, value = pcall(json.decode, raw)
    state = ok and validate(value) or nil
    if not state then loadError = '保存済みの無線表示設定が不正です。管理者に確認してください。' end
  else
    state = validate({ first = C.first, last = C.last, names = C.names, revision = 0 })
    if not state then loadError = '無線表示の初期設定を確認してください。' end
  end
  if not state then print(('[%s] %s'):format(GetCurrentResourceName(), loadError)) end
end

lib.callback.register('ptech_mediora_core:incidents:get', snapshot)
lib.callback.register('ptech_mediora_core:incidents:set', function(source, request)
  -- ボタンの非表示だけに頼らず、保存のたびに本人の所属・現在のgradeを確認する。
  if not canManage(player(source)) then return failure('無線設定はグレード5以上の上官のみ変更できます。') end
  if not state then return failure(loadError) end
  local nextState = validate(request)
  if not nextState then return failure('表示番号帯と各番号の名前（1〜40文字）を確認してください。') end
  if nextState.revision ~= state.revision then return failure('別の上官が設定を更新しました。閉じて開き直してください。') end
  -- 表示帯を狭めたときも、帯域外の既存設定名を失わない。
  local merged = {}
  for key, value in pairs(state.names) do merged[key] = value end
  for key, value in pairs(nextState.names) do merged[key] = value end
  nextState.names = merged
  nextState.revision = state.revision + 1
  local encoded = json.encode(nextState)
  local ok = pcall(SetResourceKvp, storageKey, encoded)
  if not ok or GetResourceKvpString(storageKey) ~= encoded then return failure('無線設定を保存できませんでした。') end
  state = nextState
  return snapshot(source)
end)
