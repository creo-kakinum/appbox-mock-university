/// ビルド時の設定（--dart-define=APP_ENV=...）で モック と 本番 を切り替える。
/// モックは外部のサーバー・生成AI・通知基盤に一切つながらず、端末の中だけで本物のように動く。
class Env {
  static const String appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'mock');

  /// 本番以外はモック機能（シナリオ操作パネル・フィードバック・モック表示）を含める。
  /// const なので、prod ビルドではパネルのコードがビルドから除外される（REQ-UNI-024-AC02）。
  static const bool isMock = appEnv != 'prod';
}
