import 'dart:math';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../services/ai.dart';
import '../services/prefs.dart';
import '../services/export.dart';
import '../services/search.dart';
import '../services/secrets.dart';

const chatColors = <int>[
  0xFF6750A4,
  0xFF0B7285,
  0xFF2F9E44,
  0xFFE67700,
  0xFFC2255C,
  0xFF1971C2,
  0xFF7048E8,
  0xFF5C7080,
];

/// App-wide state: settings, the Ideas list, and shared services.
class AppState extends ChangeNotifier {
  AppState(this.prefs);

  final Repo repo = Repo();
  final PrefsStore _prefsStore = PrefsStore();
  UiPrefs prefs;
  final SecretsService secrets = SecretsService();
  final AiService ai = AiService();
  final SearchService search = SearchService();
  final ExportService exporter = ExportService();

  AppSettings settings = AppSettings();
  List<Chat> chats = [];
  Map<String, List<Tag>> tagsByChat = {};
  Map<String, String> previews = {};
  String query = '';
  bool loading = true; // true until the Ideas list is loaded
  bool settingsLoaded = false;

  /// Completes when API key etc. are loaded (they load in the background).
  Future<void> settingsReady = Future<void>.value();

  // Map tab state kept here so it survives tab switches.
  final Set<String> mapExpanded = {};
  bool mapLeftRight = false;

  /// Starts loading settings and data IN PARALLEL and shows the UI as soon as
  /// the Ideas list is ready, without waiting for secure storage.
  Future<void> init() async {
    settingsReady = _loadSettings();
    await refresh();
    loading = false;
    notifyListeners();
    await settingsReady;
    notifyListeners();
  }

  Future<void> _loadSettings() async {
    final m = await secrets.readAll(); // one native call
    final s = AppSettings();
    s.provider = m['provider'] ?? 'openrouter';
    s.baseUrl = m['baseUrl'] ?? '';
    s.apiKey = m['apiKey'] ?? '';
    s.braveKey = m['braveKey'] ?? '';
    s.tavilyKey = m['tavilyKey'] ?? '';
    s.tipDismissed = m['tipDismissed'] == '1';
    final model = m['model'];
    s.model = (model != null && model.isNotEmpty)
        ? model
        : (s.preset.models.isNotEmpty ? s.preset.models.first : '');
    settings = s;
    settingsLoaded = true;
  }

  /// Appearance changes apply instantly and are saved to the small prefs file.
  Future<void> setPrefs({ThemeMode? themeMode, double? fontSize, int? accent}) async {
    if (themeMode != null) prefs.themeMode = themeMode;
    if (fontSize != null) {
      prefs.fontSize = fontSize.clamp(UiPrefs.minFontSize, UiPrefs.maxFontSize).toDouble();
    }
    if (accent != null) prefs.accent = accent;
    notifyListeners();
    await _prefsStore.save(prefs);
  }

  Future<void> saveSettings(AppSettings s) async {
    await secrets.write('provider', s.provider);
    await secrets.write('baseUrl', s.baseUrl);
    await secrets.write('apiKey', s.apiKey);
    await secrets.write('model', s.model);
    await secrets.write('braveKey', s.braveKey);
    await secrets.write('tavilyKey', s.tavilyKey);
    settings = s;
    notifyListeners();
  }

  Future<void> dismissTip() async {
    settings.tipDismissed = true;
    await secrets.write('tipDismissed', '1');
    notifyListeners();
  }

  /// Per-chat web search toggle (OFF by default).
  Future<bool> webEnabled(String chatId) async => (await secrets.read('web_$chatId')) == '1';
  Future<void> setWeb(String chatId, bool on) => secrets.write('web_$chatId', on ? '1' : '0');

  Future<void> refresh() async {
    final chatsF = repo.listChats(query);
    final tagsF = repo.tagsByChat();
    final prevF = repo.previews();
    chats = await chatsF;
    tagsByChat = await tagsF;
    previews = await prevF;
    notifyListeners();
  }

  Future<void> setQuery(String q) async {
    query = q;
    await refresh();
  }

  int _randomColor() => chatColors[Random().nextInt(chatColors.length)];

  Future<Chat> newChat() async {
    final c = await repo.createChat(title: 'New chat', color: _randomColor());
    await refresh();
    return c;
  }

  Future<Chat> newNote() async {
    final c = await repo.createChat(title: 'Quick note', color: _randomColor(), isNote: true);
    await repo.addNode(MsgNode(
      id: Repo.newId(),
      chatId: c.id,
      parentId: null,
      role: 'note',
      content: '',
      createdAt: Repo.now(),
    ));
    await refresh();
    return c;
  }

  /// Removes the chat from the list immediately (Dismissible needs that) and
  /// returns a snapshot so the caller can offer Undo.
  Future<Map<String, Object?>> deleteChat(String id) async {
    chats.removeWhere((c) => c.id == id);
    mapExpanded.remove(id);
    notifyListeners();
    final snap = await repo.exportAll(chatId: id);
    await repo.deleteChat(id);
    await refresh();
    return snap;
  }

  Future<void> restore(Map<String, Object?> snapshot) async {
    await repo.importData(Map<String, dynamic>.from(snapshot));
    await refresh();
  }

  Future<void> togglePin(Chat c) async {
    c.pinned = !c.pinned;
    await repo.updateChat(c);
    await refresh();
  }
}
