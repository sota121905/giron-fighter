/// 判定に使う LLM のサービス。
enum LlmProvider {
  claude('Claude'),
  gemini('Gemini');

  const LlmProvider(this.label);
  final String label;
}

/// ビルド時に `--dart-define` で渡す設定。API キーはコードに書かない。
///
/// 例:
/// ```
/// flutter run -d chrome --dart-define=GEMINI_API_KEY=AIza...
/// flutter run --dart-define-from-file=dart_defines.json
/// ```
///
/// どの LLM を使うかは `LLM_PROVIDER`（claude / gemini / auto）で決める。
/// auto（初期値）なら、無料枠のある Gemini のキーがあれば Gemini、なければ Claude。
class AppConfig {
  const AppConfig({
    required this.apiKey,
    required this.model,
    required this.apiUrl,
    required this.effort,
    required this.timeout,
    this.provider = LlmProvider.claude,
  });

  factory AppConfig.fromEnvironment() => AppConfig.resolve(
        providerName: const String.fromEnvironment('LLM_PROVIDER', defaultValue: 'auto'),
        anthropicKey: const String.fromEnvironment('ANTHROPIC_API_KEY'),
        claudeModel: const String.fromEnvironment('CLAUDE_MODEL', defaultValue: defaultClaudeModel),
        claudeUrl: const String.fromEnvironment('CLAUDE_API_URL', defaultValue: defaultClaudeUrl),
        geminiKey: const String.fromEnvironment('GEMINI_API_KEY'),
        geminiModel: const String.fromEnvironment('GEMINI_MODEL', defaultValue: defaultGeminiModel),
        geminiUrl: const String.fromEnvironment('GEMINI_API_URL', defaultValue: defaultGeminiUrl),
        effort: const String.fromEnvironment('CLAUDE_EFFORT', defaultValue: 'low'),
        timeout: const Duration(milliseconds: int.fromEnvironment('JUDGE_TIMEOUT_MS', defaultValue: 12000)),
      );

  /// 環境変数の値から、使うサービスとそのキー・モデル・URL を決める（テストしやすいよう分けてある）。
  factory AppConfig.resolve({
    String providerName = 'auto',
    String anthropicKey = '',
    String claudeModel = defaultClaudeModel,
    String claudeUrl = defaultClaudeUrl,
    String geminiKey = '',
    String geminiModel = defaultGeminiModel,
    String geminiUrl = defaultGeminiUrl,
    String effort = 'low',
    Duration timeout = const Duration(seconds: 12),
  }) {
    final provider = switch (providerName.trim().toLowerCase()) {
      'gemini' || 'google' => LlmProvider.gemini,
      'claude' || 'anthropic' => LlmProvider.claude,
      _ => geminiKey.isNotEmpty ? LlmProvider.gemini : LlmProvider.claude,
    };
    return switch (provider) {
      LlmProvider.gemini => AppConfig(
          provider: provider,
          apiKey: geminiKey,
          model: geminiModel,
          apiUrl: geminiUrl,
          effort: effort,
          timeout: timeout,
        ),
      LlmProvider.claude => AppConfig(
          provider: provider,
          apiKey: anthropicKey,
          model: claudeModel,
          apiUrl: claudeUrl,
          effort: effort,
          timeout: timeout,
        ),
    };
  }

  static const defaultClaudeModel = 'claude-opus-5-5';
  static const defaultClaudeUrl = 'https://api.anthropic.com/v1/messages';

  /// 常に最新の Flash-Lite を指す別名。無料枠で使える。
  /// （通常の Flash は混雑で 503 になりやすく、判定には Lite で十分速く正確だった）
  static const defaultGeminiModel = 'gemini-flash-lite-latest';
  static const defaultGeminiUrl = 'https://generativelanguage.googleapis.com/v1beta';

  final LlmProvider provider;

  /// 使うサービスの API キー。
  final String apiKey;
  final String model;

  /// Claude: Messages API の URL。Gemini: `.../v1beta` までのベース URL。
  final String apiUrl;

  /// low / medium / high（Claude のみ）。判定は短いので low で十分速い。
  final String effort;

  /// これを超えたらオフライン判定に切り替える。
  final Duration timeout;

  bool get hasApiKey => apiKey.isNotEmpty;

  /// キーを渡す環境変数の名前（画面の案内用）。
  String get apiKeyName => provider == LlmProvider.gemini ? 'GEMINI_API_KEY' : 'ANTHROPIC_API_KEY';
}
