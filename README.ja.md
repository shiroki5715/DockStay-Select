<img src="Resources/AppIcon.png" width="112" alt="">

# DockStay Select

[English](README.md) · 日本語

**無料・MITライセンス**。macOS 13以降、下配置のDockに対応。アプリの表示言語は日本語です。

**外部モニターをメイン画面にしたまま、DockはMacBookに置いておきたい。** DockStay Selectは、そんなときに標準Dockがほかの画面へ移るのを抑えるメニューバーアプリです。

**[Apple Silicon用 Beta 1 をダウンロード](https://github.com/shiroki5715/DockStay-Select/releases/tag/v0.1.0-beta.1)** · [画像付き導入ガイド](docs/install/INSTALL.ja.md)

「Assets」から `DockStaySelect-0.1.0-beta.1-arm64.dmg` を選びます。自己署名・未公証のため、macOSが起動を止める場合があります。アクセシビリティを許可する前にガイドを確認してください。導入済みのSelectには上書きしないでください。

![右画面の下端にポインタを移動しても、Dockは選択した左画面に残る例](docs/displays.svg)

内蔵画面と外部モニターのどちらも選べます。最初に選んだ画面へ手動でDockを移してください。主画面、Spaces、画面配置はそのままで、アプリがポインタを動かすこともありません。選んだ画面を取り外すと、選択を覚えたまま固定を休止します。Dockが移った場合は手動で戻してください。

## 固定の仕組み

固定中はほかの画面の露出した下端1ポイントでマウスの移動イベント（`mouseMoved`）だけを抑えます。下に別の画面が続く部分は対象外なので、上下の画面を行き来できます。クリック、ドラッグ、スクロール、キー入力は処理しません。

既存のDockStayとは別アプリです。`/Applications/DockStay.app`、旧版の設定・ログイン項目を変更しません。旧版が起動している間はSelect側が固定を休止し、旧版終了後に再評価します。ほかのDock固定アプリも停止して試してください。

## 権限とプライバシー

アクセシビリティ権限でDockの位置を確認し、マウス移動を処理します。マウスの軌跡は保存しません。モニターの識別情報や表示設定は端末内に保存します。アプリに通信・利用状況の送信機能はありません。非対象画面の最下端では他アプリのホバーにも影響します。

## ソースからのビルドと導入

ソースからの導入にはmacOS 13以降とCommand Line Toolsが必要です。

```sh
scripts/test.sh
scripts/build.sh
scripts/install.sh
open "/Applications/DockStay Select.app"
```

署名には既存の `DockStay Local Signing` を使います。別の証明書を指定する場合は `DOCKSTAY_SIGNING_IDENTITY` を設定します。証明書がない場合はKeychain Accessの証明書アシスタントで同名の自己署名ルート・コード署名証明書を作成してください。秘密鍵はこのMacだけに保管します。ad-hoc署名への自動フォールバックはありません。自己署名・未公証のローカル用アプリです。

## 試し方

1. 旧DockStayを終了します。旧版の自動起動設定はそのまま残ります。
2. Selectを開き、システム設定のアクセシビリティで `/Applications/DockStay Select.app` を許可します。旧版の許可とは別です。
3. 「状態を再確認」を押し、「固定先モニター」で画面を選びます。初期選択は内蔵画面です。
4. 案内が出たら選択した画面の露出した下端へマウスを動かし、「固定中」を確認します。

選択画面が1台だけ接続されているときは「のみ接続中」と表示され、入力監視は停止します。

選択画面は保存されます。切断・識別不能・ミラーリングなどでは固定を休止し、別画面へ勝手に切り替えません。固定を止めるときは「DockStay Selectを終了」を使います。

設定画面で「メニューバーにアイコンを表示」（既定ON）と「Dockに自身のアイコンを表示」（既定OFF）を個別に切り替えられます。変更はすぐ反映され、次回起動にも保持されます。両方を非表示にした場合やOSの表示領域不足で見えない場合も、Finderからアプリを再度開くと設定を表示できます。これらは標準Dockを隠す設定ではありません。設定画面を閉じても動作を続けます。

「ログイン時に起動」は既定OFFです。OFFにしてもアプリは終了しません。終了しても自動起動登録は変わりません。旧版の自動起動がONのままなら、再ログイン時に旧版が起動してSelectが休止します。Selectを常用する場合は、利用者が旧版の自動起動をOFFにしてください。

## 元のDockStayへ戻す

Selectの自動起動を使っていた場合はOFFにし、Selectを終了してから `/Applications/DockStay.app` を開きます。旧版の自動起動をOFFにしていた場合は、必要に応じて旧版でONに戻してください。

## 更新・削除

同じ証明書でのSelect更新は `scripts/build.sh` の後に `scripts/install.sh --update` を実行します。新旧Selectの署名検証、登録解除・停止、退避を行い、失敗時は復元を試みます。自動起動と元の稼働状態は別々に復元します。退避先は `/Applications/.DockStay Select.app.backup.<番号>` です。旧DockStayは対象外です。

登録解除・停止の確認に失敗した場合は置換を中止します。登録解除だけが完了して自動起動がOFFになっている場合があります。`--service-status` とアクティビティモニタでSelectの状態を確認し、解除・停止が完了してから再試行してください。更新を取りやめる場合は、完了を確認した後にSelectを開き、元がONだった自動起動を戻します。

`--migrate` はSelectの署名を意図的に変更する場合だけ使います。新ビルドを完成させ、現行Selectを `--unregister`、`--quit` の順で解除・終了してから `scripts/install.sh --migrate` を実行します。署名変更後はアクセシビリティのSelect項目を再追加する必要があります。

CLIでもSelectだけを操作できます。

```sh
"/Applications/DockStay Select.app/Contents/MacOS/DockStaySelect" --unregister
"/Applications/DockStay Select.app/Contents/MacOS/DockStaySelect" --quit
```

削除する場合は登録解除の成功後に終了し、Selectアプリをゴミ箱へ移動します。必要ならアクセシビリティのSelect項目と `~/Library/Application Support/DockStaySelect` も削除できます。旧DockStayの項目は削除しません。

## テスト用DMGの作成

Apple Siliconで `scripts/package.sh` を実行すると、`.build/` にアプリと[説明書](docs/TESTING.txt)を収めたテスト用DMGを作成します。インストールや公開は行いません。署名の整合性を確認できても、Gatekeeperが起動を許可するとは限りません。[build 7の検証結果](docs/VERIFICATION.md#build-7)を参照してください。

## 制限と検証

非対象画面の最下端では他アプリのhoverにも影響します。クリック・ドラッグ・スクロール・キーは抑止しません。Dockが対象外へ移った場合は手動で戻します。権限不足、対象画面の切断、Dock位置不明などでは入力抑止を休止します。画面構成変更・復帰時に再評価しますが、絶対固定や他アプリとの競合時の優先を保証しません。

Selectの実機での長時間利用、再ログイン、抜き差し、ロック、全画面動作は未検証です。旧版の実測値はSelectの検証結果ではありません。要件・設計は [docs/PLAN.md](docs/PLAN.md)、確認済みと未確認の区別は [docs/VERIFICATION.md](docs/VERIFICATION.md) を参照してください。

### メニューバーで状態を確認する

通常の青いアイコンは選択画面にDockがある状態です。薄い表示は休止、オレンジの印は移動・許可などの確認待ち、赤い印はエラーです。表示は最後の確認結果です。メニューを開くと再評価を予約します。入力監視が異常停止した場合は「状態を再確認」で明示的に再開してください。

Dockの移動待ちや位置不明のときは約1秒、3秒、7秒後に確認し、その後は画面構成の変更や選択画面の下端へのマウス移動などを待ちます。常時位置を監視しないため、別画面への移動を即時に検出できない場合があります。

## ライセンス

[MIT License](LICENSE)
