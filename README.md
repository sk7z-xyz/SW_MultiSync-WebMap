# SW_MultiSync-WebMap

SW_MultiSync（Stormworks 専用サーバーの同期改善 DLL）の連携プラグイン **WebMap** のリポジトリです。WebMap アドオン（Bridge）から届く車両の位置を本体の中継に渡し、FakeMissile が使う命令の表 `webmap.fake_orders` を提供します。製品版は 1.2.0、ID は `webmap` です。

- 仕様: [docs/spec.md](docs/spec.md)（設定、IPC、診断値、命令の表、Bridge との関係）
- 変更履歴: [CHANGELOG.md](CHANGELOG.md)（このリポジトリの製品版の項だけ）
- 位置入力と中継の設計・検証: [docs/webmap-vpos.md](docs/webmap-vpos.md)、無人機の種類: [docs/webmap-drone-kind.md](docs/webmap-drone-kind.md)

## 本体との関係

本体 SW_MultiSync は、プラグインを読み込む機能と公開 ABI（`src/pluginapi/`）を持ちます。この repo は、その ABI の版を `vendor/multisync/` に写して、単独でビルドとテストができます。写しの出典、コミット、SHA-256 は [vendor/multisync/SOURCE.md](vendor/multisync/SOURCE.md) にあります。

本体のリポジトリは変えていません。本体を変えてから写しを更新するときは、写しと SOURCE.md を同時に変えます。

## ビルドとテスト

Visual Studio の MSVC（x64）が必要です。`build.bat` と `test.bat` は BuildTools 18 または Community 2022 の `vcvars64.bat` を使います。

```
build.bat                 build\plugins\webmap.dll を作る
test.bat                  製品の画面のテスト（test_webmap_gui）と版の一致（test_plugin_versions）
```

本体との互換テストは、本体のチェックアウトを指定して動かします。

```
set CORE_ROOT=D:\IdeaProjects\SW_MultiSync_int
set CAPTURE_DIR=<.swcap が入っているフォルダー>
tests\integration\run.bat build\integration-run
```

`run.bat` は、このリポジトリの WebMap のソースを本体のヘッダーでビルドし、本体の `tools\rectest\test_relay18.cpp` もビルドして、基準の 19 件を動かします。出力の SHA-256 を `tests\integration\plugin_baseline.sha256` と比べます。`addon_001*` の 3 件は、基準のキャプチャがないため SKIP になります。ほかの件でキャプチャがなければ失敗です。結果は `build\integration-run\status.txt` と `dump\` に出ます。出力先は新しいフォルダーにしてください（既存の場合は止まります）。

続けて、本体の `src\hook\dllmain.cpp` から `swhook.dll` を作り（出力先の中だけ。本体の `build\` は使いません）、`build.bat` で作り直したこのリポジトリの `build\plugins\webmap.dll` を読み込ませて、WebMap の設定の検査 W1〜W5（`tests\integration\test_webmap_config.cpp`）を動かします。ケースごとのフォルダーは出力先の `webmap\` の下に、結果は `webmap\legacy.txt` と `webmap\drone_zero.txt` に出ます。使うポートは 28431 と 28432 です（28400〜28499 の中。28215 には接続しません）。

## 置き場所

```
src\                         製品のソース（webmap.cpp、webmap_gui.cpp、feed.h など）
src\include\webmap\          公開の命令の表 fake_orders_api.h（FakeMissile が使う）
vendor\multisync\            本体の公開ヘッダーの写し（SOURCE.md 参照）
tests\                       製品のテスト（画面、版の一致）
tests\integration\           本体のソースを指定して動かす互換テスト
docs\                        仕様と設計・検証の記録
```

配布では、ビルドした `plugins\webmap.dll` をサーバーの `plugins\` に置きます。設定は `plugins\webmap.ini` に保存されます。

## 旧パスの記録について

`docs\` の過去の記録には、本体のリポジトリでの旧パス（`plugins\webmap\`、`tools\rectest\`、`docs\progress\`）が出てきます。それぞれ `src\`、`tests\`、`docs\` に移しています。記録の日付と当時の内容はそのまま残しています。
