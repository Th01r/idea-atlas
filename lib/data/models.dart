import 'dart:convert';

/// One idea (an AI chat or a quick note).
class Chat {
  Chat({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.color,
    this.pinned = false,
    this.isNote = false,
  });

  final String id;
  String title;
  final int createdAt;
  int updatedAt;
  bool pinned;
  int color;
  final bool isNote;

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'pinned': pinned ? 1 : 0,
        'color': color,
        'is_note': isNote ? 1 : 0,
      };

  factory Chat.fromMap(Map<String, Object?> m) => Chat(
        id: m['id'] as String,
        title: m['title'] as String,
        createdAt: m['created_at'] as int,
        updatedAt: m['updated_at'] as int,
        pinned: (m['pinned'] as int) == 1,
        color: m['color'] as int,
        isNote: (m['is_note'] as int) == 1,
      );
}

/// One message in a chat tree. `parentId` is the message it replies to.
class MsgNode {
  MsgNode({
    required this.id,
    required this.chatId,
    required this.parentId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.model = '',
    this.starred = false,
  });

  final String id;
  final String chatId;
  final String? parentId;
  final String role; // 'user' | 'assistant' | 'note'
  String content;
  final String model;
  bool starred;
  final int createdAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'chat_id': chatId,
        'parent_id': parentId,
        'role': role,
        'content': content,
        'model': model,
        'starred': starred ? 1 : 0,
        'created_at': createdAt,
      };

  factory MsgNode.fromMap(Map<String, Object?> m) => MsgNode(
        id: m['id'] as String,
        chatId: m['chat_id'] as String,
        parentId: m['parent_id'] as String?,
        role: m['role'] as String,
        content: m['content'] as String,
        model: (m['model'] as String?) ?? '',
        starred: (m['starred'] as int) == 1,
        createdAt: m['created_at'] as int,
      );
}

class Tag {
  const Tag(this.id, this.name);
  final String id;
  final String name;
}

class LinkRec {
  const LinkRec({
    required this.id,
    required this.fromChatId,
    required this.toChatId,
    required this.createdAt,
    this.fromNodeId,
  });

  final String id;
  final String fromChatId;
  final String toChatId;
  final String? fromNodeId;
  final int createdAt;

  factory LinkRec.fromMap(Map<String, Object?> m) => LinkRec(
        id: m['id'] as String,
        fromChatId: m['from_chat_id'] as String,
        toChatId: m['to_chat_id'] as String,
        fromNodeId: m['from_node_id'] as String?,
        createdAt: m['created_at'] as int,
      );
}

/// One web result (title, link, short snippet).
class WebResult {
  const WebResult(this.title, this.url, this.snippet);
  final String title;
  final String url;
  final String snippet;

  Map<String, Object?> toJson() => {'title': title, 'url': url, 'snippet': snippet};

  factory WebResult.fromJson(Map<String, dynamic> j) => WebResult(
        (j['title'] ?? '').toString(),
        (j['url'] ?? '').toString(),
        (j['snippet'] ?? '').toString(),
      );
}

/// A saved web lookup, attached to the user message that triggered it.
class SearchRec {
  SearchRec({
    required this.id,
    required this.chatId,
    required this.nodeId,
    required this.query,
    required this.source,
    required this.resultsJson,
    required this.createdAt,
  });

  final String id;
  final String chatId;
  final String nodeId;
  final String query;
  final String source;
  final String resultsJson;
  final int createdAt;

  List<WebResult> get results {
    try {
      return (jsonDecode(resultsJson) as List)
          .map((e) => WebResult.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'chat_id': chatId,
        'node_id': nodeId,
        'query': query,
        'source': source,
        'results_json': resultsJson,
        'created_at': createdAt,
      };

  factory SearchRec.fromMap(Map<String, Object?> m) => SearchRec(
        id: m['id'] as String,
        chatId: m['chat_id'] as String,
        nodeId: m['node_id'] as String,
        query: m['query'] as String,
        source: m['source'] as String,
        resultsJson: m['results_json'] as String,
        createdAt: m['created_at'] as int,
      );
}
