Config = {}

-- 接続を許可する操作UI。Core v1の業務・DB・Duty処理は管理しない。
Config.Consumers = { ptech_mediora_utilities_tablet = true }
-- 応答待ちの上限。超過しても受け付け済みの処理を自動で再送しない。
Config.RequestTimeoutMs = 25000
Config.MaxRequests = 256

-- 初期値は機能リソースやTabletが未導入でも取得可能。
-- 利用可能かどうかはregisterFeatureで別途登録する。progress本体は今回未同梱。
Config.Features = {
  progress = {
    label = 'プログレスバー',
    settings = {
      theme = {
        label = '色テーマ', default = 'mediora',
        options = {
          { value = 'mediora', label = 'ミント（標準）' },
          { value = 'blue', label = 'マリン' },
          { value = 'amber', label = 'バナナ' },
          { value = 'violet', label = 'グレープ' },
          { value = 'peach', label = 'ピーチ' },
          { value = 'lime', label = 'ライム' },
        },
      },
    },
  },
}
