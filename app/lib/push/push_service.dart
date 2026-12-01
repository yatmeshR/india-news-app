import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/l10n/languages.dart';

/// A breaking-news push that arrived while the app was open.
class PushAlert {
  const PushAlert({required this.title, required this.body, this.articleId});
  final String title;
  final String body;
  final String? articleId;
}

/// Thin wrapper over Firebase Cloud Messaging so the rest of the app (and tests) never touch it.
///
/// The backend publishes to one topic per language, `breaking-<lang>`; the device just subscribes
/// to the topic for the current language, so no tokens are stored on a server.
/// Works only on Android once `android/app/google-services.json` exists; otherwise every
/// method is a harmless no-op and [ready] stays false.
class PushService {
  PushService();

  bool ready = false;

  static String topicFor(String lang) => 'breaking-$lang';

  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Firebase.initializeApp();
      ready = true;
    } catch (e) {
      debugPrint('Push disabled (Firebase not configured): $e');
    }
  }

  /// Asks for notification permission (Android 13+) and subscribes to [lang]'s topic.
  /// Returns false when push is unavailable or the user declined.
  Future<bool> enable(String lang) async {
    if (!ready) return false;
    try {
      final m = FirebaseMessaging.instance;
      final settings = await m.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return false;
      await Future.wait([
        for (final l in kLanguages)
          l.code == lang ? m.subscribeToTopic(topicFor(l.code)) : m.unsubscribeFromTopic(topicFor(l.code)),
      ]);
      return true;
    } catch (e) {
      debugPrint('Push enable failed: $e');
      return false;
    }
  }

  Future<void> disable() async {
    if (!ready) return;
    try {
      await Future.wait([
        for (final l in kLanguages) FirebaseMessaging.instance.unsubscribeFromTopic(topicFor(l.code)),
      ]);
    } catch (e) {
      debugPrint('Push disable failed: $e');
    }
  }

  /// Messages received while the app is in the foreground (the system shows no banner then).
  Stream<PushAlert> get foreground => ready
      ? FirebaseMessaging.onMessage.map(
          (m) => PushAlert(
            title: m.notification?.title ?? '',
            body: m.notification?.body ?? '',
            articleId: m.data['article_id'] as String?,
          ),
        )
      : const Stream.empty();

  /// Article id of a notification the user tapped while the app was in the background.
  Stream<String> get opened => ready
      ? FirebaseMessaging.onMessageOpenedApp
          .map((m) => m.data['article_id'] as String?)
          .where((id) => id != null)
          .cast<String>()
      : const Stream.empty();

  /// Article id of the notification that launched the app from a terminated state, if any.
  Future<String?> launchArticleId() async {
    if (!ready) return null;
    final m = await FirebaseMessaging.instance.getInitialMessage();
    return m?.data['article_id'] as String?;
  }
}
