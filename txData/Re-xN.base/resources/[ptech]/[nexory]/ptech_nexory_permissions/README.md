# Nexory Permissions

Nexory のサーバー側で、役割と操作対象を照合するリソース。ResourceManager はこのリソースを通して閲覧、起動・停止・再起動、設定変更を判定する。

## 役割を割り当てる

`roles.json` の `roles` に役割を追加する。 `members` に FiveM のプレイヤー識別子を登録するか、`ace` に既存の ACE を指定する。複数の役割に該当する人は、それぞれの許可を合わせて使える。実際のプレイヤー識別子を使う設定はサーバー上で管理する。

```json
"pokit_tester": {
  "members": [{ "identifier": "license:REPLACE_WITH_PLAYER_IDENTIFIER" }],
  "grants": [
    { "action": "ptech.resourcemanager.view" },
    { "action": "ptech.resourcemanager.start", "folder": "[ptech]/[pokit]" },
    { "action": "ptech.resourcemanager.restart", "resource": "ptech_pokit_window" }
  ]
}
```

- `folder` は `resources` 直下からのグループパスで、配下のグループにも適用される。
- `resource` はリソース名を一つ指定する。両方を省くと操作の対象は全体になる。
- メンバーに `"expiresAt": 1797609600` のように UNIX 秒を指定すると、その時刻で割り当てが失効する。
- 変更後はサーバーコンソールで `ptech_permissions_reload` を実行する。設定に誤りがあるとコンソールに表示され、適用中の設定が使われる。

初期設定は既存の `ptech.resourcemanager.view`・`.operate`・`.configure` の ACE から従来の権限を引き継ぐ。新しい担当には用途に合う役割を割り当てる。

## ResourceManager の操作

| `ptech.resourcemanager.` の後ろ | 許可する操作 |
| --- | --- |
| `view` | 画面と一覧を開く。全体の許可が必要 |
| `start` / `stop` / `restart` | 起動・停止・再起動。計画に含まれる依存先や依存元にも、実行する操作の許可が必要 |
| `startup` | 次回起動の有効・無効・一時スキップを変更する。連動して変更される対象にも許可が必要 |
| `configure` | 説明ノートとリソース設定を編集し、起動設定のロックや起動必須を変更する |
| `refresh` | サーバーのリソースを再スキャンする。全体の許可が必要 |
| `command` | 一覧からコマンドを実行する。該当コマンドの ACE も必要 |

## 他のリソースへの接続

サーバー側で `dependency 'ptech_nexory_permissions'` を宣言し、許可を判定してから操作する。操作名は呼び出すリソースの機能に合わせて定義する。

```lua
local allowed = exports.ptech_nexory_permissions:IsAllowed(
  player, 'ptech.resourcemanager.restart', targetResource
)
```
