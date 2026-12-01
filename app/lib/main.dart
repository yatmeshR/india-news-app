import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'push/push_service.dart';
import 'state/push_provider.dart';
import 'state/settings_provider.dart';

Future<void> main() async {
  usePathUrlStrategy(); // web: /feed instead of /#/feed
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final push = PushService();
  await push.init(); // no-op unless Firebase is configured on Android
  runApp(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        pushServiceProvider.overrideWithValue(push),
      ],
      child: const NewsApp(),
    ),
  );
}
