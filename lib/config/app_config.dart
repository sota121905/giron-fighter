/// ビルド時に `--dart-define` で渡す設定。API キーはコードに書かない。
///
/// 例:
/// ```
/// flutter run -d chrome --dart-define=ANTHROPIC_API_KEY=sk-ant-...
/// flutter run --dart-define-from-file=dart_defines.json
/// ```
class AppConfig {
  const AppConfig({
    required this.apiKey,
    required this.model,
    required this.apiUrl,
    required this.effort,
    required this.timeout,
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
        apiKey: String.fromEnvironment('ANTHROPIC_API_KEY'),
        model: String.fromEnvironment('CLAUDE_MODEL', defaultValue: 'claude-opus-5-5'),
        apiUrl: String.fromEnvironment(
          'CLAUDE_API_URL',
          defaultValue: 'https://api.anthropic.com/v1/messages',
        ),
        effort: String.fromEnvironment('CLAUDE_EFFORT', defaultValue: 'low'),
        timeout: Duration(
          milliseconds: int.fromEnvironment('JUDGE_TIMEOUT_MS', defaultValue: 12000),
        ),
      );

  final String apiKey;
  final String model;
  final String apiUrl;

  /// low / medium / high。判定は短いので low で十分速い。
  final String effort;

  /// これを超えたらオフライン判定に切り替える。
  final Duration timeout;

  bool get hasApiKey => apiKey.isNotEmpty;
}
