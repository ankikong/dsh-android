import 'dart:async';

import 'package:dsh_android/state/connection.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/sessions.dart';
import 'package:dsh_android/ui/shell/notification_watcher.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dsh/notifications');

class FakeSessionsController extends SessionsController {
  FakeSessionsController(this.value);

  final SessionsState value;

  @override
  Future<SessionsState> build() async => value;
}

SessionSummary session(
  String id, {
  required String title,
  bool running = false,
  String? origin,
}) => SessionSummary(
  sessionId: id,
  updatedAt: DateTime(2026, 12, 12),
  running: running,
  blank: false,
  agentAvailable: true,
  origin: origin,
  projections: SessionProjections(0, {'title': title}),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late StreamController<HostEvent> events;

  setUp(() {
    calls = [];
    events = StreamController<HostEvent>.broadcast();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'requestPermission' || 'areNotificationsEnabled' => true,
            _ => null,
          };
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    await events.close();
  });

  List<MethodCall> notifyCalls() =>
      calls.where((call) => call.method == 'notify').toList();

  Map<Object?, Object?> args(MethodCall call) =>
      call.arguments as Map<Object?, Object?>;

  Future<void> pump(WidgetTester tester, {SessionsState? state}) async {
    SharedPreferences.setMockInitialValues({'notifications.enabled': true});
    final prefs = await SharedPreferences.getInstance();
    final sessions = state ?? SessionsState(all: [session('s1', title: '会话一')]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sessionsProvider.overrideWith(() => FakeSessionsController(sessions)),
          hostEventsProvider.overrideWithValue(events.stream),
        ],
        child: const MaterialApp(home: Scaffold(body: NotificationWatcher())),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  void pause() => TestWidgetsFlutterBinding.instance
      .handleAppLifecycleStateChanged(AppLifecycleState.paused);

  testWidgets('后台时其它会话的确认也会提醒', (tester) async {
    await pump(tester);
    pause();
    events.add(
      ApprovalRequestedEvent(
        ApprovalRequest(eventId: 'a1', sessionId: 's1', toolName: 'Bash'),
      ),
    );
    await tester.pump();

    final notify = notifyCalls().single;
    expect(args(notify)['title'], '会话一');
    expect(args(notify)['body'], '需要确认：Bash');
    expect(args(notify)['sessionId'], 's1');
  });

  testWidgets('前台不提醒；后台重复投递同一审批只提醒一次', (tester) async {
    await pump(tester);
    final request = ApprovalRequest(
      eventId: 'a1',
      sessionId: 's1',
      toolName: 'Bash',
    );
    events.add(ApprovalRequestedEvent(request));
    await tester.pump();
    expect(notifyCalls(), isEmpty);

    pause();
    events.add(ApprovalRequestedEvent(request));
    await tester.pump();
    expect(notifyCalls(), isEmpty);

    events.add(
      ApprovalRequestedEvent(
        ApprovalRequest(eventId: 'a2', sessionId: 's1', toolName: 'Read'),
      ),
    );
    await tester.pump();
    expect(notifyCalls(), hasLength(1));
  });

  testWidgets('后台提问会提醒', (tester) async {
    await pump(tester);
    pause();
    events.add(
      UserQuestionRequestedEvent(
        UserQuestionRequest(
          eventId: 'q1',
          sessionId: 's1',
          questions: const [],
        ),
      ),
    );
    await tester.pump();

    final notify = notifyCalls().single;
    expect(args(notify)['body'], '需要你的回答');
  });

  testWidgets('后台失败会提醒', (tester) async {
    await pump(tester);
    pause();
    events.add(const SessionErrorEvent('s1', 'boom'));
    await tester.pump();

    final notify = notifyCalls().single;
    expect(args(notify)['title'], '会话一');
    expect(args(notify)['body'], 'boom');
  });

  testWidgets('会话从运行变为不运行会发结束提醒', (tester) async {
    await pump(tester);
    pause();
    events.add(const SessionStatusEvent('s1', true));
    await tester.pump();
    events.add(const SessionStatusEvent('s1', false));
    await tester.pump();

    final notify = notifyCalls().single;
    expect(args(notify)['title'], '会话一');
    expect(args(notify)['body'], '任务已结束');
  });

  testWidgets('没有运行基线的结束不提醒', (tester) async {
    await pump(tester);
    pause();
    events.add(const SessionStatusEvent('s1', false));
    await tester.pump();
    expect(notifyCalls(), isEmpty);
  });

  testWidgets('子代理会话不单独报结束', (tester) async {
    await pump(
      tester,
      state: SessionsState(
        all: [session('s1', title: '子代理', origin: 'subagent')],
      ),
    );
    pause();
    events.add(const SessionStatusEvent('s1', true));
    await tester.pump();
    events.add(const SessionStatusEvent('s1', false));
    await tester.pump();
    expect(notifyCalls(), isEmpty);
  });

  testWidgets('失败后紧随的结束不重复提醒', (tester) async {
    await pump(tester);
    pause();
    events.add(const SessionStatusEvent('s1', true));
    await tester.pump();
    events.add(const SessionErrorEvent('s1', 'boom'));
    await tester.pump();
    events.add(const SessionStatusEvent('s1', false));
    await tester.pump();

    final notify = notifyCalls().single;
    expect(args(notify)['body'], 'boom');
  });
}
