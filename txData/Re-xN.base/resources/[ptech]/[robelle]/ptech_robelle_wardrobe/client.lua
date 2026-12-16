local prefix = 'pokit_wardrobe:'
local function action(name, value)
  local ok, message = lib.callback.await(prefix .. name, 750, value)
  lib.notify({ type = ok and 'success' or 'error', description = message or '操作できませんでした。' })
end

local function open()
  local linked, outfits = lib.callback.await(prefix .. 'list', 750)
  local options = {}
  if not linked then
    options[1] = {
      title = 'Webアカウントと連携',
      onSelect = function()
        local input = lib.inputDialog('Webアカウントと連携', {
          { type = 'input', label = 'Webで発行した連携コード', required = true, min = 24, max = 24 },
        })
        if input then action('link', input[1]) end
      end,
    }
  else
    options[1] = {
      title = '着用中のRobelle衣装を保存',
      onSelect = function()
        local input = lib.inputDialog('コーデを保存', {
          { type = 'input', label = 'コーデ名', required = true, min = 1, max = 80 },
        })
        if input then action('save', input[1]) end
      end,
    }
    for _, outfit in ipairs(outfits) do
      options[#options + 1] = {
        title = outfit.label,
        onSelect = function() action('apply', outfit.id) end,
      }
    end
  end

  lib.registerContext({ id = 'pokit_wardrobe', title = 'ワードローブ', options = options })
  lib.showContext('pokit_wardrobe')
end

RegisterCommand('pokitwardrobe', open, false)
