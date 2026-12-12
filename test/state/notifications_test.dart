import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/notifications.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dsh/notifications');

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
            'openNotificationSettings' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  Future<ProviderContainer> create({
    Map<String, Object> values = const {},
  }) async {
    SharedPreferences.setMockInitialValues(values);
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    container.read(notificationsProvider);
    // 让 build 里的 _syncService（保活同步）跑完。
    await Future<void>.delayed(Duration.zero);
    return container;
  }

  List<MethodCall> callsTo(String method) =>
      calls.where((call) => call.method == method).toList();

  Map<Object?, Object?> notifyArgs() =>
      callsTo('notify').single.arguments as Map<Object?, Object?>;

  test('默认：通知关闭，提醒内容全部默认开启', () async {
    final container = await create();
    final settings = container.read(notificationsProvider);
    expect(settings.enabled, isFalse);
    expect(settings.keepAlive, isFalse);
    expect(settings.approvals, isTrue);
    expect(settings.questions, isTrue);
    expect(settings.errors, isTrue);
    expect(settings.turnEnd, isTrue);
    expect(settings.hasAnyKind, isTrue);
  });

  test('老配置只有 enabled 时，提醒内容按开启迁移', () async {
    final container = await create(values: {'notifications.enabled': true});
    final settings = container.read(notificationsProvider);
    expect(settings.enabled, isTrue);
    expect(settings.approvals, isTrue);
    expect(settings.questions, isTrue);
    expect(settings.errors, isTrue);
    expect(settings.turnEnd, isTrue);
  });

  test('分类开关写回偏好', () async {
    final container = await create(values: {'notifications.enabled': true});
    final controller = container.read(notificationsProvider.notifier);
    await controller.setApprovals(false);
    await controller.setQuestions(false);
    await controller.setErrors(false);
    await controller.setTurnEnd(false);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notifications.approvals'), isFalse);
    expect(prefs.getBool('notifications.questions'), isFalse);
    expect(prefs.getBool('notifications.errors'), isFalse);
    expect(prefs.getBool('notifications.turnEnd'), isFalse);
    expect(container.read(notificationsProvider).hasAnyKind, isFalse);
  });

  test('总开关关闭时不调用原生通知', () async {
    final container = await create();
    calls.clear();
    await container
        .read(notificationsProvider.notifier)
        .notify(kind: NotificationKind.approval, title: 't', body: 'b');
    expect(callsTo('notify'), isEmpty);
  });

  test('按分类开关决定是否通知', () async {
    final container = await create(
      values: {'notifications.enabled': true, 'notifications.questions': false},
    );
    final controller = container.read(notificationsProvider.notifier);
    calls.clear();
    await controller.notify(
      kind: NotificationKind.question,
      title: 't',
      body: 'q',
    );
    expect(callsTo('notify'), isEmpty);
    await controller.notify(
      kind: NotificationKind.error,
      title: 't',
      body: 'e',
    );
    expect(callsTo('notify'), hasLength(1));
  });

  test('任务结束提醒受自己的开关控制', () async {
    final container = await create(
      values: {'notifications.enabled': true, 'notifications.turnEnd': false},
    );
    final controller = container.read(notificationsProvider.notifier);
    calls.clear();
    await controller.notify(
      kind: NotificationKind.turnEnd,
      title: 't',
      body: '任务已完成',
    );
    expect(callsTo('notify'), isEmpty);

    await controller.setTurnEnd(true);
    await controller.notify(
      kind: NotificationKind.turnEnd,
      title: 't',
      body: '任务已完成',
    );
    expect(callsTo('notify'), hasLength(1));
  });

  test('通知参数带标题和正文', () async {
    final container = await create(values: {'notifications.enabled': true});
    calls.clear();
    await container
        .read(notificationsProvider.notifier)
        .notify(kind: NotificationKind.approval, title: '标题', body: '正文');
    final args = notifyArgs();
    expect(args['title'], '标题');
    expect(args['body'], '正文');
  });

  test('授予权限后总开关打开并持久化', () async {
    final container = await create();
    final ok = await container
        .read(notificationsProvider.notifier)
        .setEnabled(true);
    expect(ok, isTrue);
    expect(container.read(notificationsProvider).enabled, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool('notifications.enabled'),
      isTrue,
    );
  });

  test('拒绝权限时总开关保持关闭且不落盘', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _channel,
          (call) async => call.method == 'requestPermission' ? false : true,
        );
    final container = await create();
    final ok = await container
        .read(notificationsProvider.notifier)
        .setEnabled(true);
    expect(ok, isFalse);
    expect(container.read(notificationsProvider).enabled, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool('notifications.enabled'),
      isNull,
    );
  });

  test('关闭总开关会同时停止保活', () async {
    final container = await create(
      values: {'notifications.enabled': true, 'notifications.keepAlive': true},
    );
    calls.clear();
    await container.read(notificationsProvider.notifier).setEnabled(false);
    expect(container.read(notificationsProvider).keepAlive, isFalse);
    expect(callsTo('stopKeepAlive'), hasLength(1));
    expect(
      (await SharedPreferences.getInstance()).getBool(
        'notifications.keepAlive',
      ),
      isFalse,
    );
  });

  test('打开保活会自动打开通知并启动服务', () async {
    final container = await create();
    calls.clear();
    await container.read(notificationsProvider.notifier).setKeepAlive(true);
    final settings = container.read(notificationsProvider);
    expect(settings.enabled, isTrue);
    expect(settings.keepAlive, isTrue);
    expect(callsTo('startKeepAlive'), isNotEmpty);
  });

  test('查询系统通知权限', () async {
    final container = await create();
    final controller = container.read(notificationsProvider.notifier);
    expect(await controller.checkPermission(), isTrue);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async => false);
    expect(await controller.checkPermission(), isFalse);
  });

  test('测试提醒只在总开关打开时发送', () async {
    final container = await create(values: {'notifications.enabled': true});
    calls.clear();
    expect(
      await container
          .read(notificationsProvider.notifier)
          .sendTestNotification(),
      isTrue,
    );
    final args = notifyArgs();
    expect(args['title'], 'DSH 远程');

    final off = await create();
    calls.clear();
    expect(
      await off.read(notificationsProvider.notifier).sendTestNotification(),
      isFalse,
    );
    expect(callsTo('notify'), isEmpty);
  });

  group('任务结束跟踪', () {
    TurnTrace ended(int endSeq, String reason) => TurnTrace(
      turn: endSeq,
      startSeq: endSeq - 1,
      start: DateTime(2026, 12, 11, 10),
      spans: const [],
      endSeq: endSeq,
      end: DateTime(2026, 12, 11, 10, 0, 5),
      endReason: TurnEndReason(reason),
    );

    test('首次快照只建基线，不把历史完成轮当成新结束', () {
      final tracker = TurnCompletionTracker();
      expect(tracker.update([ended(9, 'completed')]), isNull);
      expect(tracker.update([ended(9, 'completed')]), isNull);
    });

    test('新的正常完成轮返回该轮，后续快照不重复', () {
      final tracker = TurnCompletionTracker();
      tracker.update([ended(5, 'completed')]);
      final turns = [ended(5, 'completed'), ended(9, 'completed')];
      expect(tracker.update(turns)?.endSeq, 9);
      expect(tracker.update(turns), isNull);
    });

    test('非 completed 的结束不提醒，但推进基线', () {
      final tracker = TurnCompletionTracker();
      tracker.update([ended(5, 'completed')]);
      final aborted = [ended(5, 'completed'), ended(9, 'aborted')];
      expect(tracker.update(aborted), isNull);
      expect(tracker.update([...aborted, ended(11, 'completed')])?.endSeq, 11);
    });

    test('一次快照里连续完成多轮只报最新一轮', () {
      final tracker = TurnCompletionTracker();
      tracker.update(const []);
      final turns = [ended(5, 'completed'), ended(9, 'completed')];
      expect(tracker.update(turns)?.endSeq, 9);
      expect(tracker.update(turns), isNull);
    });

    test('reset 后按新会话重新建基线', () {
      final tracker = TurnCompletionTracker();
      tracker.update([ended(5, 'completed')]);
      tracker.reset();
      expect(tracker.update([ended(9, 'completed')]), isNull);
    });
  });
}
