import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Thin wrapper over secure storage. Never logs values; failures are swallowed
/// so a broken keystore on an old phone cannot crash the app.
class SecretsService {
  final FlutterSecureStorage _s = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<String?> read(String key) async {
    try {
      return await _s.read(key: key);
    } catch (_) {
      return null;
    }
  }

  /// One native call instead of many (much faster on weak phones).
  Future<Map<String, String>> readAll() async {
    try {
      return await _s.readAll();
    } catch (_) {
      return {};
    }
  }

  Future<void> write(String key, String value) async {
    try {
      await _s.write(key: key, value: value);
    } catch (_) {}
  }
}

/// A provider preset: base URL plus model suggestions (some known to be free).
class Preset {
  const Preset(this.id, this.name, this.baseUrl, this.models, this.freeModels);
  final String id;
  final String name;
  final String baseUrl;
  final List<String> models;
  final List<String> freeModels;
}

const presets = <Preset>[
  Preset(
    'openrouter',
    'OpenRouter',
    'https://openrouter.ai/api/v1',
    ['openrouter/free', 'nvidia/nemotron-3.5-lightning:free'],
    ['openrouter/free', 'nvidia/nemotron-3.5-lightning:free'],
  ),
  Preset(
    'groq',
    'Groq',
    'https://api.groq.com/openai/v1',
    ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'],
    ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'],
  ),
  Preset(
    'gemini',
    'Google Gemini',
    'https://generativelanguage.googleapis.com/v1beta/openai/',
    ['gemini-2.0-flash', 'gemini-1.5-flash'],
    ['gemini-2.0-flash', 'gemini-1.5-flash'],
  ),
  Preset('custom', 'Custom', '', [], []),
];

/// User settings. Everything lives in secure storage (no shared_preferences).
class AppSettings {
  AppSettings({
    this.provider = 'openrouter',
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.braveKey = '',
    this.tavilyKey = '',
    this.tipDismissed = false,
  });

  String provider;
  String baseUrl; // only used for the custom provider
  String apiKey;
  String model;
  String braveKey;
  String tavilyKey;
  bool tipDismissed;

  Preset get preset => presets.firstWhere((p) => p.id == provider, orElse: () => presets.last);

  String get effectiveBaseUrl => provider == 'custom' ? baseUrl.trim() : preset.baseUrl;
}
