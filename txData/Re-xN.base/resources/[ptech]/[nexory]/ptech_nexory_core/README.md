# Nexory Core

`[nexory]/[lib]/chat` が従来名 `chat` の exports を受け、`ptech_nexory_core/lib/chat/` の Cfx.re チャット実装に渡す。チャット画面・イベント・通知の処理は Core が受け持つ。

- `server.cfg` で `resources_useSystemChat false` を設定し、`ptech_nexory_core` のあとに `chat` を固定起動する。
- `ptech_nexory_chat` はサーバー起動時の自動起動に対応する。稼働中に `/resource_manager` から起動すると、標準チャットからコマンド専用入力と Tab 補完に切り替わる。専用版への切り替え後に停止すると入力をロックし、専用版を再起動すると入力を再開する。
- 専用版で `T` を押すと、右下にポケベル型のコマンド入力欄が開く。`Tab` で候補を送り、`Space` で次の引数へ進む。`Enter` で実行し、`Esc` で閉じる。
- ポケベルの画面と操作は `ptech_nexory_chat` が持つ。変更の反映には ResourceManager で `ptech_nexory_chat` を再起動する。
- Re:xN は `setr nexory_chat:theme "qbox_chat"` で、従来のチャットに適用されていた Qbox のテーマを指定する。値にはテーマ提供リソースの `chat_theme` 名を使う。未設定なら起動中のテーマをすべて適用する。

| 機能 | リソース名 |
| --- | --- |
| チャット拡張 | `ptech_nexory_chat` |
| キー設定 | `ptech_nexory_keyconfig` |
| リソース管理 | `ptech_nexory_resource_manager` |
| 音量調整 | `ptech_nexory_soundmixer` |

ResourceManager は改名前の起動設定を読み込む。新旧両方の設定があれば新しい名前の設定を使う。ResourceManager の NUI 表示設定は、改名に伴い新しい NUI の保存領域に保存される。

## Cfx.re Base Events

`baseevents` の元ファイル一式を `lib/baseevents/` に収録する。固定起動の `ptech_nexory_core` が死亡・車両乗降のイベントを従来の `baseevents:*` 名で送受信し、`provide 'baseevents'` で従来のマニフェスト依存にも対応する。ResourceManager による個別の起動設定は Core の固定起動に集約した。

## Qbox Small Resources

既存の `qbx_smallresources` 一式を `lib/qbx_smallresources/` に収録する。Lua、設定、翻訳、上流のマニフェスト、ライセンスは同じ内容で保持する。設定変更はこのディレクトリ内の従来と同じファイルで行う。

`[nexory]/[lib]/qbx_smallresources` は旧名の exports とキー割り当てをつなぐ互換リソース。機能本体の Lua は Core が実行する。Core と互換リソースは `server.cfg` の固定起動で読み込む。

Core は初回起動時に登録済みのマニフェストから機能の提供元を決め、サーバープロセス終了まで固定する。同名の単独リソース（例 `qbx_flipvehicle`）を専用実装として認識する。別名の専用リソースはマニフェストに `nexory_core_feature 'qbx_flipvehicle'` と `dependency 'ptech_nexory_core'` を宣言し、個別の起動設定で起動する。従来の `nexory_smallresources_feature` 宣言も受け付ける。クライアントとサーバーは同じ提供元を使う。

専用実装は、置き換える機能の既存イベント、コールバック、exports を提供する。外部からの旧名 exports は選ばれた専用実装に転送する。専用実装の停止中は転送を休止し、同じ実装が再起動すると再開する。標準側の読み込みを変更するにはサーバープロセスの再起動が必要。

同じ機能に複数の提供元がある場合や、専用リソースが未知の機能名を宣言している場合は起動ログに出し、該当リソースの起動を拒否する。そのリソースが単独で宣言していた機能も含め、起動時点で有効な専用実装がない機能は標準を使う。起動後に追加された専用実装も、次回起動時の割り当てに含まれるまで起動を拒否する。

## Qbox Radial Menu

`qbx_radialmenu` 一式を `lib/qbx_radialmenu/` に収録し、Core が実行する。旧名の入口は `[nexory]/[lib]/qbx_radialmenu` に置く。メニュー項目は `lib/qbx_radialmenu/config/client.lua` で設定する。`nexory_core_feature 'qbx_radialmenu'` を宣言したリソースで置き換えられる。

画面表示は従来どおり `ox_lib` が担当する。`qbx_radialmenu` と `qb-radialmenu` の `AddOption`、`RemoveOption`、既存のイベントとコールバックを維持する。車の横転復帰は従来の `qbx_smallresources:FlipVehicle` を使用する。

## Qbox HUD

`qbx_hud` 一式を `lib/qbx_hud/` に収録し、Core が実行する。`[nexory]/[lib]/qbx_hud` が旧名の保存設定、キー割り当て、カスタムインジケーターの exports をつなぐ。HUD の設定ファイルは `lib/qbx_hud/config/` に置く。`nexory_core_feature 'qbx_hud'` を宣言したリソースで置き換えられる。

HUD の NUI、入力フォーカス、ミニマップ配信は旧名の互換リソースが受け持つ。Core の HUD はここへ画面メッセージを送り、NUI コールバックを受け取る。互換リソースの `html/`、`stream/`、`stream_enhanced/` には Core 収録分と同じ配信用ファイルを置く。

