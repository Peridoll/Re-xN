-- 画面を開くキーだけを本体で管理し、連携先の設定は各リソースに任せる。
local storage = 'keyconfig:open:v1'
local codes = {
  BACK = 8, TAB = 9, RETURN = 13, SPACE = 32,
  PAGEUP = 33, PAGEDOWN = 34, END = 35, HOME = 36,
  LEFT = 37, UP = 38, RIGHT = 39, DOWN = 40, INSERT = 45, DELETE = 46,
  LSHIFT = 160, RSHIFT = 161, LCONTROL = 162, RCONTROL = 163,
  LMENU = 164, RMENU = 165,
}
for code = 48, 57 do codes[string.char(code)] = code end
for code = 65, 90 do codes[string.char(code)] = code end
for number = 1, 12 do codes['F' .. number] = 111 + number end
for number = 0, 9 do codes['NUMPAD' .. number] = 96 + number end

local saved = GetResourceKvpString(storage)
if saved == nil and type(GetExternalKvpString) == 'function' then
  saved = GetExternalKvpString('ptech_keyconfig', storage)
end
local key = codes[saved] and saved or ''
local revision = 0
local held = true

KeyConfigShortcut = {}

function KeyConfigShortcut.get()
  return {
    revision = revision,
    actions = { 'open' },
    labels = { open = 'キー設定を開く' },
    keys = { open = { mapper = 'keyboard', key = key } },
    keyboardOnly = true,
  }
end

function KeyConfigShortcut.save(request)
  if request.revision ~= revision then
    return { error = '設定が更新されました。再取得してください。' }
  end
  local binding = type(request.keys) == 'table' and request.keys.open
  local nextKey = ''
  if not request.reset then
    if type(binding) ~= 'table' or binding.mapper ~= 'keyboard'
      or (binding.key ~= '' and not codes[binding.key]) then
      return { error = 'キーボードのキーを選択してください。' }
    end
    nextKey = binding.key
  end
  if nextKey ~= '' and type(IsRawKeyDown) ~= 'function' then
    return { error = 'この環境ではショートカットを使用できません。' }
  end
  local ok, stored = pcall(function()
    SetResourceKvp(storage, nextKey)
    return GetResourceKvpString(storage)
  end)
  if not ok or stored ~= nextKey then
    return { error = 'キー設定を保存できませんでした。' }
  end
  key, revision, held = nextKey, revision + 1, true
  return KeyConfigShortcut.get()
end

function KeyConfigShortcut.listen(open)
  if type(IsRawKeyDown) ~= 'function' then return end
  CreateThread(function()
    while true do
      if key == '' then
        Wait(250)
      else
        local pressed = IsRawKeyDown(codes[key])
        if pressed and not held and not IsPlayerSwitchInProgress() then open() end
        -- NUIにフォーカスがある間も押下状態を追跡して閉じた直後の再表示を防ぐ。
        held = pressed
        Wait(0)
      end
    end
  end)
end
