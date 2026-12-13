import 'package:dsh_android/state/notifications.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/sessions.dart';
import 'package:dsh_android/ui/shell/notification_tap_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSelectedSessionController extends SelectedSessionController {
  FakeSelectedSessionController(this.initial);

  final String? initial;

  @override
  String? build() => initial;

  String? get value => state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String? pendingSession;

  setUp(() {
    pendingSession = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, (call) async {
          if (call.method == 'takePendingOpenSession') return pendingSession;
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, null);
  });

  Future<(ProviderContainer, FakeSelectedSessionController)> pump(
    WidgetTester tester, {
    String? pending,
  }) async {
    pendingSession = pending;
    final fake = FakeSelectedSessionController(null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        selectedSessionProvider.overrideWith(() => fake),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: NotificationTapHandler(
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const Scaffold(body: Text('第二页')),
                      ),
                    ),
                    child: const Text('第一页'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(selectedSessionProvider);
    return (container, fake);
  }

  Future<void> sendOpenSession(String sessionId) async {
    final data = const StandardMethodCodec().encodeMethodCall(
      MethodCall('openSession', sessionId),
    );
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(notificationsChannel.name, data, (_) {});
  }

  testWidgets('冷启动通知点击会选中会话', (tester) async {
    final (_, fake) = await pump(tester, pending: 's1');
    expect(fake.value, 's1');
  });

  testWidgets('运行中收到 openSession 会切换会话', (tester) async {
    final (_, fake) = await pump(tester);
    expect(fake.value, isNull);

    await sendOpenSession('s2');
    await tester.pump();
    expect(fake.value, 's2');
  });

  testWidgets('收到 openSession 会先回到根路由', (tester) async {
    final (_, fake) = await pump(tester);
    await tester.tap(find.text('第一页'));
    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);

    await sendOpenSession('s2');
    await tester.pumpAndSettle();

    expect(fake.value, 's2');
    expect(find.text('第一页'), findsOneWidget);
    expect(find.text('第二页'), findsNothing);
  });
}
