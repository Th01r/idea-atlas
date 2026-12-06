import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../state/chat_controller.dart';
import 'util.dart';
import 'widgets/idea_widgets.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.chatId, this.startNodeId});
  final String chatId;
  final String? startNodeId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ChatController>(
      create: (c) => ChatController(c.read<AppState>(), chatId, startNodeId: startNodeId)..load(),
      child: const _ChatView(),
    );
  }
}

class _ChatView extends StatefulWidget {
  const _ChatView();

  @override
  State<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<_ChatView> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  int _lastCount = 0;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send(ChatController c) async {
    await c.app.settingsReady;
    if (!mounted) return;
    if (!c.hasKey) {
      snack(context, 'Add your API key in the Settings tab first.');
      return;
    }
    final t = _text.text;
    if (t.trim().isEmpty) return;
    _text.clear();
    c.send(t);
  }

  Future<void> _onMenu(ChatController c, String v) async {
    final chat = c.chat;
    if (chat == null) return;
    switch (v) {
      case 'rename':
        final t = await askText(context, 'Rename idea', initial: chat.title);
        if (t != null) await c.rename(t);
      case 'pin':
        await c.togglePin();
      case 'tags':
        await editTags(context, chat.id);
      case 'link':
        await linkToIdea(context, chat.id);
      case 'linked':
        if (!mounted) return;
        showModalBottomSheet<void>(
          context: context,
          builder: (_) => Padding(
            padding: const EdgeInsets.all(16),
            child: LinkedIdeas(chatId: chat.id, onOpen: () => Navigator.pop(context)),
          ),
        );
      case 'color':
        final col = await pickColor(context, chat.color);
        if (col != null) await c.setColor(col);
      case 'export':
        final exp = context.read<AppState>();
        try {
          await exp.exporter.shareMarkdown(exp.repo, chatId: chat.id);
        } catch (_) {
          if (mounted) snack(context, 'Could not export this chat.');
        }
      case 'delete':
        final ok = await confirm(
            context, 'Delete this idea?', 'The whole conversation and all its branches will be removed.');
        if (ok && mounted) {
          final app = context.read<AppState>();
          final nav = Navigator.of(context);
          await app.deleteChat(chat.id);
          nav.pop();
        }
    }
  }

