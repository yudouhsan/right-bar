# RightBar

MacBook のノッチによってメニューバーアイコンが隠れてしまう問題を解消する、macOS 用のメニューバー拡張ユーティリティです。

> An always-visible companion bar and spacing tuner for macOS notched displays.

![RightBar Menu Bar](docs/images/menubar.png)

<details>
<summary>スクリーンショット（設定画面）</summary>

![RightBar Settings](docs/images/settings.png)

</details>

## 主な機能

- **ノッチ左側にアイコンを常時表示**: 右側に収まりきらないメニューバーアイコンを、ノッチの左側（またはメニューバー直下の 2 段目）に並べてそのままクリックできます。
- **自動で折りたたまない設計**: 他アプリをクリックしてもバーが勝手に閉じず、必要なアイコンへいつでもワンクリックでアクセスできます。
- **メニューバー間隔のスリム化**: アイコン同士の間隔と余白を調整し、標準状態でもより多くのアイコンを並べられるようにします。
- **画面環境に応じた自動切り替え**: 「内蔵ディスプレイ使用時のみ有効」「外部モニター接続時は自動で隠す」など、作業環境に合わせた表示ルールを設定できます。
- **並び替え & 非表示管理**: 表示するアイコンの順番入れ替えや、不要なアイコンの非表示に対応しています。

## 必要な権限

メニューバー項目の取得とクリック操作のために、初回起動時に **アクセシビリティ** の許可が必要です。

## ビルド・起動方法

macOS 14 以降と Swift 5.10 以上の環境（Xcode または Command Line Tools）でビルドできます。

```sh
./build.sh
open build/RightBar.app
```

## ライセンス

[MIT License](LICENSE)
