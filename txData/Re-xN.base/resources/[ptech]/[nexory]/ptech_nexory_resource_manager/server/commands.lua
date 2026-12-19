local registry = ResourceManagerCommands

-- RegisterCommand handlers generally have no machine-readable argument schema.
-- Record the calling convention for project commands whose signatures are known.
local function command(description, params)
  return { description = description, params = params or {} }
end

local catalog = {
  ptech_nexory_resource_manager = {
    resource_manager = command('リソースマネージャーを開きます。'),
    resourcemanager = command('リソースマネージャーを開きます。'),
    ptech_resources_boot = {
      description = 'サーバー起動時の自動起動設定を適用します。サーバーコンソール専用です。',
      consoleOnly = true
    },
    ptech_resources_prepare = {
      description = '指定したリソースの先行起動を準備します。サーバーコンソール専用です。',
      consoleOnly = true
    }
  },
  ptech_nexory_core = {
    resethud = command('HUDの表示を初期化します。'),
    togglechat = command('チャットの表示モードを切り替えます。'),
    record = command('Rockstar Editor用の録画を開始します。'),
    clip = command('アクションリプレイを開始します。'),
    saveclip = command('録画したクリップを保存します。'),
    delclip = command('現在の録画を破棄します。'),
    editor = command('Rockstar Editorを開きます。')
  },
  ptech_nexory_soundmixer = { soundmixer = command('サウンドミキサーを開きます。') },
  ptech_nexory_theme = { ptech_theme = command('テーマの編集画面を開きます。') },
  ptech_aimrk_custom = { weaponcustom = command('装備中の武器のカスタム画面を開きます。') },
  ptech_pokit_core = { pokit_reload_items = command('Pokitのアイテム定義を再読み込みします。') },
  ptech_robelle_wardrobe = { pokitwardrobe = command('ワードローブを開きます。') },
  ptech_robelle_catalog = {
    pokitpack = command('所持している服をコーデにまとめます。'),
    pokitunpack = command('コーデから服を取り出します。'),
    pokitclothingscan = command('衣類カタログのスキャンを開始します。'),
    pokitgiveclothing = command('動作確認用の服を自分の荷物欄に追加します。', {
      { name = 'slot', help = 'torso / legs / feet' }
    })
  }
}

function registry.list(player, resource, allowed, all)
  local entries = {}
  for _, entry in ipairs(registry.listed(not all and resource or nil)) do
    if type(entry.resource) == 'string' and GetResourceState(entry.resource) == 'started' then
      local note = (catalog[entry.resource] or {})[entry.name:lower()]
      entries[#entries + 1] = {
        name = entry.name, resource = entry.resource, arity = entry.arity, scope = 'server', help = note,
        allowed = allowed[entry.resource] == true and not (note and note.consoleOnly)
          and IsPlayerAceAllowed(player, 'command.' .. entry.name)
      }
    end
  end
  return { entries = entries, help = all and catalog or { [resource] = catalog[resource] }, commandAccess = allowed }
end

function registry.authorize(player, resource, name, scope)
  if not registry.validName(name) or (scope ~= 'server' and scope ~= 'client') then
    return nil, 'コマンドが無効です。'
  end
  if GetResourceState(resource) ~= 'started' then return nil, 'リソースは停止中です。' end
  local note = (catalog[resource] or {})[name:lower()]
  if note and note.consoleOnly then return nil, 'サーバーコンソール専用のコマンドです。' end
  local registered
  if scope == 'server' then registered = registry.find(name, resource)
  else registered = registry.find(name) end
  if scope == 'server' and (not registered or registered.resource ~= resource) then
    return nil, 'このリソースのコマンドとして登録されていません。'
  end
  if registered and not IsPlayerAceAllowed(player, 'command.' .. registered.name) then
    return nil, 'コマンドの実行権限がありません。'
  end
  return { authorized = true }
end
