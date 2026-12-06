import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../data/repository.dart';

class ExportService {
  String get _stamp => DateFormat('yyyyMMdd').format(DateTime.now());

  Future<void> shareJson(Repo repo) async {
    final data = await repo.exportAll();
    final text = const JsonEncoder.withIndent('  ').convert(data);
    await _share('idea_atlas_$_stamp.json', text, 'application/json');
  }

  Future<void> shareMarkdown(Repo repo, {String? chatId}) async {
    final b = StringBuffer('# Idea Atlas export\n\n');
    final all = await repo.listChats('');
    final chats = all.where((c) => chatId == null || c.id == chatId).toList();
    for (final c in chats) {
      b.writeln('## ${c.title}\n');
      final nodes = await repo.nodes(c.id);
      final kids = <String?, List<MsgNode>>{};
      for (final n in nodes) {
        kids.putIfAbsent(n.parentId, () => []).add(n);
      }
      void walk(MsgNode n, int depth) {
        final pad = '  ' * depth;
        final who = n.role == 'user' ? 'You' : (n.role == 'assistant' ? 'AI' : 'Note');
        final star = n.starred ? ' ★' : '';
        final body = n.content.trim().replaceAll('\n', '\n$pad  ');
        b.writeln('$pad- **$who$star:** $body');
        final list = kids[n.id] ?? const <MsgNode>[];
        // First child continues the main line; further children are indented branches.
        for (var i = 0; i < list.length; i++) {
          walk(list[i], i == 0 ? depth : depth + 1);
        }
      }

      for (final root in kids[null] ?? const <MsgNode>[]) {
        walk(root, 0);
      }
      b.writeln();
    }
    final name = chatId == null ? 'idea_atlas_$_stamp.md' : 'idea_atlas_chat_$_stamp.md';
    await _share(name, b.toString(), 'text/markdown');
  }

  /// Lets the user pick a JSON backup; returns null if cancelled.
  Future<Map<String, dynamic>?> pickBackup() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = res?.files.single.path;
    if (path == null) return null;
    final text = await File(path).readAsString();
    final data = jsonDecode(text);
    if (data is! Map) throw const FormatException('Not a valid backup file.');
    return Map<String, dynamic>.from(data);
  }

  Future<void> _share(String name, String content, String mime) async {
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, name);
    await File(path).writeAsString(content);
    await Share.shareXFiles([XFile(path, mimeType: mime)], subject: 'Idea Atlas export');
  }
}
