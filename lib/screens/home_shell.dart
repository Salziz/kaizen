import 'package:flutter/material.dart';

import '../controllers/chat_controller.dart';
import 'projects_screen.dart';
import 'subscriptions_screen.dart';

/// The app's home: Projects and Subscriptions tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.controller});

  final ChatController? controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  var _index = 0;
  final _subscriptionsKey = GlobalKey<SubscriptionsScreenState>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          ProjectsScreen(controller: widget.controller),
          Scaffold(body: SubscriptionsScreen(key: _subscriptionsKey)),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          if (i == 1) _subscriptionsKey.currentState?.reload();
        },
        destinations: const [
          NavigationDestination(
            key: Key('tab_projects'),
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Projects',
          ),
          NavigationDestination(
            key: Key('tab_subscriptions'),
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Subscriptions',
          ),
        ],
      ),
    );
  }
}
