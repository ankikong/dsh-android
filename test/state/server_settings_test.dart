import 'package:dsh_android/state/server_settings.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Host busyEnter：steer 是插话，queue/缺失/未知值回退排队', () {
    expect(promptModeFromBusyEnter('steer'), PromptMode.steer);
    expect(promptModeFromBusyEnter('queue'), PromptMode.queue);
    expect(promptModeFromBusyEnter(null), PromptMode.queue);
    expect(promptModeFromBusyEnter(''), PromptMode.queue);
    expect(promptModeFromBusyEnter('interrupt'), PromptMode.queue);
  });
}