  void _selectText(String text) {
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Select text'),
        content: SingleChildScrollView(child: SelectableText(text)),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close'))],
      ),
    );
  }

  void _messageMenu(ChatController c, MsgNode n) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.call_split),
                title: const Text('Branch from here'),
                subtitle: const Text('Your next message becomes a new branch'),
                onTap: () {
                  Navigator.pop(sheet);
                  c.startBranchFrom(n);
                },
              ),
              if (n.role == 'assistant')
                ListTile(
                  leading: const Icon(Icons.refresh),
                  title: const Text('Regenerate'),
                  subtitle: const Text('Ask again; keeps the old reply as another branch'),
                  onTap: () {
                    Navigator.pop(sheet);
                    if (!c.hasKey) {
                      snack(context, 'Add your API key in the Settings tab first.');
                    } else {
                      c.regenerate(n);
                    }
                  },
                ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy'),
                onTap: () {
                  Navigator.pop(sheet);
                  Clipboard.setData(ClipboardData(text: n.content));
                  snack(context, 'Copied');
                },
              ),
              ListTile(
                leading: const Icon(Icons.text_fields),
                title: const Text('Select text'),
                onTap: () {
                  Navigator.pop(sheet);
                  _selectText(n.content);
                },
              ),
              ListTile(
                leading: Icon(n.starred ? Icons.star : Icons.star_border),
                title: Text(n.starred ? 'Unstar' : 'Star'),
                onTap: () {
                  Navigator.pop(sheet);
                  c.toggleStar(n);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete branch'),
                subtitle: const Text('Removes this message and everything after it'),
                onTap: () async {
                  Navigator.pop(sheet);
                  final ok = await confirm(context, 'Delete branch?',
                      'This message and all replies below it will be removed.');
                  if (ok) await c.deleteBranch(n);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSources(List<SearchRec> recs) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text('Sources', style: Theme.of(context).textTheme.titleMedium),
            for (final rec in recs) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('via ${rec.source}', style: Theme.of(context).textTheme.bodySmall),
              ),
              for (final r in rec.results)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.title),
                  subtitle: Text(r.url, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    tooltip: 'Copy link',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: r.url));
                      snack(context, 'Link copied');
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ChatController>();
    if (!c.loaded) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final cs = Theme.of(context).colorScheme;
    final path = c.path;
    final extra = (c.sending ? 1 : 0) + (c.error != null ? 1 : 0);
    final count = path.length + extra;
    if (count != _lastCount) {
      _lastCount = count;
      _scrollToEnd();
    }
    final chat = c.chat;
    final label = c.branchLabel;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(chat?.title ?? '…', maxLines: 1, overflow: TextOverflow.ellipsis),
            if (label != null)
              Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: cs.outline)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(chat?.pinned == true ? Icons.push_pin : Icons.push_pin_outlined),
            tooltip: 'Pin',
            onPressed: c.togglePin,
          ),
          PopupMenuButton<String>(
            onSelected: (v) => _onMenu(c, v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'tags', child: Text('Tags')),
              PopupMenuItem(value: 'link', child: Text('Link to idea')),
              PopupMenuItem(value: 'linked', child: Text('Linked ideas')),
              PopupMenuItem(value: 'color', child: Text('Colour')),
              PopupMenuItem(value: 'export', child: Text('Export chat (Markdown)')),
              PopupMenuItem(value: 'delete', child: Text('Delete idea')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: count == 0
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Ask anything to start.\nLong-press a message later to branch from it.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: count,
                    itemBuilder: (_, i) {
                      if (i < path.length) return _bubble(c, path[i]);
                      if (c.sending && i == path.length) return _loading(c);
                      return _errorBanner(c);
                    },
                  ),
          ),
          _composer(c),
        ],
      ),
    );
  }

  Widget _loading(ChatController c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text(c.status ?? 'Working…'),
        ],
      ),
    );
  }

  Widget _errorBanner(ChatController c) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(child: Text(c.error ?? '', style: TextStyle(color: cs.onErrorContainer))),
          TextButton(onPressed: c.retry, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _bubble(ChatController c, MsgNode n) {
    final cs = Theme.of(context).colorScheme;
    final isUser = n.role == 'user';
    final sibs = c.siblings(n);
    final pos = sibs.indexOf(n);
    final sources = n.role == 'assistant' && n.parentId != null
        ? (c.searchesByUserNode[n.parentId] ?? const <SearchRec>[])
        : const <SearchRec>[];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onLongPress: () {
              HapticFeedback.mediumImpact();
              _messageMenu(c, n);
            },
            child: Container(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.85),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser ? cs.primaryContainer : cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
                border: c.branchFromId == n.id
                    ? Border.all(color: cs.primary, width: 2)
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.content),
                  if (n.starred || (!isUser && n.model.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (n.starred) const Icon(Icons.star, size: 14),
                          if (!isUser && n.model.isNotEmpty)
                            Flexible(
                              child: Text(n.model,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(color: cs.outline)),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (sibs.length > 1)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: pos > 0 ? () => c.switchSibling(n, -1) : null,
                ),
                Text('${pos + 1}/${sibs.length}', style: Theme.of(context).textTheme.labelMedium),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: pos < sibs.length - 1 ? () => c.switchSibling(n, 1) : null,
                ),
              ],
            ),
          if (sources.isNotEmpty)
            ActionChip(
              avatar: const Icon(Icons.public, size: 16),
              label: Text('Sources (${sources.fold<int>(0, (s, r) => s + r.results.length)})'),
              onPressed: () => _showSources(sources),
            ),
        ],
      ),
    );
  }

  Widget _composer(ChatController c) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(top: BorderSide(color: cs.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (c.branchFromId != null)
              Row(
                children: [
                  Icon(Icons.call_split, size: 16, color: cs.primary),
                  const SizedBox(width: 6),
                  const Expanded(child: Text('Your next message starts a new branch')),
                  TextButton(onPressed: c.cancelBranch, child: const Text('Cancel')),
                ],
              ),
            if (c.webOn)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 4),
                  child: Text(
                    'Web search ON: only your question is sent to Wikipedia / DuckDuckGo.',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(color: cs.primary),
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  isSelected: c.webOn,
                  icon: const Icon(Icons.public_off_outlined),
                  selectedIcon: const Icon(Icons.public),
                  tooltip: 'Web search',
                  onPressed: c.toggleWeb,
                ),
                Expanded(
                  child: TextField(
                    controller: _text,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Message',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                IconButton.filled(
                  icon: const Icon(Icons.send),
                  tooltip: 'Send',
                  onPressed: c.sending ? null : () => _send(c),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
