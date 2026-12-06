import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'nav.dart';
import 'util.dart';

class IdeasScreen extends StatefulWidget {
  const IdeasScreen({super.key});

  @override
  State<IdeasScreen> createState() => _IdeasScreenState();
}

class _IdeasScreenState extends State<IdeasScreen> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      context.read<AppState>().setQuery(q);
    });
  }

  Future<void> _create(bool note) async {
    final app = context.read<AppState>();
    final chat = note ? await app.newNote() : await app.newChat();
    if (!mounted) return;
    await openChat(context, chat);
    if (mounted) app.refresh();
  }

  void _fab() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('New AI chat'),
              onTap: () {
                Navigator.pop(sheet);
                _create(false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('Quick note'),
              subtitle: const Text('No AI, just write'),
              onTap: () {
                Navigator.pop(sheet);
                _create(true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _tileMenu(Chat c) async {
    final app = context.read<AppState>();
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(c.pinned ? Icons.push_pin : Icons.push_pin_outlined),
              title: Text(c.pinned ? 'Unpin' : 'Pin to top'),
              onTap: () {
                Navigator.pop(sheet);
                app.togglePin(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete'),
              onTap: () async {
                Navigator.pop(sheet);
                final ok = await confirm(context, 'Delete "${c.title}"?',
                    'The idea and all its branches will be removed.');
                if (ok) _delete(c);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(Chat c) async {
    final app = context.read<AppState>();
    final snap = await app.deleteChat(c.id);
    if (!mounted) return;
    snack(context, 'Deleted "${clip(c.title, 24)}"',
        actionLabel: 'Undo', onAction: () => app.restore(snap));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final chats = app.chats;
    final showTip = !app.settings.tipDismissed && app.query.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Ideas')),
      floatingActionButton: FloatingActionButton(
        onPressed: _fab,
        tooltip: 'New',
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: SearchBar(
              hintText: 'Search ideas',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: _onSearch,
            ),
          ),
          Expanded(
            child: app.loading
                ? _skeleton()
                : ListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: chats.length + (showTip ? 1 : 0) + (chats.isEmpty ? 1 : 0),
              itemBuilder: (context, i) {
                if (showTip && i == 0) return _tipCard(app);
                final idx = i - (showTip ? 1 : 0);
                if (chats.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      children: [
                        Icon(Icons.lightbulb_outline, size: 48, color: cs.outline),
                        const SizedBox(height: 12),
                        Text(
                          app.query.isEmpty
                              ? 'No ideas yet. Tap + to start a chat or a quick note.'
                              : 'Nothing matches your search.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }
                return _tile(app, chats[idx]);
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Grey placeholder rows shown for the few milliseconds before data arrives.
  Widget _skeleton() {
    final c = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double w) => Container(
        width: w, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)));
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < 7; i++)
          ListTile(
            leading: CircleAvatar(backgroundColor: c),
            title: Align(alignment: Alignment.centerLeft, child: bar(160 + (i % 3) * 30)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(alignment: Alignment.centerLeft, child: bar(90)),
            ),
          ),
      ],
    );
  }

  Widget _tipCard(AppState app) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Getting started', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('1. Add a free API key in Settings.'),
            const Text('2. Tap + for an AI chat. Long-press a message to branch from it.'),
            const Text('3. Open the Map tab to see all your ideas as a graph.'),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: app.dismissTip, child: const Text('Got it')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(AppState app, Chat c) {
    final tags = app.tagsByChat[c.id] ?? const <Tag>[];
    final date = DateFormat.MMMd().format(DateTime.fromMillisecondsSinceEpoch(c.updatedAt));
    final preview = c.isNote ? '' : clip(app.previews[c.id] ?? '', 90);
    return Dismissible(
      key: ValueKey(c.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => _delete(c),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Color(c.color),
          child: Icon(c.isNote ? Icons.edit_note : Icons.chat_bubble_outline,
              size: 20, color: onColor(Color(c.color))),
        ),
        title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (preview.isNotEmpty) Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(c.isNote ? '$date · Note' : date, style: Theme.of(context).textTheme.bodySmall),
            if (tags.isNotEmpty)
              Wrap(
                spacing: 4,
                children: [
                  for (final t in tags)
                    Chip(
                      label: Text(t.name, style: Theme.of(context).textTheme.labelSmall),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: EdgeInsets.zero,
                    ),
                ],
              ),
          ],
        ),
        trailing: c.pinned ? const Icon(Icons.push_pin, size: 18) : null,
        onTap: () async {
          await openChat(context, c);
          if (mounted) app.refresh();
        },
        onLongPress: () => _tileMenu(c),
      ),
    );
  }
}
