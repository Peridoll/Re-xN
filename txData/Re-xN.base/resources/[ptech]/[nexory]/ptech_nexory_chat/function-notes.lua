local resource = GetCurrentResourceName()
local event = 'ptech_nexory_chat:'
local storage = 'function-notes:v1'
local noteLimit = 32
local rawKeysAvailable = type(IsRawKeyDown) == 'function'
local notes, programs, bindings, held = {}, {}, {}, {}
local storageError
local editorReady, editorOpen = false, false
local openWhenReady = false
local requestId = GetGameTimer()
local pendingRun

local function cleanTitle(value)
  if type(value) ~= 'string' then return end
  local title = value:match('^%s*(.-)%s*$')
  if title ~= '' and #title <= 120 and not title:find('%c') then return title end
end

local function compileNotes(items)
  local compiled, keys, ids = {}, {}, {}
  if type(items) ~= 'table' or #items > noteLimit then return nil, 'メモの保存形式が無効です。' end

  for index, note in pairs(items) do
    if type(index) ~= 'number' or index < 1 or index > #items or index % 1 ~= 0
      or type(note) ~= 'table' or not cleanTitle(note.title)
      or (note.bindingEnabled ~= nil and type(note.bindingEnabled) ~= 'boolean')
      or type(note.id) ~= 'number' or note.id % 1 ~= 0 or note.id < 1 or ids[note.id] then
      return nil, 'メモの保存形式が無効です。'
    end
    ids[note.id] = true
    local program, reason = NexoryFunctionScript.compile(note.source)
    if not program then return nil, note.title .. ' · ' .. reason end
    compiled[note.id] = program
    if program.key and note.bindingEnabled ~= false then
      local code = program.key:byte()
      if keys[code] then return nil, 'キー ' .. program.key .. ' は別のメモで使われています。' end
      keys[code] = note.id
    end
  end
  return compiled, keys
end

local function applyNotes(items, compiled, keys)
  if pendingRun and not pendingRun.fromEditor and keys[pendingRun.program.key:byte()] ~= pendingRun.noteId then
    pendingRun = nil
  end
  notes, programs, bindings, held = items, compiled, keys, {}
  if rawKeysAvailable then
    for code in pairs(keys) do held[code] = IsRawKeyDown(code) end
  end
end

local raw = GetResourceKvpString(storage)
if raw then
  local ok, record = pcall(json.decode, raw)
  if not ok or type(record) ~= 'table' or record.version ~= 1 then
    storageError = '保存したメモを読み込めませんでした。'
  else
    local compiled, keys = compileNotes(record.notes)
    if compiled then applyNotes(record.notes, compiled, keys) else storageError = keys end
  end
end

local function persist(items)
  if storageError then return nil, storageError end
  local compiled, keys = compileNotes(items)
  if not compiled then return nil, keys end
  local ok, saved = pcall(function()
    local encoded = json.encode({ version = 1, notes = items })
    SetResourceKvp(storage, encoded)
    return GetResourceKvpString(storage) == encoded
  end)
  if not ok or not saved then return nil, 'メモを保存できませんでした。' end

  applyNotes(items, compiled, keys)
  return true
end

local function listNotes()
  local items = {}
  for _, note in ipairs(notes) do
    local key = programs[note.id].key
    items[#items + 1] = {
      id = note.id, title = note.title, source = note.source,
      key = key, bindingEnabled = key ~= nil and note.bindingEnabled ~= false
    }
  end
  return { ok = true, notes = items, error = storageError, rawKeysAvailable = rawKeysAvailable }
end

local function closeEditor()
  if not editorOpen then return end
  editorOpen = false
  if pendingRun and pendingRun.fromEditor then
    local run = pendingRun
    pendingRun = nil
    run.reply({ error = 'メモ帳を閉じました。' })
  end
  SetNuiFocus(false, false)
  SendNUIMessage({ type = 'ON_NEXORY_FUNCTION_CLOSE' })
end

local function reportShortcut(message)
  TriggerEvent('chat:addMessage', { args = { 'NEXORY COMMAND', message } })
end

NexoryFunctionNotes = {}

function NexoryFunctionNotes.open()
  if editorOpen or IsNuiFocused() or IsPauseMenuActive() then return end
  if not editorReady then
    openWhenReady = true
    reportShortcut('メモ帳を読み込み中です。')
    return
  end
  editorOpen = true
  SetNuiFocus(true, true)
  SendNUIMessage({ type = 'ON_NEXORY_FUNCTION_OPEN', data = listNotes() })
end

RegisterNuiCallback('functionNotesReady', function(_, cb)
  editorReady = true
  TriggerEvent('chat:addSuggestion', '/create_function', 'コマンドのメモを作成・編集します。')
  cb({ ok = true })
  if openWhenReady then
    openWhenReady = false
    NexoryFunctionNotes.open()
  end
end)

RegisterNuiCallback('functionNotesClose', function(_, cb)
  closeEditor()
  cb({ ok = true })
end)

