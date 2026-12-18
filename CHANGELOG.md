# 変更履歴

## 1.0.0（2026-12-18）

初めての公開版です。本体 SW_MultiSync から分けたプラグインで、分ける前の製品版 1.2.0 と同じ中身を 1.0.0 として出します。分ける前の変更は次のとおりです。

- 無人機（Drone）の種類を追加しました。`addonDrone` は既定 ON で、WebMap の種類一覧の `Drone` 配列に載った車両を対象にします。種類のチェックは並び順が変わり（ミサイル・無人機・船・戦車・潜水艦・航空機・そのほか）、無人機の台数は状態の `kindDroneVehicles` に出ます。
  - 更新の順番: MultiSync の WebMap DLL（`plugins\webmap.dll`）→ WebMapBridge → MapViewer の順に新しくしてください。戻すときは MapViewer から先に戻します。
  - 新しい MapViewer と古い DLL（または古い Bridge）を組み合わせると、無人機は「そのほか」（`addonOther`、既定 OFF）の扱いになります。今まで「航空機」（`addonAir`）として WebMap の位置を使っていた無人機も、位置を使わなくなります。古い MapViewer のあいだは、無人機は今までどおり「航空機」として扱われます。

- WebMap アドオンの車両の位置（IPC `addon.poses`）を、遠くの車両の中継の元データに使えるようにしました（既定は ON。ゲームの送る位置と照合が取れてから使い、合わなければ使いません。種類は `addonMissile` などで選びます。MapViewer から種類の一覧が届かないあいだは、全部の車両を「そのほか」（`addonOther`、既定 OFF）として扱います）。仮実装で、実機での確認はこれからです。

