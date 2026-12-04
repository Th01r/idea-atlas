import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../state/app_state.dart';
import 'util.dart';
import 'widgets/idea_widgets.dart';

/// A note is a chat with is_note=1 and a single 'note' node. No AI call.
class NoteScreen extends StatefulWidget {
  const NoteScreen({super.key, required this.chatId});
  final String chatId;

  @override
  State<NoteScreen> createState() => _NoteScreenState();
}

class _NoteScreenState extends State<NoteScreen> {
  final _text = TextEditingController();
  late final AppState _app;
  Chat? _chat;
  MsgNode? _node;
  Timer? _timer;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _load();
  }

  Future<void> _load() async {
    final chat = await _app.repo.getChat(widget.chatId);
    var nodes = await _app.repo.nodes(widget.chatId);
    MsgNode node;
    if (nodes.isEmpty) {
      node = MsgNode(
        id: Repo.newId(),
        chatId: widget.chatId,
        parentId: null,
        role: 'note',
        content: '',
        createdAt: Repo.now(),
      );
      await _app.repo.addNode(node);
    } else {
      node = nodes.first;
    }
    if (!mounted) return;
    setState(() {
      _chat = chat;
      _node = node;
      _text.text = node.content;
    });
  }

  void _changed(String _) {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 700), () => _persist(_text.text));
  }

  Future<void> _persist(String text) async {
    final node = _node;
    final chat = _chat;
    if (node == null || chat == null) return;
    node.content = text;
    await _app.repo.updateNodeContent(node.id, text);
    final firstLine = text.trim().split('\n').first;
    chat.title = firstLine.isEmpty ? 'Quick note' : clip(firstLine, 40, ellipsis: false);
    chat.updatedAt = Repo.now();
    await _app.repo.updateChat(chat);
    _dirty = false;
    await _app.refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    final text = _text.text;
    final needsSave = _dirty;
    _text.dispose();
    if (needsSave) _persist(text);
    super.dispose();
  }

  Future<void> _menu(String v) async {
    final chat = _chat;
    if (chat == null) return;
    switch (v) {
      case 'pin':
        await _app.togglePin(chat);
        setState(() {});
      case 'tags':
        await editTags(context, chat.id);
      case 'link':
        await linkToIdea(context, chat.id);
      case 'color':
        final col = await pickColor(context, chat.color);
        if (col != null) {
          chat.color = col;
          await _app.repo.updateChat(chat);
          await _app.refresh();
        }
      case 'delete':
        final ok = await confirm(context, 'Delete this note?', 'This cannot be undone from here.');
        if (ok && mounted) {
          _dirty = false;
          final nav = Navigator.of(context);
          await _app.deleteChat(chat.id);
          nav.pop();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_chat?.title ?? 'Note', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<String>(
            onSelected: _menu,
            itemBuilder: (_) => [
              PopupMenuItem(value: 'pin', child: Text(_chat?.pinned == true ? 'Unpin' : 'Pin')),
              const PopupMenuItem(value: 'tags', child: Text('Tags')),
              const PopupMenuItem(value: 'link', child: Text('Link to idea')),
              const PopupMenuItem(value: 'color', child: Text('Colour')),
              const PopupMenuItem(value: 'delete', child: Text('Delete note')),
            ],
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(
          controller: _text,
          autofocus: true,
          expands: true,
          maxLines: null,
          minLines: null,
          textAlignVertical: TextAlignVertical.top,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Write your idea…',
            border: InputBorder.none,
          ),
          onChanged: _changed,
        ),
      ),
    );
  }
}