local function saveNote(data)
  local title = cleanTitle(data.title)
  if not title then return { error = 'メモ名を入力してください（120バイトまで）。' } end
  local items, matched, highestId = {}, false, 0
  for _, note in ipairs(notes) do
    highestId = math.max(highestId, note.id)
    if note.id == data.id then
      matched = true
      items[#items + 1] = { id = note.id, title = title, source = data.source, bindingEnabled = note.bindingEnabled }
    else
      items[#items + 1] = note
    end
  end
  if not matched then
    if data.id ~= nil then return { error = 'メモが見つかりません。' } end
    if #items >= noteLimit then return { error = 'メモは32件まで保存できます。' } end
    items[#items + 1] = { id = highestId + 1, title = title, source = data.source }
  end
  local ok, reason = persist(items)
  if not ok then return { error = reason } end
  local result = listNotes()
  result.selected = matched and data.id or highestId + 1
  return result
end

RegisterNuiCallback('functionNotesSave', function(data, cb)
  if not editorOpen or type(data) ~= 'table' then cb({ error = 'メモ帳を開いてください。' }); return end
  cb(saveNote(data))
end)

RegisterNuiCallback('functionNotesBinding', function(data, cb)
  if not editorOpen or type(data) ~= 'table' or type(data.enabled) ~= 'boolean' then
    cb({ error = 'キー実行の設定が無効です。' })
    return
  end
  local program = programs[data.id]
  if not program or not program.key then
    cb({ error = 'このメモにはキーが割り当てられていません。' })
    return
  end

  local items = {}
  for index, note in ipairs(notes) do
    items[index] = note.id == data.id
      and { id = note.id, title = note.title, source = note.source, bindingEnabled = data.enabled }
      or note
  end
  local ok, reason = persist(items)
  cb(ok and listNotes() or { error = reason })
end)

RegisterNuiCallback('functionNotesDelete', function(data, cb)
  if not editorOpen or type(data) ~= 'table' or not programs[data.id] then
    cb({ error = '削除するメモが見つかりません。' })
    return
  end
  local items = {}
  for _, note in ipairs(notes) do
    if note.id ~= data.id then items[#items + 1] = note end
  end
  local ok, reason = persist(items)
  cb(ok and listNotes() or { error = reason })
end)

local function runProgram(run, admin)
  if run.fromEditor and not editorOpen then run.reply({ error = 'メモ帳を閉じました。' }); return end
  if not run.fromEditor and (IsNuiFocused() or IsPauseMenuActive()) then return end

  local inVehicle = IsPedInAnyVehicle(PlayerPedId(), false)
  local commands, reason = NexoryFunctionScript.commands(run.program, { isAdmin = admin, isRideTheCar = inVehicle })
  if not commands then run.reply({ error = reason }); return end
  if #commands == 0 then run.reply({ ok = true, message = '条件に一致する実行コマンドがありません。' }); return end

  if run.fromEditor then closeEditor() end
  for _, command in ipairs(commands) do ExecuteCommand(command) end
  run.reply({ ok = true })
end

local function requestRun(id, fromEditor, reply)
  local program = programs[id]
  if not program then reply({ error = 'メモが見つかりません。' }); return end
  if pendingRun then reply({ error = '前の実行を待っています。' }); return end
  local run = { program = program, fromEditor = fromEditor, reply = reply, noteId = id }
  if not program.usesAdmin then runProgram(run, false); return end

  requestId = requestId + 1
  run.id = requestId
  pendingRun = run
  TriggerServerEvent(event .. 'requestFunctionAdmin', run.id)
  SetTimeout(2500, function()
    if pendingRun ~= run then return end
    pendingRun = nil
    reply({ error = '管理権限を確認できませんでした。' })
  end)
end

RegisterNuiCallback('functionNotesRun', function(data, cb)
  if not editorOpen or type(data) ~= 'table' then cb({ error = 'メモ帳を開いてください。' }); return end
  requestRun(data.id, true, cb)
end)

RegisterNetEvent(event .. 'functionAdmin', function(id, admin)
  if source ~= 65535 or not pendingRun or pendingRun.id ~= id then return end
  local run = pendingRun
  pendingRun = nil
  runProgram(run, admin == true)
end)

AddEventHandler('onResourceStop', function(name)
  if name == resource then closeEditor() end
end)

if rawKeysAvailable then
  CreateThread(function()
    while true do
      if not next(bindings) then
        Wait(250)
      else
        local canRun = not IsNuiFocused() and not IsPauseMenuActive()
          and not (type(IsConsoleOpen) == 'function' and IsConsoleOpen())
          and not IsRawKeyDown(0x10) and not IsRawKeyDown(0x11) and not IsRawKeyDown(0x12)
        for code, id in pairs(bindings) do
          local pressed = IsRawKeyDown(code)
          if pressed and not held[code] and canRun then
            requestRun(id, false, function(result)
              if result.error then reportShortcut(result.error) end
            end)
            canRun = false
          end
          held[code] = pressed
        end
        Wait(0)
      end
    end
  end)
end
