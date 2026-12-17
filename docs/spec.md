# WebMap 仕様

WebMap は SW_MultiSync（本体）のサーバー側プラグインです。WebMap アドオン（Bridge）から届く車両の位置を、本体の遠くの車両の中継（relay）の元データとして使います。同時に、FakeMissile が使う命令の表 `webmap.fake_orders` を提供します。この文書は、本体 `SW_MultiSync` の c9ab2fa 時点の記述（`plugin-api.md` の WebMap 節、`ipc-protocol.md` の `addon.poses`・`addon.kinds`・`status`、`CHANGELOG.md` の WebMap の項）と、このリポジトリのコードを照らし合わせて集めたものです。食い違いがあるときはコードを正とします。

## 1. 概要と依存

| 項目 | 内容 |
|---|---|
| プラグイン ID | `webmap` |
| 製品版 | 1.2.0（`src/webmap_version.h`。サーバー DLL と画面 DLL で major.minor の一致が必要。patch は違ってよい） |
| サーバー ABI | 本体のサーバー ABI は 1.1。WebMap は ABI の major 1、minor 0 以上と、`SWPLUGIN_CAP_EXTERNAL`（外部姿勢の API）を要求する |
| GUI ABI | 1.0（画面入口 `swplugin_gui_init`） |
| 提供する表 | `webmap.fake_orders` 1.0.0（`src/include/webmap/fake_orders_api.h`） |
| 置き場所 | サーバー側の `plugins\webmap.dll`。設定は `plugins\webmap.ini` に保存される |
| 入口 | `swplugin_describe`、`swplugin_config_table`、`swplugin_init`（サーバー）、`swplugin_gui_init`（GUI） |
| 公開 IPC | `addon.poses`、`addon.kinds`（コマンド）。状態は `status.plugins[]` の `id:"webmap"` |

