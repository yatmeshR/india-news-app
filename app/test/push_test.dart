import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:news_app/app.dart';
import 'package:news_app/push/push_service.dart';
import 'package:news_app/state/push_provider.dart';
import 'package:news_app/state/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePush extends PushService {
  FakePush({this.allow = true}) {
    ready = true;
  }
  final bool allow;
  final calls = <String>[];

  @override
  Future<bool> enable(String lang) async {
    calls.add('enable:$lang');
    return allow;
  }

  @override
  Future<void> disable() async => calls.add('disable');

  @override
  Stream<PushAlert> get foreground => const Stream.empty();
  @override
  Stream<String> get opened => const Stream.empty();
  @override
  Future<String?> launchArticleId() async => null;
}

Future<ProviderContainer> pump(WidgetTester tester, FakePush push, Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(sp),
    pushServiceProvider.overrideWithValue(push),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const NewsApp()));
  await tester.pump(const Duration(milliseconds: 100));
  return container;
}

void main() {
  testWidgets('turning breaking news on subscribes to the language topic', (tester) async {
    final push = FakePush();
    final c = await pump(tester, push, {'onboarded': true, 'language': 'mr'});
    expect(push.calls, isEmpty);

    c.read(settingsProvider.notifier).setBreakingAlerts(true);
    await tester.pump();
    expect(push.calls, ['enable:mr']);

    c.read(settingsProvider.notifier).setLanguage('hi');
    await tester.pump();
    expect(push.calls.last, 'enable:hi'); // moves to the new language topic

    c.read(settingsProvider.notifier).setBreakingAlerts(false);
    await tester.pump();
    expect(push.calls.last, 'disable');
    await tester.pump(const Duration(seconds: 3)); // let the splash timer finish
  });

  testWidgets('no permission prompt before onboarding is finished', (tester) async {
    final push = FakePush();
    final c = await pump(tester, push, {'breakingAlerts': true});
    expect(push.calls, isEmpty);
    c.read(settingsProvider.notifier).completeOnboarding();
    await tester.pump();
    expect(push.calls, ['enable:en']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('declined permission switches the setting back off', (tester) async {
    final push = FakePush(allow: false);
    final c = await pump(tester, push, {'onboarded': true});
    c.read(settingsProvider.notifier).setBreakingAlerts(true);
    await tester.pump();
    await tester.pump();
    expect(c.read(settingsProvider).breakingAlerts, isFalse);
    await tester.pump(const Duration(seconds: 3));
  });

  test('topic names match the backend', () {
    expect(PushService.topicFor('hi'), 'breaking-hi');
  });
}
