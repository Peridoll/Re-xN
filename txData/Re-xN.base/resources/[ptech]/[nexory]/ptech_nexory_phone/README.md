# Nexory Phone

Re:xN 向けの端末フレームとホーム画面を NPWD に適用する。NPWD の通話、連絡先、メッセージ、通知、メール、車庫を利用する。

- ResourceManager で `ptech_nexory_phone` を起動すると Re:xN の画面が有効になる。停止すると、その場で標準の見た目に戻る。
- 開き方は NPWD の設定に従う。初期状態では携帯を所持したキャラクターが `M` または `/phone` で開く。
- 本体、Qbox 連携、メール、車庫は Nexory の `[lib]` に配置している。各リソース名、NPWD の設定、DB スキーマ、既存の SoundMixer 連携を引き継ぐ。
- NPWD に追加した `ptech/phone_skin.lua` と `ptech/phone_skin.js` が、端末表示の切り替えを担当する。NPWD を更新する場合は、この2ファイルとマニフェスト・HTMLの読み込みを確認する。
