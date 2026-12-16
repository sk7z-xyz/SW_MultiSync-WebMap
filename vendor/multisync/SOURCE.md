# vendor/multisync: 本体のヘッダーの写し

WebMap の製品ソースは、本体（SW_MultiSync）の公開ヘッダーを次の写しでコンパイルする。写しは本体からバイト単位で同じ内容を取り出したもので、手で編集しない。

- 元のリポジトリ: SW_MultiSync（本体）。ブランチ feat/plugin-split
- 元のコミット: c9ab2faeb61a691627d55c078a16eaba30abc17b（短縮 c9ab2fa）
- ABI の版: サーバー ABI 1.1（`SWPLUGIN_ABI_MAJOR` 1、`SWPLUGIN_ABI_MINOR` 1）、GUI ABI 1.0（`SWPLUGIN_GUI_ABI_MAJOR` 1、`SWPLUGIN_GUI_ABI_MINOR` 0）
- 取り出し方: `git -C <本体> show c9ab2fa:<元のパス> > <この場所>`（改行は LF のまま）

| この場所 | 元のパス（本体） | SHA-256 |
|---|---|---|
| `swplugin.h` | `src/pluginapi/swplugin.h` | 5753f658ace81ea509f90563913f16c9b4dc2c2685f16c8c7b930d7a71b898ac |
| `swplugin_gui.h` | `src/pluginapi/swplugin_gui.h` | fd8beb8d8fd6ae2cf04087aebb93f5e55dfff714ec53ffc3cdf7aa0ae712eeb3 |
| `json.h` | `src/common/json.h` | c39975d1e638e6b7e7bd3bfaf1806c5da329d0b298348cd74c4e3afb61fe8442 |

SHA-256 は、コミットされた Git の中身（LF の blob そのもの）に対する値。更新するときは、写しと、この表の値と、ABI の版を同時に変える。
