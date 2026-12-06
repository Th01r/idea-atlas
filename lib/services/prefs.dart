import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Look-and-feel preferences. Not secret, so they live in a tiny JSON file that
/// loads in a few milliseconds (secure storage is slow on weak phones).
class UiPrefs {
  UiPrefs({
    this.themeMode = ThemeMode.system,
    this.fontSize = defaultFontSize,
    this.accent = 0xFF6750A4,
  });

  static const double defaultFontSize = 14;
  static const double minFontSize = 10;
  static const double maxFontSize = 36;

  ThemeMode themeMode;
  double fontSize; // points; 14 = normal
  int accent;

  Map<String, Object?> toJson() =>
      {'theme': themeMode.name, 'fontSize': fontSize, 'accent': accent};

  factory UiPrefs.fromJson(Map<String, dynamic> j) {
    final size = ((j['fontSize'] ?? defaultFontSize) as num).toDouble();
    return UiPrefs(
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == j['theme'],
        orElse: () => ThemeMode.system,
      ),
      fontSize: size.clamp(minFontSize, maxFontSize).toDouble(),
      accent: (j['accent'] as int?) ?? 0xFF6750A4,
    );
  }
}

class PrefsStore {
  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, 'ui_prefs.json'));
  }

  Future<UiPrefs> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return UiPrefs();
      return UiPrefs.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      return UiPrefs();
    }
  }

  Future<void> save(UiPrefs prefs) async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode(prefs.toJson()));
    } catch (_) {}
  }
}
