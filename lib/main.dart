import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'services/prefs.dart';
import 'state/app_state.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Tiny file read, so the very first frame already has the right theme and font size.
  final prefs = await PrefsStore().load();
  runApp(
    ChangeNotifierProvider<AppState>(
      create: (_) => AppState(prefs)..init(),
      child: const IdeaAtlasApp(),
    ),
  );
}

class IdeaAtlasApp extends StatelessWidget {
  const IdeaAtlasApp({super.key});

  ThemeData _theme(Color seed, Brightness brightness) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: brightness),
        appBarTheme: const AppBarTheme(centerTitle: false),
      );

  @override
  Widget build(BuildContext context) {
    // Only rebuild the whole app when appearance changes, not on every data change.
    final (mode, fontSize, accent) = context.select<AppState, (ThemeMode, double, int)>(
        (a) => (a.prefs.themeMode, a.prefs.fontSize, a.prefs.accent));
    final seed = Color(accent);

    return MaterialApp(
      title: 'Idea Atlas',
      debugShowCheckedModeBanner: false,
      theme: _theme(seed, Brightness.light),
      darkTheme: _theme(seed, Brightness.dark),
      themeMode: mode,
      builder: (context, child) {
        // User font size multiplies the phone's own accessibility setting.
        final mq = MediaQuery.of(context);
        final system = mq.textScaler.scale(UiPrefs.defaultFontSize) / UiPrefs.defaultFontSize;
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(system * fontSize / UiPrefs.defaultFontSize),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HomeShell(),
    );
  }
}
