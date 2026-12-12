import 'package:dsh_android/state/chat.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/ui/shell/notification_watcher.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dsh/notifications');

class FakeChatController extends ChatController {
  FakeChatController(this.initial) : super('s1');

  final ChatSnapshot initial;

  @override
  ChatSnapshot build() => initial;

  void emit(ChatSnapshot snapshot) => state = snapshot;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'requestPermission' || 'areNotificationsEnabled' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
  });

  TurnTrace ended(int endSeq, String reason) => TurnTrace(
    turn: endSeq,
    startSeq: endSeq - 1,
    start: DateTime(2026, 12, 12, 10),
    spans: const [],
    endSeq: endSeq,
    end: DateTime(2026, 12, 12, 10, 0, 5),
    endReason: TurnEndReason(reason),
  );

  ChatSnapshot snapshot(List<TurnTrace> turns) => ChatSnapshot(
    loading: false,
    running: turns.any((turn) => turn.endSeq == null),
    title: '会话标题',
    turns: turns,
  );

  Future<(FakeChatController, SharedPreferences)> pump(
    WidgetTester tester, {
    required ChatSnapshot initial,
  }) async {
    SharedPreferences.setMockInitialValues({'notifications.enabled': true});
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeChatController(initial);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          chatProvider('s1').overrideWith(() => fake),
        ],
        child: const MaterialApp(
          home: Scaffold(body: NotificationWatcher(sessionId: 's1')),
        ),
      ),
    );
    await tester.pump();
    return (fake, prefs);
  }

  List<MethodCall> notifyCalls() =>
      calls.where((call) => call.method == 'notify').toList();

  testWidgets('后台时新一轮正常完成会发任务结束提醒', (tester) async {
    final (fake, _) = await pump(
      tester,
      initial: snapshot([ended(5, 'completed')]),
    );
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.paused,
    );

    fake.emit(snapshot([ended(5, 'completed'), ended(9, 'completed')]));
    await tester.pump();

    final notify = notifyCalls().single;
    final args = notify.arguments as Map<Object?, Object?>;
    expect(args['title'], '会话标题');
    expect(args['body'], contains('任务已完成'));
  });

  testWidgets('前台完成不打扰，后台只认新完成的轮', (tester) async {
    final (fake, _) = await pump(
      tester,
      initial: snapshot([ended(5, 'completed')]),
    );
    fake.emit(snapshot([ended(5, 'completed'), ended(9, 'completed')]));
    await tester.pump();
    expect(notifyCalls(), isEmpty);

    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.paused,
    );
    fake.emit(snapshot([ended(5, 'completed'), ended(9, 'completed')]));
    await tester.pump();
    expect(notifyCalls(), isEmpty);
  });

  testWidgets('后台结束但不是正常完成时不发任务结束提醒', (tester) async {
    final (fake, _) = await pump(
      tester,
      initial: snapshot([ended(5, 'completed')]),
    );
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.paused,
    );

    fake.emit(snapshot([ended(5, 'completed'), ended(9, 'aborted')]));
    await tester.pump();
    expect(notifyCalls(), isEmpty);
  });
}
