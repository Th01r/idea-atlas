import 'package:flutter/material.dart';
import 'package:graphview/GraphView.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'nav.dart';
import 'util.dart';
import 'widgets/idea_widgets.dart';

enum MapKind { root, chat, branch, search, more }

/// Data behind one graph node.
class MapItem {
  MapItem({
    required this.kind,
    required this.label,
    this.chat,
    this.preview = '',
    this.startNodeId,
    this.branchNodeId,
    this.search,
    this.starred = false,
  });

  final MapKind kind;
  final String label;
  final Chat? chat;
  final String preview;
  final String? startNodeId; // where "Open chat" should land
  final String? branchNodeId; // used when linking from this branch
  final SearchRec? search;
  final bool starred;
}

const _maxNodes = 300;

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _tc = TransformationController();
  final _graphKey = GlobalKey();
  final _viewKey = GlobalKey();

  Graph? _graph;
  BuchheimWalkerAlgorithm? _algo;
  final Map<String, MapItem> _items = {};
  int _version = 0;
  bool _loading = true;
  bool _empty = false;

  AppState get _app => context.read<AppState>();

  @override
  void initState() {
    super.initState();
    _build(fit: true);
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  /// Builds the graph. Only expanded chats load their nodes (keeps it fast).
  Future<void> _build({bool fit = false}) async {
    final app = _app;
    final repo = app.repo;
    final chats = await repo.listChats('');

    final g = Graph();
    final items = <String, MapItem>{};
    final gnodes = <String, Node>{};
    Node gn(String id) => gnodes.putIfAbsent(id, () => Node.Id(id));

    items['root'] = MapItem(kind: MapKind.root, label: 'My Ideas');
    g.addNode(gn('root'));

    var budget = _maxNodes;
    var hidden = 0;

    for (final chat in chats) {
      if (budget <= 0) {
        hidden++;
        continue;
      }
      budget--;
      final cid = 'c:${chat.id}';
      final nodes = (chat.isNote || !app.mapExpanded.contains(chat.id))
          ? const <MsgNode>[]
          : await repo.nodes(chat.id);
      final firstText = nodes.isEmpty ? '' : nodes.first.content;
      items[cid] = MapItem(
        kind: MapKind.chat,
        label: chat.title,
        chat: chat,
        preview: clip(firstText, 200),
        starred: chat.pinned,
      );
      g.addEdge(gn('root'), gn(cid));

      if (nodes.isEmpty) continue;
      final searches = await repo.searchesForChat(chat.id);

      final kids = <String?, List<MsgNode>>{};
      for (final n in nodes) {
        kids.putIfAbsent(n.parentId, () => []).add(n);
      }
      // A "branch" starts at a root message or at any child of a node with 2+ replies.
      final branchOf = <String, String>{};
      final starredBranch = <String>{};
      for (final n in nodes) {
        final pid = n.parentId;
        final isStart = pid == null || (kids[pid]?.length ?? 0) > 1;
        final b = isStart ? n.id : (branchOf[pid] ?? n.id);
        branchOf[n.id] = b;
        if (n.starred) starredBranch.add(b);
      }

      for (final n in nodes) {
        if (branchOf[n.id] != n.id) continue;
        if (budget <= 0) {
          hidden++;
          continue;
        }
        budget--;
        final bid = 'b:${n.id}';
        var leaf = n.id;
        while ((kids[leaf] ?? const <MsgNode>[]).isNotEmpty) {
          leaf = kids[leaf]!.last.id;
        }
        items[bid] = MapItem(
          kind: MapKind.branch,
          label: firstWords(n.content, 4),
          chat: chat,
          preview: clip(n.content, 200),
          startNodeId: leaf,
          branchNodeId: n.id,
          starred: starredBranch.contains(n.id),
        );
        final pid = n.parentId;
        final parentBranch = pid == null ? null : branchOf[pid];
        final parentGraphId =
            (parentBranch != null && items.containsKey('b:$parentBranch')) ? 'b:$parentBranch' : cid;
        g.addEdge(gn(parentGraphId), gn(bid));
      }

      for (final s in searches) {
        final b = branchOf[s.nodeId];
        if (b == null || !items.containsKey('b:$b')) continue;
        if (budget <= 0) {
          hidden++;
          continue;
        }
        budget--;
        final sid = 's:${s.id}';
        items[sid] = MapItem(
          kind: MapKind.search,
          label: clip(s.query, 18),
          chat: chat,
          preview: s.query,
          startNodeId: s.nodeId,
          search: s,
        );
        g.addEdge(gn('b:$b'), gn(sid));
      }
    }

    if (hidden > 0) {
      items['more'] = MapItem(kind: MapKind.more, label: '+$hidden more');
      g.addEdge(gn('root'), gn('more'));
    }

    final cfg = BuchheimWalkerConfiguration()
      ..siblingSeparation = 24
      ..levelSeparation = 48
      ..subtreeSeparation = 32
      ..orientation = app.mapLeftRight
          ? BuchheimWalkerConfiguration.ORIENTATION_LEFT_RIGHT
          : BuchheimWalkerConfiguration.ORIENTATION_TOP_BOTTOM;

    if (!mounted) return;
    setState(() {
      _graph = g;
      _algo = BuchheimWalkerAlgorithm(cfg, TreeEdgeRenderer(cfg));
      _items
        ..clear()
        ..addAll(items);
      _empty = chats.isEmpty;
      _version++;
      _loading = false;
    });
    if (fit) _fitSoon();
  }

  void _fitSoon() {
    // Layout of the graph finishes during the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  void _fit() {
    final gBox = _graphKey.currentContext?.findRenderObject();
    final vBox = _viewKey.currentContext?.findRenderObject();
    if (gBox is! RenderBox || vBox is! RenderBox || !gBox.hasSize || !vBox.hasSize) return;
    final gs = gBox.size;
    final vs = vBox.size;
    if (gs.width <= 0 || gs.height <= 0) return;
    var scale = (vs.width / gs.width) < (vs.height / gs.height)
        ? vs.width / gs.width
        : vs.height / gs.height;
    scale = scale.clamp(0.05, 1.0).toDouble();
    final dx = (vs.width - gs.width * scale) / 2;
    final dy = (vs.height - gs.height * scale) / 2;
    // Column-major matrix: uniform scale plus translation.
    _tc.value = Matrix4(scale, 0, 0, 0, 0, scale, 0, 0, 0, 0, 1, 0, dx, dy, 0, 1);
  }

  void _toggleExpand(String chatId) {
    final set = _app.mapExpanded;
    if (!set.remove(chatId)) set.add(chatId);
    _build(fit: true);
  }

  Future<void> _openFrom(MapItem item) async {
    final chat = item.chat;
    if (chat == null) return;
    await openChat(context, chat, startNodeId: item.startNodeId);
    if (mounted) _build();
  }

  void _showSheet(MapItem item) {
    if (item.kind == MapKind.root || item.kind == MapKind.more) return;
    final chat = item.chat;
    if (chat == null) return;
    final expanded = _app.mapExpanded.contains(chat.id);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(item.kind == MapKind.search ? 'Web lookup' : chat.title,
                style: Theme.of(context).textTheme.titleLarge),
            if (item.preview.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(item.preview),
              ),
            if (item.search != null)
              for (final r in item.search!.results)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.public, size: 18),
                  title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(r.url, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            const SizedBox(height: 8),
            _Tags(chatId: chat.id),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open chat'),
                  onPressed: () {
                    Navigator.pop(sheet);
                    _openFrom(item);
                  },
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.link),
                  label: const Text('Link to another idea'),
                  onPressed: () async {
                    Navigator.pop(sheet);
                    await linkToIdea(context, chat.id, nodeId: item.branchNodeId);
                  },
                ),
                if (item.kind == MapKind.chat && !chat.isNote)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(sheet);
                      _toggleExpand(chat.id);
                    },
                    child: Text(expanded ? 'Collapse' : 'Expand'),
                  ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(sheet);
                    editTags(context, chat.id);
                  },
                  child: const Text('Edit tags'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Linked ideas', style: Theme.of(context).textTheme.titleSmall),
            LinkedIdeas(chatId: chat.id, onOpen: () => Navigator.pop(sheet)),
          ],
        ),
      ),
    );
  }

  Widget _nodeWidget(String id) {
    final item = _items[id];
    if (item == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final base = item.chat != null ? Color(item.chat!.color) : cs.primary;

    Widget body;
    switch (item.kind) {
      case MapKind.root:
        body = _box(item.label, cs.primary, onColor(cs.primary), bold: true);
      case MapKind.more:
        body = _box(item.label, cs.surfaceContainerHighest, cs.onSurface);
      case MapKind.chat:
        final expanded = _app.mapExpanded.contains(item.chat!.id);
        body = _box(
          item.label,
          base,
          onColor(base),
          bold: true,
          pinned: item.starred,
          chevron: item.chat!.isNote ? null : (expanded ? Icons.expand_less : Icons.expand_more),
          onChevron: () => _toggleExpand(item.chat!.id),
        );
      case MapKind.branch:
        body = _box(item.label, base.withValues(alpha: 0.18), cs.onSurface,
            border: base, starred: item.starred);
      case MapKind.search:
        body = Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cs.secondaryContainer,
            border: Border.all(color: base),
          ),
          child: Icon(Icons.public, size: 16, color: cs.onSecondaryContainer),
        );
    }
    return GestureDetector(onTap: () => _showSheet(item), child: body);
  }

  Widget _box(String label, Color bg, Color fg,
      {bool bold = false,
      Color? border,
      bool pinned = false,
      bool starred = false,
      IconData? chevron,
      VoidCallback? onChevron}) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 150, minWidth: 60),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: border != null ? Border.all(color: border, width: 1.5) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pinned) Icon(Icons.push_pin, size: 12, color: fg),
          if (starred) Icon(Icons.star, size: 12, color: fg),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: fg, fontSize: 12, fontWeight: bold ? FontWeight.w600 : FontWeight.normal),
            ),
          ),
          if (chevron != null)
            GestureDetector(
              onTap: onChevron,
              child: Icon(chevron, size: 18, color: fg),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final graph = _graph;
    final algo = _algo;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Map'),
        actions: [
          IconButton(
            tooltip: app.mapLeftRight ? 'Top-down layout' : 'Left-right layout',
            icon: Icon(app.mapLeftRight ? Icons.align_vertical_top : Icons.align_horizontal_left),
            onPressed: () {
              app.mapLeftRight = !app.mapLeftRight;
              _build(fit: true);
            },
          ),
          IconButton(
            tooltip: 'Fit to screen',
            icon: const Icon(Icons.fit_screen),
            onPressed: _fit,
          ),
        ],
      ),
      body: _loading || graph == null || algo == null
          ? const Center(child: CircularProgressIndicator())
          : _empty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.account_tree_outlined, size: 48, color: cs.outline),
                        const SizedBox(height: 12),
                        const Text('Your map is empty. Create an idea first.',
                            textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                )
              : ClipRect(
                  key: _viewKey,
                  child: InteractiveViewer(
                    constrained: false,
                    transformationController: _tc,
                    boundaryMargin: const EdgeInsets.all(300),
                    minScale: 0.05,
                    maxScale: 3,
                    child: Container(
                      key: _graphKey,
                      padding: const EdgeInsets.all(24),
                      child: GraphView(
                        key: ValueKey(_version),
                        graph: graph,
                        algorithm: algo,
                        paint: Paint()
                          ..color = cs.outline
                          ..strokeWidth = 1.2
                          ..style = PaintingStyle.stroke,
                        builder: (Node node) => _nodeWidget(node.key!.value as String),
                      ),
                    ),
                  ),
                ),
    );
  }
}

/// Small tag chips row for the bottom sheet.
class _Tags extends StatelessWidget {
  const _Tags({required this.chatId});
  final String chatId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Tag>>(
      future: context.read<AppState>().repo.tagsForChat(chatId),
      builder: (context, snap) {
        final tags = snap.data ?? const <Tag>[];
        if (tags.isEmpty) return const SizedBox.shrink();
        return Wrap(
          spacing: 6,
          children: [for (final t in tags) Chip(label: Text(t.name))],
        );
      },
    );
  }
}
