import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../services/ai.dart';
import '../services/search.dart';
import '../ui/util.dart';
import 'app_state.dart';

/// Holds one chat's message tree and the currently selected branch.
class ChatController extends ChangeNotifier {
  ChatController(this.app, this.chatId, {this.startNodeId});

  final AppState app;
  final String chatId;
  final String? startNodeId;

  Repo get repo => app.repo;

  Chat? chat;
  List<MsgNode> nodes = [];
  final Map<String, MsgNode> byId = {};
  final Map<String?, List<MsgNode>> children = {};
  final Map<String, List<SearchRec>> searchesByUserNode = {};

  String? leafId; // last message of the visible path
  String? branchFromId; // next message becomes a child of this node
  bool loaded = false;
  bool sending = false;
  bool webOn = false;
  String? status;
  String? error;
  String? failedUserNodeId;

  bool disposed = false;
  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!disposed) notifyListeners();
  }

  // ---------- loading ----------

  Future<void> load() async {
    final chatF = repo.getChat(chatId);
    await _reload();
    chat = await chatF;
    if (startNodeId != null && byId.containsKey(startNodeId)) {
      leafId = leafFrom(startNodeId!);
    } else if (nodes.isNotEmpty) {
      leafId = nodes.last.id; // newest message is always a leaf
    }
    loaded = true;
    _notify(); // show the conversation right away...
    webOn = await app.webEnabled(chatId); // ...then fetch the slower secure-storage flag
    _notify();
  }

  Future<void> _reload() async {
    nodes = await repo.nodes(chatId);
    byId.clear();
    children.clear();
    for (final n in nodes) {
      byId[n.id] = n;
      children.putIfAbsent(n.parentId, () => []).add(n);
    }
    searchesByUserNode.clear();
    for (final s in await repo.searchesForChat(chatId)) {
      searchesByUserNode.putIfAbsent(s.nodeId, () => []).add(s);
    }
  }

  void _add(MsgNode n) {
    nodes.add(n);
    byId[n.id] = n;
    children.putIfAbsent(n.parentId, () => []).add(n);
  }

  // ---------- tree helpers ----------

  List<MsgNode> get path => _pathTo(leafId);

  List<MsgNode> _pathTo(String? id) {
    final out = <MsgNode>[];
    var cur = id;
    while (cur != null) {
      final n = byId[cur];
      if (n == null) break;
      out.add(n);
      cur = n.parentId;
    }
    return out.reversed.toList();
  }

  List<MsgNode> siblings(MsgNode n) => children[n.parentId] ?? const <MsgNode>[];

  /// Follows the newest child down to a leaf.
  String leafFrom(String id) {
    var cur = id;
    while (true) {
      final kids = children[cur];
      if (kids == null || kids.isEmpty) return cur;
      cur = kids.last.id;
    }
  }

  String? get branchLabel {
    final parts = <String>[];
    for (final n in path) {
      final s = siblings(n);
      if (s.length > 1) parts.add('${s.indexOf(n) + 1}/${s.length}');
    }
    return parts.isEmpty ? null : 'Branch ${parts.join(' › ')}';
  }

  void switchSibling(MsgNode n, int delta) {
    final s = siblings(n);
    final i = s.indexOf(n) + delta;
    if (i < 0 || i >= s.length) return;
    leafId = leafFrom(s[i].id);
    branchFromId = null;
    _notify();
  }

  void startBranchFrom(MsgNode n) {
    branchFromId = n.id;
    _notify();
  }

  void cancelBranch() {
    branchFromId = null;
    _notify();
  }

  // ---------- message actions ----------

  Future<void> toggleStar(MsgNode n) async {
    n.starred = !n.starred;
    await repo.setStarred(n.id, n.starred);
    _notify();
  }

  Future<void> deleteBranch(MsgNode n) async {
    final parent = n.parentId;
    await repo.deleteNode(n.id);
    await _reload();
    branchFromId = null;
    if (parent != null && byId.containsKey(parent)) {
      leafId = leafFrom(parent);
    } else {
      final roots = children[null];
      leafId = (roots == null || roots.isEmpty) ? null : leafFrom(roots.last.id);
    }
    _notify();
  }

  Future<void> toggleWeb() async {
    webOn = !webOn;
    await app.setWeb(chatId, webOn);
    _notify();
  }

  // ---------- chat actions ----------

  Future<void> rename(String title) async {
    final c = chat;
    if (c == null || title.trim().isEmpty) return;
    c.title = clip(title, 60, ellipsis: false);
    await repo.updateChat(c);
    await app.refresh();
    _notify();
  }

  Future<void> togglePin() async {
    final c = chat;
    if (c == null) return;
    await app.togglePin(c);
    _notify();
  }

  Future<void> setColor(int color) async {
    final c = chat;
    if (c == null) return;
    c.color = color;
    await repo.updateChat(c);
    await app.refresh();
    _notify();
  }

  // ---------- sending ----------

  bool get hasKey => app.settings.apiKey.trim().isNotEmpty;

  Future<void> send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || sending) return;
    sending = true;
    error = null;
    failedUserNodeId = null;

    final user = MsgNode(
      id: Repo.newId(),
      chatId: chatId,
      parentId: branchFromId ?? leafId,
      role: 'user',
      content: text,
      createdAt: Repo.now(),
    );
    await repo.addNode(user);
    _add(user);
    leafId = user.id;
    branchFromId = null;

    // Auto-title from the first user message (no extra AI call).
    final c = chat;
    if (c != null && !c.isNote && nodes.length == 1) {
      c.title = clip(text, 40, ellipsis: false);
    }
    c?.updatedAt = Repo.now();
    if (c != null) await repo.updateChat(c);
    _notify();

    await _respond(user);
  }

  /// Asks the model again for the same user message. The new reply becomes a
  /// sibling of the old one, so both stay available with the < 1/2 > switcher.
  Future<void> regenerate(MsgNode assistant) async {
    final pid = assistant.parentId;
    final user = pid == null ? null : byId[pid];
    if (user == null || sending) return;
    sending = true;
    error = null;
    failedUserNodeId = null;
    leafId = user.id;
    _notify();
    await _respond(user);
  }

  Future<void> retry() async {
    final id = failedUserNodeId;
    final user = id == null ? null : byId[id];
    if (user == null || sending) return;
    sending = true;
    error = null;
    failedUserNodeId = null;
    _notify();
    await _respond(user);
  }

  Future<void> _respond(MsgNode user) async {
    final s = app.settings;
    try {
      if (!hasKey) throw AiException('Add your API key in Settings first.');

      // Context = path from the root down to this user message.
      final msgs = <Map<String, String>>[];
      for (final n in _pathTo(user.id)) {
        if (n.role != 'user' && n.role != 'assistant') continue;
        if (msgs.isNotEmpty && msgs.last['role'] == n.role) {
          // Some providers reject two same-role messages in a row: merge them.
          msgs.last['content'] = '${msgs.last['content']}\n\n${n.content}';
        } else {
          msgs.add({'role': n.role, 'content': n.content});
        }
      }

      if (webOn) {
        final saved = searchesByUserNode[user.id];
        String? block;
        if (saved != null && saved.isNotEmpty) {
          block = SearchService.promptBlock(saved.first.source, saved.first.results);
        } else {
          status = 'Searching the web…';
          _notify();
          // Only the latest question text is sent to the search sources.
          final out = await app.search.search(user.content,
              braveKey: s.braveKey, tavilyKey: s.tavilyKey);
          if (out != null) {
            final rec = SearchRec(
              id: Repo.newId(),
              chatId: chatId,
              nodeId: user.id,
              query: user.content,
              source: out.source,
              resultsJson: jsonEncode(out.results.map((r) => r.toJson()).toList()),
              createdAt: Repo.now(),
            );
            await repo.addSearch(rec);
            searchesByUserNode.putIfAbsent(user.id, () => []).add(rec);
            block = SearchService.promptBlock(out.source, out.results);
          }
        }
        if (block != null) msgs.insert(0, {'role': 'system', 'content': block});
      }

      status = 'Thinking…';
      _notify();
      final reply = await app.ai.complete(
        baseUrl: s.effectiveBaseUrl,
        apiKey: s.apiKey,
        model: s.model,
        messages: msgs,
      );
      final a = MsgNode(
        id: Repo.newId(),
        chatId: chatId,
        parentId: user.id,
        role: 'assistant',
        content: reply,
        model: s.model,
        createdAt: Repo.now(),
      );
      await repo.addNode(a);
      _add(a);
      leafId = a.id;
    } on AiException catch (e) {
      error = e.message;
      failedUserNodeId = user.id;
    } catch (_) {
      error = 'Something went wrong. Please try again.';
      failedUserNodeId = user.id;
    }
    sending = false;
    status = null;
    final c = chat;
    if (c != null) {
      c.updatedAt = Repo.now();
      await repo.updateChat(c);
    }
    await app.refresh();
    _notify();
  }
}
