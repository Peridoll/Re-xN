-- 事件対応画面の共通表示設定。無線リソース本体の帯域・参加権限は変更しない。
Config.Incidents = {
  jobs = { ambulance = true }, -- 設定を変更できる所属。
  minGrade = 5, -- 上官職以上。Qboxのgrade.levelをそのまま比較する。
  minFrequency = 1, maxFrequency = 20, -- 選択できる表示番号。接続先が返せる範囲に合わせる。
  first = 3, last = 20, -- 保存済み設定がないときの表示番号帯。
  defaultName = '警察', -- 個別指定がない番号の設定名。
  defaultRadioTitle = '警察', -- 無線側がこの名前なら、設定名だけを表示する。
  names = {
    -- 個別の初期値をここへ指定する。未指定の3〜20番はすべて「警察」。
    -- 記述例: [3] = '宝石店強盗',（例示であり、初期設定には採用していない）
  },
}
