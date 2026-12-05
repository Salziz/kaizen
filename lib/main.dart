import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'controllers/chat_controller.dart';
import 'services/catalogue_repository.dart';
import 'screens/chat_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/home_shell.dart';
import 'theme/kaizen_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load the latest hosted prices in the background; the built-in copy is
  // used until (and unless) they arrive.
  unawaited(CatalogueRepository.instance.refresh());
  final prefs = SharedPreferencesAsync();
  final onboardingCompleted =
      await prefs.getBool('onboarding_completed') ?? false;
  runApp(KaizenApp(showOnboarding: !onboardingCompleted));
}

class KaizenApp extends StatelessWidget {
  const KaizenApp({
    super.key,
    this.controller,
    this.showOnboarding,
    this.homeScreen,
  });

  final ChatController? controller;
  final bool? showOnboarding;
  final Widget? homeScreen;

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (homeScreen != null) {
      home = homeScreen!;
    } else if (showOnboarding == true) {
      home = OnboardingScreen(controller: controller);
    } else if (showOnboarding == false) {
      home = HomeShell(controller: controller);
    } else {
      home = ChatScreen(controller: controller);
    }

    return MaterialApp(
      title: 'Kaizen',
      restorationScopeId: 'kaizen_app',
      theme: buildKaizenTheme(),
      home: home,
    );
  }
}
