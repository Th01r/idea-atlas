import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../services/ai.dart';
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
  final Repo repo = Repo();
  final SecretsService secrets = SecretsService();
  final AiService ai = AiService();
  final SearchService search = SearchService();
  final ExportService exporter = ExportService();

  AppSettings settings = AppSettings();
  List<Chat> chats = [];
  Map<String, List<Tag>> tagsByChat = {};
  String query = '';
  bool loading = true;

  // Map tab state kept here so it survives tab switches.
  final Set<String> mapExpanded = {};
  bool mapLeftRight = false;

  Future<void> init() async {
    await _loadSettings();
    await refresh();
    loading = false;
    notifyListeners();
  }

  Future<void> _loadSettings() async {
    final s = AppSettings();
    s.provider = await secrets.read('provider') ?? 'openrouter';
    s.baseUrl = await secrets.read('baseUrl') ?? '';
    s.apiKey = await secrets.read('apiKey') ?? '';
    s.braveKey = await secrets.read('braveKey') ?? '';
    s.tavilyKey = await secrets.read('tavilyKey') ?? '';
    s.tipDismissed = (await secrets.read('tipDismissed')) == '1';
    final model = await secrets.read('model');
    s.model = (model != null && model.isNotEmpty)
        ? model
        : (s.preset.models.isNotEmpty ? s.preset.models.first : '');
    settings = s;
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
    chats = await repo.listChats(query);
    tagsByChat = await repo.tagsByChat();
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
