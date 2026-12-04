import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/ai.dart';
import '../services/secrets.dart';
import '../state/app_state.dart';
import 'util.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late String _provider;
  final _base = TextEditingController();
  final _key = TextEditingController();
  final _model = TextEditingController();
  final _brave = TextEditingController();
  final _tavily = TextEditingController();
  bool _showKey = false;
  bool _testing = false;
  String? _testMsg;
  bool _testOk = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>().settings;
    _provider = s.provider;
    _base.text = s.baseUrl;
    _key.text = s.apiKey;
    _model.text = s.model;
    _brave.text = s.braveKey;
    _tavily.text = s.tavilyKey;
  }

  @override
  void dispose() {
    for (final c in [_base, _key, _model, _brave, _tavily]) {
      c.dispose();
    }
    super.dispose();
  }

  Preset get _preset => presets.firstWhere((p) => p.id == _provider, orElse: () => presets.last);
  String get _baseUrl => _provider == 'custom' ? _base.text.trim() : _preset.baseUrl;

  AppSettings _collect() {
    final s = context.read<AppState>().settings;
    return AppSettings(
      provider: _provider,
      baseUrl: _base.text.trim(),
      apiKey: _key.text.trim(),
      model: _model.text.trim(),
      braveKey: _brave.text.trim(),
      tavilyKey: _tavily.text.trim(),
      tipDismissed: s.tipDismissed,
    );
  }

  Future<void> _save() async {
    await context.read<AppState>().saveSettings(_collect());
    if (mounted) snack(context, 'Settings saved');
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testMsg = null;
    });
    final app = context.read<AppState>();
    try {
      await app.ai.complete(
        baseUrl: _baseUrl,
        apiKey: _key.text,
        model: _model.text,
        messages: const [
          {'role': 'user', 'content': 'Reply with the single word: OK'}
        ],
      );
      _testOk = true;
      _testMsg = 'Connection works.';
    } on AiException catch (e) {
      _testOk = false;
      _testMsg = e.message;
    } catch (_) {
      _testOk = false;
      _testMsg = 'Something went wrong. Please try again.';
    }
    if (mounted) setState(() => _testing = false);
  }

  Future<void> _run(Future<void> Function() job, String okMsg) async {
    try {
      await job();
      if (mounted && okMsg.isNotEmpty) snack(context, okMsg);
    } on FormatException catch (e) {
      if (mounted) snack(context, e.message);
    } catch (_) {
      if (mounted) snack(context, 'That did not work. Please try again.');
    }
  }

  Future<void> _import() async {
    final app = context.read<AppState>();
    await _run(() async {
      final data = await app.exporter.pickBackup();
      if (data == null) return;
      final added = await app.repo.importData(data);
      await app.refresh();
      if (mounted) snack(context, 'Imported. $added new idea${added == 1 ? '' : 's'} added.');
    }, '');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('AI provider', style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final p in presets)
                ChoiceChip(
                  label: Text(p.name),
                  selected: _provider == p.id,
                  onSelected: (_) => setState(() {
                    _provider = p.id;
                    if (p.models.isNotEmpty && !p.models.contains(_model.text.trim())) {
                      _model.text = p.models.first;
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_provider == 'custom')
            TextField(
              controller: _base,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Base URL',
                hintText: 'https://example.com/v1',
                border: OutlineInputBorder(),
              ),
            )
          else
            Text(_preset.baseUrl, style: text.bodySmall?.copyWith(color: cs.outline)),
          const SizedBox(height: 12),
          TextField(
            controller: _key,
            obscureText: !_showKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'API key',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _model,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Model name',
              border: OutlineInputBorder(),
            ),
          ),
          if (_preset.models.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final m in _preset.models)
                  ActionChip(
                    label: Text(_preset.freeModels.contains(m) ? '$m · free' : m,
                        style: text.labelSmall),
                    onPressed: () => setState(() => _model.text = m),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton(onPressed: _save, child: const Text('Save')),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: _testing ? null : _test,
                child: _testing
                    ? const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Test connection'),
              ),
            ],
          ),
          if (_testMsg != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_testMsg!, style: TextStyle(color: _testOk ? Colors.green : cs.error)),
            ),
          const Divider(height: 32),
          Text('Better web search (optional)', style: text.titleMedium),
          const SizedBox(height: 4),
          Text('Web search works without keys. Add one of these for better results.',
              style: text.bodySmall),
          const SizedBox(height: 8),
          TextField(
            controller: _brave,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'Brave Search key', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tavily,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'Tavily key', border: OutlineInputBorder()),
          ),
          const Divider(height: 32),
          Text('Backup', style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.upload_file),
                label: const Text('Export JSON'),
                onPressed: () => _run(() => app.exporter.shareJson(app.repo), ''),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.description_outlined),
                label: const Text('Export Markdown'),
                onPressed: () => _run(() => app.exporter.shareMarkdown(app.repo), ''),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.download),
                label: const Text('Import JSON'),
                onPressed: _import,
              ),
            ],
          ),
          const Divider(height: 32),
          Text('Privacy', style: text.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'What is sent where:\n\n'
                '• Your chat messages (the path from the first message to the one you are '
                'replying to) are sent to the AI provider you chose, together with your API key '
                'as a request header.\n\n'
                '• If the globe is ON in a chat, ONLY your latest question text is sent to '
                'Wikipedia and DuckDuckGo (or Brave / Tavily if you added a key). Never your chat '
                'history or API keys. The results that come back are then included in the '
                'request to your AI provider.\n\n'
                '• Everything else (ideas, tags, links, the map, backups) stays on this phone.\n\n'
                '• Your keys are kept in Android\'s encrypted secure storage and are never logged.\n\n'
                '• No accounts, no analytics, no ads, no tracking.',
                style: text.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
