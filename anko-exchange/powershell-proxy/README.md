# PowerShell Proxy（Windows標準ランタイム版）

**Node.js も Java も使いません。** Windows 10 に最初から入っている
Windows PowerShell 5.1 と .NET Framework だけで動きます。

```
ブラウザ (ライン方式ターミナル)  --WebSocket-->  server.ps1 (HttpListener)
     タブ1                                            +-- powershell.exe #1
     タブ2                                            +-- powershell.exe #2
     タブN (何個でも)                                 +-- powershell.exe #N
```

- WebSocket接続 1本 = PowerShellプロセス 1個（パイプ方式）。
  タブごとにカレントディレクトリも変数も独立しています。
- サーバ本体は `server.ps1` の中の C# コードで、`Add-Type` が
  .NET Framework 標準のコンパイラでその場でコンパイルします。
  追加インストールは一切ありません。
- `http://localhost:9876` にしか bind しません。

## 使い方

1. このフォルダ一式を PC の好きな場所へ（例: `C:\ps-proxy-win`）
2. `start.bat` をダブルクリック
   （手動なら `powershell -ExecutionPolicy Bypass -File .\server.ps1`）
3. ブラウザで http://localhost:9876 を開く
4. 下部の入力欄にコマンドを1行書いて Enter。上/下キーで履歴、
   タブの x でそのターミナル（プロセス）終了
5. 終了はサーバの窓で `Ctrl+C`

## プログラムから呼ぶ: POST /exec（v2で追加）

画面を使わず、コマンドを送ると結果を JSON で返す実行口です。
整形済みの画面出力を読むより、ずっと小さいデータで済みます。

- 送信: `POST http://localhost:9876/exec`
  - 本文は PowerShell のスクリプトそのまま（テキスト）、または
    JSON `{"command":"...","timeout":120}`
  - 複数行のスクリプトもOK。毎回まっさらなプロセスで実行されます
    （`cd` や変数は引き継がれません。引き継ぎたい作業はターミナル側で）
  - timeout は秒。デフォルト60、最大600。超えたらプロセスを終了します
- 応答: `{"output":"標準出力","error":"標準エラー","exitCode":0,"timedOut":false,"truncated":false}`
  - 出力は各200,000文字で打ち切り（`truncated:true` が目印）
- 生存確認: `GET http://localhost:9876/health` → `{"status":"ok"}`

呼び出し例（PowerShell から）:

```powershell
Invoke-RestMethod -Method Post -Uri http://localhost:9876/exec `
  -ContentType 'text/plain' -Body 'Get-Date'
```

呼び出し例（curl.exe）:

```
curl.exe -s -X POST http://localhost:9876/exec --data-binary "Get-ChildItem D:\ | Select-Object -First 5"
```

トークン節約のコツ: 欲しい情報だけに絞るコマンドにする
（例: `Select-Object -First 5`、`Measure-Object` で件数だけ取る、
全文が要る処理は .ps1 に書いてログファイルへ出し、最後の数行だけ読む）。

注意: /exec もターミナルと同じく「このPCのユーザー権限で何でも実行できる」
口です。localhost 限定のまま、外部に公開しないでください。

## 画像・動画ビューア: GET /media（v3で追加）

PC内の画像／動画ファイルをブラウザで直接表示するための口です。

- 画面から: 上部の **「+ New viewer」** ボタンを押すと Viewer タブが開きます。
  PATH 入力欄にフルパス（例 `D:\Captures\frame.jpg`）を入れて **View** を押すと、
  画像はその場に表示、動画は再生コントロール付きで表示されます（シーク可）
- 直接呼ぶ: `GET http://localhost:9876/media?path=<URLエンコードしたフルパス>`
- 対応形式: 画像 jpg / jpeg / png / gif / webp / bmp、動画 mp4 / webm / mov / m4v
  （ブラウザが再生できないコーデックの動画は表示されません）
- 動画のシーク用に HTTP Range に対応しています
- ファイルを書き換える機能はありません（読み取り専用）。localhost 限定も従来通りです

## 更新時の注意（v1 → v2 → v3）

差し替えるのは `server.ps1` だけです。念のため、動いていた旧版は
`server.ps1.bak` などに残してから差し替えてください。
起動時に Add-Type のコンパイルエラーが出たら、旧版に戻せば元通りです。
（エラー文面を あんこ に貼ってくれれば直します）

## Node版との違い（正直な線引き）

| | 標準版（これ） | Node版 |
|---|---|---|
| 追加インストール | **なし** | Node 18以上が必要 |
| 入力方式 | 1行ずつ送るライン方式 | 本物のターミナル (PTY) |
| 対話型アプリ (選択肢が出る系など) | 苦手 | 動く |
| 実行中のコマンドを Ctrl+C で止める | できない（タブを閉じればプロセスごと終了） | できる |
| 色・プロンプト | プロンプトは現在フォルダ表示のみ | フル対応 |

普段のコマンド実行（adb、ファイル操作、スクリプト実行など）は標準版で足ります。

## トラブル時

- **'Access is denied' で起動しない**:
  HttpListener のURL登録が要る環境です。どちらか一度だけ:
  - `start.bat` を右クリック → 管理者として実行、または
  - 管理者 cmd で `netsh http add urlacl url=http://localhost:9876/ user=%USERNAME%`
- **9876 が使用中**: Node版など、別のサーバが既に 9876 で動いています。
  先にそちらを Ctrl+C で止めてください。
- **文字化け**: 出力は UTF-8 に統一しています。それでも崩れるコマンドが
  あったら、どのコマンドか教えてください。

## Node / Java のアンインストールについて

- **Node**: この標準版には不要です。ws-scrcpy-web（ポータブル版）は
  Node を同梱しているので、システムの Node を消しても影響しません。
  ただし消すのは、この標準版が動くのを確認してからにしてください。
- **Java (OpenJDK 17)**: この標準版には不要ですが、Android SDK の
  `sdkmanager` / `avdmanager` が使います。消すと SDK の追加・AVD の
  作り直しができなくなります（adb・scrcpy・エミュレータ起動・実機の
  ふちゅPay は影響なし）。必要になったら
  `winget install --id Microsoft.OpenJDK.17 -e` で戻せます。
