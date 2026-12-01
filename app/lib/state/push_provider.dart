import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/router/app_router.dart';
import '../push/push_service.dart';
import 'settings_provider.dart';

/// Overridden in main() with an initialised instance (and with a fake in tests).
final pushServiceProvider = Provider<PushService>((ref) => PushService());

/// Lets providers show snackbars without a BuildContext.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Article from a notification that launched the app; the splash opens it after the feed.
final pendingArticleIdProvider = StateProvider<String?>((ref) => null);

/// Keeps device subscriptions in step with Settings and routes notification taps.
/// Watch it once near the app root.
final pushSyncProvider = Provider<void>((ref) {
  final push = ref.watch(pushServiceProvider);

  // Subscribe only after onboarding: Android's permission prompt belongs after "Get started".
  ref.listen<({bool on, String lang})>(
    settingsProvider.select((s) => (on: s.breakingAlerts && s.onboarded, lang: s.language)),
    (prev, next) async {
      if (!next.on) {
        if (prev?.on ?? false) await push.disable();
        return;
      }
      final ok = await push.enable(next.lang);
      if (!ok && push.ready) {
        // Permission declined: reflect that in Settings instead of pretending alerts are on.
        ref.read(settingsProvider.notifier).setBreakingAlerts(false);
        final s = ref.read(stringsProvider);
        rootMessengerKey.currentState
          ?..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text('${s('alertOff')}. ${s('alertOffBody')}')));
      }
    },
    fireImmediately: true,
  );

  void open(String id) => ref.read(routerProvider).push(Routes.article(id));

  final subs = <StreamSubscription<dynamic>>[
    push.opened.listen(open),
    push.foreground.listen((alert) {
      final s = ref.read(stringsProvider);
      final id = alert.articleId;
      rootMessengerKey.currentState
        ?..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(alert.title.isEmpty ? alert.body : alert.title, maxLines: 2),
          duration: const Duration(seconds: 8),
          action: id == null ? null : SnackBarAction(label: s('read'), onPressed: () => open(id)),
        ));
    }),
  ];
  ref.onDispose(() {
    for (final s in subs) {
      s.cancel();
    }
  });

  push.launchArticleId().then((id) {
    if (id == null) return;
    final path = ref.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
    if (path == Routes.splash) {
      ref.read(pendingArticleIdProvider.notifier).state = id; // splash opens it after the feed
    } else {
      open(id);
    }
  });
});
