# 大学向け学生アプリ モック（Flutter）

要件定義書 UNI-REQ-001S 版0.9 の第7章「モック先行開発」に沿った、本番相当のモックです。
1つのFlutterソースで、次の4つの画面を持ちます（画面上部の赤い帯「表示」から切り替え）。

| 表示 | 内容 | 要件 |
|---|---|---|
| 学生アプリ | 同意・通知許可・模擬SSOログイン・デジタル学生証（60秒で変わるQR）・時間割・お知らせと既読・AI学生相談・窓口引き継ぎと来訪予約・アカウント削除 | REQ-UNI-001〜011 |
| 管理Web | 多要素認証ログインとロック・権限・操作ログ・配信（定型文つき）・既読管理と再通知・ナレッジ管理（版と公開日）・相談の有人対応・質問傾向の分析・学務CSV取り込み | REQ-UNI-012〜021 |
| 操作パネル | 模擬時刻・LMSスタブ（課題登録・提出）・他の学生の既読・入館ゲートのQR検証・認証アプリ（確認コード）・規約改訂・送信メール・初期化 | REQ-UNI-024・026 |
| 検証ガイド | 検証シナリオS1〜S6、画面から送られた指摘の一覧と対応方針 | REQ-UNI-025、7.5 |

`APP_ENV=prod` でビルドすると、モック表示・操作パネル・指摘機能はビルドに含まれません（REQ-UNI-024-AC02）。

## このモックの考え方

**本物のように動くが、本物の実装はしていないモック**です。外部のサーバー・生成AI・通知基盤・大学のシステムには一切つながらず、設定なしでインストールしてすぐ操作できます。

| 機能 | 画面上の動き | 中身 |
|---|---|---|
| 連絡の配信・既読 | 管理Webで配信すると、学生アプリに通知が出て、時間割・お知らせ・既読率が変わる | 端末内のデータを書き換えているだけ |
| 通知 | 通知許可ダイアログ、画面上部に出る通知 | OSの通知機能は使わず、同じ見え方を画面で再現 |
| AI学生相談 | 入力中の表示→回答が1文字ずつ流れる。根拠の規程を示し、続きの質問・あいさつにも返す | 生成AIは呼ばず、規程・FAQから話し言葉の回答を組み立てる |
| SSO・多要素認証 | 大学の認証画面、確認コード入力、5回誤りでロック | テスト用アカウントと、操作パネルに出る模擬の確認コード |
| LMS・学務 | 課題の取り込み、CSVの検証と差分反映 | 操作パネルのスタブとサンプルCSV |
| 日付の経過 | 締切24時間前の通知、規程の公開日、削除バッチ | 操作パネルで模擬時刻を進める |

学生アプリと管理Webは同じアプリの中にあり、画面上部の赤い帯の「表示」で切り替えます。管理Webで操作してから学生アプリに戻ると、届いた連絡が通知として表示されます。データはその端末の中だけに保存され、初期化は操作パネルから行います。

## 無料で配信する手順

外部サービスの設定や Secrets は不要です。費用もかかりません（Apple Developer Program は使いません）。

1. GitHubで新しいリポジトリを作る（GitHub Pages を無料で使うため **Public**。中身は架空データのみ）
2. このフォルダの中身をすべて push する
3. リポジトリの **Settings → Pages → Build and deployment → Source** を **GitHub Actions** にする
4. **Actions** タブで `mock-build` が動きます（10分前後）。test・web・android がすべて緑になれば完了

テスターへの配り方：

- **Android**：リポジトリの **Releases** の最新版ページをスマホで開き、`uni-student-app-mock.apk` をダウンロードしてインストール（「提供元不明のアプリ」の許可が必要です）
- **iPhone**：Safariで `https://<ユーザー名>.github.io/<リポジトリ名>/` を開く。共有ボタン → **ホーム画面に追加** で、アプリのように全画面で使えます
- **PC**：同じURLをChrome・Edge・Safariで開く（管理Webの確認に使う）

## 手元で動かす

```bash
flutter create . --project-name uni_student_app --org jp.example.unimock --platforms=android,web
python3 tool/patch_android.py .
flutter pub get
flutter test
flutter run -d chrome --dart-define=APP_ENV=mock   # PCのブラウザ
flutter run --dart-define=APP_ENV=mock             # Androidの実機
```

## テスト用アカウント（すべて架空）

| 種別 | アカウント | パスワード |
|---|---|---|
| 学生 | S26E2001 青木 遥 ほか5名 | test |
| 教務職員 | kyomu@sakura.example | Mock#2027 |
| 学生課職員 | gakusei@sakura.example | Mock#2027 |
| 教員（多要素認証が未設定） | kyoin@sakura.example | Mock#2027 |
| システム管理者 | admin@sakura.example | Mock#2027 |

管理Webの確認コードは、操作パネルの「認証アプリ（模擬）」に表示されます。

## 構成

```
lib/
  env.dart              ビルド時の切り替え（mock / prod）
  data/master.dart      マスタ（架空の学生・授業・規程・職員）
  data/backend.dart     データの保存先（モックは端末内のみ）
  data/store.dart       業務ロジック（配信・既読・相談・規程・CSV・認証・定期処理）
  ai/ai_engine.dart     AI学生相談の模擬応答（規程・FAQから会話文を組み立てる）
  ui/                   学生アプリ・管理Web・操作パネル・検証ガイド
test/widget_test.dart   受け入れ条件のうちロジックで判定できるものの自動テスト
tool/patch_android.py   flutter create 後にアプリ名を設定する
.github/workflows/      テスト・Web公開・APK作成
```

画面とロジックは共通です。本番開発では `data/backend.dart`（データの保存先）と `ai/ai_engine.dart`（AI相談）を本物の実装に差し替えます（REQ-UNI-028）。