標準配布の ZIP には WebMap の DLL は含まれません。使うときは `plugins\webmap.dll` を置き、GUI の実行ファイルの `plugins\` にも同じ版を置きます（GUI がサーバーと同じ版の画面 DLL だけを使うため）。

このリポジトリのビルドは `build.bat`（出力 `build\plugins\webmap.dll`）、製品テストは `test.bat` です。本体との互換テストは `tests\integration\run.bat` です（README を参照）。その中で、本体の `swhook.dll` に読み込ませた WebMap の設定の検査 W1〜W5（`tests\integration\test_webmap_config.cpp`）も動きます。W1〜W4 は既定値・設定の一覧・`addon.poses`・`status` の診断、W5 は `plugins\webmap.ini` の `addonDrone = 0` の読み書きと既定値の戻しを見ます。

## 2. 設定

設定はすべてプラグインの設定として登録され、`config.get` / `config.set` で読み書きします（IPC のキーは `webmap.<キー>`）。保存先は `plugins\webmap.ini` で、未知の行とコメントは保存時に残ります。

| キー | 既定値 | 意味（画面の表示名） |
|---|---|---|
| `addonMissile` | 1（ON） | ミサイルと判定された車両に WebMap の位置を使う（ミサイル） |
| `addonDrone` | 1（ON） | 座席があり、誰も乗っていない航空機に WebMap の位置を使う（無人機） |
| `addonShip` | 0（OFF） | 船に WebMap の位置を使う（船） |
| `addonTank` | 0（OFF） | 戦車に WebMap の位置を使う。現在は車体の姿勢が対象（戦車） |
| `addonSub` | 0（OFF） | 潜水艦に WebMap の位置を使う（潜水艦） |
| `addonAir` | 0（OFF） | WebMap の種類一覧で「航空機」に分類された車両に使う（航空機） |
| `addonOther` | 0（OFF） | 種類の一覧が届くまでは全車両を「そのほか」として扱う。一覧にない車両もこれに従う（そのほか） |

- 種類の設定は 7 つだけで、`addonPoses` という親の設定はありません。
- 7 つすべてが OFF になると、WebMap が持つ外部の履歴をすべて捨て、以後の束は中継に入れません（コードの `config` 処理）。1 つの種類だけ ON から OFF になったときは、その種類の車両の履歴をすぐ捨てます。
- 「無人機」（`addonDrone`）は、`addon.kinds` の `Drone` 配列がある一覧を受けたときだけ、その配列で車両を分けます。一覧に `Drone` 配列がない古い送り手では、無人機は従来どおり「航空機」の扱いになります。
- 文書と設定表は一致しました（既定値、キー名、7 種類）。

## 3. IPC コマンド

### `addon.poses`（車両の姿勢）

Bridge が送ります。WebMap が読み込まれていると受け付け、読めなければ通常の unknown-command の応答になります。

```
→ {"cmd":"addon.poses","ep":3,"tc":12000,"fl":0,"data":[[16,4011.7,9.6,-5934.8,0,0.7,0,0.7]]}
← {"ok":true,"records":1,"fed":1,"offsetKnown":true,"offset":987654}
```

| 欄 | 必須 | 意味 |
|---|---|---|
| `tc` | はい | アドオンの tick。K（Bridge の tc からワールド tick への差）を決めるのに使う |
| `data` | はい | `[車両ID, x, y, z, qx, qy, qz, qw]` の配列（ゲームの body0 と同じ軸・向き） |
| `ep` | いいえ | アドオンの世代。変わると K を決め直す |
| `fl` | いいえ | `0` は「送るものが溜まっていなかった」。到着時刻から K を推定する材料 |
| `al` `pk` `fk` | いいえ | fake 命令の表（後述）。受理した束ごとに 3 種類とも置き換える。省略は空 |

- 応答の `records` は読めた車両数、`fed` は中継に渡した数です。`fed` は、K が決まり、照合が取れ、その車両の種類が ON で、照合が外れていないときだけ増えます。
- `offsetKnown` と `offset` は、現在の K です。
- 形式が違うと `{"ok":false,"error":"need tc and data[[id,x,y,z,qx,qy,qz,qw],...]"}` が返ります。
- 1 行は 64 KB までで、超えると接続を切られます（本体の IPC の上限。このリポジトリでは検査していません）。

### `addon.kinds`（車両の種類の一覧）

Bridge が MapViewer から受けた一覧を送ります。一覧は毎回まるごと置き換えます。一覧にない車両は「そのほか」です。一度も届いていないときは、すべての車両が「そのほか」です（`addonOther` が ON のときだけ使います）。

```
→ {"cmd":"addon.kinds","Missile":[16,17],"Drone":[5],"Ship":[3],"Tank":[],"SubMarine":[],"AirCraft":[9]}
← {"ok":true,"vehicles":4}
```

- 配列の名前は `Missile`、`Drone`、`Ship`、`Tank`、`SubMarine`、`AirCraft` です。
- `vehicles` は一覧に載ったユニークな車両 ID の総数です（`Drone` も含む）。

## 4. `status` の診断値

`status.plugins[]` で `id:"webmap"` の要素を見ると、次が分かります。

- 画面の行（`rows`）: `receive`（受信）、`alignment`（時刻合わせ）、`trust`（信頼状態）、`verification`（照合）、`relay`（中継元）、`kinds`（車両の種類）。
- `data{…}` の主な値:

| 分類 | 値 | 意味 |
|---|---|---|
| 受信 | `batches`、`samples`、`fed`、`bad`、`badQuat`、`ignored`、`staleBatches`、`epChanges`、`resets` | 束・記録の数。`badQuat` は四元数の長さが 0.9〜1.1 の外（読み取りの失敗）。`ignored` は未使用の `bp` 欄を含む束 |
| K と信頼 | `offsetKnown`、`offset`、`source`（`arrival` / `matched` / `matched-override`）、`arrivalSamples`、`votes`、`trusted` | K の状態。`trusted` は、K が決まればすぐ真になり、直近 2 分に照合が合わなくなった車両が 2 台以上あり、合った車両より多いときだけ偽になる |
| 照合 | `vehMatched`、`vehBadRecent`、`vehMatchedMoving`、`quatOrder`、`quatHits[4]`、`matchOk`、`matchBad`、`matchBand`、`dMin`、`dMedian`、`dotMedian`、`vehBad`、`pending` | 車両ごとの照合の結果と、一致の距離（直近 64 件） |
| 種類 | `kindsKnown`、`kindVehicles`、`kindUpdates`、`kindSkipped`、`kindDroneVehicles` | 一覧の状態。`kindDroneVehicles` は `Drone` 配列を受けた後だけ出る |
| 中継 | `addonSamples`、`addonNoTmpl`、`addonIdle`、`addonHeavy`、`addonOld`、`addonDropped`、`addonGone`、`addonStale`、`addonHandback`、`emptyStops`、`receiveAgeMs`、`sentEntries`、`lastSentAgeMs` | 中継側で受け入れなかった数と、捨てた履歴の数。`addonStale` は 1 秒、位置が来なかった（Bridge が止まった）履歴 |
| 命令 | `fakeOrdersBatches`、`fakeOrdersInvalid`、`fakeOrdersDespawn` | fake 命令欄を処理した束、不正な欄の数、消滅により除いた命令数 |

- `receiveAgeMs`（最後に処理した束からの経過）は、受信前には省略されます。`lastSentAgeMs` は、未送信なら省略されます。
- `sentEntries`、`lastSentAgeMs` などの配信の計数は診断用です。中継の判断には使いません。
- 値が出ていないときは、ゼロではなく「未取得」として扱ってください。

## 5. 提供する表 `webmap.fake_orders` 1.0.0

FakeMissile は、この表を使って WebMap が受理した束から命令を読みます。宣言は `src/include/webmap/fake_orders_api.h` にあります。

- 命令の種類: `WM_FAKE_ALIAS`（1）、`WM_FAKE_PARK`（2）、`WM_FAKE_STANDBY`（3）。
- 命令は 1 件 `WmFakeOrderV1`（`kind`、`vehicle_id`、`target_id`）。1 つの束から作る命令は最大 `WM_FAKE_MAX_ORDERS`（384）件で、超えるとその束の fake 命令は空になります（`src/fake_orders.h`）。
- 状態は `WmFakeOrdersSnapshotV1`（件数、`serial`、世界の世代、受信 tick、K の有無と値）で、`read(provider_context, after_serial, out, orders, capacity)` で読みます。読み取り専用です。
- 束の欄の意味:
  - `al` は alias の `[F,T]`（車両 F が対象 T に従う）。
  - `pk` は船下待機の `[F,S]`（車両 F が船 S の下で待機）。
  - `fk` は自車下待機の `F` の配列。
- 制限: 各 ID は `1..UINT32_MAX-1`。各一覧は 128 件まで、車両 ID の和集合も 128 件まで。省略は空として扱う。範囲外 ID、要素数や型の不一致、自己 alias、同じ種類で同じ F の異なる対象があれば、その束の fake 命令だけを空にして `fakeOrdersInvalid` を加算する。位置データの受理結果は変えない。
- 表の版は 1.0.0 で、表の型は変えない方針です。

## 6. Bridge との関係

- Bridge（WebMapBridge）は、ゲームの外の WebMap アドオンの位置を、IPC の `addon.poses` で本体に送ります。`addon.kinds` で MapViewer の種類の一覧も送ります。
- 中継の元データにするかどうかは、本体の照合と信頼の判定で決まります。K が決まり、ゲームの位置と照合が取れた車両だけを使います。
- Bridge が止まると、受け取れなくなった履歴は捨てられます（`addonStale`）。ゲームの位置に戻る履歴は `addonHandback` で数えます。
- 更新の順番は、MultiSync の WebMap DLL（`plugins\webmap.dll`）、WebMapBridge、MapViewer の順に新しくします。戻すときは MapViewer から先に戻します。新しい MapViewer と古い DLL（または古い Bridge）を組み合わせると、無人機は「そのほか」（`addonOther`、既定 OFF）として扱われます。
- 関連する検証の記録: `docs/webmap-vpos.md`（位置入力と中継）、`docs/webmap-drone-kind.md`（無人機の種類）。
