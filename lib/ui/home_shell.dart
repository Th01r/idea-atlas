import 'package:flutter/material.dart';

import 'ideas_screen.dart';
import 'map_screen.dart';
import 'settings_screen.dart';

/// Bottom navigation: Ideas, Map, Settings. Only the selected tab is mounted,
/// so the Map reloads fresh data every time it is opened. The shell shows
/// immediately; the Ideas list fills in as soon as the database answers.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final Widget body;
    switch (_index) {
      case 1:
        body = const MapScreen();
      case 2:
        body = const SettingsScreen();
      default:
        body = const IdeasScreen();
    }
    // Back on Map/Settings returns to Ideas instead of closing the app.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _index = 0);
      },
      child: Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.lightbulb_outline),
                selectedIcon: Icon(Icons.lightbulb),
                label: 'Ideas'),
            NavigationDestination(
                icon: Icon(Icons.account_tree_outlined),
                selectedIcon: Icon(Icons.account_tree),
                label: 'Map'),
            NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings'),
          ],
        ),
      ),
    );
  }
}
