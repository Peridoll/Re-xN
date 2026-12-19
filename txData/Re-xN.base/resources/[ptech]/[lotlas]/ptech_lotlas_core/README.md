# Lotlas Core

物件ID・名称・種別・座標を管理する、サーバー専用の物件台帳。登録データは FiveM のリソース用 KVP に保存され、サーバー再起動後も参照できる。初回起動時の台帳は空。

## サーバー exports

| 関数 | 動作 |
| --- | --- |
| `RegisterProperty(id, data)` | 新規登録して保存済みの物件を返す。重複時は `already_exists`。 |
| `UpdateProperty(id, data)` | 既存の物件情報を全項目差し替えて返す。存在しない場合は `not_found`。 |
| `GetProperty(id)` | 指定の物件を返す。存在しない場合は `not_found`。 |
| `ListProperties()` | 物件をID順で返す。未登録時は空の配列。 |

`data` には `label`、`kind`、`coords` を指定する。`id` と `kind` は小文字の英数字で始まり、小文字の英数字・ハイフン・アンダースコアが使える。上限はIDが64文字、種別が32文字、名称が160バイト。座標は `vector3`、`vector4`、または `x`・`y`・`z` を持つテーブルで渡せる。戻り値の座標は `x`・`y`・`z` を持つテーブル。失敗時は `nil, reason` を返す。入力不正は `invalid_id` または `invalid_property`、保存・読み込み異常は `storage_error`。


## 地図の番地

標準のポーズマップとミニマップの番地表示には、Virus_City の **Postal Code Map & Minimap – New & Improved** を使用する。

公開リソース本体は `[lotlas]/[lib]/map` に配置している。配布時の `__resource.lua`、`client.lua`、`stream` と、ZIP同梱の `Read Me.txt` を維持する。Lotlas Core が `map` を依存リソースに指定しており、ResourceManager が `map` を先に起動する。

この公開版の機能範囲は地図の番地表示とミニマップのズーム制御。座標検索と `/postal` のGPS案内は公開ZIPの機能範囲外で、試作版からの移行時に退避した。

Re:xN 向けに、拡大時のぼやけ対策として `minimap_sea_*.ytd` 6点の mipmap 設定を12段から1段に調整した。3,072 × 3,072 px の元画像データを使用する。原版ZIPと変更前のファイルはサーバーのリソース外に保管している。

公開元は [Virus_City のリリース投稿](https://forum.cfx.re/t/release-postal-code-map-minimap-new-improved-v1-3/147458)。

### Alamo Sea の地形反映（試作）

`rex_villa_island_alamo` の衝突メッシュから湖面の高さ（Z = 30）より上を真上に投影し、島、橋、建物、桟橋の輪郭を描く。北西原点（X = -4140、Y = 8400）と 1 タイル 4500 ワールド単位のグリッドで位置を合わせ、`minimap_0_1.ytd` と `minimap_sea_0_1.ytd` に合成する。ゲームは既存の `map` から両タイルを読む。

配色はグレイプシード近くの Postal マップに合わせる。島は湖岸の黄緑と高台の緑、橋は小道の茶色、桟橋は周辺の桟橋の緑、建物は灰緑で描く。

通常の拡大表示用タイルに常時描画する試作のため、MLO の ON/OFF および最も遠いズーム用の LOD タイルへの連動は未実装。車両用の道路ノードは別途扱う。

Node.js 22.2 以降で、元の 2 タイルを含むフォルダと出力先を指定して再生成できる。次のコマンドは Core のフォルダから実行する。左右比較 PNG の左が元、右が試作。出力した 2 タイルを `[lotlas]/[lib]/map/stream` に配置して反映する。

```powershell
node ./tools/build-alamo.cjs 'D:/workspace/lotlas-alamo-prototype/original' 'D:/workspace/lotlas-alamo-rebuild'
```

