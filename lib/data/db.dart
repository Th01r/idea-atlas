import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Opens the single SQLite database (foreign keys ON so deletes cascade).
class AppDb {
  static Database? _db;

  static Future<Database> get instance async => _db ??= await _open();

  static Future<Database> _open() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, 'idea_atlas.db'),
      version: 1,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        for (final sql in _schema) {
          await db.execute(sql);
        }
      },
    );
  }

  static const _schema = <String>[
    '''CREATE TABLE chats(
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      pinned INTEGER NOT NULL DEFAULT 0,
      color INTEGER NOT NULL,
      is_note INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE nodes(
      id TEXT PRIMARY KEY,
      chat_id TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
      parent_id TEXT REFERENCES nodes(id) ON DELETE CASCADE,
      role TEXT NOT NULL,
      content TEXT NOT NULL,
      model TEXT NOT NULL DEFAULT '',
      starred INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL
    )''',
    '''CREATE TABLE tags(
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL UNIQUE
    )''',
    '''CREATE TABLE chat_tags(
      chat_id TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
      tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
      PRIMARY KEY(chat_id, tag_id)
    )''',
    '''CREATE TABLE links(
      id TEXT PRIMARY KEY,
      from_chat_id TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
      to_chat_id TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
      from_node_id TEXT REFERENCES nodes(id) ON DELETE SET NULL,
      created_at INTEGER NOT NULL
    )''',
    '''CREATE TABLE searches(
      id TEXT PRIMARY KEY,
      chat_id TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
      node_id TEXT NOT NULL REFERENCES nodes(id) ON DELETE CASCADE,
      query TEXT NOT NULL,
      source TEXT NOT NULL,
      results_json TEXT NOT NULL,
      created_at INTEGER NOT NULL
    )''',
    'CREATE INDEX idx_nodes_chat ON nodes(chat_id)',
    'CREATE INDEX idx_nodes_parent ON nodes(parent_id)',
    'CREATE INDEX idx_links_from ON links(from_chat_id)',
    'CREATE INDEX idx_links_to ON links(to_chat_id)',
    'CREATE INDEX idx_searches_chat ON searches(chat_id)',
  ];
}
