# Mediora Core

標準医療の本体は `lib/qbx_medical/` に置く。`[mediora]/[lib]/qbx_medical` を通して、既存のEMSジョブや管理機能がQbox従来の名前で医療の exports、フック、共有ファイルを使える。次回サーバー起動時に `ptech_mediora_core`、`qbx_medical` の順に読み込む。

専用医療リソースを使う場合は、そのマニフェストへ `mediora_core_feature 'qbx_medical'` と `dependency 'ptech_mediora_core'` を記載し、起動設定に追加する。Mediora Core がサーバー起動時に提供元を選ぶ。既存のQbox連携を利用する場合は、専用側が対応する exports、イベント、コールバック、負傷・ダウン状態を提供する。

標準医療では txAdmin の回復で空腹と渇きも回復する。`qbx_ambulancejob` が稼働中ならリスポーンを入院処理に渡し、停止中はその場で復帰する。
