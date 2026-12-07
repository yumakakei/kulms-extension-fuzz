<!--
SPDX-FileCopyrightText: 2026 Yuma Kakei <yumasansansan@gmail.com>
SPDX-License-Identifier: GPL-3.0-or-later

This file is part of kulms-extension-fuzz. The SPDX lines name its copyright
holder and its license, in the machine-readable form of the REUSE
specification: the GNU General Public License, version 3 or any later version
(LICENSES/GPL-3.0-or-later.txt).
-->

# kulms-extension-fuzz

ブラウザ拡張 [KULMS+](https://github.com/Radian0523/kulms-extension) をテストし，ファジングするためのリポジトリです．拡張本体には手を加えずに submodule として取り込み，このリポジトリのハーネスの上で動かします．

- [docs/findings.md](docs/findings.md)：レビューとファジングで見つかった問題の一覧と，その対応の記録です．
- [harness/](harness/)：拡張を Node の上で動かすための部品です．chrome API のモック（複数のタブで共有するストレージ，メッセージ，拡張自身のファイル），jsdom によるタブと popup，vm による background，IIFE の内部の関数や変数をテストから使えるようにする仕組み，DOM XSS などを見つける検出器があります．
- [tests/](tests/)：node:test のテストです．見つかった問題ごとに，本来あるべき振る舞いを確かめるテストを，todo を付けて置いています．問題が残っている間，そのテストは失敗しますが，テスト全体の結果は失敗になりません．
- [fuzz/](fuzz/)：Jazzer.js のファズ対象と，そのシード，辞書，既知の問題を起こす入力です．仕組みは [fuzz/README.md](fuzz/README.md) で説明しています．
- [patches/](patches/)：依存パッケージに当てるパッチです．今は，jsdom の CSS パーサーが深い入れ子でスタックをあふれさせる問題を直すパッチがあります．
- [ci/](ci/) と [.github/workflows/](.github/workflows/)：CI です．push のたびに，テスト，lint，REUSE の検査，各ファズ対象 1 分のファジング，カバレッジ（テストとファズのコーパスが拡張のコードのどこまで届くか）の計測を行います．また，毎日，各ファズ対象を 20 分ずつファジングします．

## 使い方

Node 26 以降と pnpm を使います．どちらも最新版を前提とし，pnpm のバージョンは `package.json` で固定していません（CI も最新版を入れます）．Corepack で pnpm を使う場合は，環境変数 `COREPACK_ENABLE_AUTO_PIN=0` を設定すると，Corepack が `package.json` にバージョンを書き足さなくなります．

まず，submodule の拡張と依存パッケージを取得します．

```bash
git submodule update --init
```

```bash
pnpm install
```

テストと lint は，次のコマンドで実行します．

```bash
pnpm test
```

```bash
bash ci/lint.sh
```

各ファズ対象を 60 秒ずつファジングするには，次のようにします．育ったコーパスは `fuzz-run/corpora/` に，失敗した入力は `fuzz-run/crashes/` に残ります．

```bash
bash ci/fuzz.sh 60 fuzz-run/corpora fuzz-run/crashes
```

カバレッジの計測では，テストと，指定したファズのコーパスが，拡張自身のコードのどこまで届くかを調べます．結果は，`coverage/report.txt` と，行ごとに色分けして示すページ `coverage/html/index.html` に書き出されます．毎日のファジングで育ったコーパスは，`gh` を使って `bash ci/carry-over.sh fuzz-run/corpora` で取得できます．

```bash
bash ci/coverage.sh fuzz-run/corpora
```

## ライセンス

このリポジトリのファイルは，GNU General Public License バージョン 3 以降（GPL-3.0-or-later）の下で公開しています．ただし，jsdom へのパッチ（[patches/](patches/)）は，jsdom と同じ MIT ライセンスです．各ファイルの著作権者とライセンスは，ファイル冒頭の SPDX の行，あるいは [REUSE.toml](REUSE.toml) に記しています．ライセンスの本文は [LICENSES/](LICENSES/) にあります．submodule の kulms-extension は，上流のライセンス（MIT）に従います．
