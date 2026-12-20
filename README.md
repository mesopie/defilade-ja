# Defilade 日本語化mod

[Defilade](https://store.steampowered.com/app/5246700/) を日本語で遊べるようにする非公式modです。
メニュー・ヘルプ・ユニットの説明・ゲーム内 Wiki・兵士の掛け声など、ゲーム内の英文を日本語にします。

*Unofficial Japanese translation mod for Defilade (Windows). Download the zip from Releases, close the game and run `install.bat`.*

## 導入

1. [Releases](../../releases/latest) から `defilade-ja-*.zip` をダウンロードして、好きな場所に展開します。
2. Defilade を閉じた状態で `install.bat` をダブルクリックします。
3. ゲームを起動すると日本語になっています。

- 設定画面の言語の行(ENGLISH / 简体中文)に「日本語」が追加されるので、英語・中国語との切り替えはそこでできます。
- ゲームが自動で見つからない場合は、PowerShell で `install.ps1 -GameDir "D:\...\steamapps\common\Defilade"` のようにフォルダを指定してください。

## ゲームが更新されたら(mod も更新してください)

Defilade はアップデートが頻繁にあり、そのたびに mod の DLL が元に戻って英語に戻ったり、新しく増えた文が英語のまま出たりします。
mod もゲームの更新に合わせて訳を足していくので、**ゲームが更新されたら、その都度 mod も更新してください。**

- ゲームを閉じて、展開したフォルダの `update.bat` をダブルクリックします。新しい版があれば自動でダウンロードして入れ直し、無ければ今の版を入れ直します(英語に戻った時もこれで直ります)。
- `update.bat` が入っていない古い版をお使いの方は、一度だけ [Releases](../../releases/latest) から最新の zip を取り直してください。

## 外す

ゲームを閉じて `uninstall.bat` を実行します。
うまく戻らない時は、Steam のライブラリで Defilade を右クリック →「プロパティ」→「インストール済みファイル」→「ゲームファイルの整合性を確認」で元の状態に戻ります。

## 注意

- **Windows 版のみ**対応です。
- 非公式の mod です。開発元(RBGames)とは関係ありません。不具合を開発元に報告する時は mod を外して再現するか確認してください。
- 訳は機械的な検査(差し込み文字の数と順番)は通していますが、ゲーム画面の文脈では全部を確認しきれていません。おかしな訳や英語のまま残っている所があれば Issue で教えてください。
- mod の DLL は署名のない自作のものなので、ウイルス対策ソフトに止められることがあります。中身はこのリポジトリの `proxy/proxy.c` です。
- 文字は Windows に入っている日本語フォント(Noto Sans JP → BIZ UDゴシック → 游ゴシック → メイリオの順に探します)を使います。

## 英語のまま出る所(mod では直せないもの)

- **ゲームが組み立てて差し込む文字。** 文の型(「%s が %s を奪った」など)は訳してありますが、ゲームのプログラムがそこへ入れる語(部隊名・地名・英語の複数形の「S」など)が英語のまま入ることがあります。差し込む中身はゲーム側が決めるため、mod からは変えられません。
- **アップデートで増えたばかりの文。** この mod は、ゲームに同梱された中国語訳の一覧を「訳す文の一覧」として使っています。開発元が新しい文を中国語訳に入れるまでは一覧に出てこないので、見つけた分を `tools/extra_ja.tsv` に個別に足しています(v0.1.247 のクイックマッチやロビーの表示など)。まだ英語の所があれば教えてください。

## 「Steam could not confirm this copy」と出る時

ウイルス対策ソフトが mod の DLL(`libgodotsteam.windows.template_release.x86_64.dll`)を隔離していないか確認し、`install.bat` をもう一度実行してください。この DLL が無いと、ゲームは Steam の確認で止まります。

## 仕組み

Defilade は Godot エンジン製で、通常の mod の読み込み口が塞がれています。そこで:

1. ゲームが読み込む GodotSteam の DLL(`libgodotsteam.windows.template_release.x86_64.dll`)を、同名の小さな代理 DLL に差し替えます。本物は `libgodotsteam.orig.dll` に改名して残し、代理 DLL は処理をすべて本物に渡しつつ、起動時に `ja_mod/ja_mod.gd` を autoload として登録します。
2. `ja_mod.gd` は、ゲームが中国語訳に使っている翻訳の仕組み(`res://scripts/ui/language.gd`)と同じ手順で `ja_mod/ja.json`(英文→日本語)を読み込ませます。

ゲームのファイル(pck)には一切手を加えません。

## 訳を直す

`ja_mod/ja.json` の `messages` が「英文 → 訳」の対応表です。

- `%s` `%d` `%.1f` `{name}` などはゲームが値を差し込む場所です。**英文と同じものを同じ順番で**残してください(順番を入れ替えると中身が入れ替わります)。
- `{SIDE}=LEFT` のような項目は文中の `{SIDE}` に入る値なので、訳は値だけ(`左`)を書きます。
- `tools/tr.py` は訳の分割・結合と上の検査をする道具です(使い方はファイル先頭)。

## 代理 DLL のビルド

```
python -m pip install ziglang
cd proxy
python -m ziglang cc -target x86_64-windows-gnu -O2 -shared -o libgodotsteam.windows.template_release.x86_64.dll proxy.c
```

`proxy/gdextension_interface.h` は Godot Engine(MIT ライセンス)のものです。

## ライセンス

[LICENSE](LICENSE) を見てください。プログラムは MIT License です。翻訳は無料で自由に使えますが、原文は RBGames の著作物なので商用には使えません。
