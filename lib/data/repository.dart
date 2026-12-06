import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'db.dart';
import 'models.dart';

/// All database access lives here. Screens never write SQL.
class Repo {
  static const _uuid = Uuid();
  static String newId() => _uuid.v4();
  static int now() => DateTime.now().millisecondsSinceEpoch;

  Future<Database> get _db => AppDb.instance;

  // ---------- chats ----------

  /// Pinned first, then newest. A non-empty [q] matches title or message text (LIKE).
  Future<List<Chat>> listChats(String q) async {
    final db = await _db;
    final term = q.trim();
    final rows = term.isEmpty
        ? await db.query('chats', orderBy: 'pinned DESC, updated_at DESC')
        : await db.rawQuery(
            'SELECT DISTINCT c.* FROM chats c '
            'LEFT JOIN nodes n ON n.chat_id = c.id '
            'WHERE c.title LIKE ? OR n.content LIKE ? '
            'ORDER BY c.pinned DESC, c.updated_at DESC',
            ['%$term%', '%$term%']);
    return rows.map(Chat.fromMap).toList();
  }

  Future<Chat?> getChat(String id) async {
    final db = await _db;
    final rows = await db.query('chats', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Chat.fromMap(rows.first);
  }

  Future<Chat> createChat({required String title, required int color, bool isNote = false}) async {
    final db = await _db;
    final t = now();
    final chat = Chat(
      id: newId(),
      title: title,
      createdAt: t,
      updatedAt: t,
      color: color,
      isNote: isNote,
    );
    await db.insert('chats', chat.toMap());
    return chat;
  }

  Future<void> updateChat(Chat c) async {
    final db = await _db;
    await db.update('chats', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
  }

  Future<void> deleteChat(String id) async {
    final db = await _db;
    await db.delete('chats', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- nodes ----------

  Future<List<MsgNode>> nodes(String chatId) async {
    final db = await _db;
    final rows = await db.query('nodes',
        where: 'chat_id = ?', whereArgs: [chatId], orderBy: 'created_at ASC, rowid ASC');
    return rows.map(MsgNode.fromMap).toList();
  }

  Future<void> addNode(MsgNode n) async {
    final db = await _db;
    await db.insert('nodes', n.toMap());
  }

  Future<void> updateNodeContent(String id, String content) async {
    final db = await _db;
    await db.update('nodes', {'content': content}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setStarred(String id, bool v) async {
    final db = await _db;
    await db.update('nodes', {'starred': v ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  /// Deletes the node and (by cascade) everything below it.
  Future<void> deleteNode(String id) async {
    final db = await _db;
    await db.delete('nodes', where: 'id = ?', whereArgs: [id]);
  }

  /// Short preview of each chat's newest message (one query for the whole list).
  Future<Map<String, String>> previews() async {
    final db = await _db;
    final rows = await db.rawQuery(
        'SELECT n.chat_id AS chat_id, substr(n.content, 1, 160) AS content FROM nodes n '
        'WHERE n.created_at = (SELECT MAX(m.created_at) FROM nodes m WHERE m.chat_id = n.chat_id)');
    return {for (final r in rows) r['chat_id'] as String: (r['content'] ?? '') as String};
  }

  // ---------- tags ----------

  Future<Map<String, List<Tag>>> tagsByChat() async {
    final db = await _db;
    final rows = await db.rawQuery(
        'SELECT ct.chat_id AS chat_id, t.id AS id, t.name AS name '
        'FROM chat_tags ct JOIN tags t ON t.id = ct.tag_id ORDER BY t.name');
    final out = <String, List<Tag>>{};
    for (final r in rows) {
      out.putIfAbsent(r['chat_id'] as String, () => []).add(Tag(r['id'] as String, r['name'] as String));
    }
    return out;
  }

  Future<List<Tag>> tagsForChat(String chatId) async {
    final db = await _db;
    final rows = await db.rawQuery(
        'SELECT t.id AS id, t.name AS name FROM chat_tags ct '
        'JOIN tags t ON t.id = ct.tag_id WHERE ct.chat_id = ? ORDER BY t.name',
        [chatId]);
    return rows.map((r) => Tag(r['id'] as String, r['name'] as String)).toList();
  }

  Future<void> addTag(String chatId, String rawName) async {
    final name = rawName.trim().toLowerCase();
    if (name.isEmpty) return;
    final db = await _db;
    final found = await db.query('tags', where: 'name = ?', whereArgs: [name], limit: 1);
    String tagId;
    if (found.isEmpty) {
      tagId = newId();
      await db.insert('tags', {'id': tagId, 'name': name});
    } else {
      tagId = found.first['id'] as String;
    }
    await db.insert('chat_tags', {'chat_id': chatId, 'tag_id': tagId},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeTag(String chatId, String tagId) async {
    final db = await _db;
    await db.delete('chat_tags', where: 'chat_id = ? AND tag_id = ?', whereArgs: [chatId, tagId]);
  }

  // ---------- links ----------

  Future<void> addLink(String fromChatId, String toChatId, {String? fromNodeId}) async {
    if (fromChatId == toChatId) return;
    final db = await _db;
    await db.insert('links', {
      'id': newId(),
      'from_chat_id': fromChatId,
      'to_chat_id': toChatId,
      'from_node_id': fromNodeId,
      'created_at': now(),
    });
  }

  Future<List<LinkRec>> linksForChat(String chatId) async {
    final db = await _db;
    final rows = await db.query('links',
        where: 'from_chat_id = ? OR to_chat_id = ?',
        whereArgs: [chatId, chatId],
        orderBy: 'created_at DESC');
    return rows.map(LinkRec.fromMap).toList();
  }

  Future<void> deleteLink(String id) async {
    final db = await _db;
    await db.delete('links', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- searches ----------

  Future<void> addSearch(SearchRec s) async {
    final db = await _db;
    await db.insert('searches', s.toMap());
  }

  Future<List<SearchRec>> searchesForChat(String chatId) async {
    final db = await _db;
    final rows = await db.query('searches',
        where: 'chat_id = ?', whereArgs: [chatId], orderBy: 'created_at ASC');
    return rows.map(SearchRec.fromMap).toList();
  }

  // ---------- backup ----------

  /// Full-fidelity dump. With [chatId] it dumps only that chat (used for undo).
  Future<Map<String, Object?>> exportAll({String? chatId}) async {
    final db = await _db;
    Future<List<Map<String, Object?>>> q(String table, [String? where, List<Object?>? args]) =>
        db.query(table, where: where, whereArgs: args);

    final one = chatId != null;
    return {
      'app': 'idea_atlas',
      'version': 1,
      'exported_at': now(),
      'chats': await q('chats', one ? 'id = ?' : null, one ? [chatId] : null),
      'nodes': await q('nodes', one ? 'chat_id = ?' : null, one ? [chatId] : null),
      'tags': one
          ? await db.rawQuery(
              'SELECT * FROM tags WHERE id IN (SELECT tag_id FROM chat_tags WHERE chat_id = ?)',
              [chatId])
          : await q('tags'),
      'chat_tags': await q('chat_tags', one ? 'chat_id = ?' : null, one ? [chatId] : null),
      'links': await q('links', one ? 'from_chat_id = ? OR to_chat_id = ?' : null,
          one ? [chatId, chatId] : null),
      'searches': await q('searches', one ? 'chat_id = ?' : null, one ? [chatId] : null),
    };
  }

  /// Merges a dump into the database. Rows with an existing id are skipped.
  /// Returns how many chats were new.
  Future<int> importData(Map<String, dynamic> data) async {
    if (data['app'] != 'idea_atlas') {
      throw const FormatException('This is not an Idea Atlas backup file.');
    }
    final db = await _db;
    List<Map<String, Object?>> rows(String key) => ((data[key] as List?) ?? const [])
        .map((e) => Map<String, Object?>.from(e as Map))
        .toList();

    var added = 0;
    await db.transaction((txn) async {
      // Parents may arrive after children inside one file; check FKs at commit.
      await txn.execute('PRAGMA defer_foreign_keys = ON');
      final chatIds =
          (await txn.query('chats', columns: ['id'])).map((r) => r['id'] as String).toSet();

      for (final r in rows('chats')) {
        final id = r['id'] as String;
        if (!chatIds.contains(id)) added++;
        await txn.insert('chats', r, conflictAlgorithm: ConflictAlgorithm.ignore);
        chatIds.add(id);
      }

      final nodeRows = rows('nodes')
        ..sort((a, b) => (a['created_at'] as int).compareTo(b['created_at'] as int));
      for (final r in nodeRows) {
        if (!chatIds.contains(r['chat_id'])) continue;
        await txn.insert('nodes', r, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final nodeIds =
          (await txn.query('nodes', columns: ['id'])).map((r) => r['id'] as String).toSet();

      // Tags are unique by name: reuse an existing tag with the same name.
      final tagMap = <String, String>{};
      for (final r in rows('tags')) {
        final name = r['name'] as String;
        final found = await txn.query('tags', where: 'name = ?', whereArgs: [name], limit: 1);
        if (found.isNotEmpty) {
          tagMap[r['id'] as String] = found.first['id'] as String;
        } else {
          await txn.insert('tags', r, conflictAlgorithm: ConflictAlgorithm.ignore);
          tagMap[r['id'] as String] = r['id'] as String;
        }
      }
      for (final r in rows('chat_tags')) {
        final tagId = tagMap[r['tag_id']];
        if (tagId == null || !chatIds.contains(r['chat_id'])) continue;
        await txn.insert('chat_tags', {'chat_id': r['chat_id'], 'tag_id': tagId},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      for (final r in rows('links')) {
        if (!chatIds.contains(r['from_chat_id']) || !chatIds.contains(r['to_chat_id'])) continue;
        final fromNode = r['from_node_id'];
        if (fromNode != null && !nodeIds.contains(fromNode)) r['from_node_id'] = null;
        await txn.insert('links', r, conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      for (final r in rows('searches')) {
        if (!chatIds.contains(r['chat_id']) || !nodeIds.contains(r['node_id'])) continue;
        await txn.insert('searches', r, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
    return added;
  }
}
