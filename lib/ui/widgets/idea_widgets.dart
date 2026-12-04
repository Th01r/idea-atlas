import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../nav.dart';
import '../util.dart';

// ---------- link picker ----------

/// Bottom sheet listing chats (with search) so the user can pick one.
Future<Chat?> pickChat(BuildContext context, {String? excludeId}) {
  return showModalBottomSheet<Chat>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PickerSheet(excludeId: excludeId),
  );
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({this.excludeId});
  final String? excludeId;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  List<Chat> _items = [];

  @override
  void initState() {
    super.initState();
    _load('');
  }

  Future<void> _load(String q) async {
    final list = await context.read<AppState>().repo.listChats(q);
    if (!mounted) return;
    setState(() => _items = list.where((c) => c.id != widget.excludeId).toList());
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height * 0.7;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: h,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search ideas to link',
                  border: OutlineInputBorder(),
                ),
                onChanged: _load,
              ),
            ),
            Expanded(
              child: _items.isEmpty
                  ? const Center(child: Text('No ideas found.'))
                  : ListView.builder(
                      itemCount: _items.length,
                      itemBuilder: (_, i) {
                        final c = _items[i];
                        return ListTile(
                          leading: CircleAvatar(
                              radius: 10, backgroundColor: Color(c.color)),
                          title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () => Navigator.pop(context, c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pick an idea and link [chatId] to it.
Future<void> linkToIdea(BuildContext context, String chatId, {String? nodeId}) async {
  final repo = context.read<AppState>().repo;
  final target = await pickChat(context, excludeId: chatId);
  if (target == null || !context.mounted) return;
  await repo.addLink(chatId, target.id, fromNodeId: nodeId);
  if (context.mounted) snack(context, 'Linked to "${target.title}"');
}

// ---------- tags ----------

Future<void> editTags(BuildContext context, String chatId) {
  return showDialog<void>(context: context, builder: (_) => _TagsDialog(chatId: chatId));
}

class _TagsDialog extends StatefulWidget {
  const _TagsDialog({required this.chatId});
  final String chatId;

  @override
  State<_TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends State<_TagsDialog> {
  final _ctrl = TextEditingController();
  List<Tag> _tags = [];

  AppState get _app => context.read<AppState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final t = await _app.repo.tagsForChat(widget.chatId);
    if (mounted) setState(() => _tags = t);
  }

  Future<void> _add() async {
    final name = _ctrl.text;
    _ctrl.clear();
    await _app.repo.addTag(widget.chatId, name);
    await _load();
    await _app.refresh();
  }

  Future<void> _remove(Tag t) async {
    await _app.repo.removeTag(widget.chatId, t.id);
    await _load();
    await _app.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tags'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_tags.isEmpty) const Text('No tags yet.'),
          Wrap(
            spacing: 6,
            children: [
              for (final t in _tags)
                InputChip(label: Text(t.name), onDeleted: () => _remove(t)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            decoration: InputDecoration(
              hintText: 'Add a tag',
              suffixIcon: IconButton(icon: const Icon(Icons.add), onPressed: _add),
            ),
            onSubmitted: (_) => _add(),
          ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }
}

// ---------- colour ----------

Future<int?> pickColor(BuildContext context, int current) {
  return showDialog<int>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Colour'),
      content: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final col in chatColors)
            GestureDetector(
              onTap: () => Navigator.pop(c, col),
              child: CircleAvatar(
                backgroundColor: Color(col),
                child: col == current ? const Icon(Icons.check, color: Colors.white) : null,
              ),
            ),
        ],
      ),
    ),
  );
}

// ---------- linked ideas list ----------

/// Shows ideas linked to [chatId]; tap to open, X to remove the link.
class LinkedIdeas extends StatefulWidget {
  const LinkedIdeas({super.key, required this.chatId, this.onOpen});
  final String chatId;
  final VoidCallback? onOpen; // called before navigating (e.g. close a sheet)

  @override
  State<LinkedIdeas> createState() => _LinkedIdeasState();
}

class _LinkedIdeasState extends State<LinkedIdeas> {
  late Future<List<_LinkRow>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<_LinkRow>> _load() async {
    final repo = context.read<AppState>().repo;
    final links = await repo.linksForChat(widget.chatId);
    final out = <_LinkRow>[];
    for (final l in links) {
      final outgoing = l.fromChatId == widget.chatId;
      final other = await repo.getChat(outgoing ? l.toChatId : l.fromChatId);
      if (other != null) out.add(_LinkRow(l, other, outgoing));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_LinkRow>>(
      future: _future,
      builder: (context, snap) {
        final rows = snap.data ?? const <_LinkRow>[];
        if (rows.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No linked ideas yet.'),
          );
        }
        return Column(
          children: [
            for (final r in rows)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(r.outgoing ? Icons.north_east : Icons.south_west, size: 18),
                title: Text(r.chat.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  icon: const Icon(Icons.link_off, size: 18),
                  tooltip: 'Remove link',
                  onPressed: () async {
                    await context.read<AppState>().repo.deleteLink(r.link.id);
                    if (mounted) setState(() => _future = _load());
                  },
                ),
                onTap: () {
                  widget.onOpen?.call();
                  openChat(context, r.chat);
                },
              ),
          ],
        );
      },
    );
  }
}

class _LinkRow {
  _LinkRow(this.link, this.chat, this.outgoing);
  final LinkRec link;
  final Chat chat;
  final bool outgoing;
}
